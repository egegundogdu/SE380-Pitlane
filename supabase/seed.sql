-- Local development sample: a 2019 BMW 320i with seven months of history.
-- Loaded by `supabase db reset` into the local stack only (config.toml [db.seed]);
-- never apply it to a cloud project. Sign in with the six-digit code sent to
-- demo@garaj.test; the local inbox is http://localhost:54324. No password exists.
--
-- Rows go through the same RPCs as the app, so ownership, versions, operation
-- ids, the odometer rule and the expense ledger behave exactly as in use.
-- Dates are relative to the reset day: the dashboard stays current and no row
-- is ever in the future. Kilometres rise with the dates, as the trigger demands.
-- Expected result: 61.000 km baseline + 15.000 km interval, 68.450 km today,
-- so "7.550 km" to the next service; traffic insurance due in 21 days.
begin;

insert into auth.users(
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) values (
  '00000000-0000-0000-0000-000000000000', 'dee0dee0-0000-4000-8000-000000000001',
  'authenticated', 'authenticated', 'demo@garaj.test', '', now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', ''
) on conflict (id) do nothing;

insert into auth.identities(
  id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
) values (
  'dee0dee0-0000-4000-8000-000000000002', 'dee0dee0-0000-4000-8000-000000000001',
  'dee0dee0-0000-4000-8000-000000000001',
  '{"sub":"dee0dee0-0000-4000-8000-000000000001","email":"demo@garaj.test","email_verified":true}',
  'email', now(), now(), now()
) on conflict do nothing;

-- From here on the demo user writes its own rows, as the app would.
select set_config('request.jwt.claim.sub', 'dee0dee0-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"dee0dee0-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select public.setup_vehicle(jsonb_build_object(
  'vehicle', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000a1',
    'brand', 'BMW', 'model', '320i', 'year', 2019, 'color', 'Mineral gri',
    'plate', '35 GRJ 320', 'fuel_types', jsonb_build_array('petrol'),
    'engine', '2.0 benzinli, 184 hp',
    'service_interval_km', 15000, 'service_interval_months', 12,
    'inspection_due', current_date + 75,
    'traffic_insurance_due', current_date + 21,
    'casco_due', current_date + 140,
    'engine_status', 'normal', 'engine_status_at', now() - interval '3 days',
    'fuel_level_pct', 55, 'fuel_level_at', now() - interval '1 day',
    'reminders_enabled', true),
  'reading', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000b1',
    'km', 61200, 'read_on', current_date - 200)
), 'dee0dee0-0000-4000-8001-000000000001');

-- Maintenance: the periodic service is the baseline; the others do not reset it.
select public.save_service_record(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000c1',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'performed_on', current_date - 200, 'km', 61000, 'type', 'periodic',
  'title', 'Periyodik bakım', 'workshop', 'Bornova Oto Servis',
  'total_cost_kurus', 640000, 'resets_interval', true,
  'parts', jsonb_build_array(
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d1', 'label', 'Motor yağı 5W-30', 'cost_kurus', 210000),
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d2', 'label', 'Yağ filtresi', 'cost_kurus', 45000),
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d3', 'label', 'Hava filtresi', 'cost_kurus', 52000),
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d4', 'label', 'Polen filtresi', 'cost_kurus', 48000))
), 'dee0dee0-0000-4000-8001-000000000002');

select public.save_service_record(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000c2',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'performed_on', current_date - 95, 'km', 64700, 'type', 'tires',
  'title', 'Kış lastiği değişimi', 'workshop', 'Karşıyaka Lastik',
  'total_cost_kurus', 120000,
  'parts', jsonb_build_array(
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d5', 'label', 'Sök-tak ve balans'))
), 'dee0dee0-0000-4000-8001-000000000003');

select public.save_service_record(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000c3',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'performed_on', current_date - 30, 'km', 66900, 'type', 'brakes',
  'title', 'Ön fren balataları', 'workshop', 'Bornova Oto Servis',
  'total_cost_kurus', 380000,
  'parts', jsonb_build_array(
    jsonb_build_object('id', 'dee0dee0-0000-4000-8000-0000000000d6', 'label', 'Fren balatası', 'cost_kurus', 260000))
), 'dee0dee0-0000-4000-8001-000000000004');

-- Fuel: a new branch is created with its first visit; later visits refer to it.
-- Coordinates stand for points the user confirmed; one branch has none.
select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e1',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'filled_at', (current_date - 160 + time '08:40') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 42.150, 'unit_price_kurus', 4989, 'amount_kurus', 210286,
  'odometer_km', 62480, 'is_full_tank', true,
  'station', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000f1', 'name', 'Shell Bornova', 'brand', 'Shell',
    'address', 'Ankara Cd. No:120', 'district', 'Bornova', 'city', 'İzmir',
    'lat', 38.4622, 'lng', 27.2165)
), 'dee0dee0-0000-4000-8001-000000000005');

