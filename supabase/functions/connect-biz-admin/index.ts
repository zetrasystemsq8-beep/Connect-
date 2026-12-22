// supabase/functions/connect-biz-admin/index.ts
// CONNECT Batch 8 Edge Function.
//
// action "evidence_url"  (called by the Flutter admin app with the admin's JWT)
//   -> asks the database (as the admin) for the evidence path; the database checks the admin role
//      and writes an audit-log entry; then returns a 120-second signed URL from the PRIVATE bucket.
//
// action "cleanup"       (called by a scheduler with header x-cron-secret)
//   -> deletes verification evidence due for deletion (30 days after the decision, never when
//      legal_hold is set), marks it deleted, and runs connect_biz_maintenance().
//
// Secrets to set: CRON_SECRET (any long random string). SUPABASE_URL, SUPABASE_ANON_KEY and
// SUPABASE_SERVICE_ROLE_KEY are provided automatically by Supabase.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const BUCKET = "connect-biz-private";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  let body: Record<string, unknown> = {};
  try {
    body = await req.json();
  } catch (_) {
    return json({ error: "Invalid request body" }, 400);
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const action = String(body.action ?? "");

  // ───────── evidence_url: admin only ─────────
  if (action === "evidence_url") {
    const auth = req.headers.get("Authorization");
    if (!auth) return json({ error: "Sign in required" }, 401);

    const fileId = String(body.file_id ?? "");
    if (!/^[0-9a-f-]{36}$/i.test(fileId)) return json({ error: "Invalid file" }, 400);

    // Run as the caller so auth.uid() and the admin check inside the function apply.
    const asUser = createClient(url, anon, { global: { headers: { Authorization: auth } } });
    const { data: path, error } = await asUser.rpc("connect_biz_admin_verif_file_path", { p_file: fileId });
    if (error || !path) {
      return json({ error: error?.message ?? "Evidence is not available" }, 403);
    }

    const admin = createClient(url, service);
    const { data, error: signErr } = await admin.storage.from(BUCKET).createSignedUrl(String(path), 120);
    if (signErr || !data?.signedUrl) return json({ error: "Could not create a secure link" }, 500);
    return json({ url: data.signedUrl });
  }

  // ───────── cleanup: scheduler only ─────────
  if (action === "cleanup") {
    const secret = Deno.env.get("CRON_SECRET");
    if (!secret || req.headers.get("x-cron-secret") !== secret) {
      return json({ error: "Forbidden" }, 403);
    }
    const admin = createClient(url, service);

    const { data: due, error: dueErr } = await admin.rpc("connect_biz_evidence_due");
    if (dueErr) return json({ error: dueErr.message }, 500);

    // The database returns at most 200 files per call; if more are due, the next run picks them up.
    const rows = (due ?? []) as { verification_id: string; file_id: string; storage_path: string }[];
    let removed = 0;
    const done = new Set<string>();
    const failed = new Set<string>();

    for (const r of rows) {
      const { error } = await admin.storage.from(BUCKET).remove([r.storage_path]);
      // A missing object counts as already deleted; any other error keeps the row for a retry.
      if (error && !/not found/i.test(error.message)) {
        failed.add(r.verification_id);
      } else {
        removed++;
        done.add(r.verification_id);
      }
    }
    // Only mark a verification deleted when every one of its files was removed.
    const ready = [...done].filter((id) => !failed.has(id));
    let marked = 0;
    if (ready.length) {
      const { data, error } = await admin.rpc("connect_biz_evidence_mark_deleted", { p_verifications: ready });
      if (error) return json({ error: error.message }, 500);
      marked = Number(data ?? 0);
    }

    const { data: maint } = await admin.rpc("connect_biz_maintenance");
    return json({ files_removed: removed, verifications_marked: marked, retry_later: failed.size, maintenance: maint });
  }

  return json({ error: "Unknown action" }, 400);
});
