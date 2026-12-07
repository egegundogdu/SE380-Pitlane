-- An orphan can come back. A queued upload retried after its first copy was
-- cleaned re-creates the same path; if that save also fails or is discarded,
-- the new copy is unreferenced again. A finished job for the path must not
-- shield it, so the scan reopens finished jobs instead of skipping them.
-- Jobs still pending or leased are left as they are.
create or replace function public.worker_enqueue_orphans() returns integer
language plpgsql security definer set search_path = '' as $$
declare affected integer;
begin
  if not pg_catalog.pg_try_advisory_xact_lock(991223,1) then return 0; end if;
  if exists(select 1 from private.worker_state where key='orphans' and last_ran_at>now()-interval '1 day') then return 0; end if;
  insert into public.storage_cleanup_jobs(user_id,bucket,path,reason)
    select split_part(o.name,'/',1)::uuid,o.bucket_id,o.name,'orphan' from storage.objects o
    where o.bucket_id in ('appraisals','vehicle-photos') and o.created_at<now()-interval '24 hours'
      and o.name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|jpeg|png|webp)$'
      and not exists(select 1 from public.appraisal_reports a where o.bucket_id='appraisals' and a.file_path=o.name)
      and not exists(select 1 from public.vehicles v where o.bucket_id='vehicle-photos' and v.photo_path=o.name)
    on conflict(bucket,path) do update set
      reason='orphan',user_id=excluded.user_id,attempts=0,next_attempt_at=now(),
      lease_until=null,last_error=null,done_at=null
    where public.storage_cleanup_jobs.done_at is not null;
  get diagnostics affected=row_count;
  insert into private.worker_state(key,last_ran_at) values('orphans',now()) on conflict(key) do update set last_ran_at=excluded.last_ran_at;
  return affected;
end $$;

revoke all on function public.worker_enqueue_orphans() from public,anon,authenticated;
grant execute on function public.worker_enqueue_orphans() to service_role;
