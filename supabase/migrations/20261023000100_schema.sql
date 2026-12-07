-- Garaj: confirmed fields only. Receipt images, OCR text and corrections never enter SQL.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;
alter default privileges in schema private revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from public;

create table public.vehicles (
  id uuid primary key,
  brand text not null check (length(trim(brand)) between 1 and 100),
  model text not null check (length(trim(model)) between 1 and 150),
  year integer check (year between 1886 and 2100),
  color text,
  plate text not null check (length(trim(plate)) between 1 and 30),
  fuel_types text[] not null default array['petrol']::text[]
    check (cardinality(fuel_types) > 0 and fuel_types <@ array['petrol','diesel','lpg','electric','hybrid','other']::text[]),
  engine text,
  service_interval_km integer not null default 15000 check (service_interval_km > 0),
  service_interval_months integer not null default 12 check (service_interval_months between 1 and 120),
  inspection_due date,
  traffic_insurance_due date,
  casco_due date,
  engine_status text not null default 'unknown' check (engine_status in ('unknown','normal','needs_check')),
  engine_status_at timestamptz,
  engine_status_note text,
  fuel_level_pct integer check (fuel_level_pct between 0 and 100),
  fuel_level_at timestamptz,
  photo_path text,
  reminders_enabled boolean not null default false,
  remind_km_before integer not null default 1000 check (remind_km_before >= 0),
  remind_days_before integer not null default 14 check (remind_days_before between 0 and 365)
);
create table public.odometer_readings (
  id uuid primary key,
  vehicle_id uuid not null,
  km integer not null check (km between 0 and 10000000),
  read_on date not null,
  source text not null default 'manual' check (source in ('onboarding','manual')),
  note text
);
create table public.service_records (
  id uuid primary key,
  vehicle_id uuid not null,
  performed_on date not null,
  km integer check (km between 0 and 10000000),
  type text not null default 'periodic' check (type in ('periodic','oil','inspection','repair','tires','battery','brakes','other')),
  title text not null check (length(trim(title)) between 1 and 250),
  workshop text,
  total_cost_kurus bigint check (total_cost_kurus >= 0),
  notes text,
  resets_interval boolean not null default false
);
create table public.service_parts (
  id uuid primary key,
  service_record_id uuid not null,
  label text not null check (length(trim(label)) between 1 and 250),
  cost_kurus bigint check (cost_kurus >= 0)
);
create table public.stations (
  id uuid primary key,
  name text not null check (length(trim(name)) between 1 and 250),
  brand text,
  address text,
  district text,
  city text,
  tax_no text,
  lat double precision check (lat between -90 and 90),
  lng double precision check (lng between -180 and 180),
  check ((lat is null) = (lng is null))
);
create table public.fuel_entries (
  id uuid primary key,
  vehicle_id uuid not null,
  station_id uuid,
  filled_at timestamptz not null,
  fuel_type text not null check (fuel_type in ('petrol','diesel','lpg','other')),
  product_name text,
  liters numeric(12,3) not null check (liters > 0),
  unit_price_kurus bigint check (unit_price_kurus > 0),
  amount_kurus bigint not null check (amount_kurus > 0),
  odometer_km integer check (odometer_km between 0 and 10000000),
  is_full_tank boolean not null default false,
  notes text
);
create table public.expenses (
  id uuid primary key,
  vehicle_id uuid not null,
  category text not null check (category in ('insurance','tax_fees','parking_toll','wash','fines','other')),
  amount_kurus bigint not null check (amount_kurus > 0),
  spent_on date not null,
  title text not null check (length(trim(title)) between 1 and 250),
  notes text
);
create table public.vehicle_issues (
  id uuid primary key,
  vehicle_id uuid not null,
  title text not null check (length(trim(title)) between 1 and 250),
  severity text not null default 'warning' check (severity in ('info','warning','critical')),
  source text not null default 'manual' check (source = 'manual'),
  resolved_at timestamptz
);
create table public.appraisal_reports (
  id uuid primary key,
  vehicle_id uuid not null,
  report_date date not null,
  km integer check (km between 0 and 10000000),
  company text,
  file_path text not null,
  mime_type text not null check (mime_type in ('application/pdf','image/jpeg','image/png')),
  notes text
);

