-- Apply manually AFTER deploying cleanup-worker and adding these Vault secrets via
-- the dashboard: garaj_cleanup_url (full function URL), garaj_cleanup_secret (>=32 random chars).
-- Do not put a real URL/secret/key in migration history or Git.
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

create or replace function private.kick_cleanup() returns void
language plpgsql security definer set search_path = '' as $$
declare worker_url text; worker_secret text;
begin
  select decrypted_secret into worker_url from vault.decrypted_secrets where name='garaj_cleanup_url' limit 1;
  select decrypted_secret into worker_secret from vault.decrypted_secrets where name='garaj_cleanup_secret' limit 1;
  if worker_url is null or worker_secret is null then return; end if;
  perform net.http_post(url:=worker_url,
    headers:=jsonb_build_object('Content-Type','application/json','x-cleanup-secret',worker_secret),
    body:='{}'::jsonb,timeout_milliseconds:=1000);
end $$;
revoke all on function private.kick_cleanup() from public,anon,authenticated;

do $$
declare previous_job bigint;
begin
  select jobid into previous_job from cron.job where jobname='garaj-cleanup-worker';
  if found then perform cron.unschedule(previous_job); end if;
  perform cron.schedule('garaj-cleanup-worker','*/10 * * * *','select private.kick_cleanup();');
end $$;
