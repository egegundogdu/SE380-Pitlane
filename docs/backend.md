# Garaj backend

Bu klasör çalıştırılabilir Supabase migrationları, JSON RPC'leri, Storage kurallarını,
kalıcı temizlik işçisini ve testleri içerir. Gerçek Supabase projesine bağlanılmadı;
hiçbir bulut verisi oluşturulmadı. PostgreSQL 17 veya üzeri hedeflenir.

## Yerel kurulum ve doğrulama

Docker ve Supabase CLI kurulu bir ortamda, proje kökünde:

```powershell
supabase start
supabase db reset
supabase test db
```

`supabase/tests/database/security_and_rules.test.sql` pgTAP testleri transaction
içinde sahte hesaplar oluşturur ve sonunda rollback yapar. `db reset` ayrıca
`supabase/seed.sql` örneğini yükler: `demo@garaj.test` hesabında 2019 BMW 320i,
bakım/yakıt/masraf geçmişi ve bir açık sorun. Kayıtlar uygulamanın RPC'leriyle,
sıfırlama gününe göre tarihlenerek yazılır; seed yalnızca yerel yığın içindir,
bulut projesine uygulanmaz. Docker olmadan `supabase/tests/seed.mjs` aynı dosyayı
PGlite üzerinde küçük Auth karşılıklarıyla yükler ve kayıt sayılarını doğrular (komutlar
aşağıda). Bu hesap e-posta koduyla açılır. Varsayılan yerel e-posta
Inbox adresi `http://localhost:54324` olur. Üretimde e-posta şablonunda
`{{ .Token }}` ile altı haneli kod gönderilmeli; ilk dış kullanıcıdan önce özel SMTP
kurulmalıdır. Anonim giriş kapalıdır. E-posta koduyla girişin ardından normal
Supabase erişim JWT'si RPC/Data API çağrılarında kullanılır.

İki gerçek bağlantıyla yarış testi (yalnızca atılabilir test veritabanında):

```powershell
# psycopg[binary] kurulu Python ortamında:
$env:DATABASE_URL = 'postgresql://postgres:postgres@127.0.0.1:54322/postgres'
python supabase/tests/concurrency.py
```

Hafif PostgreSQL-WASM kontrolü:

```powershell
# @electric-sql/pglite paketinin dist/index.js yolunu belirtin:
$env:PGLITE_MODULE = 'C:\test-dependencies\pglite\dist\index.js'
node --wasm-num-compilation-tasks=1 --max-old-space-size=256 supabase/tests/smoke.mjs
node --wasm-num-compilation-tasks=1 --max-old-space-size=256 supabase/tests/security.mjs
node --wasm-num-compilation-tasks=1 --max-old-space-size=256 supabase/tests/seed.mjs
```

Node yoksa `supabase/.temp/` altındaki Deno ve PGlite ile (paket `fs/promises` gibi
öneksiz Node modülleri kullandığı için bayrak gerekir):

```powershell
$env:DENO_DIR = 'supabase\.temp\deno-cache'
.\supabase\.temp\deno\deno.exe run --cached-only --unstable-bare-node-builtins --allow-read --allow-env supabase/tests/smoke.mjs
.\supabase\.temp\deno\deno.exe run --cached-only --unstable-bare-node-builtins --allow-read --allow-env supabase/tests/security.mjs
.\supabase\.temp\deno\deno.exe run --cached-only --unstable-bare-node-builtins --allow-read --allow-env supabase/tests/seed.mjs
# İşçinin yetkilendirme sınırı (işçiyi alt süreç olarak başlatır):
.\supabase\.temp\deno\deno.exe run --cached-only --unstable-bare-node-builtins --allow-read --allow-env --allow-run --allow-net=127.0.0.1 supabase/tests/worker_auth.mjs
```

Bu testler Supabase'in Auth/Storage şemalarını küçük yerel karşılıklarla kurar;
gerçek GoTrue, Storage HTTP, iki bağlantı veya pg_cron doğrulaması yerine geçmez.
`security.mjs` hesaplar arası erişimi, korunan alanları, silme kilidini, işçiye özel
RPC'leri, yetim dosyanın yeniden kuyruğa girmesini ve işlem kaydının içerik
saklamadığını sınar.

