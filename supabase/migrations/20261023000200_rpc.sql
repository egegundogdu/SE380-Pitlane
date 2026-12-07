-- Private helpers are not exposed by PostgREST. All public saves use the same wire contract.
create function private.begin_operation(p_operation_id uuid,p_request jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare previous private.operation_results;
begin
  if not private.lock_account_write() then raise exception using errcode='42501',message='ACCOUNT_UNAVAILABLE'; end if;
  if p_operation_id is null then raise exception using errcode='22023',message='OPERATION_ID_REQUIRED'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_operation_id::text,782));
  select * into previous from private.operation_results where user_id=auth.uid() and operation_id=p_operation_id;
  if found then
    if previous.request<>p_request then raise exception using errcode='22023',message='OPERATION_ID_REUSED'; end if;
    return previous.response;
  end if;
  return null;
end $$;
create function private.finish_operation(p_operation_id uuid,p_request jsonb,p_response jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.operation_results(user_id,operation_id,request,response) values(auth.uid(),p_operation_id,p_request,p_response);
  return p_response;
end $$;
revoke all on function private.begin_operation(uuid,jsonb),private.finish_operation(uuid,jsonb,jsonb) from public,anon;
grant execute on function private.begin_operation(uuid,jsonb),private.finish_operation(uuid,jsonb,jsonb) to authenticated;

-- Patch semantics for edits. Defaults apply only to omitted columns on creation.
create function private.save_record(p_table text,p_payload jsonb,p_operation_id uuid,p_expected_version integer) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare current_row jsonb; record_id uuid; vehicle_id uuid; columns_sql text; values_sql text; updates_sql text; result_row jsonb; key text;
begin
  if p_table<>all(array['vehicles','odometer_readings','service_records','service_parts','stations','fuel_entries','expenses','vehicle_issues','appraisal_reports']) then
    raise exception using errcode='22023',message='INVALID_ENTITY';
  end if;
  if jsonb_typeof(p_payload)<>'object' then raise exception using errcode='22023',message='PAYLOAD_OBJECT_REQUIRED'; end if;
  record_id:=(p_payload->>'id')::uuid;
  if record_id is null then raise exception using errcode='22023',message='RECORD_ID_REQUIRED'; end if;
  for key in select jsonb_object_keys(p_payload) loop
    if key=any(array['user_id','version','last_op_id','created_at','updated_at'])
      or not exists(select 1 from pg_catalog.pg_attribute a where a.attrelid=('public.'||p_table)::regclass and a.attname=key and a.attnum>0 and not a.attisdropped) then
      raise exception using errcode='22023',message='UNKNOWN_OR_RESERVED_FIELD',detail=key;
    end if;
  end loop;
  -- Parent before child is also the lock order for cascading vehicle deletion.
  execute format('select to_jsonb(t) from public.%I t where id=$1',p_table) into current_row using record_id;
  if p_table='vehicles' then vehicle_id:=record_id;
  elsif p_table<>'stations' and p_table<>'service_parts' then
    vehicle_id:=coalesce((current_row->>'vehicle_id')::uuid,(p_payload->>'vehicle_id')::uuid);
  end if;
  if vehicle_id is not null then
    perform 1 from public.vehicles where id=vehicle_id for update;
  end if;
  execute format('select to_jsonb(t) from public.%I t where id=$1 for update',p_table) into current_row using record_id;
  if current_row is not null then
    if p_expected_version is null or (current_row->>'version')::integer<>p_expected_version then
      raise exception using errcode='40001',message='VERSION_CONFLICT',detail=current_row::text;
    end if;
    if p_payload ? 'vehicle_id' and p_payload->'vehicle_id' is distinct from current_row->'vehicle_id' then
      raise exception using errcode='23514',message='VEHICLE_IMMUTABLE';
    end if;
    select string_agg(format('%1$I=r.%1$I',k),',') into updates_sql from jsonb_object_keys(p_payload) k where k<>'id';
    updates_sql:=concat_ws(',',updates_sql,'last_op_id=$2','version=$3');
    execute format('update public.%1$I t set %2$s from jsonb_populate_record(null::public.%1$I,$1) r where t.id=$4 returning to_jsonb(t)',p_table,updates_sql)
      into result_row using p_payload,p_operation_id,p_expected_version,record_id;
  else
    if p_expected_version is not null then raise exception using errcode='40001',message='RECORD_DELETED'; end if;
    p_payload:=p_payload||jsonb_build_object('user_id',auth.uid(),'last_op_id',p_operation_id);
    select string_agg(format('%I',k),','),string_agg(format('r.%I',k),',') into columns_sql,values_sql from jsonb_object_keys(p_payload) k;
    execute format('insert into public.%1$I (%2$s) select %3$s from jsonb_populate_record(null::public.%1$I,$1) r returning to_jsonb(%1$I)',p_table,columns_sql,values_sql)
      into result_row using p_payload;
  end if;
  return result_row;
end $$;
revoke all on function private.save_record(text,jsonb,uuid,integer) from public,anon;
grant execute on function private.save_record(text,jsonb,uuid,integer) to authenticated;

create function private.run_single(p_table text,p_payload jsonb,p_operation_id uuid,p_expected_version integer) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare request jsonb; result jsonb;
begin
  request:=jsonb_build_object('entity',p_table,'payload',p_payload,'expected_version',p_expected_version);
  result:=private.begin_operation(p_operation_id,request);
  if result is not null then return result; end if;
  result:=private.save_record(p_table,p_payload,p_operation_id,p_expected_version);
  return private.finish_operation(p_operation_id,request,result);
end $$;
revoke all on function private.run_single(text,jsonb,uuid,integer) from public,anon;
grant execute on function private.run_single(text,jsonb,uuid,integer) to authenticated;

do $$
declare pair text[];
begin
  foreach pair slice 1 in array array[
    ['save_vehicle','vehicles'],['save_odometer_reading','odometer_readings'],['save_station','stations'],
    ['save_expense','expenses'],['save_issue','vehicle_issues'],['save_appraisal_report','appraisal_reports']
  ] loop
    execute format('create function public.%I(p_payload jsonb,p_operation_id uuid,p_expected_version integer default null) returns jsonb language sql security invoker set search_path='''' as $fn$ select private.run_single(%L,p_payload,p_operation_id,p_expected_version); $fn$',pair[1],pair[2]);
    execute format('revoke all on function public.%I(jsonb,uuid,integer) from public,anon',pair[1]);
    execute format('grant execute on function public.%I(jsonb,uuid,integer) to authenticated',pair[1]);
  end loop;
end $$;

create function public.save_service_record(p_payload jsonb,p_operation_id uuid,p_expected_version integer default null) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare request jsonb; result jsonb; part jsonb; parent_id uuid;
begin
  request:=jsonb_build_object('entity','service_records','payload',p_payload,'expected_version',p_expected_version);
  result:=private.begin_operation(p_operation_id,request);
  if result is not null then return result; end if;
  result:=private.save_record('service_records',p_payload-'parts',p_operation_id,p_expected_version);
  parent_id:=(result->>'id')::uuid;
  if p_payload ? 'parts' then
    if jsonb_typeof(p_payload->'parts')<>'array' then raise exception using errcode='22023',message='PARTS_ARRAY_REQUIRED'; end if;
    delete from public.service_parts where service_record_id=parent_id;
    for part in select value from jsonb_array_elements(p_payload->'parts') loop
      perform private.save_record('service_parts',part||jsonb_build_object('id',coalesce(part->>'id',gen_random_uuid()::text),'service_record_id',parent_id),p_operation_id,null);
    end loop;
  end if;
  select result||jsonb_build_object('parts',coalesce(jsonb_agg(to_jsonb(p) order by p.label,p.id),'[]'::jsonb)) into result
    from public.service_parts p where service_record_id=parent_id;
  return private.finish_operation(p_operation_id,request,result);
end $$;
revoke all on function public.save_service_record(jsonb,uuid,integer) from public,anon;
grant execute on function public.save_service_record(jsonb,uuid,integer) to authenticated;

create function public.save_fuel_entry(p_payload jsonb,p_operation_id uuid,p_expected_version integer default null) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare request jsonb; result jsonb; station_row jsonb; station_uuid uuid;
begin
  request:=jsonb_build_object('entity','fuel_entries','payload',p_payload,'expected_version',p_expected_version);
  result:=private.begin_operation(p_operation_id,request);
  if result is not null then return result; end if;
  if p_payload ? 'station' and p_payload->'station'<>'null'::jsonb then
    station_uuid:=(p_payload->'station'->>'id')::uuid;
    if p_payload ? 'station_id' and (p_payload->>'station_id')::uuid<>station_uuid then raise exception using errcode='22023',message='STATION_ID_MISMATCH'; end if;
    select to_jsonb(s) into station_row from public.stations s where id=station_uuid;
    if station_row is null then
      perform private.save_record('stations',p_payload->'station',p_operation_id,null);
    end if;
    p_payload:=(p_payload-'station')||jsonb_build_object('station_id',station_uuid);
  else p_payload:=p_payload-'station';
  end if;
  result:=private.save_record('fuel_entries',p_payload,p_operation_id,p_expected_version);
  return private.finish_operation(p_operation_id,request,result);
end $$;
revoke all on function public.save_fuel_entry(jsonb,uuid,integer) from public,anon;
grant execute on function public.save_fuel_entry(jsonb,uuid,integer) to authenticated;

create function public.setup_vehicle(p_payload jsonb,p_operation_id uuid,p_expected_version integer default null) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare request jsonb; result jsonb; vehicle_row jsonb; reading_row jsonb; service_row jsonb; vehicle_uuid uuid;
begin
  if p_expected_version is not null then raise exception using errcode='22023',message='SETUP_CREATE_ONLY'; end if;
  request:=jsonb_build_object('entity','setup','payload',p_payload);
  result:=private.begin_operation(p_operation_id,request);
  if result is not null then return result; end if;
  vehicle_row:=private.save_record('vehicles',p_payload->'vehicle',p_operation_id,null);
  vehicle_uuid:=(vehicle_row->>'id')::uuid;
  reading_row:=private.save_record('odometer_readings',(p_payload->'reading')||jsonb_build_object('vehicle_id',vehicle_uuid,'source','onboarding'),p_operation_id,null);
  if p_payload ? 'service' and p_payload->'service'<>'null'::jsonb then
    service_row:=private.save_record('service_records',(p_payload->'service')||jsonb_build_object('vehicle_id',vehicle_uuid,'type','periodic','resets_interval',true),p_operation_id,null);
  end if;
  result:=jsonb_build_object('vehicle',vehicle_row,'reading',reading_row,'service',service_row);
  return private.finish_operation(p_operation_id,request,result);
end $$;
revoke all on function public.setup_vehicle(jsonb,uuid,integer) from public,anon;
grant execute on function public.setup_vehicle(jsonb,uuid,integer) to authenticated;

create function public.delete_record(p_payload jsonb,p_operation_id uuid,p_expected_version integer default null) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare request jsonb; result jsonb; existing jsonb; entity text; record_id uuid; vehicle_uuid uuid;
begin
  request:=jsonb_build_object('entity','delete','payload',p_payload,'expected_version',p_expected_version);
  result:=private.begin_operation(p_operation_id,request);
  if result is not null then return result; end if;
  entity:=p_payload->>'table'; record_id:=(p_payload->>'id')::uuid;
  if entity<>all(array['vehicles','odometer_readings','service_records','stations','fuel_entries','expenses','vehicle_issues','appraisal_reports']) or entity is null or record_id is null then
    raise exception using errcode='22023',message='INVALID_ENTITY';
  end if;
  execute format('select to_jsonb(t) from public.%I t where id=$1',entity) into existing using record_id;
  vehicle_uuid:=case when entity='vehicles' then record_id else (existing->>'vehicle_id')::uuid end;
  if vehicle_uuid is not null then perform 1 from public.vehicles where id=vehicle_uuid for update; end if;
  execute format('select to_jsonb(t) from public.%I t where id=$1 for update',entity) into existing using record_id;
  if existing is not null then
    if p_expected_version is null or p_expected_version<>(existing->>'version')::integer then raise exception using errcode='40001',message='VERSION_CONFLICT',detail=existing::text; end if;
    execute format('delete from public.%I where id=$1',entity) using record_id;
  end if;
  result:=jsonb_build_object('id',record_id,'deleted',true);
  return private.finish_operation(p_operation_id,request,result);
end $$;
revoke all on function public.delete_record(jsonb,uuid,integer) from public,anon;
grant execute on function public.delete_record(jsonb,uuid,integer) to authenticated;

-- Optional scheduler migration replaces this with a Vault-backed pg_net call.
create function private.kick_cleanup() returns void language plpgsql security definer set search_path = '' as $$ begin return; end $$;

create function public.request_account_deletion(p_operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare request_row public.account_deletion_requests;
begin
  if auth.uid() is null or not exists(select 1 from auth.users where id=auth.uid()) then raise exception using errcode='42501',message='AUTH_REQUIRED'; end if;
  if p_operation_id is null then raise exception using errcode='22023',message='OPERATION_ID_REQUIRED'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text,781));
  insert into public.account_deletion_requests(user_id) values(auth.uid()) on conflict(user_id) do nothing;
  select * into request_row from public.account_deletion_requests where user_id=auth.uid();
  perform private.kick_cleanup();
  return jsonb_build_object('id',request_row.id,'status',request_row.status,'requested_at',request_row.requested_at);
end $$;
revoke all on function public.request_account_deletion(uuid) from public,anon;
grant execute on function public.request_account_deletion(uuid) to authenticated;

-- Foreign-key SET NULL is an internal edit too; replay recognition belongs to RPCs,
-- not to suppressing trigger writes (which would break station deletion).
create or replace function private.guard_record() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not private.lock_account_write() then raise exception using errcode='42501',message='ACCOUNT_UNAVAILABLE'; end if;
  if new.user_id <> auth.uid() then raise exception using errcode='42501',message='OWNERSHIP'; end if;
  if tg_op='INSERT' then new.version:=1; new.created_at:=now();
  else
    if new.id<>old.id or new.user_id<>old.user_id then raise exception using errcode='42501',message='IMMUTABLE_ID'; end if;
    if new.version<>old.version then raise exception using errcode='40001',message='VERSION_CONFLICT',detail=old.version::text; end if;
    if new.last_op_id=old.last_op_id then new.last_op_id:=gen_random_uuid(); end if;
    new.version:=old.version+1; new.created_at:=old.created_at;
  end if;
  new.updated_at:=now(); return new;
end $$;
