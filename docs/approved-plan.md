# Garaj — Araç Takip Uygulaması (Flutter + Supabase) Planı

> **Kapsam değişikliği (2 Aralık 2026).** Sunumu sadeleştirmek için şu kısımlar
> uygulamadan çıkarıldı: fiş tarama ve cihazda OCR (yakıt kaydı elle girilir), Google
> Haritalar ve konumdan istasyon seçimi (istasyon düz metin; aracın son 5 istasyonu
> öneri olarak çıkar), ekspertiz raporu arayüzü (veri ve senkron desteği korundu),
> golden ve cihaz testleri, betikler ve CI. Aşağıdaki plan onaylandığı hâliyle tarihsel
> kayıt olarak duruyor; güncel durum `docs/DEVAM.md` ve `README.md` içindedir.

## Bağlam
Kullanıcı aracının yakıt, bakım ve masraflarını tek yerde takip edeceği bir mobil uygulama istiyor. 5 ekranlık bir taslak paylaştı (koyu tema, neon yeşil, cam kartlar) ve tasarımı serbest bıraktı. İstenen özellikler:
1. **Fiş tarama:** yakıt fişinin fotoğrafından yakıt türünü, tarihi, tutarı ve litreyi çıkarıp kaydetmek.
2. **Özet (ilk ekran):** sonraki bakıma kalan km, güncel km, son ve sonraki bakım tarihi. Altında uyarılar ve eksikler, en altta son 5 farklı istasyon haritada.
3. **Bakım geçmişi:** her kaydın km'si, tarihi ve değişen parçaları.
4. **Masraflar:** kategori yüzdeleri, haftalık/aylık/yıllık donut grafik, detaylı rapor butonu.
5. **Aracım:** marka/model, motor, plaka, km, yakıt seviyesi, motor durumu. Servis hatırlatıcısı açılıp kapatılabilir. En altta ekspertiz raporu.

Plan iki incelemeden geçti ve her ikisinin notları bu sürüme işlendi. Son tercihler: e-posta koduyla giriş, yerel fiş arşivi ve önce ana özellikleri tamamlayan bir ilk sürüm.

İlk geliştirme hedefi uçtan uca küçük bir dilim: giriş → araç ekleme → elle yakıt kaydı → kaydın masraf toplamında görünmesi. Bu dilim hesap, yerel taslak, Supabase ve raporlama bağlantısını birlikte doğrular. Fiş okuma sonra aynı kayıt akışına eklenir.

**Kararlar**
- Flutter (iOS + Android) ve Supabase (Postgres, Auth, Storage, Edge Functions).
- Giriş, e-postaya gelen 6 haneli kodla yapılır. Anonim giriş yok.
- Fiş okuma cihazda: paketlenmiş ML Kit OCR ve kural tabanlı ayrıştırıcı.
  - Fiş fotoğrafı, ham OCR çıktısı ve düzeltmeler yalnızca telefonda kalır ve telefon yedeğine dahil edilmez.
  - Buluta yalnızca kullanıcının onayladığı kayıt alanları gider.
- Araç verisi kullanıcı beyanına dayanır ve kural motoruyla işlenir. OBD-II sonraki sürümlerde.
- İlk sürüm yalnızca Türkçe (metinler baştan ARB dosyalarında), yalnızca koyu tema, çoklu araç destekli.

**Ortam**
- Makine Windows 11. Git, VS Code, JDK 21 ve Chrome kurulu; Flutter ve Android SDK yok, F0'da kurulacak.
- Flutter Windows'ta iOS derleyemiyor. Bu yüzden:
  - Günlük geliştirme Android'de yapılacak.
  - iOS derlemesi en baştan Codemagic CI'da çalışacak.
  - Gerçek iPhone'da kamera ve OCR testi F3'te TestFlight ile yapılacak.
- Proje kalıcı bir klasörde oluşturulacak; şu anki oturum klasörü geçici.

## İkinci incelemeye göre eklenenler
| Not | Plandaki karşılığı |
|---|---|
| Telefon yedeği | Yerel veri (fiş arşivi, OCR, önbellek, taslaklar) Android ve iOS yedeğinin dışında tutuluyor. Oturum anahtarı cihaza bağlı güvenli depoda. Kullanıcıya verilen ifade: "Garaj fiş fotoğrafını sunucusuna yüklemez." |
| Sunucu tarafı silme | Dosya ve hesap silme işleri sunucudaki kalıcı iş tablolarında tutuluyor; zamanlanmış bir işçi bunları tekrar tekrar deniyor. Sahipsiz kalan dosyalar ayrıca taranıyor. Hesap silme talebinden sonra yazma ve yükleme kapanıyor |
| Eşzamanlılık | Km'yi etkileyen yazımlar araç satırı kilitlenerek sıraya giriyor. Her kayıtta sürüm ve son işlem kimliği tutuluyor, böylece eski bir istek yeni bir düzenlemeyi ezemiyor |
| Bilinmeyen son bakım | Kurulumda "Bilmiyorum" seçeneği var ve sahte kayıt oluşturulmuyor. Gösterge "Bakım bilgisi gerekli" yazıyor |
| Yakıt seviyesi | Tamamen manuel. Hiçbir kayıt, LPG tam depo kaydı dahil, seviyeyi otomatik değiştirmiyor |
| Çevrimdışı görüntüleme | Yerel veritabanında kayıt önbelleği var. Ekranlar çevrimdışı da açılıyor ve son eşitleme zamanını gösteriyor |
| OCR ölçütleri | Ölçütlerin paydaları tanımlandı. 20 fiş başlangıç kontrolü; %2 iddiası için en az 150 yüksek güvenli alan gerekiyor |
| SMTP ve iPhone | Özel SMTP ilk dış test kullanıcısından önce kuruluyor. Gerçek iPhone'da kamera/OCR testi F3'te |
| İlk hedef | F1, giriş → araç → elle yakıt kaydı → masraf toplamı diliminden oluşuyor |

