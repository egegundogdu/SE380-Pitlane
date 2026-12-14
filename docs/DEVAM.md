# Garaj — devam ve doğrulama kaydı

**Tarih:** 24 Ekim 2026, Europe/Istanbul. Yeni derleme/test sonucu geldikçe bu belge güncellenmelidir.

**Kalıcı proje:** `C:\Users\user\Documents\Codex\garaj`

**SDK/önbellekler:** `C:\Users\user\Documents\Codex\tools`

Kullanıcı daha sonra devam edebilmek için bu yolu istedi. Kaynaklar geçici sohbet klasöründe değildir. Sonraki oturum `AGENTS.md`, bu belge, `README.md` ve `docs/approved-plan.md` ile başlamalıdır. Planın tamamı ve mağaza yayını tamamlanmış sayılmaz.

## Uygulananlar

> 2 Aralık 2026'da fiş okuma, harita/konum ve ekspertiz arayüzü sunum için kaldırıldı.
> Aşağıdaki liste o tarihe kadar yapılanlardır; güncel kapsam için "2 Aralık 2026"
> bölümüne bakın.

- Android/iOS Flutter projesi, web önizlemesi, Neon Garaj koyu tasarımı, dört sekme/ekleme akışları, Türkçe ARB ve gömülü fontlar.
- E-posta kodu giriş arayüzü ve Supabase adapteri; gerçek proje olmadan yerel önizleme. Anonim giriş yok.
- Çoklu araç, kurulum/düzenleme, kilometre geçmişi/düzeltme, bilinmeyen son bakım, bakım/parça geçmişi, manuel motor/yakıt beyanı, sorunlar ve belge tarihleri.
- Yakıt/masraf kayıtları; tek sayımlı defter, dönemler, donut/bar grafikler, detaylı liste ve ağırlıklı yakıt fiyatı.
- Cihaz OCR kodu: kamera/galeri, isteğe bağlı belge tarayıcı ve kamera fallback'i, Türkçe sayı/alan ayrıştırma, kullanıcı kontrolü, tutarlılık ve olası tekrar uyarıları.
- Özel hesap bazlı yerel fiş arşivi; Android lost-picker sahiplik kontrolü ve yakıt kaydının bu cihazdaki fişini bulma/görüntüleme. Fotoğraf/OCR bulut payload'ına girmez.
- SQLite önbellek/taslak/kuyruk, aynı işlem kimliğiyle tekrar, sürüm çakışması ve hesap değişirken gecikmiş yanıtların izolasyonu. Bekleyen kayıtlar raporlara eklenmez.
- Fiş dosyaları doğrulanmış silmeden sonra temizlenir. Araç silme alt fişleri temizler; sunucu uzlaştırması bağlı olmayan çekimleri ve bekleyen yakıtların fotoğraflarını korur.
- İstasyon/şube seçimi, mevcut konum/adres/elle nokta onayı, son beş farklı şube ve yol tarifi. Native haritalar anahtar gelene kadar kapalıdır.
- Yerel bildirim planlayıcı ve native ayarlar; bakım/belge tarihleri ve kilometre eşiği. Gerçek teslimat cihazda doğrulanmadı.
- Dört SQL migration, RLS/FK, RPC, kilometre kilidi, sürüm/idempotency, özel Storage, kalıcı dosya/hesap silme kuyruğu; Edge cleanup işçisi ve ayrı scheduler SQL'i.
- Android/iOS yedekleme dışlama, cihaza bağlı oturum deposu kaynak ayarları ve Codemagic yapılandırması.
- İstasyon adayları VKN, marka, ad, adres ve (girilmişse) mesafe puanıyla sıralanır ve gerekçesiyle gösterilir; seçimi her zaman kullanıcı yapar (`lib/features/fuel/domain/station_candidates.dart`).
- Ayarlar'da cihaz içi fiş okuma doğruluk raporu: alan bazında doğruluk, kapsama, sessiz hata oranı ve kesin %95 üst sınır (`receipt_accuracy.dart`). Veri cihazdan çıkmaz.
- Fiş formunda kullanıcının başlattığı "Okuma sorununu bildir": paylaşılacak metin önce gösterilir; fotoğraf, hesap ve kaydedilen değerler eklenmez, uzun numaralar ve plaka gizlenir (`receipt_issue_report.dart`).

## 24 Ekim 2026 inceleme oturumu (Claude)

Önceki oturum yarım bir değişiklikte kalmıştı; bu oturumda kod plana göre incelendi ve şu hatalar kapatıldı:

- **Derleme kırığı:** `garage_controller.dart`, henüz eklenmemiş `cancelAll(clearCycleAnchors:)` parametresini çağırıyordu. Parametre `NotificationService`'e eklendi: hesap geçişi bildirimleri iptal eder ama km döngü çapalarını korur; çıkış/hesap silme çapaları da siler.
- **Dizel fişi formu kırıyordu:** OCR `motorin` döndürüyor, yakıt formu ve araç profili ise `dizel` kullanıyordu. Dropdown'da olmayan değer Flutter'da hata verir. Ayrıştırıcı artık `dizel` döndürüyor, eski yazımlar `DomainRules.canonicalFuelType` ile eşleniyor.
- **Araç bağlamı hiç uygulanmıyordu:** `vehicleFuelTypes` ayrıştırıcıya geçirilmiyordu; tek yakıtlı araç önerisi ve "fiş araçla uyuşmuyor" uyarısı çalışmıyordu. Fiş giriş sayfası artık `ReceiptParser.applyVehicleFuelTypes` uyguluyor (öneri olarak, sessiz değişiklik yok).
- **Elektrik yakıt kaydı sunucuda reddedilirdi:** `fuel_entries.fuel_type` yalnız petrol/diesel/lpg/other kabul ediyor; form ise Elektrik seçtiriyordu. Yakıt formu artık yalnızca `DomainRules.fuelEntryTypes` (benzin/dizel/lpg) sunuyor; beklenmeyen kayıtlı kod "Diğer" olarak güvenle gösteriliyor.
- **İstasyon sıralaması bağlı değildi:** `station_candidates.dart` yazılmış ama ne forma bağlanmış ne de test edilmişti. Bağlandı, fişteki VKN ve marka ipucu olarak iletiliyor, yeni istasyon VKN/markayla kaydediliyor.
- **(+) menüsü telefonda taşıyordu:** emülatördeki uçtan uca test, beş seçenekli ekleme menüsünün varsayılan 9/16 yükseklikli alt sayfaya sığmadığını gösterdi (92 px taşma). Menü artık içeriğe göre boyutlanıyor ve gerekirse kayıyor; 360/392 genişlik × 1/2 yazı ölçeği testleri eklendi. Eski düzende bu dört testin dördü de başarısız oluyordu.
- **Aynı SQLite dosyasına iki bağlantı:** ana kontrolcü ve fiş arşivi aynı hesap dosyasını ayrı bağlantılarla açıyor. Eşzamanlı yazmada `database is locked` riski vardı. Bağlantılar artık `busy_timeout` ve WAL kullanıyor, tablo `IF NOT EXISTS` ile oluşuyor. Gerçek SQLite ile eşzamanlı yazma testi eklendi (`test/local`).
- **Kullanılmayan `pdfx` kaldırıldı:** kodda hiç kullanılmıyordu (PDF'ler sistem görüntüleyicisiyle açılıyor). Paket eski Kotlin Gradle eklentisi uyguladığı için gelecek Flutter sürümlerinde derlemeyi kıracaktı.
- **Tasarım raporu için alınan cihaz görüntüleri üç sorun daha gösterdi:**
  - Son istasyonlar kartında harita deseni listenin üstüne taşıyordu; çizim artık kendi alanına kırpılıyor.
  - Belge geri sayımı Özet'te 17, Aracım'da 16 gün diyordu. İki ekran artık `DomainRules.daysUntil` ile aynı İstanbul takvim gününü sayıyor; testi eklendi.
  - Ayarlar'daki sürüm etiketi "1.0.0" yazıyordu; pubspec ile aynı olacak şekilde 0.1.0 yapıldı.
- Ekran görüntüsü testi eklendi: `integration_test/screenshots_test.dart` + `test_driver/integration_test.dart`. Ayrı bir önizleme hesabına örnek veri yükleyip 19 ekranı `work/report-shots/` altına kaydeder; komut dosyanın başında yazıyor.
- Kalan iki analiz uyarısı kapatıldı.

## 24 Ekim 2026 — dış servis gerektirmeyen eksikler (Claude, ikinci oturum)

Plan koda göre madde madde denetlendi; kullanıcının seçtiği şu eksikler kapatıldı:

- **"Bu araca kaydet" plaka önerisi:** fişteki plaka garajdaki başka bir araca aitse yakıt formu o aracı önerir. Seçilirse kayıt, yinelenen kayıt kontrolü ve istasyon önerileri o araçla yapılır; uygulamada seçili araç değişmez ve "Seçili araca kaydet" ile geri alınır. Eşleşme `DomainRules.plateKey` / `vehicleForPlate` ile boşluk ve büyük-küçük harften bağımsızdır; iki araç aynı plakayı taşıyorsa öneri çıkmaz. Düzenlenen yakıt kaydı artık kendi aracında kalır.
- **Hareket:** gösterge yayı ve donut dolarak açılır (donut dönem değişince yeniden dolar), sayfa bölümleri sırayla belirir (`Reveal`, `flutter_animate`). Sistemde "animasyonları kaldır" açıksa hepsi kapanır.
- **Rakamlar:** tema metinlerinde `tnum` (tabular) açık; Inter ve Space Grotesk dosyalarında özellik doğrulandı.
- **Çip fontu hatası:** `chipTheme.labelStyle` yazı ailesi vermediği için filtre/ekleme çipleri Inter yerine sistem fontuyla çiziliyordu (eski ekran görüntülerinde kutu olarak görünüyor). Düzeltildi.
- **Saat:** ekranlar, iş kuralları ve fiş ayrıştırıcı `DateTime.now()` yerine `clock.now()` kullanır; testler tarihi sabitleyebilir. Kontrolcüdeki eşitleme zaman damgaları değişmedi.
- **Golden testleri:** `test/goldens/` dört ana ekranı 390×844 ×1 ve 360×640 ×2'de, başka araca ait plakalı fiş formunu 390×844'te karşılaştırır (9 görüntü, sabit tarih 24.10.2026). Görüntüler Windows'ta üretilir; Codemagic `--exclude-tags golden` ile çalışır.
- **Erişilebilirlik testleri:** `test/ui/accessibility_test.dart` dört ana ekranı (×1/×2, üst ve alt yarı), ekleme menüsünü ve fiş formunu Android 48 dp / iOS 44 pt dokunma alanı ve etiket kılavuzlarıyla; gösterge ve grafiklerin ekran okuyucu etiketlerini; tüm metin renklerinin zeminlerde ≥4.5:1 kontrastını denetler. Flutter'ın piksel tabanlı `textContrastGuideline` testi kullanılmadı: 9–11 px metinde kenar yumuşatma pikselleri baskın olduğu için gerçek oranı 7.6:1 olan ikincil metni 2.2–4.0:1 ölçtü.
- **`supabase/seed.sql`:** yerel `supabase db reset` için `demo@garaj.test` hesabında 2019 BMW 320i; 3 bakım (parçalarla), 6 yakıt/4 şube, 6 masraf, km okuması ve bir açık sorun. Kayıtlar uygulamanın RPC'leriyle ve sıfırlama gününe göre tarihlenerek yazılır. `config.toml` seed'i açar. **Çalıştırılmadı:** bu makinede PostgreSQL/Docker/Node yok; ilk `supabase db reset` sırasında doğrulanmalı.
- Kurulum sihirbazı kullanıcı kararıyla şimdilik tek sayfa kaldı. Planda üst kartlar ve alt bar için öngörülen **blur yapılmadı**.

## 24 Ekim 2026 — "Gösterge" tasarımı (Claude, üçüncü oturum)

Kullanıcı ilk taslaklara bağlı kalmadan en uygun tasarımı istedi. Neon yeşil cam kart
taslağının yerine "Gösterge" tasarım sistemi kuruldu; ayrıntı `docs/tasarim.md`.

- **Tema:** açık ve koyu iki ayrı palet, telefonun ayarını izler; Ayarlar › Görünüm'de
  Sistem / Açık / Koyu (`core/application/appearance.dart`, tercih `shared_preferences`'ta,
  `main()` açılıştan önce okur). Vurgu mavi ve yalnızca eylemler için; yeşil, amber ve
  kırmızı yalnızca durum bildirir.
- **Yazı:** 11 boyutluk, 15 rollü tek ölçek. Ekran kodunda 19 farklı sabit boyut ve 12 px
  altında 48 kullanım vardı; 12 px altı artık 0. Türkçe büyük harf `trUpper` ile.
- **Özet:** başlık durumu söyler; bakım kartı km ve süre için iki çentikli gösterge çizer ve
  önce dolan sınırı büyük yazar. Eski gösterge yalnızca km gösteriyordu; örnek veride
  takvim sınırı 19 gün sonra dolarken "11.550 km · Normal" diyordu. Gündem, uyarıları ve
  ileri tarihli belgeleri tek listede aciliyete göre sıralar. "Bu ay" harcama ve yakıt.
- **Diğer ekranlar:** Geçmiş seyir defteri gibi tarih sütunlu; Masraflar'da toplam, donut ve
  oran çubukları tek kartta, trend grafiğinde seçili dönem öne çıkar; Detaylı rapor kategori
  tablosu ve güne göre gruplu liste; Aracım'da plaka rozetli araç kartı, özellikler, durum ve
  belgeler satırları; Uyarılar aciliyete göre gruplu; Ayarlar bölümlü; giriş ekranı yeni.
- **Bileşenler:** `PanelCard`, `PanelList`/`PanelRow`, `StatusPill` (ton), `InfoNote`,
  `ToneIcon`, `PlateBadge`, `MetricTile`, `TickMeter`. `GlassCard`, `ArcGauge` ve sabit renk
  sınıfı kaldırıldı.
- **Formlar:** Kaydet altta sabit ve klavyenin üstünde; formlar ve fiş tarama tam ekran (kök
  navigator) açılır, alt çubuğu örter; tarih alanları diğer alanlarla aynı görünümde; kısa
  alanlar yan yana. Araç formu bölümlere ayrıldı (sihirbaz kullanıcı kararıyla tek sayfa).
- **Eski sürümde düzeltilen hatalar:** "Kilometreyi güncelleyin" uyarısı km formu yerine araç
  formunu açıyordu; bilgi girilmemişken "beyan Bilgi yok" yazıyordu. Yeni tasarımda testlerin
  yakaladığı iki eksik (araç seçicinin 34 dp dokunma alanı, hatırlatıcı anahtarının etiketsiz
  kalması) yayından önce kapatıldı.
- `garage_pages.dart` sayfa başına `pages/*.dart` parçalarına bölündü; herkese açık API aynı.
  `ServiceSchedule` artık km ve süre ilerlemesini ayrı verir (`kmProgress`, `timeProgress`,
  `limitedByKm`; birim testli).
- **Karşılaştırma görüntüleri:** `test/design/design_capture_test.dart` aynı örnek veriyle
  (2019 BMW 320i, sabit tarih 24.10.2026) gerçek kabuğu çeker; eski sürüm 8e2cba1 geçici
  bir git worktree'de aynı testle çekildi. Görüntüler `work/design/{before,after-dark,
  after-light}` altında (Git'e girmez).
- **Doğrulanmayan:** gerçek telefonda görünüm ve klavye davranışı, emülatörde uçtan uca test,
  VoiceOver/TalkBack ile elle deneme.

Bilerek ertelenen: **EXIF fotoğraf konumu.** Android'in fotoğraf seçicisi konum meta verisini genelde siler; iOS'ta tam meta veri ek fotoğraf izni ister. Bu yüzden güvenilir bir konum kaynağı değil. Konum için "Şu an istasyondayım", adres önerisi ve haritadan seçim yeterli; ihtiyaç olursa sonraki sürümde ele alınmalı.

## 25 Ekim 2026 — dış inceleme düzeltmeleri (Claude, dördüncü oturum)

24 Ekim incelemesindeki sekiz bulgunun (yedi P2, bir P3) hepsi kodla doğrulandı ve geçerli
çıktı. 1, 3 ve 5 numaralılar "Gösterge" tasarımıyla gelen gerilemelerdi. Hepsi kapatıldı:

1. **Oturum sınırı:** Formlar ve fiş tarama kök navigator'da, `SessionGate`'in dışında açılır.
   Üstü örtülü widget'ların aboneliklerini Riverpod 3 duraklattığı için kapı oturumun
   düştüğünü form kapanana kadar görmüyordu: eski hesabın formu açık ve kaydedilebilir
   kalıyordu. Yeni `SessionBoundary` (`session_gate.dart`), `MaterialApp.router`'ın
   `builder`'ında navigator'ın üstünden oturumu izler. Hesap biterse ya da değişirse
   sekmelerin üstündeki her rotayı kapatır; oturum açık kimse yoksa bellekteki hesabı
   unutur (`GarageController.closeAccount`, yerel önbellek kalır). İkinci savunma: form
   açıldığı hesabı hatırlar, başka hesaba kaydetmeyi reddeder.
2. **Çevrimdışı hatırlatıcılar:** Açılış önceki bildirim planını siler, yenisini yalnızca
   başarılı bir eşitleme kuruyordu; çevrimdışı açılışta hiç hatırlatıcı kalmıyordu.
   `initialize()` artık hesabın önbelleğinden hemen yeniden planlar. Bildirim servisi
   `notificationServiceProvider` üzerinden gelir; testler kayıt tutan sahteyi kullanır.
3. **Bakım göstergesi:** Km sınırı tam dolmuş, takvim 28 gün geçmişken iki ilerleme de
   %100'e kırpıldığı için km seçiliyor, "0 km" yazıp gecikmeyi göstermiyordu. Karşılaştırma
   artık kırpılmamış ilerlemeyle (`kmUsed`, `timeUsed`), gecikme `ServiceStatus.overdue`'dan.
4. **Fiş girişi taşması:** Tarama girişindeki `AspectRatio(1.25)` 2× yazıda 360 px'te 50,
   390 px'te 26 px taşıyordu. Alan artık en az bu oranda ama içerik kadar uzayabiliyor.
5. **Kaydet hatası:** Kaydet altta sabitlenince hata metni listenin başında, görüş dışında
   kalmıştı. Hata artık Kaydet'in hemen üstünde ve canlı bölge olarak okunuyor; doğrulama
   hatasında da "Kırmızıyla işaretli alanları kontrol et." çıkıyor.
6. **Yetim dosya temizliği:** `worker_enqueue_orphans`, aynı yol için tamamlanmış iş varsa
   `on conflict do nothing` ile yeni yetimi atlıyordu. `20261025000500_orphan_requeue.sql`
   tamamlanmış işi yeniden açar (deneme ve hata sıfırlanır), bekleyen işe dokunmaz.
7. **Saat dilimi:** "Bu ay" cihaz saatinden hesaplanıyordu; İstanbul dışında ay sınırında yanlış
   ay görünüyordu (UTC 31 Ekim 22:30 = İstanbul 1 Kasım). `ReportPeriod.current` raporlardaki
   gibi `istanbulDate(clock.now())` kullanır; Özet ve Masraflar ona geçti.
8. **Araç fotoğrafı (P3):** Fotoğraf okunamazsa ya da yüklenirken boş alan yerine araç çizimi.

- **Testler:** `test/ui/session_and_forms_test.dart` (9: oturum kaybı, formun hesap bekçisi,
  Kaydet yanında hata, zorunlu alan mesajı, fiş girişi 360/390 × 1/2 ölçek, fotoğraf
  yedeği); uygulama testlerine 2 (çevrimdışı açılışta yeniden plan, oturum kaybında hesabı
  unutma), alan kurallarına 2 (eşit sınır, Türkiye ayı), pgTAP'e yetim işin yeniden açılması.
- **İncelemenin teşhis testleri** (`work/review-20261024`, hata varken geçecek biçimde yazılmış):
  dördü de artık tam teşhis iddiasında kalıyor; taşma yok, form kapanıyor, hata hemen görünür.
- **Doğrulanmayan:** yeni migration ve pgTAP senaryosu bu ortamda çalıştırılmadı (Docker,
  Postgres, Node yok). Oturum testi önizleme oturumuyla; gerçek Supabase çıkışı ve oturum
  süresinin dolması (`onAuthStateChange`) cihazda denenmedi.

## 25 Ekim 2026 — kapsamlı test ve düzeltmeler (Claude, beşinci oturum)

Tüm testler, emülatör, PGlite güvenlik denemeleri ve uç değer denemeleri yapıldı;
yüksek ve orta öncelikli bulgular düzeltildi:

- **Sayılar:** "80.000" artık 80 değil 80.000 km (`parseTurkishInteger`; nokta yalnızca
  binlik ayırır, belirsiz "80.00" reddedilir). Doğrulayıcı kaydetmeyle aynı ayrıştırıcıyı
  kullanır. Formlar sunucu sınırlarını uygular (km ≤ 10.000.000, yıl, bakım aralığı,
  metin uzunlukları; `DomainRules.vehicleProblem`).
- **Kuyruk:** Hata türüne göre ayrılır (`core/application/failures.dart`): bağlantı,
  sonra dene, sürüm, sunucu reddi, cihaz. Kullanıcı gerektiren kayıt kenara alınır, arkası
  gönderilir. Gönderim sürerken eklenen kayıt aynı turda gider. Bekleyen değişikliği olan
  kayda yeni değişiklik bir sonraki sürümü bekler ve kuyruktaki hâlin üstüne kurulur
  (`_onTopOfQueued`; birleştirme kuralı altıncı oturumda değişti, aşağıya bakın). Öndeki değişiklik
  reddedilirse arkadakiler sunucudaki sürümle gider; sürüm çakışmasına düşerse onlar da
  bekler, başka cihazın değişikliğini ezmez. Km kontrolü kuyruktaki kayıtları da sayar.
  Ayarlar penceresi yalnızca gerçek sürüm çakışmasına "başka cihazda değişmiş" der.
- **Mesajlar:** "Invalid argument(s):" / "Bad state:" önekleri ve İngilizce Supabase
  mesajları kullanıcıya gitmez (`userMessage`, `authMessage`).
- **iOS yolu:** Belge ve fiş dosyaları, uygulama klasörü değişse de yeniden bulunur.
- **Sunucu:** `20261025000600_operation_receipts.sql` işlem kaydında içerik yerine özet ve
  makbuz tutar; işçi 90 günden eskiyi siler.
- Testlere çevrildi: `test/application/sync_queue_test.dart`, `failures_test.dart`,
  `test/ui/form_input_test.dart`, `long_content_layout_test.dart`,
  `test/domain/turkish_numbers_test.dart`, `receipt_parser_fuzz_test.dart`,
  `test/local/private_directory_test.dart`, `supabase/tests/security.mjs`.
  Ortak test düzeneği `test/support/controller_harness.dart`.
- **Düşük öncelikliler de kapatıldı:** taslaklar ayrı anahtarda (`drafts`); tuş başına
  hesabın tamamı yazılmaz, eski anlık görüntüdeki taslaklar bir kez taşınır. Fişten hiçbir
  alan okunamazsa form bunu söyler (`_readAnything`). Kırpma ekranı Türkçe, oran
  düğmeleri gizli. "Yeni kayıt" çekmecesi güvenli alanda. Seçilen yakıt günü hem cihazda
  hem İstanbul'da o güne düşer (`pickedDayMoment`). Serbest metinlerin sunucu sınırı var
  (`20261025000700_text_limits.sql`, NOT VALID) ve formlar aynı sınırı uygular. Düzenleme
  formları kuyruktaki son hâlle açılır ve bunu söyler (`latest`). `tool/env.ps1` çağıranın
  hata tercihini geri verir. Düzenleme formundaki fiş araması her tuşta tekrarlanmaz ve
  hesap yokken formu çökertmez.

## 25 Ekim 2026 — ikinci dış denetim düzeltmeleri (Claude, altıncı oturum)

Denetim raporu 10 bulgu verdi (dosyalar `work/audit-20261025`, Git dışı). Hepsi yeniden
üretildi ve düzeltildi; denetimin 10 tekrar testi artık geçiyor.

- **Geç gelen yenileme (P1):** Daha yeni bir yenilemeden ya da onaylanan bir gönderimden
  sonra gelen eski anlık görüntü uygulanmaz (`_refreshGeneration`, `_appliedWrites`).
  Böylece yeni kaydı ve cihazdaki fiş fotoğrafını silemez. Geride kalmış bir isteğin
  hatası da uygulamayı çevrimdışı göstermez.
- **Release derlemesi (P1):** R8, ML Kit'in kullanılmayan dil modellerinde duruyordu;
  `android/app/proguard-rules.pro` eklendi. Release imzası `android/key.properties`
  dosyasından okunur; dosya yoksa debug anahtarı kullanılır ve uyarı yazılır
  (`docs/native-config.md`). Codemagic artık release APK de derler. Gerçek yükleme
  anahtarı henüz yok.
- **Release'te fiş okuma (bu oturumda bulundu):** Derleme geçtikten sonra release APK
  emülatörde açıldı. ML Kit açılışta bileşen kayıtlarını oluşturamıyordu
  (`Could not instantiate ...CommonComponentRegistrar`), çünkü R8 tam modu bu
  sınıfların boş kurucusunu siliyordu. Fiş okuma `NullPointerException` ile düşüyordu.
  `ComponentRegistrar` kurucuları için keep kuralı eklendi. Yeni
  `tool/release-native-check.ps1`, yerel eklenti kontrollerini release uygulaması olarak
  emülatörde çalıştırır. Kural olmadan bu kontrol düşüyor, kuralla geçiyor.
- **Kuyruk (P2):**
  - Formlar kuyruktaki son hâlle açılır. Bu yüzden `shown` verilmeden yapılan kayıt olduğu
    gibi kaydedilir; çevrimdışı bir değişikliği geri almak (ör. eklenen notu silmek)
    artık kaybolmaz.
  - Form açıkken kuyruğa yeni bir değişiklik girerse, yalnızca formun açıldığı hâle
    göre değişen alanlar onun üstüne uygulanır. Sorun çözme de son hâlden kurulur.
  - Gönderim sürerken kaldırılan kayıt gönderilmez. Gönderilmekte olan kayıt
    kaldırılamaz; Ayarlar'da "Kaldır" düğmesi gizlenir.
  - Zincirin başı kaldırılınca arkadakiler bir sürüm geri çekilir ve kaldırılan
    değişikliğin alanları eski değerlerine döner; sahte sürüm çakışması olmaz.
  - 80 günden uzun bekleyen işlem kendiliğinden gönderilmez (sunucu makbuzu 90 gün
    tutar). "Yine de gönder" yeni işlem kimliği ve güncel sürümle gönderir; aynı kaydın
    arkadaki değişiklikleri de onunla bekler.
- **Seed (P2):** `seed.sql` fazladan beş parantez yüzünden hiç yüklenmiyordu.
  Düzeltildi; `supabase/tests/seed.mjs` dosyayı PGlite'ta yükleyip doğrular.
- **Koordinat (P2):** "NaN" ve "Infinity" kabul edilmez (`parseCoordinate`); yakıt
  formunda ve istasyon konum seçicisinde.
- **Dar ekran (P2):** 320×568, ×2 yazı ve çok büyük tutarlarda taşma yok. PanelRow'un
  sağ öğesi satırın en fazla %45'ini alır. Masraf göstergesinde pay ve tutar sığmazsa
  alt satıra iner. Normal içerikte görüntü değişmedi (golden'lar aynı).
- **Beyan tarihi (P3):** Motor ve yakıt seviyesi beyanı Türkiye gününe göre gösterilir
  (`momentDateText`); 00:30'da yapılan beyan önceki gün görünmez.
- **Bu oturumda ayrıca bulunan:** Fiş arşivi açılamadığında (hesap yok ya da arşiv
  kapalı) Ayarlar'daki fiş doğruluğu kartı çizim sırasında hata veriyordu. Arşiv
  yöntemleri artık reddi Future hatası olarak döndürür.
- **Düzeltilmeyenler:**
  - Web derlemesindeki CupertinoIcons yazı tipi uyarısı. Bir bağımlılıktan geliyor,
    uygulama bu simgeleri kullanmıyor; gidermek için `cupertino_icons` paketinin
    indirilmesi gerekir.
  - Büyük yazı düzeni: ≤360 px ve ×2 yazıda başlıklar kelime ortasından bölünüyor,
    320 px'de masraf grafiğinin ay etiketleri üst üste biniyor, uzun durum etiketi iki
    satıra iniyor. Bunlar taşma ya da çökme değil; ayrı bir iyileştirme işi.
- **Testler:**
  - `sync_queue_test.dart` (+7): form açıldıktan sonra kuyruğa giren düzenleme, geri alma
    (iki yoldan), zincir başını kaldırma, gönderim sırasında kaldırma, geç yenileme (iki
    test), 80 gün sınırı.
  - `form_input_test.dart`: NaN koordinat (2 test).
  - `form_details_test.dart`: bekleyen kayıt penceresi, beyan günü.
  - `long_content_layout_test.dart`: ×2 yazı ve sabit saat eklendi.
  - `integration_test/native_checks.dart`: özel klasör, SQLite, güvenli depo, çizilmiş
    fişle ML Kit okuma, gerçek hatırlatıcı zamanlama. Debug'da
    `native_plugins_test.dart`, release'te `tool/release-native-check.ps1` ile çalışır.
  - Her yeni kuyruk ve koordinat testinin, düzeltme geçici olarak geri alınınca düştüğü
    denendi.

## 29 Ekim 2026 — teslim öncesi kontrol (Claude, yedinci oturum)

Proje okul teslimi için yerelde çalışacak; kontrol buna göre yapıldı.

- **Tam kontrol:** format ve `flutter analyze` temiz; `flutter test` 249 geçti, 2 atlandı.
  PGlite'ta yedi migration, smoke, `security.mjs` (54) ve `seed.mjs` geçti. Temizlik işçisinde
  `deno check/lint/fmt` ve `worker_auth.mjs` geçti.
- **Emülatör (API 30):** `local_flow_test` ve `native_plugins_test` geçti; R8'li release native
  kontrolü geçti. Release AAB derlendi (80,3 MB, targetSdk 36, 64-bit `.so` dosyaları 16 KB
  hizalı, debug anahtarıyla imzalı). `GARAJ_PREVIEW=true` ile release APK emülatörde açıldı;
  araç ekleme, form doğrulaması, düzenleme ve yeniden başlatma sonrası veri denendi.
- **Web önizlemesi:** release derlemesi ve `flutter run -d web-server` (debug) tarayıcıda
  elle denendi: araç → yakıt → masraf toplamı → sayfa yenileme. Konsolda uygulama hatası yok.
  CanvasKit gstatic'ten yüklendiği için web önizlemesi internet ister.
- **Temiz kopya:** yalnızca Git'in dışlamadığı 220 dosyayla `pub get`, analiz, 249 test ve web
  derlemesi geçti.
- **Düzeltilen:** `tool/release-native-check.ps1` `--no-pub` kullanıyordu. Flutter 3.47 bu
  bayrakla eklenti kaydını release için yeniden üretmez; debug bir koşudan kalan kayıt
  `IntegrationTestPlugin` içerdiği için derleme düşüyordu. Bayrak kaldırıldı. `tool/env.ps1`
  kardeş `tools` klasörü yoksa ortam değişkenlerine dokunmuyor. README'ye başka bilgisayarda
  çalıştırma bölümü eklendi.
- **Teslim:** `work/teslim/` altında proje raporu (PDF ve kaynak HTML) ve kaynak zip'i. Rapor
  görüntüleri `test/design/design_capture_test.dart` ile güncel koddan üretildi.
- **Mağaza için açık kalanlar** değişmedi: release imza anahtarı, uygulama simgesi (varsayılan
  Flutter logosu), gizlilik politikası, Supabase projesi, iOS derlemesi.

## 2 Aralık 2026 — sunum için kapsam sadeleştirme (Claude, sekizinci oturum)

Üç kişilik okul projesinin sunumunu kolaylaştırmak için anlatması ve derlemesi en zor
kısımlar çıkarıldı. Plan, kullanıcının taslağı ve bir dış inceleme yorumuyla netleştirildi.
Her adımdan sonra `flutter analyze` ve `flutter test` yeşil tutuldu.

- **Fiş okuma (OCR) kaldırıldı:** `lib/features/fuel/` (ML Kit, belge tarayıcı, kırpma,
  yerel fiş arşivi, doğruluk raporu, okuma sorunu paylaşımı), "Fiş tara" menüsü,
  Ayarlar'daki fiş arşivi, formdaki fiş ve plaka önerisi, `DomainRules.plateKey` /
  `vehicleForPlate`. Paketler: `google_mlkit_text_recognition`, `cunning_document_scanner`,
  `image_cropper`, `share_plus`. `proguard-rules.pro`, `UCropActivity` ve kamera izni
  metni gitti.
- **Harita ve konum kaldırıldı:** istasyon konum seçici, aday sıralaması, harita kartı,
  yol tarifi, `parseCoordinate`, `RecentStation.hasLocation`. Paketler: `google_maps_flutter`,
  `geolocator`, `geocoding`, `url_launcher`. Konum izinleri, Gradle/AppDelegate'teki Maps
  anahtar kodu, `GarajDartDefines` ve kullanılmayan `assets/map/` silindi.
- **Ekspertiz arayüzden çıkarıldı:** Aracım'daki bölüm ve yükle/görüntüle/sil, `file_picker`,
  belge açan native `openDocument` ve FileProvider. Veri modeli, senkron, backend tabloları,
  RPC ve `appraisals` bucket'ı korundu.
- **Testler ve araçlar:** golden testleri, `local_flow_test` dışındaki cihaz testleri,
  `test_driver/`, `flutter_driver`, `dart_test.yaml`, `tool/`, `codemagic.yaml` ve
  `.vscode`'daki makineye bağlı SDK yolu kaldırıldı. Kullanılmayan 134 ARB anahtarı
  silindi; yaklaşık 40'ı eski tasarımdan beri zaten kullanılmıyordu.
- **Davranış değişiklikleri:**
  - Tutar/litre ayrıştırıcı `turkish_numbers.dart`'a taşındı ve harf onarımı kaldırıldı:
    "1O0", "12,4O", "₺100" artık reddedilir; ayraç kuralları ve kuruş/mililitre kesinliği aynı.
  - İstasyon alanı boşken aracın son 5 istasyonu öneri olarak çıkar. Yazılan ad tek
    kayıtlı istasyonla eşleşirse o kullanılır (boşluk, büyük/küçük harf ve Türkçe karakter
    farkı gözetilmez; `DomainRules.stationsNamed`). Birden çok eşleşmede kayıt durur,
    eşleşenler listelenir ve kullanıcı seçer.
  - Yerel önizleme Android/iOS'ta bildirim izni ister ve hatırlatıcı planlar. Web ve
    masaüstünde `requestPermission` "sorulacak izin yok" anlamında true döner.
  - Giriş ekranı faydaları ve Özet'in alt satırı artık fiş vaat etmiyor.
- **Testlerde:** fiş testleri silindi. Fiş fotoğrafı da doğrulayan dört controller testi ve
  bir kuyruk testi silinmek yerine fiş satırları çıkarılarak korundu. Eklenenler: sayı
  ayrıştırıcının kabul/red durumları, `test/domain/station_names_test.dart` (5), istasyon
  önerisi/eşleşme/çoklu şube UI testleri (3), önizleme bildirimleri (2). Önizleme
  bildirim testlerinin eski koşulla düştüğü denendi. `local_flow_test` her koşuda benzersiz
  istasyon adı kullanır; emülatördeki test hesabında eski koşulardan kalan aynı adlı
  istasyonlar onu durdurmaz.
- **Eski kurulum kararı:** sunum temiz kurulumla yapılır. Yerinde güncellemede kayıtlar
  korunur; eski fiş fotoğrafları (`receipts/`), aynı SQLite dosyasındaki `receipt:*`
  kayıtları ve güvenli depodaki bir anahtar okunmadan kalır. Geçiş kodu yazılmadı,
  SQLite dosyası topluca silinmez; uygulamayı kaldırmak ya da "Hesabı sil" temizler.
- **Rapor** (`work/teslim/rapor-kaynak/`, `work/teslim/Garaj-Proje-Raporu.pdf`): ekran
  görüntüleri uyarlanmış tasarım testiyle açık ve koyu temada yeniden alındı
  (`work/teslim/ekran-acik`, `ekran-koyu`); "Fiş okuma hattı" yerine "Yakıt kaydı kuralları"
  bölümü yazıldı; sayılar, test tablosu ve proje yapısı yenilendi. PDF headless Edge ile
  basıldı. Tasarım testi (`test/design/`) görüntüler alındıktan sonra silindi.
- **Commit kiti** (`work/teslim/commit-kiti`, `Garaj-Web-Yukleme`, zip'ler): GitHub'da 1A–3C
  yüklü olduğu için iki yol var. Devam yolu D1 (A) → D2 (C) → D3 (B) düzeltmeleriyle başlar,
  sonra 4A–8C gelir; boş depo yolu 1A–8C'dir. Dağılım kişi başı 8 commit (devam yolunda
  ayrıca birer D commit'i). D1, GitHub'daki hâli `adimlar/baslangic-3C-manifest.txt` ile
  denetler (116 dosya; elle oluşturulan 6 nokta dosyasında yalnızca varlık). İki yol da
  geçici depolarda kitin kendi betiğiyle baştan oynatıldı: her commit'ten sonra analiz
  temiz, bölüm sonlarında testler geçti, son ağaç teslim klasörüyle aynı. İlk denemede
  `adim.ps1`'de `$Yol` parametresiyle çakışan bir değişken bulundu ve düzeltildi.
  GitHub'daki depo buradan görülemedi; ekip 3C SHA'sını `REHBER.md`'ye yazacak.
- **Eski kit ve rapor** `work/teslim/eski-2026-10-30/` altında değişmeden duruyor.

## Son doğrulama durumu

| Alan | Doğrulanan durum / devam eden iş |
| --- | --- |
| Tüm depo testleri | **202 geçti** (2 Aralık 2026, Windows): `flutter test --no-pub`. Alan kuralları, Türkçe sayılar, istasyon adları, yerel depo, uzak katman, durum yöneticisi ve kuyruk, bildirim planlayıcı, arayüz ve erişilebilirlik testleri |
| Kritik regresyonlar | Hesap/taslak izolasyonu, gecikmiş hesap yanıtları, kayıp yanıt/idempotency, eski sürümün yeniyi ezmemesi, okuma/sorun/ekspertiz/silmede sürüm yenileme, kuyruk sürümü ve art arda geri alma (`sync_queue_test.dart`), oturum kaybında formların kapanması, çevrimdışı ve önizleme açılışında hatırlatıcı planı, eşzamanlı SQLite yazımı |
| Remote adapter | **6 test geçti**; payload, enum, sayfalama ve kuruş/null alanları. Gerçek Supabase bağlantısı değildir |
| Statik analiz | `flutter analyze` tüm depoda **sorun yok**; `dart format --set-exit-if-changed lib test integration_test` temiz |
| Backend | Bu oturumda değişmedi. **Yedi migration PGlite** üzerinde uygulandı; smoke, `security.mjs` (54 kontrol) ve `seed.mjs` geçti (25 Ekim 2026). Gerçek pgTAP, iki bağlantılı yarış testi ve Supabase CLI çalıştırılmadı |
| Cleanup işçisi | Bu oturumda değişmedi; tip denetimi, `deno lint`, `deno fmt --check` ve `worker_auth.mjs` geçti (25 Ekim 2026); canlı Storage/Auth silme denenmedi |
| Android ve web derleme | Debug APK (x64), R8'li release APK (x64, 25,0 MB; özel R8 kuralı yok) ve `flutter build web` derlendi (2 Aralık 2026). `key.properties` olmadığı için release debug anahtarıyla imzalı. Web tarayıcıda elle denenmedi |
| Android emülatör (API 30, x64) | **Uçtan uca test geçti** (2 Aralık 2026): `integration_test/local_flow_test.dart`. **Release APK'da bildirim teslimi doğrulandı:** temiz kurulum → yerel önizleme → araç (muayene yarın) → hatırlatıcı açık; `dumpsys alarm` 3 Aralık 09:00 alarmını gösterdi, saat 21:00'e alınınca "Muayene zamanı geldi" bildirimi geldi (`work/teslim/bildirim-teslimi-emulator.png`). İstenen izinler: internet, bildirim, açılışta başlama, ağ durumu, titreşim; kamera ve konum yok. API 30'da bildirim izni varsayılan açık olduğundan izin penceresi görülmedi; Android 13+ penceresi denenmedi |
| Gerçek Android/iPhone | Bildirim teslimi, yedekleme ve bulut uçtan uca kabulü tamamlanmadı |
| iOS | Doğrulama hedefi (sonuç ancak Mac'teki koşudan sonra yazılır): `flutter pub get`, `flutter analyze`, `flutter test`, simülatörde `flutter run` ve hatırlatıcı açılınca izin penceresi. `AppDelegate.swift` ve `Info.plist` değişiklikleri Windows'ta derlenemedi |

Testlerin çoğu sahte yerel/remote servislerle istemci kurallarını doğrular. Canlı Supabase Auth/Storage, pg_cron veya iki gerçek PostgreSQL bağlantısı yerine geçmez.

## Ortam ve komutlar

Flutter **3.47.7 stable**, Dart **3.13.5**, JDK 21 kullanılıyor. Android SDK/build/emülatör araçları komut satırından kuruldu; Android Studio kurulmadı. FVM çalıştırıcısı varsayılmamalı; `.fvmrc` sürüm kaydıdır. Bu bilgisayarda SDK ve önbellekler `C:\Users\user\Documents\Codex\tools` altındadır. `tool/env.ps1` kaldırıldı; aynı ortam her yeni PowerShell oturumunda şöyle kurulur:

```powershell
$t = 'C:\Users\user\Documents\Codex\tools'
$env:PUB_CACHE = "$t\pub-cache"
$env:GRADLE_USER_HOME = "$t\gradle-cache"
$env:ANDROID_HOME = "$t\android-sdk"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ANDROID_USER_HOME = "$t\android-user"
$env:ANDROID_AVD_HOME = "$t\android-user\avd"
$env:Path = "$t\flutter\bin;$t\android-sdk\platform-tools;$t\android-sdk\emulator;" + $env:Path
Set-Location -LiteralPath 'C:\Users\user\Documents\Codex\garaj'
```

Kontroller ve çalıştırma:

```powershell
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test --no-pub
flutter run -d emulator-5554
```

Bellek/disk baskısı yaşandı: UI testleri ve büyük native derlemeleri eşzamanlı başlatmayın. SDK ve önbellekleri sırf yeniden başlamak için silmeyin. `work` logları ve SDK'lar Git'e girmez. İlk native derlemeler Gradle/Android dosyaları indirebilir; ağ hatasını iş kuralı testi hatası saymayın.

## Dış bağımlılıklar ve kabul sınırları

1. **Supabase projesi henüz yok.** URL ve public anon/publishable key gerekli. `config/development.example.json` dosyasından Git dışı `config/development.json` oluşturulmalı. Önce geliştirme projesinde migration/pgTAP, RPC, Auth kodu ve Storage doğrulanmalı. Özel SMTP ve cleanup secret/Vault/cron kurulumu ayrıca gereklidir. Ayrıntılar `docs/backend.md`.
2. **Apple erişimi yok.** macOS/Xcode derlemesi, gerçek iPhone/TestFlight ve imzalama gerekli. iOS kontrolü sunum öncesinde Mac'te yapılacak.
3. PDF/CSV **dışa aktarma**, İngilizce, parça değişim aralığı takibi, tüketim/km maliyeti tahmini, ayrı LPG seviyesi, MTV ve OBD-II onaylı planda sonraki sürümdedir. Fiş okuma, harita/konum ve ekspertiz arayüzü kapsam dışıdır (yukarıdaki 2 Aralık bölümü). Çevrimdışı önbellek/taslak/kuyruk kodlandı; gerçek telefon/uçak modu kabulü ayrıca yapılmalıdır.
4. Yayın için gizlilik/KVKK, mağaza varlıkları, release imzaları, TalkBack/VoiceOver ve yedekleme testleri tamamlanmalıdır.

## Sonraki ajanın ilk adımları

1. `git status`, `git log`, bu belge ve son `work` loglarını okuyun. Çalışma `devam/plan-uygulama` dalında. Commitlenmemiş değişiklik varsa kullanıcı onayıyla kaydedin.
2. Başlamadan aynı klasörde başka bir ajanın çalışmadığından emin olun.
3. Tek tam kontrol: format, `flutter analyze`, `flutter test --no-pub`. Ardından emülatörde `integration_test/local_flow_test.dart` (komut README'de). Android yerel ayarlarına ya da eklentilere dokunulduysa release APK'yı derleyip emülatörde açın.
4. Commit kiti `work/teslim/` altındadır; GitHub'da 1A–3C yüklüdür, devam yolu D1–D3 düzeltmeleriyle başlar (`work/teslim/commit-kiti/COMMIT-PLANI.md`).
5. Supabase/Apple/SMTP erişimleri gelince `docs/backend.md` ve `docs/native-config.md` adımlarını uygulayın. Gerçek sırları kaynak veya sohbet çıktısına koymayın.
6. Yeni sonuçları bu belgeye tarih/komutla yazın.

Yeni oturum için başlangıç mesajı:

> `C:\Users\user\Documents\Codex\garaj` projesinden devam et. Önce `AGENTS.md`, `docs/DEVAM.md` ve `docs/approved-plan.md` dosyalarını oku. Son derleme/test durumunu doğrula; tamamlanan işi baştan kurmadan kalan Android cihaz, iOS ve servis kabul işlerini sürdür.