## JSON API sözleşmesi

Bütün UUID'ler (kayıt, işlem, gerekiyorsa parça ve istasyon) istemcide üretilir.
Para alanları tam sayı **kuruş**, `liters` kesin `numeric(12,3)` değeridir. Dart tarafı
litreyi binlik litre birimiyle tutar. Bilinmeyen payload alanları reddedilir.

Standart kaydetme RPC parametreleri:

```json
{
  "p_payload": {"id": "client-generated-uuid", "other_field": "value"},
  "p_operation_id": "operation-uuid-preserved-on-retry",
  "p_expected_version": null
}
```

Yeni kayıtta `p_expected_version=null`; düzenlemede okunan `version` gönderilir.
Düzenleme **patch** niteliğindedir: gönderilmeyen alan korunur, JSON `null` alanı
boşaltır. `user_id`, `version`, `last_op_id`, `created_at`, `updated_at` payload'a
konulmaz; sunucu bunları yönetir. Yanıt doğrudan kaydın snake_case JSON'udur,
bu metadata alanlarını da içerir.

| RPC | Payload |
| --- | --- |
| `save_vehicle` | `vehicles` alanları; create için id, brand, model, plate gerekir |
| `save_odometer_reading` | id, vehicle_id, km, read_on (`YYYY-MM-DD`), note?; source varsayılan manual |
| `save_station` | id, name, brand?, address?, district?, city?, tax_no?, lat?, lng? |
| `save_fuel_entry` | id, vehicle_id, filled_at (ISO timestamp), fuel_type, liters, amount_kurus; station_id?, station?, unit_price_kurus?, odometer_km?, is_full_tank?, product_name?, notes? |
| `save_service_record` | id, vehicle_id, performed_on, title; type?, km?, total_cost_kurus?, workshop?, resets_interval?, notes?, parts? |
| `save_expense` | id, vehicle_id, category, amount_kurus, spent_on, title, notes? |
| `save_issue` | id, vehicle_id, title; severity?, resolved_at? |
| `save_appraisal_report` | id, vehicle_id, report_date, file_path, mime_type; km?, company?, notes? |

`save_fuel_entry.station` yeni şube için `{id,name,...}` olabilir; istasyon ve yakıt
aynı transaction'da oluşur. Mevcut şube bilgisi bu RPC'den değiştirilmez; düzenlemek
için `save_station` kullanılır. İstasyon koordinatları yalnızca kullanıcı onayladıktan
sonra gönderilir; VKN'ye veya mesafeye göre otomatik birleştirme yoktur.

`save_service_record.parts` gönderilirse önceki parçaların **tamamını değiştirir**;
her öğe `{id?,label,cost_kurus?}` şeklindedir. Gönderilmezse parça listesi korunur.
Yanıt servis JSON'u ve `parts:[...]` dizisidir. Fatura toplamı `total_cost_kurus`
otoritesidir; parça tutarları deftere ikinci kez eklenmez. `resets_interval` create
varsayılanı false'tur; periyodik bakım formu kullanıcının seçimini açıkça göndermelidir.

`setup_vehicle` aynı standart parametreleri, yalnızca create işlemi için alır:

```json
{
  "vehicle": {"id":"...","brand":"BMW","model":"320i","plate":"35 TEST 19"},
  "reading": {"id":"...","km":80000,"read_on":"2026-10-23"},
  "service": {"id":"...","performed_on":"2026-01-10","km":70000,"title":"Periyodik bakım"}
}
```

Son bakım bilinmiyorsa `service` anahtarını atlayın veya null gönderin. Yanıt
`{vehicle:row,reading:row,service:row|null}` olur. `setup_vehicle` create-only'dir.

