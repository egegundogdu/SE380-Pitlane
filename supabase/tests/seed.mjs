// Runs the real supabase/seed.sql after all migrations on PostgreSQL-WASM,
// with the Auth columns the seed writes. A full `supabase db reset` remains the
// authoritative check; this catches a broken seed without Docker.
//   node supabase/tests/seed.mjs
//   deno run --unstable-bare-node-builtins --allow-read --allow-env supabase/tests/seed.mjs
import assert from 'node:assert/strict';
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
  create table auth.users(id uuid primary key,email text,is_anonymous boolean default false,
    instance_id uuid,aud text,role text,encrypted_password text,email_confirmed_at timestamptz,
    raw_app_meta_data jsonb,raw_user_meta_data jsonb,created_at timestamptz,updated_at timestamptz,
    confirmation_token text,recovery_token text,email_change_token_new text,email_change text);
  create table auth.identities(id uuid primary key,user_id uuid,provider_id text,identity_data jsonb,
    provider text,last_sign_in_at timestamptz,created_at timestamptz,updated_at timestamptz,
    unique(provider_id,provider));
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
await db.exec(await readFile(path.join(root, 'seed.sql'), 'utf8'));

const count = async (table) => (await db.query(`select count(*)::integer as n from ${table}`)).rows[0].n;
const expected = { vehicles: 1, service_records: 3, fuel_entries: 6, stations: 4, expenses: 6, vehicle_issues: 1 };
for (const [table, n] of Object.entries(expected)) assert.equal(await count(table), n, table);
// The seed's own promise: 61.000 km baseline, 68.450 km today.
assert.equal((await db.query('select km from current_odometer')).rows[0].km, 68450);
// The seed is for a fresh database (`supabase db reset`). Its payloads use
// now(), so a second run is refused as reused operation ids, by design.
console.log(`PASS: seed.sql loads ${JSON.stringify(expected)} and 68.450 km`);
await db.close();