## Mimari
```
Flutter app — Riverpod 3 (durum) · go_router (4 sekme + modal akışlar)
  presentation   ekranlar + neon tasarım sistemi
  application    provider'lar; veriyi iş kurallarıyla birleştirir
  domain         freezed modeller + saf Dart iş kuralları (birim testli)
  data/remote    Supabase repo'ları ve RPC çağrıları
  data/local     drift (SQLite); kullanıcı başına ayrı dosya, telefon yedeğine kapalı:
                 fiş arşivi · taslaklar ve bekleyen işlemler · çevrimdışı kayıt önbelleği
        │  HTTPS — RLS + bileşik FK sahiplik zinciri
Supabase — Auth (e-posta kodu) · Postgres (tablolar, view, RPC, trigger, iş tabloları)
         · Storage (ekspertiz, araç fotoğrafı) · Edge Function (temizlik işçisi, pg_cron ile)
```
- **İşlem kimliği ve sürüm:**
  - Her kaydın UUID'si cihazda üretilir. Her kaydetme denemesi bir işlem kimliği taşır ve tekrarlarda aynı kimlik kullanılır.
  - Güncellemeler, okunduğu andaki `version` değerini de gönderir.
  - Sunucu, sürümü eşleşmeyen isteği çakışma olarak reddeder. Aynı işlem kimliğinin tekrarını ise başarılı sayar.
  - Böylece ağ tekrarı kopya kayıt üretmez, eski bir istek de yeni bir düzenlemeyi ezemez.
- **Tek işlem:** birden fazla tabloya yazan kayıtlar tek bir RPC ile, yani tek transaction'da kaydedilir.
- **Taslaklar ve otomatik tekrar:**
  - Formlar yazılırken yerelde taslak olarak saklanır.
  - Gönderim başarısız olursa kayıt "Gönderilmeyi bekliyor" listesine girer.
  - Bağlantı geri geldiğinde ve uygulama her açıldığında aynı işlem kimliğiyle tekrar gönderilir.
  - Sürüm çakışması çıkarsa karar kullanıcıya bırakılır.
- **Çevrimdışı görüntüleme:**
  - Aktif aracın kayıtları tamamen yerel önbellekte tutulur; kişisel kullanımda veri hacmi küçük. Diğer araçlar görüntülendikçe önbelleğe girer.
  - Ekranlar önce önbellekten açılır, bağlantı varsa tazelenir. Çevrimdışıyken "Son eşitleme 14:32" bandı görünür.
  - Bekleyen kayıtlar raporlara karıştırılmaz, ayrı listede durur.
- **Hesap izolasyonu:**
  - Yerel veritabanı ve fiş klasörü her kullanıcıya ayrıdır.
  - Çıkışta kapanır ve başka bir hesapta görünmez.
  - Hesap silme talebinde yerel veri hemen silinir.
- **Telefon yedeği:**
  - Android'de `allowBackup="false"` ve `dataExtractionRules` ile uygulama verisi hem bulut yedeğinin hem cihazdan cihaza aktarımın dışında tutulur.
  - iOS'ta yerel veri dizini `isExcludedFromBackup` ile işaretlenir.
  - Oturum anahtarı flutter_secure_storage'da cihaza bağlı (ThisDeviceOnly) olarak saklanır.
- **Genişleme noktaları:** `ReceiptExtractor` (gerekirse ileride başka bir çıkarıcı eklenir) ve `TelemetrySource` (şimdi beyan, sonra OBD-II).

## Paketler
Sürümler F0'da sabitlenir: Flutter sürümü FVM ile (`.fvmrc`), paket sürümleri commit'lenen `pubspec.lock` ile.