select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e2',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'filled_at', (current_date - 120 + time '18:15') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 40.800, 'unit_price_kurus', 5049, 'amount_kurus', 205999,
  'odometer_km', 63950, 'is_full_tank', true,
  'station', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000f2', 'name', 'Opet Alsancak', 'brand', 'Opet',
    'address', 'Şehit Nevres Bulvarı', 'district', 'Konak', 'city', 'İzmir',
    'lat', 38.4368, 'lng', 27.1429)
), 'dee0dee0-0000-4000-8001-000000000006');

select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e3',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'station_id', 'dee0dee0-0000-4000-8000-0000000000f1',
  'filled_at', (current_date - 80 + time '07:55') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 44.300, 'unit_price_kurus', 5129, 'amount_kurus', 227215,
  'odometer_km', 65400, 'is_full_tank', true
), 'dee0dee0-0000-4000-8001-000000000007');

select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e4',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'filled_at', (current_date - 45 + time '12:30') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 39.600, 'unit_price_kurus', 5175, 'amount_kurus', 204930,
  'odometer_km', 66720, 'is_full_tank', true,
  'station', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000f3', 'name', 'Petrol Ofisi Karşıyaka', 'brand', 'Petrol Ofisi',
    'district', 'Karşıyaka', 'city', 'İzmir',
    'lat', 38.4602, 'lng', 27.1108)
), 'dee0dee0-0000-4000-8001-000000000008');

select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e5',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'station_id', 'dee0dee0-0000-4000-8000-0000000000f2',
  'filled_at', (current_date - 12 + time '19:05') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 43.050, 'unit_price_kurus', 5219, 'amount_kurus', 224678,
  'odometer_km', 68010, 'is_full_tank', true
), 'dee0dee0-0000-4000-8001-000000000009');

-- A top-up without a kilometre reading is allowed and stays out of the odometer log.
select public.save_fuel_entry(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000e6',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'filled_at', (current_date - 2 + time '09:20') at time zone 'Europe/Istanbul',
  'fuel_type', 'petrol', 'product_name', 'Kurşunsuz Benzin 95',
  'liters', 20.000, 'unit_price_kurus', 5239, 'amount_kurus', 104780,
  'station', jsonb_build_object(
    'id', 'dee0dee0-0000-4000-8000-0000000000f4', 'name', 'BP Çiğli', 'brand', 'BP',
    'district', 'Çiğli', 'city', 'İzmir')
), 'dee0dee0-0000-4000-8001-000000000010');

select public.save_odometer_reading(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-0000000000b2',
  'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'km', 68450, 'read_on', current_date - 1
), 'dee0dee0-0000-4000-8001-000000000011');

-- Manual expenses never use the fuel or service categories (the table forbids them).
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000101', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'tax_fees', 'amount_kurus', 412500, 'spent_on', current_date - 100, 'title', 'MTV 1. taksit'
), 'dee0dee0-0000-4000-8001-000000000012');
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000102', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'insurance', 'amount_kurus', 315000, 'spent_on', current_date - 60, 'title', 'Kasko taksiti'
), 'dee0dee0-0000-4000-8001-000000000013');
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000103', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'parking_toll', 'amount_kurus', 64500, 'spent_on', current_date - 40, 'title', 'Otoyol ve köprü geçişleri'
), 'dee0dee0-0000-4000-8001-000000000014');
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000104', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'wash', 'amount_kurus', 45000, 'spent_on', current_date - 20, 'title', 'İç-dış yıkama'
), 'dee0dee0-0000-4000-8001-000000000015');
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000105', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'parking_toll', 'amount_kurus', 12000, 'spent_on', current_date - 8, 'title', 'Otopark'
), 'dee0dee0-0000-4000-8001-000000000016');
select public.save_expense(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000106', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'category', 'other', 'amount_kurus', 8500, 'spent_on', current_date - 3, 'title', 'Silecek suyu',
  'notes', 'Antifrizli, 3 L'
), 'dee0dee0-0000-4000-8001-000000000017');

select public.save_issue(jsonb_build_object(
  'id', 'dee0dee0-0000-4000-8000-000000000201', 'vehicle_id', 'dee0dee0-0000-4000-8000-0000000000a1',
  'title', 'Lastik basıncını kontrol et', 'severity', 'warning'
), 'dee0dee0-0000-4000-8001-000000000018');

reset role;
commit;
