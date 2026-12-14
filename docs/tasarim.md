# Garaj tasarım sistemi — "Gösterge"

Bu belge uygulamanın görsel dilini tanımlar. Kaynak kod: `lib/core/theme/garaj_theme.dart`
(belirteçler, yazı ölçeği, bileşen temaları) ve `lib/core/widgets/garaj_widgets.dart`
(ortak bileşenler). Ekranlarda sabit renk ya da yazı boyutu yazılmaz; her değer bu iki
dosyadan gelir.

## İlkeler

1. **Önce durum.** Özet ekranı kaydırmadan iki soruyu yanıtlar: araç iyi mi, sırada ne var.
   Başlık bir slogan değil, durumun kendisidir ("Her şey yolunda", "3 konu dikkat istiyor").
2. **Renk anlam taşır.** Arayüz nötrdür. Vurgu rengi (mavi) yalnızca eylemlerde kullanılır:
   düğme, bağlantı, seçili sekme. Yeşil, amber ve kırmızı yalnızca durum bildirir; bir durum
   asla yalnız renkle verilmez, yanında sözcük (`StatusPill`) bulunur.
3. **Sayılar göstergedir.** Kilometre, para ve geri sayımlar Space Grotesk ile, sabit
   genişlikli rakamlarla (`tnum`) yazılır. Etiketler sessiz kalır.
4. **İki tema.** Açık tema gündüz pompa başında okunurluk için, koyu tema gece kullanımı
   için ayrı ayrı ayarlanmıştır; biri diğerinin tersi değildir. Varsayılan telefonun
   ayarıdır; Ayarlar › Görünüm'den Sistem / Açık / Koyu seçilir (cihaza kaydedilir).
5. **Okunur ve dokunulur.** Hiçbir metin 12 px'in altında değildir. Her dokunma alanı en az
   48 dp'dir. Metin renkleri her iki temada her zeminde en az 4,5:1 kontrast verir.
6. **Yerel kimlik.** Araç adı Türkiye'de plakadır: `PlateBadge` beyaz zemin, siyah çerçeve
   ve mavi TR şeridiyle plakayı çizer. Türkçe büyük harf için `trUpper` kullanılır
   (i → İ, ı → I).

## Renk belirteçleri

| Belirteç | Açık | Koyu | Kullanım |
|---|---|---|---|
| `canvas` | `#F2F4F6` | `#0E1113` | Sayfa zemini |
| `surface` | `#FFFFFF` | `#161A1E` | Kart, sayfa altı, alt çubuk |
| `raised` | `#EEF1F4` | `#1F252A` | Bir kat yukarı: seçili segment, ikon kuyusu (koyuda giriş alanı) |
| `line` | `#DCE1E6` | `#2B3238` | Kıl çizgi ve ayırıcı |
| `ink` | `#121619` | `#EEF2F4` | Ana metin |
| `inkMuted` | `#5A6570` | `#9BA6AE` | İkincil metin |
| `accent` / `onAccent` | `#2D5BD8` / beyaz | `#7FA8FF` / `#0B1A33` | Yalnızca eylemler |
| `ok` | `#187A4A` | `#4FD18B` | Normal |
| `warn` | `#8F5300` | `#F3B94D` | Yaklaşıyor |
| `danger` | `#C42B2B` | `#FF7B7B` | Gecikti, silme |
| `info` | `#1F6FB2` | `#6FC3FF` | Bilgi notu |

Tonlu dolgular `palette.soft(renk)` ile üretilir (koyu %16, açık %10). Masraf kategorileri
için ayrı, birbirinden net ayrışan sekiz renk vardır (`palette.category(key)`): yakıt mavi,
bakım camgöbeği, sigorta mor, vergi pembe, otopark turuncu, yıkama yeşil, ceza kırmızı,
diğer gri. Plaka renkleri iki temada aynıdır (`PlateColors`).

## Yazı ölçeği

