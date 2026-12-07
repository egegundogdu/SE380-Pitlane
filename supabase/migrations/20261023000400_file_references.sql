-- A queued upload may outlive the 24-hour orphan grace period. A later save must
-- never create a report/photo reference to a file that has already been removed.
create function private.ensure_file_reference(p_bucket text,p_path text) returns void
language plpgsql security definer set search_path = '' as $$
declare pending public.storage_cleanup_jobs;
begin
  if auth.uid() is null or split_part(p_path,'/',1)<>auth.uid()::text
    or p_bucket not in ('appraisals','vehicle-photos') then
    raise exception using errcode='42501',message='OWNERSHIP';
  end if;
  select * into pending from public.storage_cleanup_jobs where bucket=p_bucket and path=p_path for update;
  if found then
    if pending.reason<>'orphan' then raise exception using errcode='23514',message='FILE_RETIRED'; end if;
    if pending.lease_until is not null then raise exception using errcode='40001',message='FILE_CLEANUP_IN_PROGRESS'; end if;
  end if;
  if not exists(select 1 from storage.objects where bucket_id=p_bucket and name=p_path) then
    raise exception using errcode='23514',message='FILE_NOT_FOUND';
  end if;
  -- If an unclaimed orphan has now acquired a valid reference, retire its cleanup
  -- job in the SAME transaction. Claiming workers serialize on this row lock.
  if pending.id is not null then
    update public.storage_cleanup_jobs set done_at=now(),last_error=null,lease_until=null where id=pending.id;
  end if;
end $$;
revoke all on function private.ensure_file_reference(text,text) from public,anon;
grant execute on function private.ensure_file_reference(text,text) to authenticated;

create or replace function private.validate_fields() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare v_path text; old_path text; v_vehicle uuid; v_bucket text;
begin
  if tg_table_name='expenses' then
    if new.spent_on>(now() at time zone 'Europe/Istanbul')::date then raise exception using errcode='23514',message='FUTURE_DATE'; end if;
  end if;
  if tg_table_name='appraisal_reports' then
    if new.report_date>(now() at time zone 'Europe/Istanbul')::date then raise exception using errcode='23514',message='FUTURE_DATE'; end if;
    v_path:=new.file_path; v_vehicle:=new.vehicle_id; v_bucket:='appraisals';
    if tg_op='UPDATE' then old_path:=old.file_path; end if;
  elsif tg_table_name='vehicles' then
    v_path:=new.photo_path; v_vehicle:=new.id; v_bucket:='vehicle-photos';
    if tg_op='UPDATE' then old_path:=old.photo_path; end if;
  end if;
  if v_path is not null then
    if split_part(v_path,'/',1)<>new.user_id::text or split_part(v_path,'/',2)<>v_vehicle::text
      or v_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|jpeg|png|webp)$' then
      raise exception using errcode='23514',message='INVALID_FILE_PATH';
    end if;
    if tg_op='INSERT' or v_path is distinct from old_path then
      perform private.ensure_file_reference(v_bucket,v_path);
    end if;
  end if;
  return new;
end $$;

create function public.worker_file_is_referenced(p_bucket text,p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.appraisal_reports where p_bucket='appraisals' and file_path=p_path)
    or exists(select 1 from public.vehicles where p_bucket='vehicle-photos' and photo_path=p_path);
$$;
revoke all on function public.worker_file_is_referenced(text,text) from public,anon,authenticated;
grant execute on function public.worker_file_is_referenced(text,text) to service_role;
