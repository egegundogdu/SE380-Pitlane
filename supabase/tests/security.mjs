// Account isolation, reserved fields, deletion freeze, worker-only RPCs,
// orphan re-queue and the idempotency log's privacy, on PostgreSQL-WASM.
// Authoritative RLS/Storage checks remain the Supabase pgTAP suite.
//   node supabase/tests/security.mjs
//   deno run --unstable-bare-node-builtins --allow-read --allow-env supabase/tests/security.mjs
import { readFile, readdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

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
}

let passed = 0;
const failures = [];
const record = (ok, name, detail) => { if (ok) passed++; else failures.push(`${name}${detail ? ` -> ${detail}` : ''}`); };
async function value(sql, params = []) { const row = (await db.query(sql, params)).rows[0]; return row ? Object.values(row)[0] : undefined; }
async function is(name, sql, expected, params = []) {
  try { const v = await value(sql, params); record(String(v) === String(expected), name, `got ${v}, want ${expected}`); }
  catch (e) { record(false, name, `threw ${e.message}`); }
}
async function lives(name, sql, params = []) {
  try { await db.query(sql, params); record(true, name); } catch (e) { record(false, name, `threw ${e.message}`); }
}
async function throws(name, sql, pattern, params = []) {
  try { await db.query(sql, params); record(false, name, 'did not throw'); }
  catch (e) { record(pattern.test(`${e.message} ${e.detail ?? ''}`), name, `threw ${e.message}`); }
}
async function as(user) {
  await db.exec('reset role');
  if (user === 'service') { await db.exec('set role service_role'); await db.query("select set_config('request.jwt.claim.sub','',false)"); return; }
  if (user === null) { await db.query("select set_config('request.jwt.claim.sub','',false)"); return; }
  await db.exec('set role authenticated');
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user]);
}
const A = '11111111-1111-4111-8111-111111111111', B = '22222222-2222-4222-8222-222222222222', ANON = '33333333-3333-4333-8333-333333333333';
const VA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', VB = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab';
const FUEL = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', ST = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const FUEL_OP = '10000000-0000-4000-8000-000000000002';
const uuid = () => crypto.randomUUID();
const fuelSave = `select save_fuel_entry('{"id":"${FUEL}","vehicle_id":"${VA}","station":{"id":"${ST}","name":"Örnek istasyon","lat":38.4,"lng":27.1},"filled_at":"2025-01-11T00:30:00+03:00","fuel_type":"petrol","liters":40.125,"unit_price_kurus":5200,"amount_kurus":208650,"odometer_km":80100,"notes":"gizli not 42"}','${FUEL_OP}')`;
await db.query('insert into auth.users(id,email,is_anonymous) values($1,$2,false),($3,$4,false),($5,null,true)', [A, 'a@example.invalid', B, 'b@example.invalid', ANON]);