| Rol | Yazı tipi | Boyut | Nerede |
|---|---|---|---|
| `displayLarge` | Space Grotesk 600 | 44 | Bakıma kalan |
| `displayMedium` | Space Grotesk 600 | 34 | Dönem toplamı |
| `displaySmall` | Space Grotesk 600 | 24 | Metrik kutuları |
| `headlineMedium` | Inter 700 | 26 | Sayfa başlığı |
| `headlineSmall` | Inter 700 | 22 | Sayfa altı ve iletişim kutusu başlığı |
| `titleLarge` | Inter 600 | 19 | Üst çubuk başlığı |
| `titleMedium` | Inter 600 | 16 | Bölüm başlığı |
| `titleSmall` | Inter 600 | 15 | Satır başlığı |
| `bodyLarge` / `bodyMedium` | Inter 400 | 16 / 15 | Metin |
| `bodySmall` | Inter 400 | 13 | İkincil metin (`inkMuted`) |
| `labelLarge` / `labelMedium` | Inter 600 | 15 / 13 | Düğme, etiket |
| `labelSmall` | Inter 600, +0,6 aralık | 12 | Üst etiket (büyük harf, `trUpper`) |

Ölçülen değerler için `TextStyle.measurement` uzantısı Space Grotesk'e ve sabit genişlikli
rakamlara geçirir.

## Ölçüler

- 4'lük ızgara. Sayfa kenarı 16, kart içi 16, bölüm başlığı üstü 28.
- Yarıçap: kart 18, düğme ve alan 14, çip 10, durum etiketi tam yuvarlak.
- Koyu temada gölge yoktur; katmanlar zemin tonu ve kıl çizgiyle ayrılır. Açık temada
  kartlar ek olarak çok hafif bir gölge alır (beyaz üstüne beyazda ikinci ipucu).

## Bileşenler

- `PanelCard`: tek kap stili. `PanelList` + `PanelRow`: kıl çizgiyle ayrılmış, en az 56 dp
  satırlar.
- `StatusPill(etiket, tone:)`: durum sözcükle ve renkle. `InfoNote`: forma eklenen kısa
  açıklama ve uyarı.
- `ToneIcon`: tonlu kuyu içinde ikon. `EmptyState`: boş durum ve tek eylem.
- `PlateBadge`: Türk plakası; büyük yazıda en fazla 1,3 kat büyür.
- `MetricTile`: etiket, ölçü, açıklama.
- `TickMeter`: bakım aralığını çentikli bir gösterge olarak çizer. Dolu çentikler kullanılan
  payı, uzun çentik bugünü gösterir. Özet'te km ve süre için iki ayrı gösterge vardır; önce
  dolacak olan (ikisi de dolduysa daha çok aşılan) parlak çizilir ve büyük yazıyla öne çıkar.
- `ExpenseDonut`: kategori dağılımı; yanında oranları okutan çubuklu açıklama bulunur.
- Formlar: Kaydet düğmesi altta sabittir ve klavyenin üstünde kalır. Kaydetme hatası
  düğmenin hemen üstünde çıkar; liste başında kalsa uzun formda görülmez. Formlar tam ekran
  açılır ve alt çubuğu örter; oturum düşerse kendiliğinden kapanır. Kısa alanlar sığdığında
  yan yana durur (`pair`).

## Hareket

Gösterge ve donut dolarak açılır. Sayfa bölümleri ilk açılışta sırayla belirir; gecikme
sekizinci bölümden sonra artmaz. Sistemde "animasyonları kaldır" açıksa hepsi kapanır
(`reduceMotion`). Bulanıklık (blur) bilerek kullanılmaz: düşük donanımda maliyetlidir ve
okunurluğa katkısı yoktur.

## Doğrulama

- `test/ui/accessibility_test.dart`: iki paletin tüm metin ve zemin çiftleri için kontrast
  (≥ 4,5:1), yazı ölçeğinde 12 px alt sınırı, dört ana ekranda (1× ve 2× yazı) ve formlarda
  dokunma alanı ile etiket kılavuzları, grafiklerin ekran okuyucu etiketleri.
- `test/ui/garage_ui_test.dart` ve `long_content_layout_test.dart`: ana ekranlar 320–430 px
  genişlikte, 1×–2× yazı ölçeğinde ve uzun içerikle taşmadan çizilir.
