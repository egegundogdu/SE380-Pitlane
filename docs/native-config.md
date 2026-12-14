# Native ayarlar: release imzası ve bildirimler

Android minimum SDK 24, iOS minimum sürüm 16.0'dır. iOS Podfile,
Runner Debug/Profile/Release hedefleri ve AppFrameworkInfo aynı minimum sürümdedir.
Windows üzerinde iOS derlemesi yapılmaz; iOS doğrulaması macOS/Xcode ve gerçek iPhone
üzerinden yapılır.

Uygulamanın kendi native kodu küçüktür. Android `MainActivity.kt` ve iOS
`AppDelegate.swift`, `garaj/device_storage` kanalında iki çağrı sunar: hesabın özel
klasör yolu (`privateDirectory`) ve dosyayı yedeklemeden dışlama
(`excludeFromBackup`). Harita, konum, kamera ya da belge açma için native kod, anahtar
veya izin yoktur. Araç fotoğrafı galeriden seçilir (`image_picker`).

## Android release imzası

Release imzası Git'e girmeyen `android/key.properties` dosyasından okunur. Yollar
`android/` klasörüne göredir; mutlak yol da olur:

```properties
storeFile=C:/Users/<kullanici>/anahtarlar/garaj-upload.jks
storePassword=<anahtar deposu parolası>
keyAlias=upload
keyPassword=<anahtar parolası>
```

Anahtar JDK `keytool` ile bir kez üretilir:

```powershell
keytool -genkey -v -keystore C:/Users/<kullanici>/anahtarlar/garaj-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Dosya yoksa release derlemesi debug anahtarıyla imzalanır ve Gradle bunu uyarı olarak
yazar. Böyle bir APK test için kurulabilir, mağazaya yüklenemez. `key.properties`, `*.jks`
ve `*.keystore` `.gitignore` içindedir. Anahtar ve parolalar sohbete, loglara ya da
kaynağa yazılmaz; anahtarın yedeği güvenli bir yerde tutulur. Google Play App Signing
kullanılırsa bu anahtar yükleme anahtarıdır.

Flutter release derlemesinde R8 küçültmesi açıktır. Projeye özel R8 kuralı gerekmez;
yalnızca ML Kit için tutulan `proguard-rules.pro` fiş okumayla birlikte kaldırıldı.
R8 hataları yalnızca release derlemesinde görünür. Bir eklenti eklenince release APK'yı
derleyip emülatörde açın ve temel akışı deneyin.

## Yerel bildirimler

Android'de POST_NOTIFICATIONS ve RECEIVE_BOOT_COMPLETED izinleri, scheduled/boot
receiver'ları ve core-library desugaring yapılandırılmıştır. Servis inexact zamanlama
kullanır; exact-alarm izni gerekmez. iOS AppDelegate UNUserNotificationCenter
delegate'ini FlutterAppDelegate'e bağlar.

Başlatma izin istemez. Kullanıcı araç hatırlatıcılarını açtığında izin istenir.
Servis cihazın saat dilimini kullanır; uygun takvim günlerinde yerel 09:00 için
planlar. Kilometre uyarıları aynı bakım dönemi boyunca sabit haftalık döngüye
bağlanır. Çıkış/hesap silme tüm bekleyen bildirimleri iptal eder.

Yerel önizleme de Android ve iOS'ta izin ister ve hatırlatıcı planlar; bulut bağlantısı
gerekmez. Web ve masaüstünde native servis işlem yapmaz: hatırlatıcıyı açmak bir ayar
olarak kaydedilir, bildirim kurulmaz.

Teslimatı denemek için (emülatör, release APK):

1. `flutter build apk --release --dart-define=GARAJ_PREVIEW=true` ile derleyip kurun,
   yerel önizlemeyi açın.
2. Bir araca yarın tarihli bir belge (ör. muayene) girin ve Aracım'da servis
   hatırlatıcılarını açın. Android 13 ve üstü izin sorar.
3. `adb shell dumpsys alarm` çıktısında uygulamanın 09:00 alarmı görünür.
4. Emülatör saatini o 09:00'ın ötesine alın; bildirim çekmecesinde hatırlatma görünür.

Bildirimler 09:00'da geldiği için sunumda göstermek isteniyorsa cihaz saati önceden
ayarlanmalıdır. Gerçek cihaz kabulü: izin reddi/açma, araç anahtarını kapatma, yeni
bakım sonrası eski uyarı iptali, Android yeniden başlatma ve iPhone foreground/background
teslimatı.