// Account isolation, as in security_and_rules.test.sql.
await as(A);
await lives('setup is atomic', `select setup_vehicle('{"vehicle":{"id":"${VA}","brand":"BMW","model":"320i","plate":"35 TEST 19","year":2019},"reading":{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","km":80000,"read_on":"2025-01-10"}}','10000000-0000-4000-8000-000000000001')`);
await is('unknown maintenance invents no service', 'select count(*)::integer from service_records', 0);
await lives('station and fuel save together', fuelSave);
await is('Istanbul midnight stays on its reporting day', 'select spent_on::text from expense_ledger', '2025-01-11');
await throws('owner cannot be changed', `update vehicles set user_id='${B}' where id='${VA}'`, /OWNERSHIP/);
await as(B);
await is('B cannot read A vehicles', 'select count(*)::integer from vehicles', 0);
await is('B cannot read A ledger', 'select count(*)::integer from expense_ledger', 0);
await throws('B cannot attach an expense to A vehicle', `select save_expense('{"id":"${uuid()}","vehicle_id":"${VA}","category":"other","amount_kurus":100,"spent_on":"2025-01-10","title":"x"}','${uuid()}')`, /foreign key/);
await lives('B creates its own vehicle', `select save_vehicle('{"id":"${VB}","brand":"Test","model":"B","plate":"06 TEST 2"}','${uuid()}')`);
await throws('B cannot reference A station', `select save_fuel_entry('{"id":"${uuid()}","vehicle_id":"${VB}","station_id":"${ST}","filled_at":"2025-01-10T12:00:00+03:00","fuel_type":"petrol","liters":10,"amount_kurus":50000}','${uuid()}')`, /foreign key/);
await throws('B cannot upload into A folder', `insert into storage.objects(bucket_id,name) values('appraisals','${A}/${VA}/${uuid()}.pdf')`, /row-level security/);
await throws('B cannot edit A fuel with a version', `select save_fuel_entry('{"id":"${FUEL}","notes":"B"}','${uuid()}',1)`, /RECORD_DELETED/);
await lives('B deleting A vehicle is a silent no-op', `select delete_record('{"table":"vehicles","id":"${VA}"}','${uuid()}',1)`);
await lives('B direct delete of A rows matches nothing', `delete from vehicles where id='${VA}'`);
await lives('B direct update of A rows matches nothing', `update vehicles set plate='HACK' where id='${VA}'`);
await as(null);
await is('A vehicle is untouched by B', `select plate from vehicles where id='${VA}'`, '35 TEST 19');

// Clients reach neither worker RPCs nor durable jobs.
await as(B);
for (const fn of ['worker_claim_cleanup_jobs()', 'worker_claim_account_deletions()', `worker_list_account_files('${A}')`, 'worker_enqueue_orphans()', `worker_file_is_referenced('appraisals','x')`, 'worker_purge_operation_results()']) {
  await throws(`client cannot call ${fn}`, `select * from ${fn}`, /permission denied/);
}
for (const table of ['storage_cleanup_jobs', 'account_deletion_requests', 'private.operation_results']) {
  await throws(`client cannot read ${table}`, `select * from ${table}`, /permission denied/);
}

// Free text has an upper bound (migration 20261025000700).
const note = (length) => `select save_expense('${JSON.stringify({ id: uuid(), vehicle_id: VB, category: 'other', amount_kurus: 100, spent_on: '2025-01-10', title: 'Uzun not', notes: 'x'.repeat(length) })}','${uuid()}')`;
await throws('a note over 2000 characters is refused', note(2001), /check constraint/);
await lives('a note of 2000 characters is kept', note(2000));
await throws('a megabyte note is refused', note(1_000_000), /check constraint/);

// Reserved columns cannot be set through the save RPCs.
await as(A);
for (const key of ['user_id', 'version', 'last_op_id', 'created_at', 'updated_at']) {
  await throws(`reserved field ${key} is refused`, `select save_vehicle('{"id":"${VA}","${key}":"${key === 'version' ? 9 : B}"}','${uuid()}',1)`, /UNKNOWN_OR_RESERVED_FIELD/);
}
await throws('system columns are refused', `select save_vehicle('{"id":"${VA}","ctid":"(0,1)"}','${uuid()}',1)`, /UNKNOWN_OR_RESERVED_FIELD/);
await throws('a fuel entry cannot move to another vehicle', `select save_fuel_entry('{"id":"${FUEL}","vehicle_id":"${VB}"}','${uuid()}',1)`, /VEHICLE_IMMUTABLE/);
await as(ANON);
await throws('an anonymous user is not an account holder', `select save_vehicle('{"id":"${uuid()}","brand":"X","model":"Y","plate":"Z"}','${uuid()}')`, /ACCOUNT_UNAVAILABLE|row-level/);

