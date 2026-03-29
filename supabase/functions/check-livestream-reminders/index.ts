import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------

interface LivestreamEvent {
  id: string;
  title: string;
}

interface DeviceToken {
  token: string;
}

interface ApnsResult {
  token: string;
  status: number;
  reason?: string;
}

// ---------------------------------------------------------------------------
// APNs JWT (ES256, no external dependencies — Deno crypto.subtle)
// ---------------------------------------------------------------------------

function base64UrlToBytes(base64url: string): Uint8Array {
  const base64 = base64url.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64.padEnd(base64.length + (4 - (base64.length % 4)) % 4, "=");
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function bytesToBase64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=/g, "");
}

function pemToDer(pem: string): Uint8Array {
  const stripped = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  return base64UrlToBytes(stripped.replace(/\+/g, "-").replace(/\//g, "_"));
}

async function generateApnsJwt(
  keyP8: string,
  keyId: string,
  teamId: string
): Promise<string> {
  const header = { alg: "ES256", kid: keyId };
  const now = Math.floor(Date.now() / 1000);
  const payload = { iss: teamId, iat: now };

  const encodedHeader = bytesToBase64Url(
    new TextEncoder().encode(JSON.stringify(header))
  );
  const encodedPayload = bytesToBase64Url(
    new TextEncoder().encode(JSON.stringify(payload))
  );
  const signingInput = `${encodedHeader}.${encodedPayload}`;

  const keyDer = pemToDer(keyP8);
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    keyDer,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    cryptoKey,
    new TextEncoder().encode(signingInput)
  );

  return `${signingInput}.${bytesToBase64Url(new Uint8Array(signature))}`;
}

// ---------------------------------------------------------------------------
// Send a single APNs push notification
// ---------------------------------------------------------------------------

async function sendApnsNotification(
  token: string,
  jwt: string,
  bundleId: string,
  title: string,
  body: string,
  streamId: string
): Promise<ApnsResult> {
  const url = `https://api.push.apple.com/3/device/${token}`;

  const notificationPayload = {
    aps: {
      alert: { title, body },
      sound: "default",
    },
    stream_id: streamId,
    notification_type: "livestream_reminder",
  };

  const response = await fetch(url, {
    method: "POST",
    headers: {
      "authorization": `bearer ${jwt}`,
      "apns-topic": bundleId,
      "apns-push-type": "alert",
      "content-type": "application/json",
    },
    body: JSON.stringify(notificationPayload),
  });

  let reason: string | undefined;
  if (!response.ok) {
    try {
      const json = (await response.json()) as { reason?: string };
      reason = json.reason;
    } catch {
      // ignore parse errors
    }
    console.error(`APNs error for token ${token.slice(0, 10)}...: status=${response.status} reason=${reason}`);
  }

  return { token, status: response.status, reason };
}

// ---------------------------------------------------------------------------
// Edge Function entry point
// ---------------------------------------------------------------------------

Deno.serve(async (_req: Request): Promise<Response> => {
  try {
    const apnsKey = Deno.env.get("APNS_KEY");
    const apnsKeyId = Deno.env.get("APNS_KEY_ID");
    const apnsTeamId = Deno.env.get("APNS_TEAM_ID");
    const apnsBundleId = Deno.env.get("APNS_BUNDLE_ID");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!apnsKey || !apnsKeyId || !apnsTeamId || !apnsBundleId || !supabaseUrl || !serviceRoleKey) {
      console.error("Missing required environment variables");
      return new Response(
        JSON.stringify({ error: "Missing environment variables" }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    // Find livestreams starting in 25–35 minutes that haven't had a reminder sent
    const now = new Date();
    const windowStart = new Date(now.getTime() + 25 * 60 * 1000).toISOString();
    const windowEnd = new Date(now.getTime() + 35 * 60 * 1000).toISOString();

    const { data: streams, error: streamsError } = await supabase
      .from("livestream_events")
      .select("id, title")
      .eq("reminder_sent", false)
      .gte("starts_at", windowStart)
      .lte("starts_at", windowEnd);

    if (streamsError) {
      console.error("Failed to fetch livestream events:", streamsError.message);
      return new Response(
        JSON.stringify({ error: streamsError.message }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const upcomingStreams = (streams as LivestreamEvent[]) ?? [];
    if (upcomingStreams.length === 0) {
      console.log("No upcoming streams needing reminders");
      return new Response(
        JSON.stringify({ reminded: 0 }),
        { status: 200, headers: { "content-type": "application/json" } }
      );
    }

    // Fetch opted-in device tokens
    const { data: rows, error: tokensError } = await supabase
      .from("device_tokens")
      .select("token")
      .eq("platform", "ios")
      .eq("livestream_enabled", true);

    if (tokensError) {
      console.error("Failed to fetch device tokens:", tokensError.message);
      return new Response(
        JSON.stringify({ error: tokensError.message }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const tokens = (rows as DeviceToken[]) ?? [];
    if (tokens.length === 0) {
      console.log("No opted-in devices, skipping reminders");
      return new Response(
        JSON.stringify({ reminded: 0 }),
        { status: 200, headers: { "content-type": "application/json" } }
      );
    }

    const jwt = await generateApnsJwt(apnsKey, apnsKeyId, apnsTeamId);
    let totalReminded = 0;

    for (const stream of upcomingStreams) {
      const results = await Promise.all(
        tokens.map((row) =>
          sendApnsNotification(
            row.token,
            jwt,
            apnsBundleId,
            "Recordatorio de Transmisión",
            `${stream.title} comienza en 30 minutos`,
            stream.id
          )
        )
      );

      // Mark reminder as sent regardless of individual delivery failures
      const { error: updateError } = await supabase
        .from("livestream_events")
        .update({ reminder_sent: true })
        .eq("id", stream.id);

      if (updateError) {
        console.error(`Failed to mark reminder_sent for stream ${stream.id}:`, updateError.message);
      }

      // Clean up stale tokens
      const staleTokens = results
        .filter((r) => r.status === 410 || r.reason === "BadDeviceToken")
        .map((r) => r.token);

      if (staleTokens.length > 0) {
        const { error: deleteError } = await supabase
          .from("device_tokens")
          .delete()
          .in("token", staleTokens);

        if (deleteError) {
          console.error("Failed to delete stale tokens:", deleteError.message);
        } else {
          console.log(`Deleted ${staleTokens.length} stale token(s)`);
        }
      }

      const sent = results.filter((r) => r.status === 200).length;
      console.log(`Sent ${sent}/${tokens.length} reminders for "${stream.title}"`);
      totalReminded += 1;
    }

    return new Response(
      JSON.stringify({ reminded: totalReminded }),
      { status: 200, headers: { "content-type": "application/json" } }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    console.error("Unhandled error:", message);
    return new Response(
      JSON.stringify({ error: message }),
      { status: 500, headers: { "content-type": "application/json" } }
    );
  }
});