-- Durable internal jobs deliberately have NO auth.users FK: they must survive deletion.
create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique,
  requested_at timestamptz not null default now(),
  status text not null default 'pending' check (status in ('pending','processing','completed')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  lease_until timestamptz,
  last_error text,
  completed_at timestamptz
);
create table public.storage_cleanup_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  bucket text not null check (bucket in ('appraisals','vehicle-photos')),
  path text not null,
  reason text not null check (reason in ('row_deleted','replaced','orphan','account')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  lease_until timestamptz,
  last_error text,
  done_at timestamptz,
  created_at timestamptz not null default now(),
  unique (bucket,path)
);
create table private.operation_results (
  user_id uuid not null references auth.users(id) on delete cascade,
  operation_id uuid not null,
  request jsonb not null,
  response jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id,operation_id)
);

do $$
declare t text;
begin
  foreach t in array array['vehicles','odometer_readings','service_records','service_parts','stations','fuel_entries','expenses','vehicle_issues','appraisal_reports'] loop
    execute format('alter table public.%I add column user_id uuid not null default auth.uid() references auth.users(id) on delete cascade, add column version integer not null default 1 check (version > 0), add column last_op_id uuid not null, add column created_at timestamptz not null default now(), add column updated_at timestamptz not null default now(), add unique (id,user_id)',t);
    execute format('create index %I on public.%I(user_id)',t || '_user_idx',t);
  end loop;
  foreach t in array array['odometer_readings','service_records','fuel_entries','expenses','vehicle_issues','appraisal_reports'] loop
    execute format('alter table public.%I add foreign key (vehicle_id,user_id) references public.vehicles(id,user_id) on delete cascade',t);
    execute format('create index %I on public.%I(vehicle_id)',t || '_vehicle_idx',t);
  end loop;
end $$;
alter table public.service_parts add foreign key (service_record_id,user_id) references public.service_records(id,user_id) on delete cascade;
create index service_parts_record_idx on public.service_parts(service_record_id);
alter table public.fuel_entries add foreign key (station_id,user_id) references public.stations(id,user_id) on delete set null (station_id);
create index fuel_entries_station_idx on public.fuel_entries(station_id);
create index odometer_readings_date_idx on public.odometer_readings(vehicle_id,read_on desc,km desc);
create index fuel_entries_date_idx on public.fuel_entries(vehicle_id,filled_at desc);
create index service_records_date_idx on public.service_records(vehicle_id,performed_on desc);
create index expenses_date_idx on public.expenses(vehicle_id,spent_on desc);
create index cleanup_due_idx on public.storage_cleanup_jobs(next_attempt_at) where done_at is null;

create function private.can_access_account() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and exists(select 1 from auth.users u where u.id = auth.uid() and not coalesce(u.is_anonymous,false))
    and not exists(select 1 from public.account_deletion_requests d where d.user_id = auth.uid());
$$;
revoke all on function private.can_access_account() from public, anon;
grant execute on function private.can_access_account() to authenticated, service_role;

-- Shared account lock serializes deletion requests with writes/uploads already in progress.
create function private.lock_account_write() returns boolean
language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then return false; end if;
  perform pg_catalog.pg_advisory_xact_lock_shared(pg_catalog.hashtextextended(auth.uid()::text,781));
  return private.can_access_account();
end $$;
revoke all on function private.lock_account_write() from public, anon;
grant execute on function private.lock_account_write() to authenticated, service_role;