// The idempotency log keeps digests and receipts, never record content.
await as(A);
await is('a replay still answers with the produced version', `select (${fuelSave.slice(7)})->>'version'`, 1);
await throws('one operation id cannot carry different input', `select save_fuel_entry('{"id":"${FUEL}","notes":"Farklı"}','${FUEL_OP}',1)`, /OPERATION_ID_REUSED/);
const version = await value(`select version from fuel_entries where id='${FUEL}'`);
await lives('A deletes its fuel entry', `select delete_record('{"table":"fuel_entries","id":"${FUEL}"}','${uuid()}',${version})`);
await as(null);
await is('no log entry keeps the deleted note or station', `select count(*)::integer from private.operation_results where response::text ~ 'gizli not|Örnek istasyon|38\\.4'`, 0);
await is('requests are kept only as SHA-256 digests', `select bool_and(request_digest ~ '^[0-9a-f]{64}$')::text from private.operation_results`, 'true');
await db.query(`insert into private.operation_results(user_id,operation_id,request_digest,response,created_at) values($1,$2,repeat('0',64),'{}',now()-interval '91 days')`, [B, uuid()]);
await as('service');
await is('the worker drops receipts after 90 days', 'select worker_purge_operation_results()', 1);
await is('and runs at most once a day', 'select worker_purge_operation_results()', 0);
await as(null);
await is('recent receipts stay for retries', 'select (count(*)>0)::text from private.operation_results', 'true');

// A deletion request freezes the account, its files included.
await db.query(`insert into storage.objects(bucket_id,name,owner_id) values('vehicle-photos','${A}/${VA}/${uuid()}.jpg','${A}')`);
await as(A);
await lives('A requests deletion', `select request_account_deletion('${uuid()}')`);
await is('a frozen account cannot read its vehicles', 'select count(*)::integer from vehicles', 0);
await is('a frozen account cannot read its files', 'select count(*)::integer from storage.objects', 0);
await throws('a frozen account cannot upload', `insert into storage.objects(bucket_id,name) values('vehicle-photos','${A}/${VA}/${uuid()}.jpg')`, /row-level security/);

// Orphans come back (migration 20261025000500).
await as(null);
const returned = `${B}/${VB}/99999999-9999-4999-8999-999999999999.jpg`;
const leased = `${B}/${VB}/88888888-8888-4888-8888-888888888888.jpg`;
await db.query(`insert into storage.objects(bucket_id,name,owner_id,created_at) values('vehicle-photos',$1,$3,now()-interval '2 days'),('vehicle-photos',$2,$3,now()-interval '2 days')`, [returned, leased, B]);
await db.query(`insert into storage_cleanup_jobs(user_id,bucket,path,reason,done_at) values($1,'vehicle-photos',$2,'orphan',now()-interval '1 day')`, [B, returned]);
await db.query(`insert into storage_cleanup_jobs(user_id,bucket,path,reason,attempts,lease_until) values($1,'vehicle-photos',$2,'orphan',3,now()+interval '5 minutes')`, [B, leased]);
await db.query(`delete from private.worker_state where key='orphans'`);
await as('service');
await is('the orphan scan reopens a finished job', 'select worker_enqueue_orphans()', 1);
await as(null);
await is('the reopened job is due again', 'select (done_at is null and attempts=0 and reason=$$orphan$$)::text from storage_cleanup_jobs where path=$1', 'true', [returned]);
await is('a leased job is left alone', 'select (attempts=3 and lease_until is not null)::text from storage_cleanup_jobs where path=$1', 'true', [leased]);
await as('service');
await is('a second scan on the same day is a no-op', 'select worker_enqueue_orphans()', 0);
await as(B);
await lives('B references the returned photo', `select save_vehicle('{"id":"${VB}","photo_path":"${returned}"}','${uuid()}',1)`);
await as(null);
await is('a referenced orphan retires its job', 'select (done_at is not null)::text from storage_cleanup_jobs where path=$1', 'true', [returned]);

await db.close();
for (const failure of failures) console.error(`FAIL: ${failure}`);
console.log(`${failures.length ? 'FAILED' : 'PASS'}: ${passed} security checks passed, ${failures.length} failed`);
if (failures.length) process.exit(1);
