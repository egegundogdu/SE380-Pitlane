// Optional fast PostgreSQL-WASM check. Authoritative RLS/Storage checks use Supabase pgTAP.
// PGLITE_MODULE=/absolute/path/to/pglite/dist/index.js node supabase/tests/smoke.mjs
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';
import path from 'node:path';
process.on('unhandledRejection', e => { console.error({ message: e.message, code: e.code, detail: e.detail, where: e.where }); process.exit(1); });

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const modulePath = process.env.PGLITE_MODULE ?? path.join(root, '.temp/pglite/package/dist/index.js');
const { PGlite } = await import(pathToFileURL(modulePath).href);
const db = new PGlite();
await db.exec(`
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
  create schema auth; create schema storage;
  create table auth.users(id uuid primary key,email text,is_anonymous boolean default false);
  create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
  create function auth.role() returns text language sql stable as $$select current_user::text$$;
  grant usage on schema auth,storage to anon,authenticated,service_role;
  grant execute on function auth.uid(),auth.role() to anon,authenticated,service_role;
  create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
  create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text references storage.buckets(id),name text,owner_id text,created_at timestamptz default now());
  create function storage.foldername(text) returns text[] language sql immutable as $$select (string_to_array($1,'/'))[1:array_length(string_to_array($1,'/'),1)-1]$$;
  alter table storage.objects enable row level security;
  grant select,insert,update,delete on storage.objects to authenticated;
`);
for (const file of (await readdir(path.join(root, 'migrations'))).filter(f => f.endsWith('.sql')).sort()) {
  await db.exec(await readFile(path.join(root, 'migrations', file), 'utf8'));
  console.log(`Migration OK: ${file}`);
}
const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const vehicle = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const fuel = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const reading = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const station = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const op1 = '10000000-0000-4000-8000-000000000001';
const op2 = '10000000-0000-4000-8000-000000000002';
const op3 = '10000000-0000-4000-8000-000000000003';
const op4 = '10000000-0000-4000-8000-000000000004';
await db.query('insert into auth.users(id) values($1),($2)', [a, b]);
await db.exec('set role authenticated');
await db.query("select set_config('request.jwt.claim.sub',$1,false)", [a]);
async function rpc(name, payload, op, version = null) {
  return (await db.query(`select public.${name}($1::jsonb,$2::uuid,$3::integer) as result`, [JSON.stringify(payload), op, version])).rows[0].result;
}
const setup = {
  vehicle: { id: vehicle, brand: 'BMW', model: '320i', year: 2019, plate: '35 TEST 19' },
  reading: { id: reading, km: 80000, read_on: '2026-01-10' },
};
assert.equal((await rpc('setup_vehicle', setup, op1)).vehicle.version, 1);
assert.equal((await rpc('setup_vehicle', setup, op1)).vehicle.version, 1);
const fuelPayload = { id: fuel, vehicle_id: vehicle, station: { id: station, name: 'Örnek İstasyon' }, filled_at: '2026-01-11T00:30:00+03:00', fuel_type: 'petrol', liters: '40.125', amount_kurus: 208650, unit_price_kurus: 5200, odometer_km: 80100 };
assert.equal((await rpc('save_fuel_entry', fuelPayload, op2)).version, 1);
assert.equal((await rpc('save_fuel_entry', fuelPayload, op2)).version, 1);
assert.equal(Number((await db.query('select sum(amount_kurus) as total from public.expense_ledger')).rows[0].total), 208650);
assert.equal((await db.query('select spent_on::text from public.expense_ledger')).rows[0].spent_on, '2026-01-11');
assert.equal((await db.query('select km from public.current_odometer')).rows[0].km, 80100);
await assert.rejects(() => rpc('save_odometer_reading', { id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccd', vehicle_id: vehicle, km: 90000, read_on: '2026-01-01' }, op3), /ODOMETER_CONFLICT/);
assert.equal((await rpc('save_fuel_entry', { id: fuel, notes: 'Düzeltme' }, op3, 1)).version, 2);
await assert.rejects(() => rpc('save_fuel_entry', { id: fuel, notes: 'Eski' }, op4, 1), /VERSION_CONFLICT/);
// A delayed retry of the ORIGINAL creation returns its recorded result without reverting v2.
assert.equal((await rpc('save_fuel_entry', fuelPayload, op2)).version, 1);
assert.equal((await db.query('select notes from public.fuel_entries')).rows[0].notes, 'Düzeltme');
await db.query("select set_config('request.jwt.claim.sub',$1,false)", [b]);
assert.equal((await db.query('select * from public.vehicles')).rows.length, 0);
await assert.rejects(() => rpc('save_fuel_entry', { ...fuelPayload, id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbc', station: undefined, station_id: station }, op4), /VEHICLE_NOT_FOUND|foreign key/);
await db.query("select set_config('request.jwt.claim.sub',$1,false)", [a]);
await rpc('delete_record', { table: 'stations', id: station }, op4, 1);
assert.equal((await db.query('select station_id from public.fuel_entries')).rows[0].station_id, null);
const service = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const appraisal = 'ffffffff-ffff-4fff-8fff-ffffffffffff';
const baseService = { id: service, vehicle_id: vehicle, performed_on: '2026-01-12', title: 'Bakım', km: 80200, total_cost_kurus: 100000 };
await assert.rejects(() => rpc('save_service_record', { ...baseService, parts: [{ label: 'Filtre', cost_kurus: -1 }] }, '10000000-0000-4000-8000-000000000007'), /check constraint/);
assert.equal((await db.query('select count(*)::integer as n from public.service_records')).rows[0].n, 0);
const savedService = await rpc('save_service_record', { ...baseService, parts: [{ label: 'Filtre', cost_kurus: 25000 }] }, '10000000-0000-4000-8000-000000000007');
assert.equal(savedService.parts.length, 1);
assert.equal(Number((await db.query('select sum(amount_kurus) as total from public.expense_ledger')).rows[0].total), 308650);
const reportPath = `${a}/${vehicle}/${appraisal}.pdf`;
await assert.rejects(() => rpc('save_appraisal_report', { id: appraisal, vehicle_id: vehicle, report_date: '2026-01-12', file_path: reportPath, mime_type: 'application/pdf' }, '10000000-0000-4000-8000-000000000008'), /FILE_NOT_FOUND/);
await db.query('insert into storage.objects(bucket_id,name,owner_id) values($1,$2,$3)', ['appraisals', reportPath, a]);
await rpc('save_appraisal_report', { id: appraisal, vehicle_id: vehicle, report_date: '2026-01-12', file_path: reportPath, mime_type: 'application/pdf' }, '10000000-0000-4000-8000-000000000008');
await rpc('delete_record', { table: 'appraisal_reports', id: appraisal }, '10000000-0000-4000-8000-000000000009', 1);
await db.exec('reset role');
assert.equal((await db.query('select count(*)::integer as n from public.storage_cleanup_jobs')).rows[0].n, 1);
await db.exec('set role service_role');
assert.equal((await db.query('select * from public.worker_claim_cleanup_jobs()')).rows.length, 1);
assert.equal((await db.query('select * from public.worker_claim_cleanup_jobs()')).rows.length, 0);
assert.equal((await db.query('select public.worker_file_is_referenced($1,$2) as yes', ['appraisals', reportPath])).rows[0].yes, false);
const retryReport = 'ffffffff-ffff-4fff-8fff-fffffffffffe';
const retryPath = `${a}/${vehicle}/${retryReport}.pdf`;
await db.exec('reset role');
await db.query('insert into storage.objects(bucket_id,name,owner_id) values($1,$2,$3)', ['appraisals', retryPath, a]);
await db.query("insert into public.storage_cleanup_jobs(user_id,bucket,path,reason,lease_until) values($1,'appraisals',$2,'orphan',now()+interval '5 minutes')", [a, retryPath]);
await db.exec('set role authenticated');
await db.query("select set_config('request.jwt.claim.sub',$1,false)", [a]);
const retryPayload = { id: retryReport, vehicle_id: vehicle, report_date: '2026-01-12', file_path: retryPath, mime_type: 'application/pdf' };
const retryOp = '10000000-0000-4000-8000-000000000010';
await assert.rejects(() => rpc('save_appraisal_report', retryPayload, retryOp), /FILE_CLEANUP_IN_PROGRESS/);
await db.exec('reset role');
await db.query('update public.storage_cleanup_jobs set lease_until=null where path=$1', [retryPath]);
await db.exec('set role authenticated');
await rpc('save_appraisal_report', retryPayload, retryOp);
await db.exec('reset role');
assert.equal((await db.query('select done_at is not null as done from public.storage_cleanup_jobs where path=$1', [retryPath])).rows[0].done, true);
await db.exec('set role service_role');
assert.equal((await db.query('select public.worker_file_is_referenced($1,$2) as yes', ['appraisals', retryPath])).rows[0].yes, true);
await db.exec('set role authenticated');
const station2 = 'dddddddd-dddd-4ddd-8ddd-ddddddddddde';
await rpc('save_station', { id: station2, name: 'İkinci istasyon' }, '10000000-0000-4000-8000-000000000011');
const currentFuelVersion = (await db.query('select version from public.fuel_entries where id=$1', [fuel])).rows[0].version;
await rpc('save_fuel_entry', { id: fuel, station_id: station2 }, '10000000-0000-4000-8000-000000000012', currentFuelVersion);
await db.query('select public.request_account_deletion($1)', ['10000000-0000-4000-8000-000000000005']);
await assert.rejects(() => rpc('save_vehicle', { id: vehicle, color: 'Mavi' }, '10000000-0000-4000-8000-000000000006', 1), /ACCOUNT_UNAVAILABLE/);
await db.exec('reset role');
await db.query("select set_config('request.jwt.claim.sub','',false)");
// Simulate the worker removing Storage objects before Auth admin deletion.
await db.query('delete from storage.objects where owner_id=$1', [a]);
await db.query('delete from auth.users where id=$1', [a]);
assert.equal((await db.query('select count(*)::integer as n from public.vehicles where user_id=$1', [a])).rows[0].n, 0);
assert.equal((await db.query('select count(*)::integer as n from public.fuel_entries where user_id=$1', [a])).rows[0].n, 0);
assert.equal((await db.query('select count(*)::integer as n from public.account_deletion_requests where user_id=$1', [a])).rows[0].n, 1);
console.log('PASS: transactions, service rollback, parts totals, idempotency, versions, Istanbul dates, RLS/FKs, odometer, station deletion, durable cleanup/leases, missing-file checks, orphan/retry coordination, deletion freeze, Auth cascade with referenced stations');
await db.close();
