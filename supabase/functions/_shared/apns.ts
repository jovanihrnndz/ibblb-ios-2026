// ---------------------------------------------------------------------------
// Shared APNs module for Supabase Edge Functions
// ---------------------------------------------------------------------------

import { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

export type ApnsEnvironment = "production" | "development";

export interface DeviceTokenRow {
  token: string;
  apns_environment: ApnsEnvironment;
}

export interface ApnsResult {
  token: string;
  status: number;
  reason?: string;
}

export interface ApnsPayload {
  aps: {
    alert: { title: string; body: string };
    sound?: string;
  };
  [key: string]: unknown;
}

export interface ApnsEnv {
  apnsKey: string;
  apnsKeyId: string;
  apnsTeamId: string;
  apnsBundleId: string;
  supabaseUrl: string;
  serviceRoleKey: string;
}

// ---------------------------------------------------------------------------
// Internal helpers
// ---------------------------------------------------------------------------

function base64UrlToBytes(base64url: string): Uint8Array {
  const base64 = base64url.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64.padEnd(
    base64.length + (4 - (base64.length % 4)) % 4,
    "="
  );
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function bytesToBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) binary += String.fromCharCode(bytes[i]);
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=/g, "");
}

function pemToDer(pem: string): Uint8Array {
  const stripped = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  // PEM uses standard base64; convert to base64url for the shared decoder
  return base64UrlToBytes(stripped.replace(/\+/g, "-").replace(/\//g, "_"));
}

const APNS_HOST: Record<ApnsEnvironment, string> = {
  production: "https://api.push.apple.com",
  development: "https://api.development.push.apple.com",
};

const STALE_REASONS = new Set([
  "BadDeviceToken",
  "Unregistered",
  "DeviceTokenNotForTopic",
]);

// ---------------------------------------------------------------------------
// Exported functions
// ---------------------------------------------------------------------------

/**
 * Generates an ES256 JWT for APNs authentication using Deno's crypto.subtle.
 */
export async function generateApnsJwt(
  keyP8: string,
  keyId: string,
  teamId: string
): Promise<string> {
  const header = { alg: "ES256", kid: keyId };
  const payload = { iss: teamId, iat: Math.floor(Date.now() / 1000) };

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

/**
 * Sends a single APNs push notification, routing to the correct host based on
 * the device token row's apns_environment field.
 */
export async function sendApnsNotification(
  row: DeviceTokenRow,
  jwt: string,
  bundleId: string,
  payload: ApnsPayload
): Promise<ApnsResult> {
  const host = APNS_HOST[row.apns_environment];
  if (!host) {
    console.error(`Unknown apns_environment: ${row.apns_environment} for token ${row.token.slice(0, 10)}...`);
    return { token: row.token, status: 0, reason: "UnknownEnvironment" };
  }
  const url = `${host}/3/device/${row.token}`;

  const response = await fetch(url, {
    method: "POST",
    headers: {
      "authorization": `bearer ${jwt}`,
      "apns-topic": bundleId,
      "apns-push-type": "alert",
      "content-type": "application/json",
    },
    body: JSON.stringify(payload),
  });

  let reason: string | undefined;
  if (response.status !== 200) {
    try {
      const json = (await response.json()) as { reason?: string };
      reason = json.reason;
    } catch {
      // ignore JSON parse errors
    }
    console.error(
      `APNs [${row.apns_environment}] error for token ${row.token.slice(0, 10)}...: status=${response.status} reason=${reason}`
    );
  }

  return { token: row.token, status: response.status, reason };
}

/**
 * Returns true when the APNs result indicates the device token is stale and
 * should be removed from the database.
 */
export function isStaleResult(r: ApnsResult): boolean {
  return r.status === 410 || (r.reason !== undefined && STALE_REASONS.has(r.reason));
}

/**
 * Returns true when the token is valid but was registered against the wrong
 * APNs environment. The correct action is to flip apns_environment in the
 * database rather than delete the token.
 */
export function isWrongEnvironmentResult(r: ApnsResult): boolean {
  return r.reason === "BadEnvironmentKeyInToken";
}

/**
 * Flips the apns_environment for tokens that received a BadEnvironmentKeyInToken
 * error. Groups updates into two batched writes (to production / to development)
 * instead of issuing one query per token.
 */
export async function flipEnvironments(
  supabase: SupabaseClient,
  wrongEnvTokens: string[],
  tokenRows: DeviceTokenRow[]
): Promise<void> {
  if (wrongEnvTokens.length === 0) return;

  const toProduction: string[] = [];
  const toDevelopment: string[] = [];

  for (const token of wrongEnvTokens) {
    const row = tokenRows.find((t) => t.token === token);
    if (!row) {
      console.warn(`Wrong-env token ${token.slice(0, 10)}... not found in token list, skipping flip`);
      continue;
    }
    if (row.apns_environment === "development") {
      toProduction.push(token);
    } else {
      toDevelopment.push(token);
    }
  }

  if (toProduction.length > 0) {
    const { error } = await supabase
      .from("device_tokens")
      .update({ apns_environment: "production" })
      .in("token", toProduction);
    if (error) {
      console.error(`Failed to flip ${toProduction.length} token(s) to production:`, error.message);
    } else {
      console.log(`Flipped ${toProduction.length} token(s) → production`);
    }
  }

  if (toDevelopment.length > 0) {
    const { error } = await supabase
      .from("device_tokens")
      .update({ apns_environment: "development" })
      .in("token", toDevelopment);
    if (error) {
      console.error(`Failed to flip ${toDevelopment.length} token(s) to development:`, error.message);
    } else {
      console.log(`Flipped ${toDevelopment.length} token(s) → development`);
    }
  }
}

/**
 * Reads required APNs and Supabase env vars. Returns null if any are missing
 * so the caller can log the error and respond with 500.
 */
export function readApnsEnv(): ApnsEnv | null {
  const apnsKey = Deno.env.get("APNS_KEY");
  const apnsKeyId = Deno.env.get("APNS_KEY_ID");
  const apnsTeamId = Deno.env.get("APNS_TEAM_ID");
  const apnsBundleId = Deno.env.get("APNS_BUNDLE_ID");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  const missing = [
    !apnsKey && "APNS_KEY",
    !apnsKeyId && "APNS_KEY_ID",
    !apnsTeamId && "APNS_TEAM_ID",
    !apnsBundleId && "APNS_BUNDLE_ID",
    !supabaseUrl && "SUPABASE_URL",
    !serviceRoleKey && "SUPABASE_SERVICE_ROLE_KEY",
  ].filter(Boolean);

  if (missing.length > 0) {
    console.error(`readApnsEnv: missing required environment variables: ${missing.join(", ")}`);
    return null;
  }

  return {
    apnsKey: apnsKey!,
    apnsKeyId: apnsKeyId!,
    apnsTeamId: apnsTeamId!,
    apnsBundleId: apnsBundleId!,
    supabaseUrl: supabaseUrl!,
    serviceRoleKey: serviceRoleKey!,
  };
}
