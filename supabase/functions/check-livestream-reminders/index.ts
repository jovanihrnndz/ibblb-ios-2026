import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  DeviceTokenRow,
  generateApnsJwt,
  isStaleResult,
  isWrongEnvironmentResult,
  readApnsEnv,
  sendApnsNotification,
} from "../_shared/apns.ts";

interface LivestreamEvent {
  id: string;
  title: string;
}

Deno.serve(async (_req: Request): Promise<Response> => {
  try {
    const env = readApnsEnv();
    if (!env) {
      return new Response(
        JSON.stringify({ error: "Missing environment variables" }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const supabase = createClient(env.supabaseUrl, env.serviceRoleKey);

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
      .select("token, apns_environment")
      .eq("platform", "ios")
      .eq("livestream_enabled", true);

    if (tokensError) {
      console.error("Failed to fetch device tokens:", tokensError.message);
      return new Response(
        JSON.stringify({ error: tokensError.message }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const tokens = (rows as DeviceTokenRow[]) ?? [];
    if (tokens.length === 0) {
      console.log("No opted-in devices, skipping reminders");
      return new Response(
        JSON.stringify({ reminded: 0 }),
        { status: 200, headers: { "content-type": "application/json" } }
      );
    }

    const jwt = await generateApnsJwt(env.apnsKey, env.apnsKeyId, env.apnsTeamId);
    let totalReminded = 0;
    const allStaleTokens = new Set<string>();
    const allWrongEnvTokens = new Set<string>();

    for (const stream of upcomingStreams) {
      const results = await Promise.all(
        tokens.map((row) =>
          sendApnsNotification(row, jwt, env.apnsBundleId, {
            aps: {
              alert: { title: "Recordatorio de Transmisión", body: `${stream.title} comienza en 30 minutos` },
              sound: "default",
            },
            stream_id: stream.id,
            notification_type: "livestream_reminder",
          })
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

      results.filter(isStaleResult).forEach((r) => allStaleTokens.add(r.token));
      results.filter(isWrongEnvironmentResult).forEach((r) => allWrongEnvTokens.add(r.token));

      const sent = results.filter((r) => r.status === 200).length;
      console.log(`Sent ${sent}/${tokens.length} reminders for "${stream.title}"`);
      totalReminded += 1;
    }

    // Single deduplicated stale token cleanup across all streams
    if (allStaleTokens.size > 0) {
      const { error: deleteError } = await supabase
        .from("device_tokens")
        .delete()
        .in("token", [...allStaleTokens]);
      if (deleteError) {
        console.error("Failed to delete stale tokens:", deleteError.message);
      } else {
        console.log(`Deleted ${allStaleTokens.size} stale token(s)`);
      }
    }

    // Flip apns_environment for wrong-environment tokens instead of deleting them
    if (allWrongEnvTokens.size > 0) {
      for (const token of allWrongEnvTokens) {
        const currentRow = tokens.find((t) => t.token === token);
        const flippedEnv = currentRow?.apns_environment === "production" ? "development" : "production";
        await supabase
          .from("device_tokens")
          .update({ apns_environment: flippedEnv })
          .eq("token", token);
      }
      console.log(`Flipped apns_environment for ${allWrongEnvTokens.size} token(s)`);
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