Silme RPC'si `delete_record(p_payload:{table,id}, p_operation_id,
p_expected_version)` şeklindedir. Var olan kayıt için sürüm gerekir; bulunmayan
kayıtta `{id,deleted:true}` döner. Tablo adı izin listesinden doğrulanır. Araç silme
alt kayıtları cascade ile temizler. İstasyon silme yakıt kaydını korur, station_id'yi
null yapar ve yakıt sürümünü artırır.

Hesap silme: `request_account_deletion(p_operation_id:uuid)` →
`{id,status,requested_at}`. Kabulden sonra istemci yerel verisini temizleyip çıkış
yapar. Aynı talep güvenle tekrar çağrılabilir; kullanıcı kimliği JWT'den alınır.

Enum değerleri:

- Yakıt: `petrol`, `diesel`, `lpg`, `other`; vehicle.fuel_types ek olarak
  `electric`, `hybrid` alır.
- Bakım: `periodic`, `oil`, `inspection`, `repair`, `tires`, `battery`, `brakes`, `other`.
- Manuel masraf: `insurance`, `tax_fees`, `parking_toll`, `wash`, `fines`, `other`.
- Motor beyanı: `unknown`, `normal`, `needs_check`; sorun önem: `info`, `warning`, `critical`.

## Okuma arayüzleri ve tutarlılık

Kayıt tabloları Data API'den hesaba göre okunur. Ek view'lar:

- `odometer_log`: source_id, source_type (`manual/fuel/service`), user_id,
  vehicle_id, km, read_on.
- `current_odometer`: araç başına son günün en yüksek km'si ve okuma kaynağı.
- `expense_ledger`: source_id, source_type (`expense/fuel/service`), user_id,
  vehicle_id, category, amount_kurus, spent_on, title.
- `recent_stations`: araç başına son beş farklı şube; station_id, name, brand,
  address, lat, lng, last_visit, visit_count, last_unit_price_kurus, station_rank.

View'ların tamamı `security_invoker=true` kullanır. Timestamp'ten rapor gününe
dönüşüm Europe/Istanbul ile yapılır. Haftalık/aylık/yıllık toplamlar Dart'ta defterden
hesaplanır; paginated okuma yapan istemci tüm sayfaları almalıdır (API max_rows=1000).
Güncel km ayrı saklanmaz, böylece düzeltme/silme sonrası eski değer kalmaz.

RLS bütün kullanıcı tablolarını ve özel Storage bucket'larını sınırlar; sahiplik
zinciri `(parent_id,user_id)` bileşik FK'leriyle doğrulanır. Hesabı silinmiş veya
silme talebi olan JWT'ler yeni veri göremez/yazamaz. Sunucu içi iş tablolarında
istemci erişimi yoktur. SECURITY DEFINER yardımcılarının search_path'i sabittir ve
PUBLIC/anon execute yetkisi kaldırılmıştır. İstemcinin yazma sözleşmesi RPC'dir;
işlem sonucu kaydı oluşturmak için ham tablo yazımı kullanılmaz.

Bir işlemin sonucu private.operation_results içinde transaction ile birlikte
saklanır. Aynı işlem kimliği/aynı payload özgün sonucu döndürür; farklı payload
aynı kimliği kullanırsa reddedilir. Kayıt içerik tutmaz (migration
20261025000600): isteğin yalnızca SHA-256 özeti ve yanıtın kimlik/sürüm makbuzu
saklanır. Tekrar gönderime bu makbuz döner; ilk çağrı tam yanıtı alır. Not, plaka ve
istasyon konumu kullanıcı kaydı sildiğinde sunucuda kalmaz. Temizlik işçisi 90 günden
eski makbuzları günde bir kez siler (`worker_purge_operation_results`); bundan uzun
bekleyen bir tekrar yeni işlem sayılır. Bu yüzden istemci 80 günden uzun bekleyen bir
işlemi kendiliğinden göndermez (`DomainRules.maxQueuedAge`): kenara alır, kullanıcı
"Yine de gönder" derse yeni işlem kimliği ve sunucudaki güncel sürümle gönderir ya da
kaldırır. Aradaki 10 gün, makbuz silinmeden önce bu kuralın devreye girmesini sağlar.
Böylece bir create, kayıt başka cihazdan silindikten sonra kendiliğinden yeniden
oluşturulamaz. Tekrarlanan özgün
yanıt eski bir version içerebilir; istemci sunucu durumunu tekrar tazelemeli ve
önbellekte daha yüksek sürümü daha düşük sürümle değiştirmemelidir.

Serbest metinlerin üst sınırı vardır (migration 20261025000700): notlar 2000, adres ve
kısa notlar 500, servis/şirket/marka 250, renk ve motor 100, vergi no 20 karakter.
Kısıtlar NOT VALID eklenir; eski satırlar olduğu gibi kalır, her yeni yazım denetlenir.

Kilometreyi etkileyen yazımlar aynı vehicles satırını kilitler. Geçmiş okumalar yeni
okumadan büyük, sonraki okumalar yeni okumadan küçük olamaz; aynı gün birden fazla
okumaya izin verilir. Tarihler gelecekte olamaz; tarihli bakımda km bilinmiyorsa null
kalır. Aracın kimliği düzenleme sırasında değiştirilemez.

İstemcinin ayrıştıracağı hata mesajları: `VERSION_CONFLICT` / `RECORD_DELETED`
(SQLSTATE 40001), `ODOMETER_CONFLICT` / `FUTURE_DATE` (23514),
`ACCOUNT_UNAVAILABLE` (42501), `OPERATION_ID_REUSED` (22023).
`FILE_NOT_FOUND` (23514) dosyanın yüklenmediğini veya orphan temizliğiyle silindiğini
belirtir; istemci özel yerel kopyayı yeniden yüklemelidir. `FILE_CLEANUP_IN_PROGRESS`
(40001) aktif dosya temizliği bitene kadar aynı işlemin bekletilmesini gerektirir.
`FILE_RETIRED` (23514) daha önce kullanıcı tarafından silinmiş/değiştirilmiş bir
dosya yolunun yeniden kullanılmasını engeller; yeni dosya için yeni UUID yolu gerekir.
ODOMETER_CONFLICT detail alanı çatışan source_id/source_type/km/read_on JSON'udur.
VERSION_CONFLICT detail güncel kayıt JSON'udur. RLS/FK hataları sahiplik ihlalini
belirtir; kullanıcıya başka hesaba ait tanımlayıcılar gösterilmemelidir.

## Dosyalar ve kalıcı temizlik

Bucket'lar private: `appraisals` (PDF/JPEG/PNG, 20 MiB), `vehicle-photos`
(JPEG/PNG/WebP, 10 MiB). Ekspertiz arayüzden çıkarıldı; `appraisals` bucket'ı, tablo,
RPC ve istemcinin veri/senkron desteği ileride kullanılmak üzere korundu. İstemci yükleme yolu `{uid}/{vehicle_id}/{uuid}.ext`;
değiştirmede yeni UUID yolu kullanılır, overwrite politikası yoktur. Yükleme önce,
SQL kayıt sonra yapılır; görüntüleme kısa süreli signed URL ile gerçekleştirilir.

Satırın silinmesi/değişmesi aynı SQL transaction'ında storage_cleanup_jobs kaydı
oluşturur. İşçi API ile fiziksel dosyayı siler, başarısız işlerde artan sürelerle
yeniden dener; beş dakikalık lease eşzamanlı işçileri sınırlar. Satıra hiç
bağlanmamış, 24 saatten eski dosyalar günlük taramayla kuyruğa girer. Aynı yol
daha önce temizlenmiş olsa da (örneğin kuyruktaki bir yükleme silinen dosyayı yeniden
oluşturup yine sahipsiz kaldıysa) tarama tamamlanmış işi yeniden açar
(`20261025000500_orphan_requeue.sql`); bekleyen ya da kiralanmış işlere dokunmaz. Yeni dosya
referansı oluşturulurken Storage kaydı kontrol edilir. Sahipsiz dosya işi henüz
başlamadıysa kayıt aynı transaction'da o işi iptal eder; aktif lease varsa kayıt
bekletilir. İşçi de silmeden önce dosyanın güncel referansını yeniden kontrol eder.
İş tabloları
auth.users'a cascade FK taşımaz; hesap silinince de işin sonucu kaybolmaz.

Hesap talebi, hesaba ait devam eden yazımların bitmesini bekleyen exclusive kilit
alır; sonraki veritabanı yazımları ve Storage yüklemeleri kapanır. İşçi bütün
dosyaları Storage API ile siler, sonra Auth admin API ile kullanıcıyı siler.
Kısmi başarısızlık veya telefondan uygulamanın kaldırılması işi durdurmaz.

Bulut projesi sağlandıktan sonra:

1. Migrationları geliştirme projesine uygulayın ve gerçek pgTAP testlerini çalıştırın.
2. En az 32 karakter rastgele `GARAJ_CLEANUP_SECRET` değerini Supabase Edge
   Function secrets alanına ekleyin; gerçek değeri Git'e veya mobil uygulamaya koymayın.
3. `supabase functions deploy cleanup-worker` ile işçiyi yayınlayın. SUPABASE_URL ve
   SUPABASE_SERVICE_ROLE_KEY yalnızca Edge çalışma ortamında kalır.
4. Vault'ta `garaj_cleanup_url` ve aynı `garaj_cleanup_secret` sırlarını oluşturun.
5. `supabase/optional/enable_cleanup_schedule.sql` dosyasını uygulayın. Bu işlem
   pg_cron/pg_net'i kurar; her 10 dakikada işçiyi ve hesap talebinde anlık tetiklemeyi açar.

Scheduler ayrı tutulduğu için sırlar sağlanmadan temel migrationlar çalışabilir.
Scheduler kurulmadan silme talepleri kalıcı biçimde bekler; üretim kabulünde bu
adım zorunludur. İşçi yalnız POST ve `x-cleanup-secret` kabul eder; istemci JWT'si
ve anon key işçiyi çalıştıramaz. HTTP yanıtı/loglar yalnız işlem sayılarını içerir.
Operasyonda done_at boş ve yüksek attempts olan işleri ve bekleyen hesap taleplerini
izleyin. Signed URL'leri uzun ömürlü veya public URL yapmayın.

## Bu ortamda doğrulananlar

- Yedi migration PostgreSQL-WASM (PGlite 0.5.11, Deno 2.2.12) üzerinde uygulanıp
  yürütüldü (25 Ekim 2026).
- Setup, yakıt/istasyon, bakım/parça, rollback, masraf tek sayım, sahiplik/FK,
  kilometre, Europe/Istanbul günü, sürüm çakışması, gecikmiş işlem tekrarı,
  istasyon silme, dosya işi/lease ve hesap yazma kilidi smoke testleri geçti.
- `security.mjs` 54 kontrolün hepsini geçti; pgTAP senaryolarının PGlite karşılıkları,
  yetim dosyanın yeniden açılması, işlem kaydı gizliliği ve serbest metin sınırları dahil.
- `seed.mjs` geçti: `seed.sql` hatasız yüklenir; 1 araç, 3 bakım, 6 yakıt, 4 istasyon,
  6 masraf, 1 açık sorun ve son okuma 68.450 km (25 Ekim 2026). Dış denetimin bulduğu
  fazladan parantezler (42601 sözdizimi hatası) düzeltildi; bu test hatanın geri
  gelmesini yakalar.
- Edge Function `deno check` geçti; dependency lock dosyası kaydedildi.
- `deno lint`, `deno fmt --check` ve localhost HTTP yetkilendirme testi
  (`supabase/tests/worker_auth.mjs`) geçti: GET, eksik/yanlış secret ve kullanıcı
  JWT'si reddedildi; backend'e bağlanılmadı. Çevrimdışı tip kontrolü için
  `deno test --no-run --cached-only` kullanıldı (`deno check` bu sürümde
  `--cached-only` almıyor).
- Docker/Supabase CLI ve gerçek proje olmadığı için gerçek pgTAP, iki bağlantılı
  concurrency, GoTrue e-posta, Storage API silme, pg_cron ve bulut işçisi henüz
  yürütülmedi. Test kodları hazır; bunlar proje bağlandığında yayın öncesi zorunludur.
