// AdMob rewarded-ad Server-Side Verification (SSV) callback.
// Deploy WITHOUT JWT verification (Google calls it, not the app):
//   supabase functions deploy admob-ssv --no-verify-jwt
// Secrets used (set by Supabase automatically): SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
// Optional secret: ADMOB_AD_UNIT_ID  (only credit for your own ad unit)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";
let cache: { at: number; keys: Record<string, string> } | null = null;

async function getKeys(force = false): Promise<Record<string, string>> {
  if (!force && cache && Date.now() - cache.at < 6 * 3600_000) return cache.keys;
  const res = await fetch(KEYS_URL);
  if (!res.ok) throw new Error("verifier keys fetch failed");
  const json = await res.json();
  const keys: Record<string, string> = {};
  for (const k of json.keys) keys[String(k.keyId)] = k.pem;
  cache = { at: Date.now(), keys };
  return keys;
}

function b64urlToBytes(s: string): Uint8Array {
  s = s.replace(/-/g, "+").replace(/_/g, "/");
  while (s.length % 4) s += "=";
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}

// ECDSA signature from Google is DER; WebCrypto wants raw r||s (64 bytes).
function derToRaw(der: Uint8Array): Uint8Array {
  let o = 2;
  if (der[1] & 0x80) o = 2 + (der[1] & 0x7f);
  const rl = der[o + 1];
  let r = der.slice(o + 2, o + 2 + rl);
  o = o + 2 + rl;
  const sl = der[o + 1];
  let s = der.slice(o + 2, o + 2 + sl);
  const fix = (x: Uint8Array) => {
    while (x.length > 32 && x[0] === 0) x = x.slice(1);
    const out = new Uint8Array(32);
    out.set(x, 32 - x.length);
    return out;
  };
  const raw = new Uint8Array(64);
  raw.set(fix(r), 0);
  raw.set(fix(s), 32);
  return raw;
}

async function importPem(pem: string): Promise<CryptoKey> {
  const b64 = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey(
    "spki", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"],
  );
}

async function verify(rawQuery: string, signature: string, keyId: string) {
  let keys = await getKeys();
  if (!keys[keyId]) keys = await getKeys(true);
  const pem = keys[keyId];
  if (!pem) return false;
  const marker = "&signature=";
  const idx = rawQuery.indexOf(marker);
  if (idx < 0) return false;
  const message = new TextEncoder().encode(rawQuery.substring(0, idx));
  const key = await importPem(pem);
  return crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" }, key,
    derToRaw(b64urlToBytes(signature)), message,
  );
}

Deno.serve(async (req) => {
  try {
    const url = new URL(req.url);
    const rawQuery = url.search.startsWith("?") ? url.search.slice(1) : url.search;
    const p = url.searchParams;
    const signature = p.get("signature");
    const keyId = p.get("key_id");
    const txId = p.get("transaction_id");
    const userId = p.get("user_id");

    if (!signature || !keyId || !txId || !userId) {
      return new Response("bad request", { status: 400 });
    }
    if (!(await verify(rawQuery, signature, keyId))) {
      console.error("REJECT invalid signature, key_id=", keyId);
      return new Response("invalid signature", { status: 403 });
    }
    const expectedUnit = (Deno.env.get("ADMOB_AD_UNIT_ID") ?? "").trim();
    const gotUnit = (p.get("ad_unit") ?? "").trim();
    // AdMob's "Verify URL" tool sends a signed dummy request with this sample
    // ad unit. Answer 200 so verification passes, but NEVER credit anything.
    if (gotUnit === "1234567890") {
      console.log("AdMob verify-tool test request OK (no coin credited)");
      return new Response(JSON.stringify({ status: "test_ok" }), { status: 200 });
    }
    if (expectedUnit && gotUnit &&
        gotUnit.split("/").pop() !== expectedUnit.split("/").pop()) {
      console.error("REJECT wrong ad unit. got=", gotUnit, "expected=", expectedUnit);
      return new Response("wrong ad unit", { status: 403 });
    }

    const db = createClient(
      Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    const { data, error } = await db.rpc("credit_ad_reward", {
      p_user_id: userId, p_transaction_id: txId, p_ad_unit: p.get("ad_unit"),
      p_key_id: keyId, p_reward_item: p.get("reward_item"),
      p_reward_amount: p.get("reward_amount"),
    });
    if (error) {
      console.error("credit_ad_reward", error.message);
      return new Response("error", { status: 500 }); // Google will retry
    }
    return new Response(JSON.stringify(data), { status: 200 });
  } catch (e) {
    console.error(e);
    return new Response("error", { status: 500 });
  }
});