create function private.guard_record() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not private.lock_account_write() then raise exception using errcode='42501', message='ACCOUNT_UNAVAILABLE'; end if;
  if new.user_id <> auth.uid() then raise exception using errcode='42501', message='OWNERSHIP'; end if;
  if tg_op = 'INSERT' then
    new.version := 1;
    new.created_at := now();
  else
    if new.id <> old.id or new.user_id <> old.user_id then raise exception using errcode='42501', message='IMMUTABLE_ID'; end if;
    if new.version <> old.version then raise exception using errcode='40001', message='VERSION_CONFLICT', detail=old.version::text; end if;
    if new.last_op_id = old.last_op_id then return null; end if;
    new.version := old.version + 1;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['vehicles','odometer_readings','service_records','service_parts','stations','fuel_entries','expenses','vehicle_issues','appraisal_reports'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('grant select,insert,update,delete on public.%I to authenticated',t);
    execute format('grant all on public.%I to service_role',t);
    execute format('create policy owner_read on public.%I for select to authenticated using (user_id=(select auth.uid()) and (select private.can_access_account()))',t);
    execute format('create policy owner_insert on public.%I for insert to authenticated with check (user_id=(select auth.uid()) and private.lock_account_write())',t);
    execute format('create policy owner_update on public.%I for update to authenticated using (user_id=(select auth.uid()) and (select private.can_access_account())) with check (user_id=(select auth.uid()) and private.lock_account_write())',t);
    execute format('create policy owner_delete on public.%I for delete to authenticated using (user_id=(select auth.uid()) and private.lock_account_write())',t);
    execute format('create trigger a_guard before insert or update on public.%I for each row execute function private.guard_record()',t);
  end loop;
end $$;
alter table public.account_deletion_requests enable row level security;
alter table public.storage_cleanup_jobs enable row level security;
revoke all on public.account_deletion_requests,public.storage_cleanup_jobs from anon,authenticated;
grant all on public.account_deletion_requests,public.storage_cleanup_jobs to service_role;
revoke all on private.operation_results from public,anon,authenticated;

create view public.odometer_log with (security_invoker=true) as
  select id as source_id,'manual'::text as source_type,user_id,vehicle_id,km,read_on from public.odometer_readings
  union all select id,'fuel',user_id,vehicle_id,odometer_km,(filled_at at time zone 'Europe/Istanbul')::date from public.fuel_entries where odometer_km is not null
  union all select id,'service',user_id,vehicle_id,km,performed_on from public.service_records where km is not null;
create view public.current_odometer with (security_invoker=true) as
  select distinct on (vehicle_id) user_id,vehicle_id,km,read_on,source_type,source_id
  from public.odometer_log order by vehicle_id,read_on desc,km desc,source_id;
create view public.expense_ledger with (security_invoker=true) as
  select id as source_id,'expense'::text as source_type,user_id,vehicle_id,category,amount_kurus,spent_on,title from public.expenses
  union all select id,'fuel',user_id,vehicle_id,'fuel',amount_kurus,(filled_at at time zone 'Europe/Istanbul')::date,coalesce(product_name,'Yakıt') from public.fuel_entries
  union all select id,'service',user_id,vehicle_id,'service',total_cost_kurus,performed_on,title from public.service_records where total_cost_kurus is not null;
create view public.recent_stations with (security_invoker=true) as
  with visits as (
    select f.*,count(*) over(partition by vehicle_id,station_id) as visit_count,
      row_number() over(partition by vehicle_id,station_id order by filled_at desc,id) as latest
    from public.fuel_entries f where station_id is not null
  ), ranked as (
    select v.*,row_number() over(partition by vehicle_id order by filled_at desc,station_id) as station_rank
    from visits v where latest=1
  )
  select r.user_id,r.vehicle_id,s.id as station_id,s.name,s.brand,s.address,s.lat,s.lng,
    r.filled_at as last_visit,r.visit_count,r.unit_price_kurus as last_unit_price_kurus,r.station_rank
  from ranked r join public.stations s on s.id=r.station_id and s.user_id=r.user_id where station_rank<=5;
grant select on public.odometer_log,public.current_odometer,public.expense_ledger,public.recent_stations to authenticated,service_role;
revoke all on public.odometer_log,public.current_odometer,public.expense_ledger,public.recent_stations from anon;

create function private.validate_odometer() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare v_vehicle uuid; v_user uuid; v_km integer; v_day date; bad record;
begin
  if tg_op='DELETE' then
    perform 1 from public.vehicles where id=old.vehicle_id and user_id=old.user_id for update;
    return old;
  end if;
  v_vehicle := new.vehicle_id; v_user := new.user_id;
  if tg_op='UPDATE' and new.vehicle_id <> old.vehicle_id then
    raise exception using errcode='23514',message='VEHICLE_IMMUTABLE';
  end if;
  perform 1 from public.vehicles where id=v_vehicle and user_id=v_user for update;
  if not found then raise exception using errcode='23503',message='VEHICLE_NOT_FOUND'; end if;
  if tg_table_name='odometer_readings' then v_km:=new.km; v_day:=new.read_on;
  elsif tg_table_name='fuel_entries' then v_km:=new.odometer_km; v_day:=(new.filled_at at time zone 'Europe/Istanbul')::date;
  else v_km:=new.km; v_day:=new.performed_on;
  end if;
  if v_day > (now() at time zone 'Europe/Istanbul')::date then raise exception using errcode='23514',message='FUTURE_DATE'; end if;
  if v_km is not null then
    select l.* into bad from public.odometer_log l
      where l.vehicle_id=v_vehicle and l.user_id=v_user
      and not(l.source_id=new.id and l.source_type=case tg_table_name when 'odometer_readings' then 'manual' when 'fuel_entries' then 'fuel' else 'service' end)
      and ((l.read_on<v_day and l.km>v_km) or (l.read_on>v_day and l.km<v_km)) limit 1;
    if found then raise exception using errcode='23514',message='ODOMETER_CONFLICT',detail=jsonb_build_object('source_id',bad.source_id,'source_type',bad.source_type,'km',bad.km,'read_on',bad.read_on)::text; end if;
  end if;
  return new;
end $$;
create trigger b_odometer before insert or update or delete on public.odometer_readings for each row execute function private.validate_odometer();
create trigger b_odometer before insert or update or delete on public.fuel_entries for each row execute function private.validate_odometer();
create trigger b_odometer before insert or update or delete on public.service_records for each row execute function private.validate_odometer();

create function private.validate_fields() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare v_path text; v_vehicle uuid;
begin
  if tg_table_name='expenses' then
    if new.spent_on>(now() at time zone 'Europe/Istanbul')::date then raise exception using errcode='23514',message='FUTURE_DATE'; end if;
  end if;
  if tg_table_name='appraisal_reports' then
    if new.report_date>(now() at time zone 'Europe/Istanbul')::date then raise exception using errcode='23514',message='FUTURE_DATE'; end if;
    v_path:=new.file_path; v_vehicle:=new.vehicle_id;
  elsif tg_table_name='vehicles' then v_path:=new.photo_path; v_vehicle:=new.id;
  end if;
  if v_path is not null and (split_part(v_path,'/',1)<>new.user_id::text or split_part(v_path,'/',2)<>v_vehicle::text
    or v_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|jpeg|png|webp)$') then
    raise exception using errcode='23514',message='INVALID_FILE_PATH';
  end if;
  return new;
end $$;
create trigger c_fields before insert or update on public.vehicles for each row execute function private.validate_fields();
create trigger c_fields before insert or update on public.appraisal_reports for each row execute function private.validate_fields();
create trigger c_fields before insert or update on public.expenses for each row execute function private.validate_fields();

create function private.enqueue_file_cleanup() returns trigger
language plpgsql security definer set search_path = '' as $$
declare old_path text; new_path text; bucket_name text;
begin
  if tg_table_name='vehicles' then old_path:=old.photo_path; bucket_name:='vehicle-photos';
    if tg_op='UPDATE' then new_path:=new.photo_path; end if;
  else old_path:=old.file_path; bucket_name:='appraisals';
    if tg_op='UPDATE' then new_path:=new.file_path; end if;
  end if;
  if old_path is not null and old_path is distinct from new_path then
    insert into public.storage_cleanup_jobs(user_id,bucket,path,reason)
      values(old.user_id,bucket_name,old_path,case when tg_op='DELETE' then 'row_deleted' else 'replaced' end)
      on conflict(bucket,path) do update set done_at=null,next_attempt_at=now(),lease_until=null;
  end if;
  return null;
end $$;
create trigger file_cleanup after update or delete on public.vehicles for each row execute function private.enqueue_file_cleanup();
create trigger file_cleanup after update or delete on public.appraisal_reports for each row execute function private.enqueue_file_cleanup();

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
  ('appraisals','appraisals',false,20971520,array['application/pdf','image/jpeg','image/png']),
  ('vehicle-photos','vehicle-photos',false,10485760,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

create policy garaj_file_read on storage.objects for select to authenticated using (
  bucket_id in ('appraisals','vehicle-photos') and (storage.foldername(name))[1]=(select auth.uid())::text
  and (select private.can_access_account()));
create policy garaj_file_insert on storage.objects for insert to authenticated with check (
  bucket_id in ('appraisals','vehicle-photos') and private.lock_account_write()
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|jpeg|png|webp)$'
  and exists(select 1 from public.vehicles v where v.id::text=(storage.foldername(name))[2] and v.user_id=(select auth.uid())));
-- No overwrite policy: replacements always receive a fresh UUID path.
create policy garaj_file_delete on storage.objects for delete to authenticated using (
  bucket_id in ('appraisals','vehicle-photos') and private.lock_account_write()
  and (storage.foldername(name))[1]=(select auth.uid())::text);
