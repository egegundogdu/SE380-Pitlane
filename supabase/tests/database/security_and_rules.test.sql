begin;
create extension if not exists pgtap with schema extensions;
set local search_path=public,extensions,pg_catalog;
select no_plan();

insert into auth.users(id,email,is_anonymous) values
 ('11111111-1111-4111-8111-111111111111','garaj-a@example.invalid',false),
 ('22222222-2222-4222-8222-222222222222','garaj-b@example.invalid',false);

set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',true);
select lives_ok($q$select setup_vehicle(
 '{"vehicle":{"id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","brand":"BMW","model":"320i","plate":"35 TEST 19","year":2019},"reading":{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","km":80000,"read_on":"2025-01-10"}}',
 '10000000-0000-4000-8000-000000000001')$q$,'setup is atomic and allows unknown maintenance');
select is((select count(*)::integer from service_records),0,'unknown maintenance does not invent a service');
select lives_ok($q$select setup_vehicle(
 '{"vehicle":{"id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","brand":"BMW","model":"320i","plate":"35 TEST 19","year":2019},"reading":{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","km":80000,"read_on":"2025-01-10"}}',
 '10000000-0000-4000-8000-000000000001')$q$,'retry returns original response');
select is((select count(*)::integer from vehicles),1,'retry did not create a second vehicle');

select lives_ok($q$select save_fuel_entry(
 '{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","station":{"id":"dddddddd-dddd-4ddd-8ddd-dddddddddddd","name":"Örnek istasyon"},"filled_at":"2025-01-11T00:30:00+03:00","fuel_type":"petrol","liters":40.125,"unit_price_kurus":5200,"amount_kurus":208650,"odometer_km":80100}',
 '10000000-0000-4000-8000-000000000002')$q$,'station and fuel save together');
select is((select sum(amount_kurus)::bigint from expense_ledger),208650::bigint,'fuel is counted exactly once');
select is((select spent_on::text from expense_ledger),'2025-01-11','Istanbul midnight stays on the correct reporting day');
select is((select km from current_odometer),80100,'current odometer uses all sources');
select is((select visit_count::integer from recent_stations),1,'recent station view has one visit');

select throws_like($q$select save_odometer_reading(
 '{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccd","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","km":90000,"read_on":"2025-01-01"}',
 '10000000-0000-4000-8000-000000000003')$q$,'%ODOMETER_CONFLICT%','earlier reading cannot exceed later km');
select lives_ok($q$select save_odometer_reading(
 '{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccd","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","km":79000,"read_on":"2025-01-01"}',
 '10000000-0000-4000-8000-000000000003')$q$,'historical lower reading is accepted');
select is((select km from current_odometer),80100,'historical reading does not lower current km');

select lives_ok($q$select save_fuel_entry('{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","notes":"Yeni"}','10000000-0000-4000-8000-000000000004',1)$q$,'expected version edits record');
select throws_like($q$select save_fuel_entry('{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","notes":"Eski"}','10000000-0000-4000-8000-000000000005',1)$q$,'%VERSION_CONFLICT%','old version cannot overwrite edit');
select throws_like($q$select save_fuel_entry('{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","notes":"Farklı"}','10000000-0000-4000-8000-000000000004',1)$q$,'%OPERATION_ID_REUSED%','one operation UUID cannot represent different input');

select throws_like($q$select save_service_record(
 '{"id":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","performed_on":"2025-01-12","title":"Bakım","km":80200,"parts":[{"label":"Filtre","cost_kurus":-1}]}',
 '10000000-0000-4000-8000-000000000006')$q$,'%check constraint%','invalid part aborts the service transaction');
select is((select count(*)::integer from service_records),0,'failed part left no parent service');
select lives_ok($q$select save_service_record(
 '{"id":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","performed_on":"2025-01-12","title":"Bakım","km":80200,"total_cost_kurus":100000,"parts":[{"label":"Filtre","cost_kurus":25000}]}',
 '10000000-0000-4000-8000-000000000006')$q$,'valid service and parts save together after failed operation');
select is((select sum(amount_kurus)::bigint from expense_ledger),308650::bigint,'part cost is not added on top of invoice total');
select throws_like($q$insert into expenses(id,vehicle_id,category,amount_kurus,spent_on,title,last_op_id) values(gen_random_uuid(),'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','fuel',100,'2025-01-11','Kopya',gen_random_uuid())$q$,'%check constraint%','manual ledger cannot duplicate fuel category');
select throws_like($q$update vehicles set user_id='22222222-2222-4222-8222-222222222222' where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$q$,'%OWNERSHIP%','owner cannot be changed');

select throws_like($q$select save_appraisal_report('{"id":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","report_date":"2025-01-12","file_path":"11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee.pdf","mime_type":"application/pdf"}',gen_random_uuid())$q$,'%FILE_NOT_FOUND%','missing Storage object cannot become an appraisal record');
select lives_ok($q$insert into storage.objects(bucket_id,name,owner_id) values('appraisals','11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee.pdf','11111111-1111-4111-8111-111111111111')$q$,'own private folder upload policy accepts a valid path');

