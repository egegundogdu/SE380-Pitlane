-- The idempotency log only has to recognise a retried operation and answer
-- it with the version it produced. It kept every request and response whole,
-- so notes, plates and station locations stayed on the server after the user
-- deleted the record, until the account itself was deleted. It now keeps a
-- digest of the request and a receipt of ids and versions; old entries are
-- reduced the same way, and the cleanup worker drops entries after 90 days.

create function private.request_digest(p_request jsonb) returns text
language sql immutable set search_path = '' as $$
  -- jsonb text is canonical (key order, spacing), so equal requests match.
  select encode(sha256(convert_to(p_request::text,'UTF8')),'hex');
$$;

create function private.operation_receipt(p_response jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_object_agg(e.key,
      case when jsonb_typeof(e.value)='object' then
        (select coalesce(jsonb_object_agg(n.key,n.value),'{}'::jsonb)
           from jsonb_each(e.value) n where n.key in ('id','version'))
      else e.value end),'{}'::jsonb)
  from jsonb_each(p_response) e
  where e.key in ('id','version','deleted')
     or (e.key in ('vehicle','reading','service') and jsonb_typeof(e.value)='object');
$$;
revoke all on function private.request_digest(jsonb),private.operation_receipt(jsonb) from public,anon,authenticated;

alter table private.operation_results add column request_digest text;
update private.operation_results
  set request_digest=private.request_digest(request),response=private.operation_receipt(response);
alter table private.operation_results alter column request_digest set not null;
alter table private.operation_results drop column request;
create index operation_results_created_idx on private.operation_results(created_at);

create or replace function private.begin_operation(p_operation_id uuid,p_request jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare previous private.operation_results;
begin
  if not private.lock_account_write() then raise exception using errcode='42501',message='ACCOUNT_UNAVAILABLE'; end if;
  if p_operation_id is null then raise exception using errcode='22023',message='OPERATION_ID_REQUIRED'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_operation_id::text,782));
  select * into previous from private.operation_results where user_id=auth.uid() and operation_id=p_operation_id;
  if found then
    if previous.request_digest<>private.request_digest(p_request) then raise exception using errcode='22023',message='OPERATION_ID_REUSED'; end if;
    return previous.response;
  end if;
  return null;
end $$;

-- The caller still receives the full result; only the stored copy shrinks.
create or replace function private.finish_operation(p_operation_id uuid,p_request jsonb,p_response jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.operation_results(user_id,operation_id,request_digest,response)
    values(auth.uid(),p_operation_id,private.request_digest(p_request),private.operation_receipt(p_response));
  return p_response;
end $$;

-- A queued operation retried after this long is treated as new; 90 days is
-- far beyond any realistic offline stretch. Runs at most once a day.
create function public.worker_purge_operation_results() returns integer
language plpgsql security definer set search_path = '' as $$
declare removed integer;
begin
  if not pg_catalog.pg_try_advisory_xact_lock(991223,2) then return 0; end if;
  if exists(select 1 from private.worker_state where key='operation_results' and last_ran_at>now()-interval '1 day') then return 0; end if;
  delete from private.operation_results where created_at<now()-interval '90 days';
  get diagnostics removed=row_count;
  insert into private.worker_state(key,last_ran_at) values('operation_results',now()) on conflict(key) do update set last_ran_at=excluded.last_ran_at;
  return removed;
end $$;
revoke all on function public.worker_purge_operation_results() from public,anon,authenticated;
grant execute on function public.worker_purge_operation_results() to service_role;
