-- Worker-only interfaces. No client can read durable jobs or invoke these functions.
create table private.worker_state(key text primary key,last_ran_at timestamptz not null);

create function public.worker_claim_cleanup_jobs(p_limit integer default 50)
returns setof public.storage_cleanup_jobs language sql security definer set search_path = '' as $$
  with candidates as (
    select id from public.storage_cleanup_jobs where done_at is null and next_attempt_at<=now()
      and (lease_until is null or lease_until<now()) order by next_attempt_at,id
      for update skip locked limit least(greatest(p_limit,1),100)
  )
  update public.storage_cleanup_jobs j set attempts=attempts+1,lease_until=now()+interval '5 minutes'
    from candidates c where j.id=c.id returning j.*;
$$;
create function public.worker_claim_account_deletions(p_limit integer default 5)
returns setof public.account_deletion_requests language sql security definer set search_path = '' as $$
  with candidates as (
    select id from public.account_deletion_requests where status<>'completed' and next_attempt_at<=now()
      and (lease_until is null or lease_until<now()) order by requested_at,id
      for update skip locked limit least(greatest(p_limit,1),20)
  )
  update public.account_deletion_requests r set status='processing',attempts=attempts+1,lease_until=now()+interval '5 minutes'
    from candidates c where r.id=c.id returning r.*;
$$;
create function public.worker_list_account_files(p_user_id uuid,p_limit integer default 1000)
returns table(bucket text,path text) language sql security definer set search_path = '' as $$
  select o.bucket_id,o.name from storage.objects o
  where o.bucket_id in ('appraisals','vehicle-photos')
    and (split_part(o.name,'/',1)=p_user_id::text or o.owner_id=p_user_id::text)
    and exists(select 1 from public.account_deletion_requests r where r.user_id=p_user_id and r.status<>'completed')
  order by o.bucket_id,o.name limit least(greatest(p_limit,1),1000);
$$;
create function public.worker_enqueue_orphans() returns integer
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
    on conflict(bucket,path) do nothing;
  get diagnostics affected=row_count;
  insert into private.worker_state(key,last_ran_at) values('orphans',now()) on conflict(key) do update set last_ran_at=excluded.last_ran_at;
  return affected;
end $$;

revoke all on function public.worker_claim_cleanup_jobs(integer),public.worker_claim_account_deletions(integer),public.worker_list_account_files(uuid,integer),public.worker_enqueue_orphans() from public,anon,authenticated;
grant execute on function public.worker_claim_cleanup_jobs(integer),public.worker_claim_account_deletions(integer),public.worker_list_account_files(uuid,integer),public.worker_enqueue_orphans() to service_role;

-- One uploaded object belongs to one report; deleting a report cannot break a second report.
alter table public.appraisal_reports add unique(file_path);
