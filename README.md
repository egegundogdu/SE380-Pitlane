# Garaj

Flutter ile Android/iOS için geliştirilen Türkçe araç bakım, yakıt ve masraf takip uygulaması. Açık ve koyu tema, çoklu araç, bakım ve belge hatırlatıcıları, çevrimdışı kayıt kuyruğu ve Supabase bağlantı katmanı içerir.

Başka bir oturumda devam etmek için [docs/DEVAM.md](docs/DEVAM.md), [AGENTS.md](AGENTS.md) ve [onaylı planı](docs/approved-plan.md) okuyun. Güncel test/cihaz/bulut kabul durumu DEVAM dosyasındadır; onaylı planın ve mağaza yayınının tamamı bitmiş değildir.

## Ortam

- **Flutter 3.47.7 veya üstü** (Dart 3.13.5+) PATH'te olmalı; `flutter doctor` ile kontrol edin.
- Android için Android SDK ve bir emülatör ya da USB hata ayıklaması açık bir telefon.
- iOS için macOS, Xcode ve CocoaPods.
- İlk kurulum internet ister: paketler ve Gradle/CocoaPods bileşenleri indirilir.

Geliştirme bilgisayarındaki taşınabilir SDK düzeni ve ortam değişkenleri [docs/DEVAM.md](docs/DEVAM.md) içindedir.

## Çalıştırma

Supabase gerekmez: uygulama **yerel önizleme** modunda açılır, veriler yalnızca o cihazda veya tarayıcıda tutulur.

```sh
flutter pub get
flutter run
```

- Debug derlemede giriş ekranında "Yerel önizlemeyi aç" düğmesi çıkar. Cihaz seçmek için `flutter devices` ve `flutter run -d <kimlik>` kullanın.
- Web: `flutter run -d chrome`. Web önizlemesi CanvasKit'i internetten yükler. Bildirimler yalnızca Android/iOS'ta çalışır.
- Telefona kurulacak APK: `flutter build apk --release --dart-define=GARAJ_PREVIEW=true`. Çıktı `build/app/outputs/flutter-apk/app-release.apk` olur. Release derlemesinde `GARAJ_PREVIEW=true` verilmezse uygulama giriş ekranında kalır.
- **Sunum temiz kurulumla yapılır.** Fiş okumalı eski sürüm kuruluysa önce kaldırın. Yerinde güncellemede araç, yakıt, bakım ve masraf kayıtları korunur; eski fiş fotoğrafları ve okuma kayıtları uygulamanın özel klasöründe okunmadan kalır. Uygulamayı kaldırmak ya da Ayarlar'daki "Hesabı sil" bunları temizler.

## Testler

```sh
flutter analyze
flutter test
```

`flutter test` yalnızca `test/` klasörünü çalıştırır: alan kuralları, Türkçe sayı ayrıştırma, yerel depo, uzak katman, durum yöneticisi ve gönderim kuyruğu, bildirim planlayıcı ve arayüz testleri.

İsteğe bağlı uçtan uca test emülatör veya cihaz ister ve normal kontrollerde çalışmaz. Önizleme hesabıyla araç → elle yakıt → masraf toplamı → çıkış → yeniden açılışta verinin korunmasını dener:

```sh
flutter test integration_test/local_flow_test.dart -d <cihaz> --dart-define=PREVIEW_USER_ID=00000000-0000-4000-8000-000000000099
```

Model/JSON ya da ARB değişikliğinden sonra üretilen dosyaları yenileyin:

```sh
dart run build_runner build --delete-conflicting-outputs
flutter gen-l10n
```

`pubspec.lock` depoda tutulur.

## Gerçek servis bağlantısı

Supabase projesi henüz yok. Proje sağlanınca önce [backend kurulumunu](docs/backend.md) tamamlayın: migrationlar, Auth e-posta kodu, özel Storage, temizlik işçisi ve scheduler. İlk dış kullanıcıdan önce özel SMTP gerekir.

`config/development.example.json` dosyasını Git'in dışladığı `config/development.json` adıyla kopyalayın (Windows'ta `Copy-Item`) ve kendi geliştirme projenizin değerleriyle doldurun:

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT.supabase.co",
  "SUPABASE_ANON_KEY": "YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY",
  "GARAJ_PREVIEW": false
}
```

```sh
flutter run --dart-define-from-file=config/development.json
```

Mobil uygulama public anon/publishable key kullanır. `service_role`, cleanup secret veya kişisel verileri Git'e koymayın. Release imzası ve bildirim ayarları [native-config.md](docs/native-config.md) içindedir.

## Kapsam

- Yakıt kaydı elle girilir: tutar, litre, litre fiyatı ve istasyon/şube. Alan boşken aracın son 5 istasyonu öneri olarak çıkar. Yazılan ad tek bir kayıtlı istasyonla aynıysa o istasyon kullanılır; aynı adda birden fazla istasyon varsa kullanıcı listeden seçer ya da şubeyi de yazar.
- Fiş okuma (OCR), Google Haritalar/konum ve ekspertiz arayüzü sunum için kapsam dışında bırakıldı. Ekspertiz arayüzden çıkarıldı; veri ve senkron desteği korundu.

## Veri sınırları

- Para tam sayı kuruş; Dart yakıt hacmi binlik litre birimidir. Tutar ve litre alanları yalnızca rakam, nokta, virgül ve boşluk kabul eder; harfleri rakama çevirmez.
- Araç fotoğrafı özel Storage kullanır. Cleanup işçisi ve cron kurulumu üretimde silme kabulünün parçasıdır.
- Bekleyen kayıtlar rapor toplamlarına karıştırılmaz. İşlem kimliği tekrarda korunur; sürüm çakışması kullanıcıya sunulur.
- Motor durumu ve yakıt seviyesi kullanıcı beyanıdır; bakım uyarıları motor teşhisi üretmez.

Kod girişleri: `lib/core/domain`, `lib/core/application/garage_controller.dart`, `lib/core/data`, `lib/features/vehicle/presentation/record_forms.dart`, `lib/features/dashboard/presentation`, `supabase/migrations`.
