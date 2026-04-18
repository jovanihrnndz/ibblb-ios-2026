import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  DeviceTokenRow,
  generateApnsJwt,
  isStaleResult,
  isWrongEnvironmentResult,
  readApnsEnv,
  sendApnsNotification,
} from "../_shared/apns.ts";

interface RequestBody {
  id: string;
  title: string;
  startDate?: string;
}

Deno.serve(async (req: Request): Promise<Response> => {
  try {
    if (req.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405 });
    }

    const body = (await req.json()) as RequestBody;
    const { id: eventId, title, startDate } = body;

    if (!eventId || !title) {
      return new Response(
        JSON.stringify({ error: "Missing required fields: id, title" }),
        { status: 400, headers: { "content-type": "application/json" } }
      );
    }

    const env = readApnsEnv();
    if (!env) {
      return new Response(
        JSON.stringify({ error: "Missing environment variables" }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const notificationBody = startDate
      ? `${title} — ${new Date(startDate).toLocaleDateString("es-US", { month: "long", day: "numeric" })}`
      : title;

    const supabase = createClient(env.supabaseUrl, env.serviceRoleKey);
    const { data: rows, error: dbError } = await supabase
      .from("device_tokens")
      .select("token, apns_environment")
      .eq("platform", "ios")
      .eq("events_enabled", true);

    if (dbError) {
      console.error("Failed to fetch device tokens:", dbError.message);
      return new Response(
        JSON.stringify({ error: dbError.message }),
        { status: 500, headers: { "content-type": "application/json" } }
      );
    }

    const tokens = (rows as DeviceTokenRow[]) ?? [];
    if (tokens.length === 0) {
      return new Response(
        JSON.stringify({ sent: 0, total: 0 }),
        { status: 200, headers: { "content-type": "application/json" } }
      );
    }

    const jwt = await generateApnsJwt(env.apnsKey, env.apnsKeyId, env.apnsTeamId);

    const results = await Promise.all(
      tokens.map((row) =>
        sendApnsNotification(row, jwt, env.apnsBundleId, {
          aps: { alert: { title: "Nuevo Evento", body: notificationBody }, sound: "default" },
          event_id: eventId,
          notification_type: "new_event",
        })
      )
    );

    const staleTokens = results.filter(isStaleResult).map((r) => r.token);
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

    const wrongEnvTokens = results.filter(isWrongEnvironmentResult).map((r) => r.token);
    if (wrongEnvTokens.length > 0) {
      for (const token of wrongEnvTokens) {
        const currentRow = tokens.find((t) => t.token === token);
        const flippedEnv = currentRow?.apns_environment === "production" ? "development" : "production";
        await supabase
          .from("device_tokens")
          .update({ apns_environment: flippedEnv })
          .eq("token", token);
      }
      console.log(`Flipped apns_environment for ${wrongEnvTokens.length} token(s)`);
    }

    const sent = results.filter((r) => r.status === 200).length;
    const byEnv = {
      production: tokens.filter((t) => t.apns_environment === "production").length,
      development: tokens.filter((t) => t.apns_environment === "development").length,
    };
    console.log(`Sent ${sent}/${tokens.length} event notifications (prod=${byEnv.production} dev=${byEnv.development}) for "${title}"`);

    return new Response(
      JSON.stringify({ sent, total: tokens.length, byEnvironment: byEnv }),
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
