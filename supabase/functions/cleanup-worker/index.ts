import { createClient } from "npm:@supabase/supabase-js@2.57.4";

type CleanupJob = {
  id: string;
  bucket: "appraisals" | "vehicle-photos";
  path: string;
  attempts: number;
};
type DeletionRequest = { id: string; user_id: string; attempts: number };
type StoredFile = { bucket: string; path: string };

// verify_jwt is disabled for this function only. A dedicated secret authenticates cron.
// Never accept a mobile publishable/anon key or a user JWT as worker authorization.
async function equalSecret(input: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const a = new Uint8Array(
    await crypto.subtle.digest("SHA-256", encoder.encode(input)),
  );
  const b = new Uint8Array(
    await crypto.subtle.digest("SHA-256", encoder.encode(expected)),
  );
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a[i] ^ b[i];
  return difference === 0;
}

const response = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
const message = (error: unknown): string => {
  if (error && typeof error === "object" && "message" in error) {
    return String(error.message).slice(0, 1000);
  }
  return String(error).slice(0, 1000);
};
const retryAt = (attempts: number) =>
  new Date(
    Date.now() + Math.min(86400, 30 * 2 ** Math.min(attempts, 12)) * 1000,
  ).toISOString();

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return response(405, { error: "POST_REQUIRED" });
  }
  const secret = Deno.env.get("GARAJ_CLEANUP_SECRET");
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!secret || secret.length < 32 || !url || !key) {
    return response(503, { error: "WORKER_NOT_CONFIGURED" });
  }
  if (
    !await equalSecret(request.headers.get("x-cleanup-secret") ?? "", secret)
  ) {
    return response(401, { error: "UNAUTHORIZED" });
  }
  const db = createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const counts = {
    accountsDeleted: 0,
    filesDeleted: 0,
    failed: 0,
    orphansQueued: 0,
    operationsPurged: 0,
  };
  try {
    const { data: orphanCount, error: orphanError } = await db.rpc(
      "worker_enqueue_orphans",
    );
    if (orphanError) throw orphanError;
    counts.orphansQueued = Number(orphanCount ?? 0);

    // Idempotency receipts older than 90 days; the RPC runs once a day.
    const { data: purged, error: purgeError } = await db.rpc(
      "worker_purge_operation_results",
    );
    if (purgeError) throw purgeError;
    counts.operationsPurged = Number(purged ?? 0);

    const { data: requests, error: requestError } = await db.rpc(
      "worker_claim_account_deletions",
      { p_limit: 5 },
    );
    if (requestError) throw requestError;
    for (const deletion of (requests ?? []) as DeletionRequest[]) {
      try {
        let exhausted = false;
        // Bound one invocation; partial progress is durable and resumes on the next lease.
        for (let batch = 0; batch < 10; batch++) {
          const { data, error } = await db.rpc("worker_list_account_files", {
            p_user_id: deletion.user_id,
            p_limit: 500,
          });
          if (error) throw error;
          const files = (data ?? []) as StoredFile[];
          if (files.length === 0) {
            exhausted = true;
            break;
          }
          for (const bucket of ["appraisals", "vehicle-photos"]) {
            const paths = files.filter((f) => f.bucket === bucket).map((f) =>
              f.path
            );
            if (paths.length === 0) continue;
            const { error: removeError } = await db.storage.from(bucket).remove(
              paths,
            );
            if (removeError) throw removeError;
            counts.filesDeleted += paths.length;
          }
        }
        if (!exhausted) throw new Error("MORE_FILES_REMAIN");
        // Auth checks Storage ownership again, protecting against an upload completing late.
        const { error: authError } = await db.auth.admin.deleteUser(
          deletion.user_id,
        );
        if (authError && authError.status !== 404) throw authError;
        const { error: completeError } = await db.from(
          "account_deletion_requests",
        )
          .update({
            status: "completed",
            completed_at: new Date().toISOString(),
            lease_until: null,
            last_error: null,
          })
          .eq("id", deletion.id);
        if (completeError) throw completeError;
        counts.accountsDeleted++;
      } catch (error) {
        counts.failed++;
        const { error: retryError } = await db.from("account_deletion_requests")
          .update({
            status: "pending",
            lease_until: null,
            next_attempt_at: retryAt(deletion.attempts),
            last_error: message(error),
          })
          .eq("id", deletion.id);
        if (retryError) throw retryError;
      }
    }

    const { data: jobs, error: jobsError } = await db.rpc(
      "worker_claim_cleanup_jobs",
      { p_limit: 50 },
    );
    if (jobsError) throw jobsError;
    for (const job of (jobs ?? []) as CleanupJob[]) {
      try {
        const { data: referenced, error: referenceError } = await db.rpc(
          "worker_file_is_referenced",
          { p_bucket: job.bucket, p_path: job.path },
        );
        if (referenceError) throw referenceError;
        if (!referenced) {
          const { error } = await db.storage.from(job.bucket).remove([
            job.path,
          ]);
          if (error) throw error;
          counts.filesDeleted++;
        }
        const { error: finishError } = await db.from("storage_cleanup_jobs")
          .update({
            done_at: new Date().toISOString(),
            lease_until: null,
            last_error: null,
          }).eq("id", job.id);
        if (finishError) throw finishError;
      } catch (error) {
        counts.failed++;
        const { error: retryError } = await db.from("storage_cleanup_jobs")
          .update({
            lease_until: null,
            next_attempt_at: retryAt(job.attempts),
            last_error: message(error),
          }).eq("id", job.id);
        if (retryError) throw retryError;
      }
    }
    // Logs and HTTP response contain counts only: no UUIDs, filenames or document contents.
    return response(200, counts);
  } catch {
    console.error(
      "Garaj cleanup worker failed; inspect server-only durable job errors.",
    );
    return response(500, { error: "WORKER_FAILED", ...counts });
  }
});