select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',true);
select is((select count(*)::integer from vehicles),0,'B cannot read A vehicles');
select is((select count(*)::integer from expense_ledger),0,'security invoker ledger respects RLS');
select is((select count(*)::integer from storage.objects),0,'B cannot read A files');
select throws_like($q$select save_expense('{"id":"ffffffff-ffff-4fff-8fff-ffffffffffff","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","category":"other","amount_kurus":100,"spent_on":"2025-01-10","title":"Başkasının aracı"}',gen_random_uuid())$q$,'%foreign key%','B cannot attach its expense to A vehicle');
select lives_ok($q$select save_vehicle('{"id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab","brand":"Test","model":"B","plate":"06 TEST 2"}',gen_random_uuid())$q$,'B creates its own vehicle');
select throws_like(format($q$select save_expense(%L::jsonb,gen_random_uuid())$q$,jsonb_build_object('id',gen_random_uuid(),'vehicle_id','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab','category','other','amount_kurus',100,'spent_on','2025-01-10','title','Uzun not','notes',repeat('x',2001))),'%check constraint%','free-text notes have an upper bound');
select throws_like($q$select save_fuel_entry('{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbc","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab","station_id":"dddddddd-dddd-4ddd-8ddd-dddddddddddd","filled_at":"2025-01-10T12:00:00+03:00","fuel_type":"petrol","liters":10,"amount_kurus":50000}',gen_random_uuid())$q$,'%foreign key%','B cannot reference A station');
select throws_like($q$insert into service_parts(id,service_record_id,label,last_op_id) values(gen_random_uuid(),'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Başkasının bakımı',gen_random_uuid())$q$,'%foreign key%','cross-owner parent part link is rejected');
select throws_like($q$insert into storage.objects(bucket_id,name) values('appraisals','11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/ffffffff-ffff-4fff-8fff-ffffffffffff.pdf')$q$,'%row-level security%','B cannot upload into A folder');
select throws_like($q$select * from storage_cleanup_jobs$q$,'%permission denied%','client cannot inspect worker jobs');
select throws_like($q$select * from worker_claim_cleanup_jobs()$q$,'%permission denied%','client cannot invoke cleanup worker RPC');
select throws_like($q$select worker_purge_operation_results()$q$,'%permission denied%','client cannot purge the idempotency log');

select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',true);
select lives_ok($q$select save_appraisal_report('{"id":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","vehicle_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","report_date":"2025-01-12","file_path":"11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee.pdf","mime_type":"application/pdf"}',gen_random_uuid())$q$,'appraisal record can reference the uploaded file');
select lives_ok($q$select delete_record('{"table":"appraisal_reports","id":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee"}','10000000-0000-4000-8000-000000000007',1)$q$,'report deletion enqueues cleanup via definer trigger');
select lives_ok($q$select request_account_deletion('10000000-0000-4000-8000-000000000008')$q$,'account deletion request accepted');
select throws_like($q$select save_vehicle('{"id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","color":"Mavi"}',gen_random_uuid(),1)$q$,'%ACCOUNT_UNAVAILABLE%','request freezes further writes');
select throws_like($q$insert into storage.objects(bucket_id,name) values('vehicle-photos','11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/ffffffff-ffff-4fff-8fff-ffffffffffff.jpg')$q$,'%row-level security%','request freezes uploads');

reset role;
select is((select count(*)::integer from private.operation_results where response::text ~ 'Örnek istasyon|Bakım|Filtre'),0,'the idempotency log keeps receipts, not record content');
select is((select bool_and(request_digest ~ '^[0-9a-f]{64}$') from private.operation_results),true,'requests are kept only as digests');
select is((select count(*)::integer from storage_cleanup_jobs),1,'one durable cleanup job exists');
select is((select count(*)::integer from account_deletion_requests),1,'one durable account request exists');
set local role service_role;
select is((select count(*)::integer from worker_claim_cleanup_jobs()),1,'worker can lease durable jobs');
select is((select count(*)::integer from worker_claim_cleanup_jobs()),0,'lease prevents simultaneous worker claims');
select is((select count(*)::integer from worker_claim_account_deletions()),1,'worker can lease account deletion');
reset role;

-- A path once cleaned as an orphan is uploaded again by a retried queue entry
-- and abandoned a second time: the scan must reopen the finished job.
insert into storage.objects(bucket_id,name,owner_id,created_at) values('vehicle-photos','11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/99999999-9999-4999-8999-999999999999.jpg','11111111-1111-4111-8111-111111111111',now()-interval '2 days');
insert into storage_cleanup_jobs(user_id,bucket,path,reason,done_at) values('11111111-1111-4111-8111-111111111111','vehicle-photos','11111111-1111-4111-8111-111111111111/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/99999999-9999-4999-8999-999999999999.jpg','orphan',now()-interval '1 day');
delete from private.worker_state where key='orphans';
set local role service_role;
select is((select worker_enqueue_orphans()),1,'orphan scan reopens the finished job of a returned path');
reset role;
select is((select (done_at is null and attempts=0 and reason='orphan')::text from storage_cleanup_jobs where path like '%/99999999-9999-4999-8999-999999999999.jpg'),'true','reopened job is due for the worker again');

select * from finish();
rollback;
