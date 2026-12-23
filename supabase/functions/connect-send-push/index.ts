// CONNECT push sender. Called by the "connect-push-webhook" database webhook
// on INSERT into public.connect_notifications. Uses CONNECT-specific secrets only.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const sa = JSON.parse(Deno.env.get("CONNECT_FCM_SERVICE_ACCOUNT")!);
const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

function b64url(data: ArrayBuffer | Uint8Array): string {
  const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const enc = new TextEncoder();
  const unsigned = b64url(enc.encode(JSON.stringify({ alg: "RS256", typ: "JWT" }))) + "." +
    b64url(enc.encode(JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })));
  const pem = String(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: unsigned + "." + b64url(sig),
    }),
  });
  const json = await res.json();
  if (!json.access_token) throw new Error("Could not get a Google access token");
  return json.access_token as string;
}

Deno.serve(async (req) => {
  if (req.headers.get("x-webhook-secret") !== Deno.env.get("CONNECT_WEBHOOK_SECRET")) {
    return new Response("forbidden", { status: 403 });
  }
  const n = (await req.json()).record;
  if (!n?.user_id) return new Response("ignored");

  const { data: tokens } = await admin
    .from("connect_device_tokens").select("token").eq("user_id", n.user_id);
  if (!tokens || tokens.length === 0) return new Response("no devices");

  const at = await accessToken();
  let sent = 0;
  for (const t of tokens) {
    const r = await fetch(
      `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
      {
        method: "POST",
        headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token: t.token,
            notification: { title: n.title, body: n.body ?? "" },
            data: { link: n.link ?? "", kind: n.kind ?? "" },
            android: {
              priority: "HIGH",
              ttl: "86400s",
              notification: {
                channel_id: "connect_alerts",
                sound: "default",
                default_vibrate_timings: true,
                notification_priority: "PRIORITY_HIGH",
                visibility: "PUBLIC",
                icon: "ic_stat_connect",
                color: "#008751",
              },
            },
          },
        }),
      },
    );
    if (r.ok) sent++;
    else {
      const text = await r.text();
      if (text.includes("UNREGISTERED") || text.includes("NOT_FOUND")) {
        await admin.from("connect_device_tokens").delete().eq("token", t.token);
      }
    }
  }
  return new Response(`sent ${sent}`);
});
