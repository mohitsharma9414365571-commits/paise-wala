// Game-provider server-to-server completion callback.
// Deploy WITHOUT JWT verification (provider calls it):
//   supabase functions deploy provider-callback --no-verify-jwt
// Secret PROVIDER_SECRETS = JSON, e.g. {"providerA":"long-random-secret"}
//
// Provider sends POST JSON: {provider, event_id, user_id, task_id}
// and header  x-signature: hex(HMAC_SHA256(secret, raw request body))
// This only creates a PENDING submission. Coins are credited later,
// when an admin approves it (admin_review_activity_submission).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

function hex(buf: ArrayBuffer) {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  try {
    const raw = await req.text();
    const body = JSON.parse(raw);
    const { provider, event_id, user_id, task_id } = body;
    if (!provider || !event_id || !user_id || !task_id) {
      return new Response("bad request", { status: 400 });
    }
    const secrets = JSON.parse(Deno.env.get("PROVIDER_SECRETS") ?? "{}");
    const secret = secrets[provider];
    if (!secret) return new Response("unknown provider", { status: 403 });

    const key = await crypto.subtle.importKey(
      "raw", new TextEncoder().encode(secret),
      { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
    );
    const sig = hex(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(raw)));
    if (!safeEqual(sig, (req.headers.get("x-signature") ?? "").toLowerCase())) {
      return new Response("invalid signature", { status: 403 });
    }

    const db = createClient(
      Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    const { data, error } = await db.rpc("record_provider_event", {
      p_provider: provider, p_event_id: String(event_id),
      p_user_id: user_id, p_task_id: task_id, p_payload: body,
    });
    if (error) return new Response(error.message, { status: 400 });
    return new Response(JSON.stringify(data), { status: 200 });
  } catch (e) {
    console.error(e);
    return new Response("error", { status: 500 });
  }
});