| Amaç | Paket |
|---|---|
| Durum, yönlendirme, modeller | flutter_riverpod + riverpod_generator, go_router, freezed + json_serializable, uuid |
| Backend + oturum | supabase_flutter, flutter_secure_storage (oturum için özel LocalStorage), connectivity_plus (otomatik tekrar) |
| Yerel veri | drift + drift_flutter, path_provider, crypto (fiş parmak izi için) |
| Fiş görüntüsü + OCR | image_picker + image_cropper (ana yol), cunning_document_scanner (cihazda varsa ek kolaylık), google_mlkit_text_recognition (paketlenmiş Latin modeli) |
| Konum + harita | geolocator, geocoding (cihazın kendi geocoder'ı), google_maps_flutter, url_launcher |
| Grafik | Gauge ve donut için kendi CustomPainter'larımız, bar grafik için fl_chart |
| Bildirim | flutter_local_notifications, timezone, flutter_timezone |
| Dosyalar | file_picker, pdfx, share_plus (yalnızca kullanıcının başlattığı paylaşım) |
| Arayüz + dil | flutter_animate, intl + flutter_localizations (ARB), shared_preferences |
| Test + CI | flutter_test, mocktail, golden ve erişilebilirlik testleri, integration_test, pgTAP, Codemagic |

## Veri modeli (`supabase/migrations/`)
Her tabloda şu alanlar var:
- `id` (uuid, cihazda üretilir)
- `user_id` (varsayılan `auth.uid()`)
- `version` (her güncellemede 1 artar)
- `last_op_id`
- `created_at` / `updated_at`

RLS tüm işlemlerde `user_id = auth.uid()` koşulunu arar; update'te hem `using` hem `with check` uygulanır. Hesap silme talebi bekleyen kullanıcı için insert ve update politikaları kapanır.

**Sahiplik zinciri:** ebeveyn tablolarda `unique (id, user_id)` tanımlanır, çocuk tablolar bileşik foreign key kullanır. Örnekler:
- `(vehicle_id, user_id) → vehicles(id, user_id) on delete cascade`
- `(service_record_id, user_id) → service_records(id, user_id) on delete cascade`
- `(station_id, user_id) → stations(id, user_id) on delete set null (station_id)`

Böylece kimse kendi `user_id`'siyle başka bir hesabın aracına, bakımına ya da istasyonuna bağlı kayıt açamaz.

| Tablo | Önemli alanlar |
|---|---|
| vehicles | brand, model, year, color, plate, fuel_types[] (ör. benzin+LPG), engine, service_interval_km (15.000), service_interval_months (12), inspection_due, traffic_insurance_due, casco_due, engine_status (unknown/normal/needs_check) + engine_status_at + engine_status_note, fuel_level_pct + fuel_level_at (yalnızca elle), photo_path, reminders_enabled, remind_km_before (1.000), remind_days_before (14) |
| odometer_readings | vehicle_id, km, read_on, source (onboarding/manual), note. Yalnızca elle girilen okumaları tutar |
| service_records | vehicle_id, performed_on, km (bilinmiyorsa boş), type (periodic/oil/inspection/repair/tires/battery/brakes/other), title, workshop, total_cost (fatura toplamı), notes, resets_interval |
| service_parts | service_record_id, label, cost. Tutar bilgi amaçlıdır, masraf toplamına eklenmez |
| stations | name, brand, address, district, city, tax_no (VKN), lat/lng. Koordinat yalnızca kullanıcı onayladıysa yazılır |
| fuel_entries | vehicle_id, station_id, filled_at, fuel_type, product_name, liters, unit_price, amount (yalnızca yakıt tutarı), odometer_km (opsiyonel), is_full_tank, notes |
| expenses | vehicle_id, category (insurance/tax_fees/parking_toll/wash/fines/other), amount, spent_on, title, notes. Check constraint fuel ve service kategorilerini yasaklar |
| vehicle_issues | vehicle_id, title, severity (info/warning/critical), source (şimdilik manual; obd sonra), resolved_at |
| appraisal_reports | vehicle_id, report_date, km, company, file_path, mime_type, notes |
| storage_cleanup_jobs | bucket, path, reason (row_deleted/replaced/orphan/account), attempts, next_attempt_at, last_error, done_at. İstemci erişemez |
| account_deletion_requests | user_id, requested_at, status, attempts, last_error, completed_at. İstemci erişemez, yalnızca RPC ile yazılır |
| **view** odometer_log | odometer_readings + fuel_entries.odometer_km + service_records.km (boş olanlar hariç). Kolonlar: vehicle_id, km, tarih, source_type, source_id |
| **view** expense_ledger | expenses + fuel_entries + service_records.total_cost. Kolonlar: source_type, source_id, category, amount, tarih, title |
| **view** recent_stations | Araç başına son 5 farklı istasyon: son ziyaret, ziyaret sayısı, son ₺/L |

- View'lar `security_invoker` ile tanımlanır, böylece alttaki tabloların RLS kuralları geçerli olur.
- **RPC'ler:** her biri tek transaction'dır ve işlem kimliği ile sürüm alır. `request_account_deletion` dışındakiler security invoker'dır.
  - `setup_vehicle`: araç + ilk km; son bakım biliniyorsa periyodik bakım kaydı da.
  - `save_service_record`: bakım kaydı + parçalar.
  - `save_fuel_entry`: gerekirse yeni istasyon + yakıt kaydı.
  - `save_expense`.
  - `request_account_deletion`.
- **Trigger'lar:**
  - *Sürüm:* `version` eşleşmezse çakışma hatası verir. Aynı `last_op_id` ile gelen tekrar değişiklik yapmadan başarılı sayılır.
  - *Km:* önce araç satırını `SELECT … FOR UPDATE` ile kilitler; böylece aynı aracın eşzamanlı yazımları sıraya girer. Sonra yeni okumanın başka günlerdeki okumalarla çelişip çelişmediğine bakar: tarih ilerlerken km azalıyorsa kayıt reddedilir ve hata çakışan kaydı belirtir.
  - *Dosya:* ekspertiz satırı silinince ya da araç fotoğrafı değişince/silinince eski dosya için aynı transaction içinde `storage_cleanup_jobs` kaydı oluşturur.
- **Storage:** iki özel bucket var, `appraisals` ve `vehicle-photos`. Dosya yolu `{uid}/{vehicle_id}/{uuid}.ext`, politika klasör bazlı, dosyalar signed URL ile açılır. Hesap silme talebi bekleyen kullanıcı yükleme yapamaz. Fişler için bulutta bucket yok.
- **Sunucu tarafı temizlik** (Edge Function `cleanup-worker`; pg_cron her 10 dakikada bir pg_net üzerinden çağırır, hesap silme talebinde hemen de tetiklenir):
  - *Dosya işleri:* Storage API ile silinir. Başarısız olanlar artan bekleme süreleriyle tekrar denenir.
  - *Sahipsiz dosyalar:* hiçbir satırın göstermediği ve 24 saatten eski dosyalar günlük taramayla işe eklenir. Yükleme ortasında uygulama kapanırsa ya da silinirse geride kalan dosyalar böyle temizlenir.
  - *Hesap silme:*
    1. Kullanıcının tüm klasörleri silinir.
    2. Klasörler boşalınca auth kullanıcısı silinir; tablolar cascade ile temizlenir.
    3. Talep tamamlandı olarak işaretlenir.
    Uygulama telefondan silinmiş olsa bile işlem sunucuda tamamlanır.

## Ekranlar
Alt bar: **Özet · Geçmiş · (+) · Masraflar · Aracım**. (+) menüsü: Fiş Tara / Yakıt Ekle / Masraf Ekle / Bakım Ekle / Km Güncelle.

Tüm ekranlar çevrimdışı da önbellekten açılır ve son eşitleme bandını gösterir. Sürüm çakışmasında şu seçenekler sunulur: "Bu kayıt başka bir cihazda değişti — Son hâli göster / Benimkini yine de uygula".

1. **Giriş ve kurulum**
   - E-posta adresi girilir, gelen 6 haneli kodla giriş yapılır.
   - Sihirbaz üç adımdan oluşur:
     - Araç bilgileri.
     - Motor ve güncel km.
     - Son bakım: tarih + km (km biliniyorsa) ya da **"Bilmiyorum"**. Bilinmiyorsa kayıt oluşturulmaz. Bu adımda bakım aralığı ve muayene/trafik sigortası/kasko tarihleri de girilir.
   - Sihirbaz yarıda kalırsa yerel taslaktan devam eder.
2. **Özet**
   - Plaka rozetli araç seçici ve uyarıları açan zil.
   - Gauge'un üç durumu var:
     - "Sonraki bakıma X km".
     - Taban km bilinmiyorsa "Sonraki bakıma X gün".
     - Bakım bilgisi yoksa "Bakım bilgisi gerekli" ve "Son bakımı ekle" butonu.
   - Kutucuklar:
     - Güncel KM (okuma tarihiyle birlikte).
     - Son Bakım.
     - Sonraki Bakım (takvim tarihi, altında km sınırı).
   - Uyarılar ve Eksikler kartı.
   - Son İstasyonlar: konumu onaylanmış istasyonlar haritada pinli, tamamı altta çip olarak. Dokununca yol tarifi açılır.
3. **Yakıt kaydı / Fiş Tara**
   - Giriş yolları:
     - Elle gir.
     - Fotoğraf çek.
     - Galeriden seç.
     - Belge tarayıcı (cihazda kullanılabiliyorsa; hata verirse kameraya geçilir).
   - Form alanları: yakıt türü, tarih/saat, yakıt tutarı, litre, birim fiyat, istasyon, km (opsiyonel), tam depo, not.
   - Her alanın durumu görünür:
     - Okundu.
     - Öneri: kullanıcı onaylamadan kaydedilmez.
     - Hesaplandı.
     - Bulunamadı: fişte bulunan tutarlar seçilebilir çipler olarak sunulur.
   - Uyarı bantları:
     - Eski tarihli fiş.
     - Olası tekrar kayıt.
     - Km çakışması.
     - Fişte yakıt dışı ürün var.
     - Fişteki plaka başka bir araca ait: "Bu araca kaydet" önerisi çıkar, seçili araç kendiliğinden değişmez.
   - İstasyon: önceki istasyonlardan aday listesi ya da yeni istasyon. Yeni istasyonun noktasını kullanıcı seçer:
     - "Şu an istasyondayım".
     - Fotoğrafın konumu.
     - Adres önerisi.
     - Haritadan seçim.
     - Konumsuz kayıt.
   - Fiş ekranında "Garaj fiş fotoğrafını sunucusuna yüklemez." notu yer alır.
4. **Geçmiş**
   - Tür filtre çipleri, yıl başlıkları ve parlayan düğümlü bir zaman çizelgesi. Her kayıtta tarih, başlık, km, parça çipleri ve tutar görünür.
   - Bakım formu alanları:
     - Tür, tarih, km (opsiyonel), servis.
     - Değişen parçalar: katalogdan hızlı seçim ya da serbest metin; parça başına tutar opsiyonel.
     - Toplam tutar, not.
     - "Sayacı sıfırla".
   - Parça tutarlarının toplamı fatura toplamını aşarsa uyarı çıkar.
5. **Masraflar**
   - Haftalık/Aylık/Yıllık seçimi ve ‹ Ekim 2026 › dönem gezinmesi.
   - Grafikler: ortasında toplam yazan, yüzde lejantlı donut ve son 6 dönemin yığılmış bar grafiği.
   - Manuel masraf formunda yakıt ve bakım kategorisi yok; bunlar için ilgili forma yönlendirme var.
   - **Detaylı Rapor:**
     - Kategori tablosu.
     - Tarihe göre gruplu liste. Her satırda kaynağı yazar; dokununca kaynağın formu açılır.
     - Kategori filtresi ve arama.
     - Yakıt özeti: yakıt türüne göre toplam litre, harcama ve ağırlıklı ortalama ₺/L.
6. **Aracım**
   - Araç kartı: fotoğraf ya da siluet; marka, model, yıl; motor, renk, plaka ve km çipleri.
   - **Bakım durumu** (hesaplanır): Normal / Yaklaşıyor / Gecikti / Bilgi gerekli.
   - **Motor durumu** (kullanıcı beyanı): Bilgi yok / Normal / Kontrol gerekli, güncelleme tarihiyle.
   - **Yakıt seviyesi** (kullanıcı beyanı): yüzde ve tarih. Çift yakıtlı araçta bu, gösterge panelindeki ana yakıt seviyesidir. Hiçbir kayıt seviyeyi otomatik değiştirmez.
   - Belgeler (muayene, sigorta, kasko geri sayımı), Servis Hatırlatıcıları anahtarı, Kilometreyi düzelt.
   - En altta **Ekspertiz raporu**: güncel rapor kartı ve geçmiş raporlar; yükleme, görüntüleme, silme.
7. **Uyarılar listesi:** tüm uyarılar burada. Hazır şablonlarla sorun eklenir ve çözüldü olarak işaretlenir. Şablonlar: silecek suyu, lastik basıncı, yağ seviyesi, arıza lambası, balata, akü, AdBlue, soğutma suyu.
8. **Ayarlar:**
   - Hesap, çıkış, hesabı silme. Hesap silme talebi internet gerektirir; talep onaylanınca yerel veri silinir ve oturum kapanır.
   - Bildirim eşikleri.
   - Gönderilmeyi bekleyen kayıtlar.
   - Yerel fiş arşivi: kullanılan alan, temizleme, ve "Telefon değişirse ya da uygulama silinirse fiş fotoğrafları geri gelmez; kayıtlar buluttan geri gelir" bilgisi.

## İş kuralları (saf Dart, `domain/` altında, hepsi birim testli)
- **Kilometre:**
  - Güncel km, en son tarihli gündeki okumaların en yükseğidir. Geçmiş tarihli bir kayıt güncel km'yi değiştirmez. Örnek: araç bugün 80.000 km'deyken geçen ayın 78.000 km'lik fişi eklenirse güncel km 80.000 kalır.
  - Farklı günler arasında tarih ilerlerken km azalamaz. Bu kural veritabanında araç kilidiyle uygulanır. Çelişkide kayıt engellenir ve çakışan kayıt gösterilir. Kullanıcı isterse yakıt kaydını km'siz kaydedebilir.
  - "Kilometreyi düzelt" ekranı tüm okumaları listeler. Her satır kendi kaynağında düzenlenir ya da silinir; yanlış girilmiş yüksek bir değer böyle düzeltilir.
- **Sonraki bakım:**
  - Taban, sayacı sıfırlayan son bakımdır (tarihe göre). Taban yoksa durum "bilgi gerekli" olur.
  - Takvim sınırı = taban tarih + aralık ay.
  - Km sınırı = taban km + aralık; yalnızca taban km biliniyorsa hesaplanır.
  - "Yaklaşıyor": kalan km ≤ eşik ya da kalan gün ≤ eşik.
  - "Gecikti": yalnızca güncel km sınırı geçtiyse ya da takvim tarihi geçtiyse.
  - İlk sürümde kullanım tahmini yok.
- **Bakım durumu** doğrudan sonraki bakım hesabının sonucudur. Motor durumu bundan türetilmez.
- **Yakıt seviyesi:** yalnızca kullanıcı beyanıdır. Tam depo kaydı, LPG dahil, seviyeyi değiştirmez.
- **Uyarı motoru** (ilk sürüm kuralları):
  - Bakım bilgisi gerekli, bakım yaklaşıyor ya da gecikti.
  - Muayene, trafik sigortası, kasko: 30 gün kala uyarı, tarih geçince kritik.
  - Muayene ya da trafik sigortası tarihi girilmemişse bilgi notu.
  - Açık sorunlar.
  - Km 30 günden uzun süredir güncellenmemiş.
- **Masraf toplama:** dönem sınırları (hafta Pazartesi–Pazar), kategori toplamları, toplamı tam %100 eden yüzdeler (en büyük kalan yöntemi), son 6 dönem.
- **Yakıt özeti:** her yakıt türü için Σtutar, Σlitre ve ağırlıklı ortalama fiyat (Σtutar / Σlitre).
- **İstasyon adayları:** VKN, marka/ad benzerliği, adres benzerliği ve varsa mesafeye göre sıralanmış öneriler. Seçimi her zaman kullanıcı yapar.
- **Tekrar ve çakışma:**
  - Ağ tekrarı: işlem kimliği.
  - Başka cihazdaki daha yeni düzenleme: sürüm kontrolü.
  - Aynı fişin yeniden taranması: yerel parmak izi (fiş no + Z no + tarih + VKN) ve benzerlik (aynı araç, aynı gün, ±0,50 ₺, ±0,1 L) kontrol edilir. Sonuç bir "olası tekrar" uyarısıdır; kullanıcı yine de kaydedebilir.
- **Hatırlatmalar:**
  - Takvime bağlı bildirimler (bakım tarihi, belgeler) `zonedSchedule` ile kurulur.
  - Km eşiğine girilince uygulama içinde uyarı çıkar ve bakım kaydı girilene kadar haftada bir bildirim gelir.
  - Bakım bilgisi yoksa bakım bildirimi kurulmaz.
  - Bildirim planı sabit ID'lerle kurulur; uygulama her açıldığında ve ilgili veri her değiştiğinde yeniden kurulur.

## Fiş ayrıştırma hattı
1. **Görüntü:** kamera ya da galeriden alınır, istenirse elle kırpılır. Belge tarayıcı yalnızca ek kolaylıktır; Android'de ilk kullanımda bileşen indirmesi gerekebildiği için zorunlu giriş noktası değildir.
2. **OCR:** paketlenmiş ML Kit Latin modeli satırları ve her satırın bounding box'ını verir.
3. **Satır kurma** (`row_builder.dart`): eğim düzeltilir, satırlar y-merkezine göre kümelenip x'e göre sıralanır. Böylece sol ve sağ sütunlar tek satırda birleşir.
4. **Normalizasyon** (`turkish_text.dart`):
   - Metin Türkçe büyük harfe çevrilip ASCII'ye katlanır.
   - Sayılardaki OCR karışıklıkları düzeltilir.
   - Örnek: `parseTrAmount("*2.086,37") == 2086.37`.
5. **Önce yakıt satırı aranır:**
   - Yakıt anahtar kelimesi geçen satır ve yakınındaki `litre X birim fiyat` ile satır tutarı bulunur. Yakıt tutarı bu satırdan alınır.
   - TOPLAM satırı yalnızca çapraz kontrol için kullanılır. TOPLAM yakıt tutarından büyükse "fişte yakıt dışı ürün var" bilgisi gösterilir.
   - Ödeme satırları (KREDİ KARTI, NAKİT, PARA ÜSTÜ) ve KDV satırları aday olamaz.
   - Yakıt satırı bulunamazsa tutar boş bırakılır ve fişte bulunan tutarlar seçilebilir çipler olarak sunulur.
6. **Diğer alanlar:**
   - Tarih: gelecek tarih hatadır. 1 yıldan eski tarih "kontrol et" uyarısıyla kabul edilir.
   - Yakıt türü: sözlükte net bir eşleşme yoksa öneri olarak sunulur ve kullanıcıya onaylatılır.
   - İstasyon ipuçları (marka sözlüğü, ürün adı, adres, VKN) yalnızca aday üretir.
   - Plaka yalnızca araç önerir.
7. **Tutarlılık:**
   - Üç değer (tutar, litre, birim fiyat) bağımsız okunmuş ve birbiriyle tutarlıysa ✓ gösterilir.
   - Biri hesaplandıysa "hesaplandı" etiketi konur ve ✓ gösterilmez.
   - Makul aralığın dışındaki değerler düşük güvenli sayılır.
8. **Çıktı:** her alan için değer, durum (okundu/öneri/hesaplandı/bulunamadı), güven ve uyarılar.
9. **Yerel arşiv:**
   - Fotoğraf, ham OCR satırları, ayrıştırma sonucu ve onaylanan değerler yalnızca cihazda tutulur ve telefon yedeğine dahil edilmez.
   - Başka bir cihazda kayıt görünür ama fiş görünmez.
   - Yakıt kaydı silinince bu dosyalar da silinir.
   - "Okuma sorununu bildir" seçildiğinde kullanıcı paylaşılacak içeriği görür ve kendisi gönderir.
   - Geliştirici ekranı, tahmin edilen değerlerle onaylanan değerleri cihaz üzerinde karşılaştırır. Bu veri cihazdan çıkmaz.

## Tasarım sistemi — "Neon Garaj" (koyu)
- **Renk token'ları:**
  - Zemin #07090A, yüzey #0F1413.
  - Cam dolgu: %4 beyaz ve 1px gradyan kenarlık.
  - Ana renk neon nane #2EF2A0, glow efektiyle.
  - Metin #E9F5EF (ana) ve #8FA39A (ikincil).
  - Amber #FFB547, kırmızı #FF5A6E.
- **Kategori renkleri** birbirinden net ayrışır: yakıt nane, bakım amber, sigorta gök mavisi, vergi mor, otopark/köprü pembe, yıkama sarı, ceza kırmızı, diğer gri.
- **Tipografi:** Inter, rakamlar için Space Grotesk. Rakamlar tabular, fontlar uygulamaya gömülü.
- **Bileşenler:**
  - GlassCard, NeonButton, StatTile, NeonChip, SegmentedControl, TimelineNode, ArcGauge, DonutChart, PlateBadge, AppBottomBar (+ FAB).
  - "Öneri", "hesaplandı" ve "beyan · tarih" durumları için ortak bir alan rozeti.
  - Çevrimdışı bandı ve çakışma diyaloğu.
- **Hareket ve performans:** gauge ve donut dolarak açılır, listeler sırayla belirir, kayıtta haptik geri bildirim var. Blur yalnızca üst kartlarda ve alt barda kullanılır.
- **Erişilebilirlik:**
  - Kontrast en az 4.5:1, dokunma alanı en az 48 dp.
  - Grafiklerin ekran okuyucu özeti var.
  - Küçük ekranda ve büyük yazıda (×2'ye kadar) düzen bozulmaz.

## Klasör yapısı
```
garaj/
  .fvmrc · pubspec.yaml · pubspec.lock · codemagic.yaml
  android/app/src/main/res/xml/data_extraction_rules.xml
  lib/
    main.dart · app/ (app.dart, router.dart)
    core/ theme/ · widgets/ · charts/ · utils/ (formatters, turkish_text) · sync/ (işlem kimliği, tekrar, önbellek)
    l10n/ app_tr.arb
    features/
      auth/ · vehicle/ · odometer/ · service/ · fuel/ (receipt/, stations/) · expenses/
      dashboard/ · alerts/ (rules/) · notifications/ · settings/
      (her biri: domain/ · data/ (remote/, local/) · application/ · presentation/)
  test/ (fixtures/receipts/dev/, feature testleri, goldens/)
  integration_test/
  supabase/ migrations/ · functions/cleanup-worker/ · tests/ (pgTAP) · seed.sql (örnek: 2019 BMW 320i)
  assets/ fonts/ · map/dark_neon.json · images/
```

## Fazlar
Her faz kendi özelliğinin silme akışını, taslak/çevrimdışı/hata durumlarını ve testlerini de kapsar. Bir faz şu üç koşul sağlanınca biter: `flutter analyze` temiz, testler yeşil, iOS CI derlemesi başarılı.

- **F0 – Ortam ve altyapı**
  - Kalıcı klasör, git ve GitHub reposu.
  - FVM ile sabitlenmiş Flutter sürümü; Android Studio ve emülatör; Supabase CLI.
  - Proje iskeleti: tema, temel widget'lar, ARB dosyası, go_router iskeleti.
  - drift ile yerel veritabanı (kullanıcı başına ayrı dosya).
  - Yedekleme istisnaları ve güvenli oturum deposu.
  - Supabase migration: tablolar, bileşik FK'ler, RLS, sürüm ve km trigger'ları, view'lar, iş tabloları.
  - pgTAP sahiplik testleri. Çalışacakları ortam F0'da netleşecek: ya Docker ile yerel Supabase ya da geliştirme veritabanı.
  - Codemagic'te ilk imzasız iOS derlemesi.
- **F1 – İlk dikey dilim**
  - E-posta koduyla giriş/çıkış ve hesap izolasyonu.
  - Araç ekleme: temel bilgiler + güncel km.
  - Elle yakıt kaydı: istasyon adı seçme ya da yeni ekleme, taslak, işlem kimliği, sürüm, otomatik tekrar, km kuralı.
  - Masraflar'da dönem toplamı (`expense_ledger`).
  - Çevrimdışı önbellek.
  - *Bitti sayılması için:*
    - Akış Android'de uçtan uca çalışıyor.
    - Uçak modunda girilen kayıt bekliyor; bağlantı gelince tek kayıt olarak gidiyor.
    - Çevrimdışıyken ekranlar önbellekten açılıyor.
- **F2 – Araç ve bakım**
  - Kurulum sihirbazının tamamı ("Bilmiyorum" dahil) ve çoklu araç.
  - Aracım ekranı: motor durumu, yakıt seviyesi, belgeler, Kilometreyi düzelt.
  - Ekspertiz raporu ve araç fotoğrafı (sunucu tarafı temizlikle).
  - Bakım geçmişi: kayıt, parçalar, zaman çizelgesi, filtre.
  - Sonraki bakım ve Bakım durumu.
  - Hesap silme (sunucu işi ve yazma kilidi).
- **F3 – Fiş tarama**
  - OCR hattı aynı yakıt kayıt akışına eklenir:
    - Kamera, galeri ve belge tarayıcı girişleri.
    - Ayrıştırıcı (geliştirme seti fikstürleriyle test edilir).
    - Alan durumları ve istasyon adayları.
    - Yerel arşiv ve olası tekrar uyarısı.
  - Gerçek iPhone'da TestFlight ile kamera/OCR testi; cihaz içi doğruluk ekranı.
- **F4 – Masraflar:** manuel masraf ekleme/düzenleme/silme, donut ve bar grafikler, dönem gezinmesi, Detaylı Rapor.
- **F5 – Özet ve harita:** gauge durumları ve kutucuklar, uyarı motoru, uyarılar ve sorunlar, istasyon harita noktası onayı, son istasyonlar haritası ve yol tarifi.
- **F6 – Bildirimler:** izinler, hatırlatma planlayıcı, Aracım'daki anahtar ve eşik ayarları.
- **İlk yayın (sertleştirme)**
  - Hata kurtarma senaryoları.
  - Silme akışlarının ve erişilebilirliğin denetimi (TalkBack/VoiceOver).
  - Gerçek Android telefon ve iPhone'da tam test turu.
  - Gizlilik/KVKK metni, ikon ve splash, mağaza hazırlığı.
- **Sonraki sürümler**
  - İngilizce.
  - Parça değişim takibi (parça ömrü ve değişim aralıkları).
  - PDF/CSV dışa aktarma ve fiş arşivini kullanıcı isteğiyle dışa aktarma.
  - Tüketim (L/100 km), km başı maliyet ve kullanım tahmini; hangi verinin neyi kapsadığı netleştirildikten sonra.
  - Çift yakıtlı araçta ayrı LPG seviyesi.
  - MTV hatırlatması ve bakım faturası fotoğrafı.
  - Ardından OBD-II: BLE ELM327 adaptörle yakıt seviyesi, arıza kodları ve akü voltajı okunur. Motor durumu için yalnızca öneri üretir.

## Senden gerekenler (zamanlamasıyla)
- **F0:**
  - Supabase projesi (bölge: Frankfurt): URL ve anon key.
    - Supabase'in varsayılan e-postası yalnızca proje ekibindeki adreslere gidiyor. Bu yüzden geliştirmede kullanacağın e-posta proje ekibinde olmalı.
  - GitHub (özel repo) ve Codemagic hesabı.
- **F3'ten önce:** Apple Developer üyeliği ve App Store Connect API anahtarı (Codemagic imzalama ve TestFlight için).
- **İlk dış test kullanıcısından önce:** SMTP sağlayıcısı (ör. Resend).
- **F5'ten önce:** faturalandırması açık bir Google Cloud projesi ve Maps SDK (Android + iOS) anahtarı. Maliyet kalemleri:
  - Mobil Maps SDK ile harita gösterimi şu an ücretsiz kullanım listesinde.
  - Adresten konum bulmak için Google Geocoding API kullanılmıyor; cihazın kendi geocoder'ı kullanılıyor (ücretsiz ama hız sınırlı).
  - Places API kullanılmıyor.
  - Yol tarifi harici harita uygulamasında açılıyor.
- **Fişler:**
  - Geliştirme için 15–20 fiş.
  - Ayrıca ayarlama sırasında hiç bakılmayacak bir değerlendirme seti: başlangıçta 20 fiş, %2 hedefini doğrulamak için zamanla 40–50 fişe çıkacak.
  - Farklı markalardan olmalı (Shell, Opet, PO, BP, LPG…); kart numaraları kapatılabilir.

## Doğrulama
- **Birim testler:** satır kurma, Türkçe sayı ve tarih, ayrıştırıcı (geliştirme seti fikstürleri), km kuralları (geçmiş tarihli kayıt, çakışma, düzeltme), sonraki bakım (bilgi yok / yalnızca takvim / km + takvim), uyarı motoru, masraf toplayıcı, yakıt özeti, istasyon adayları, tekrar ve çakışma kuralları, hatırlatma planı.
- **Veritabanı testleri** (pgTAP; sahte kullanıcılarla transaction içinde çalışır, sonunda rollback):
  - Okuma izolasyonu.
  - Başka hesabın vehicle_id/station_id/service_record_id değeriyle ekleme ve güncelleme reddediliyor.
  - user_id değiştirilemiyor.
  - Storage'da başka kullanıcının klasörüne okuma ve yazma reddediliyor.
  - Km trigger senaryoları.
  - RPC atomikliği: parça yazılırken hata olursa bakım kaydı da oluşmuyor.
  - Sürüm çakışması reddediliyor; aynı işlem kimliğinin tekrarı başarılı sayılıyor.
  - Hesap silme talebinden sonra yazma ve yükleme reddediliyor.
  - expenses tablosuna yakıt ya da bakım kategorisi yazılamıyor.
- **Eşzamanlılık** (iki ayrı bağlantıyla çalışan test script'i):
  - Aynı araca çelişen km'lerle iki paralel yazım yapılınca yalnızca biri kabul ediliyor.
  - Eski sürümle gelen güncelleme yeni düzenlemeyi ezmiyor.
- **Sunucu temizliği:**
  - Ekspertiz silinince iş oluşuyor ve dosya siliniyor.
  - Başarısız iş tekrar deneniyor.
  - Yükleme ortasında uygulama kapatılırsa geride kalan sahipsiz dosya 24 saat sonra temizleniyor.
  - Uygulama telefondan silinmiş olsa da hesap silme tamamlanıyor: dosyalar, satırlar ve auth kullanıcısı gidiyor.
- **Telefon yedeği:**
  - Android'de `bmgr` ile alınan yedekte uygulama verisinin olmadığı doğrulanıyor.
  - iOS'ta yerel veri dizininin `isExcludedFromBackup` değeri entegrasyon testiyle okunuyor.
- **OCR ölçütleri** (etiketli değerlendirme setinde, alan türü bazında):
  - **Doğruluk** = doğru okunan alan / etiketli alan.
  - **Sessiz hata oranı** = yüksek güvenle gösterilip yanlış çıkan alan / tüm yüksek güvenli alanlar.
  - **Kapsama** = yüksek güvenli alan / etiketli alan. Bu ölçüt, sessiz hata oranının her şeyi düşük güvenli işaretleyerek düşürülmesini engeller.
  - Hedefler: tarih, yakıt tutarı ve litrede en az %90 doğruluk; yakıt türünde en az %95 doğruluk; sessiz hata en fazla %2.
  - 20 fiş yalnızca başlangıç kontrolüdür. Sıfır hata olsa bile %2'nin altını %95 güvenle göstermek için yaklaşık 150 yüksek güvenli alan gerekir; bu da 40–50 fiş eder.
- **Widget, golden ve erişilebilirlik testleri:**
  - Ana ekranlar 360×640, 390×844 ve 430×932 boyutlarında, ×1 ve ×2 yazı ölçeğinde test edilir.
  - Flutter erişilebilirlik kılavuz testleri: kontrast, dokunma alanı, etiketler.
  - Grafikler için semantics testleri.
- **Uçtan uca testler** (Android emülatör ya da telefon):
  - F1 dilimi: giriş → araç → elle yakıt kaydı → kayıt Masraflar toplamında görünüyor.
  - Uçak modunda kaydet → kayıt bekliyor → bağlantı gelince yalnızca tek kayıt oluşuyor.
  - Uçak modunda Özet, Geçmiş ve Masraflar önbellekten açılıyor.
  - Fiş tara → onayla → kayıt haritada ve donut'ta görünüyor.
  - Aynı fiş yeniden taranınca olası tekrar uyarısı çıkıyor.
  - Geçmiş tarihli fiş eklenince güncel km değişmiyor.
  - Kurulumda "Bilmiyorum" seçilince gösterge "Bakım bilgisi gerekli" yazıyor.
  - Periyodik bakım eklenince gauge sıfırlanıyor.
  - Hatırlatıcı açılıp kapatılabiliyor.
  - Ekspertiz raporu yüklenip silinebiliyor.
  - A hesabıyla fiş taranıp çıkış yapılıyor, B ile giriş yapılıyor: A'nın verisi görünmüyor.
- **iOS:**
  - Her fazda CI derlemesi yapılır.
  - F3'te gerçek iPhone'da kamera/OCR testi yapılır.
  - İlk yayından önce aynı uçtan uca liste iPhone'da çalıştırılır ve VoiceOver kontrol edilir.