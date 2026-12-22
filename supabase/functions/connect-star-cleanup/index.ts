// Deletes files whose retention date has passed (rejected/withdrawn photos, old
// contestant photos, verification evidence, withdrawn winner photos).
// Called once a day by pg_cron. Uses the CONNECT-specific secret only.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  if (req.headers.get("x-cleanup-secret") !== Deno.env.get("CONNECT_CLEANUP_SECRET")) {
    return new Response("forbidden", { status: 403 });
  }
  const { data: due, error } = await admin
    .from("connect_star_file_retention")
    .select("id,bucket,path")
    .is("deleted_at", null)
    .lte("delete_after", new Date().toISOString())
    .limit(200);
  if (error) return new Response(error.message, { status: 500 });

  let deleted = 0;
  let failed = 0;
  for (const row of due ?? []) {
    const { error: rmErr } = await admin.storage.from(row.bucket).remove([row.path]);
    if (rmErr) {
      failed++;
      continue;
    }
    await admin
      .from("connect_star_file_retention")
      .update({ deleted_at: new Date().toISOString() })
      .eq("id", row.id);
    deleted++;
  }
  return new Response(JSON.stringify({ deleted, failed }), {
    headers: { "Content-Type": "application/json" },
  });
});
