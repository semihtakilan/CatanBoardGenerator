# App Store'a çıkış

Board Night'ı App Store'a göndermek için gerekenler bu klasörde. Uygulamanın kendisi
hazır: paket kimliği, gizlilik bildirimi, şifreleme beyanı, ikon ve iki dil yerinde.

| Bilgi | Değer |
|---|---|
| Uygulama adı | Board Night (iki dilde de aynı) |
| Paket kimliği (Bundle ID) | `com.semihtakilan.boardnight` |
| SKU (önerilen) | `boardnight-ios` |
| Ana dil | English (U.S.), ek dil: Turkish |
| Cihaz | Yalnızca iPhone, dikey, iOS 17 ve üstü |
| Sürüm | 1.0 |

Paket kimliği ilk yüklemeden sonra değiştirilemez. Başka bir kimlik istiyorsan
uygulama kaydını açmadan önce `project.pbxproj` içindeki `PRODUCT_BUNDLE_IDENTIFIER`
değerlerini değiştir.

Uygulamanın eski adı "Ada Kur", eski kimliği `com.semihtakilan.adakur` idi. O adla bir
şey açtıysan silmen gerekmez:

- *Eski kimliği kaydettiysen:* kullanılmadan kalabilir ya da Identifiers listesinden
  silebilirsin. Yenisini 1. adımdaki gibi kaydet.
- *Eski adla uygulama kaydı açtıysan:* App Store Connect → uygulama → App Information
  altında adı "Board Night", Bundle ID'yi yeni kimlik yap. Bundle ID, ilk derleme
  yüklenene kadar değiştirilebilir. SKU değişmez ama onu yalnızca sen görürsün.

## 1. Hesapta yapılacaklar

1. **Kimliği kaydet.** developer.apple.com → Certificates, Identifiers & Profiles →
   Identifiers → "+" → App IDs → App. Bundle ID: *Explicit*, `com.semihtakilan.boardnight`.
   Ek yetenek (capability) işaretleme.
2. **Uygulama kaydını aç.** App Store Connect → Apps → "+" → New App. Platform iOS,
   ad "Board Night", ana dil English (U.S.), yukarıdaki paket kimliği, SKU
   `boardnight-ios`. Ad başka bir uygulamada kullanılıyorsa App Store Connect burada
   söyler (mağaza aramasında bu adla uygulama çıkmadı, ama kesin cevap bu adımdadır).
   Alınmışsa mağaza adı olarak "Board Night: Island Setup" yaz; telefondaki ad yine
   "Board Night" kalır.
3. **API anahtarı al.** App Store Connect → Users and Access → Integrations →
   App Store Connect API → Team Keys → "+". Erişim için "App Manager" yeterli olmalı;
   imzalama adımı yetki hatası verirse "Admin" gerekir. İndirilen `AuthKey_XXXXXXXXXX.p8`
   dosyasını şuraya koy (depoya **koyma**, bir kez indirilebilir):

   ```
   ~/.appstoreconnect/private_keys/AuthKey_XXXXXXXXXX.p8
   ```
4. **Üç değeri not et:** Key ID, Issuer ID (aynı sayfada) ve Team ID
   (developer.apple.com → Membership details).
5. **Gizlilik ve destek sayfasını yayınla.** Depoda Settings → Pages → "Deploy from a
   branch" → dal `initial-import`, klasör `/docs`. Sayfalar şu adreslerde açılır:
   - Destek: https://semihtakilan.github.io/CatanBoardGenerator/
   - Gizlilik: https://semihtakilan.github.io/CatanBoardGenerator/privacy.html

   Uygulamanın ayarlar sayfasındaki "Gizlilik politikası" bağlantısı da bu adrese gider
   (`AboutLine.privacyPolicy`). Depo adı değişirse adres de değişir.

## 2. App Store Connect'teki sorulara cevaplar

Bunlar uygulamanın bugünkü davranışına göre doğru cevaplardır.

**App Privacy (gizlilik etiketleri).** "Do you or your third-party partners collect
data from this app?" → **No**. Etiket "Data Not Collected" olur. Uygulama hiçbir veriyi
dışarı göndermez; hesap, analiz ve reklam yoktur. Tek ağ isteği açılışta Apple'ın kendi
servisine yapılan sürüm sorgusudur.

**Age Rating.** Bütün içerik sorularına "None" / "No". Kullanıcıların birbirine içerik
gönderdiği bir yer, web erişimi, kumar ya da yarışma yok. Sonuç: 4+.

**Kategori.** Primary: Utilities. Secondary: Entertainment. (Uygulama bir oyun değil,
oyunun yanında kullanılan bir araç; Games kategorisi yanlış olur.)

**Fiyat.** Free. **Erişilebilirlik:** bütün ülkeler.

**Export Compliance.** Sorulmaz: `ITSAppUsesNonExemptEncryption = NO` derlemede yazılı.
Uygulama yalnızca sistemin HTTPS'ini kullanır.

**Content Rights.** "Does your app contain, show, or access third-party content?"
Cevap, aşağıdaki 5. bölümdeki görsellerin kime ait olduğuna bağlı.

**App Review Information.** Sign-in required: kapalı. Notlar: `review_notes.txt`
dosyasının içeriği. İletişim bilgilerini (ad, telefon, e-posta) kendin gir. Notlarda
görsellerin kime ait olduğu yazmıyor; 5. bölümü netleştirince bir cümleyle ekle.

**Copyright.** `2026 <adın>`.

## 3. Bu klasörde ne var

| Dosya | Ne |
|---|---|
| `metadata/en-US/`, `metadata/tr/` | Mağaza metinleri: ad, alt başlık, tanıtım metni, açıklama, anahtar kelimeler, sürüm notu, adresler. Dosya adları fastlane düzeninde. |
| `screenshots/en-US/`, `screenshots/tr/` | 6,9 inç iPhone ekran görüntüleri (1320 × 2868), yedişer tane. |
| `review_notes.txt` | İnceleme ekibine notlar (İngilizce). |

Metinlerde ve anahtar kelimelerde hiçbir kutu oyununun ya da yayıncının adı geçmez;
açıklamanın sonunda bağımsızlık notu vardır. Öyle kalsın (bkz. 5. bölüm).

## 4. Derlemeyi yüklemek

```
ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx ASC_TEAM_ID=XXXXXXXXXX \
  Tools/appstore_upload.sh
```

Betik Release arşivini alır, hesabın otomatik imzalamasıyla imzalar ve App Store
Connect'e yükler. Derleme numarası yükleme anının tarih ve saatidir, böylece her
yükleme bir öncekinden büyük numara alır. Yüklenen derleme birkaç dakika içinde
TestFlight sekmesinde görünür.

## 5. Yayından önce karar verilecekler

**Marka.** Uygulamanın adında, alt başlığında, anahtar kelimelerinde, açıklamasında ve
ekran görüntülerinde başka bir oyunun ya da yayıncının tescilli adı geçmemeli. Apple
bunu 5.2.1 maddesiyle reddeder; yayıncılar da sonradan kaldırma talebi gönderebilir.
Bu klasördeki metinler buna göre yazıldı, mağazaya giden paketin içinde de o ad yok.
Geriye kalan iki yer: depo adı (gizlilik sayfasının adresinde görünür) ve Xcode
projesinin adı (kullanıcı görmez). Depoyu `BoardNight` olarak yeniden adlandırırsan
gizlilik ve destek adresleri de değişir: `metadata/*/` altındaki üç adres dosyası ile
`AboutLine.privacyPolicy` yeni adrese çevrilmeli.

**Görsellerin hakları.** Mağazaya çıkan her görselin sana ait ya da lisanslı olması
gerekir:

- *Uygulama ikonu:* gece denizinde altıgen ada karosu. Bir görsel üretim modeliyle
  (Creative Claw hesabınla) üretildi; basılı setin resimlerini içermiyor. Hizmetin
  üretilen görsellerin ticari kullanımına izin verdiğini plan koşullarından doğrula.
- *3D görünüm:* basılı setin baskı dosyalarından üretilen resimler. Bu dosyaları sen
  tasarlamadıysan, lisansının ticari olmayan bir uygulamada bile yeniden yayımlamaya izin
  verip vermediğine bak.
- *Liman simgeleri:* kaynak kartlarından kesildi. Kartların çizimi kime ait?
- *Klasik görünüm:* karolar ve deniz bu uygulama için çizildi; bir yayıncının
  çizimlerinin kopyası değil.

Bir görselin hakkından emin değilsen o görünümü ilk sürümden çıkarmak ya da görseli
yeniden çizmek, mağazadan kaldırılma riskinden ucuzdur.

## 6. Ekran görüntülerini yeniden üretmek

Uygulamanın görünümü değişince:

```
UDID=$(xcrun simctl create "magaza" com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-18-4)
xcrun simctl boot $UDID && xcrun simctl bootstatus $UDID -b
xcrun simctl status_bar $UDID override --time "9:41" --batteryState charged --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3
for L in en tr; do
  xcrun simctl uninstall $UDID com.semihtakilan.boardnight
  TEST_RUNNER_STORE_SHOTS=$L TEST_RUNNER_SHOTS_DIR=$PWD/AppStore/screenshots/$([ $L = en ] && echo en-US || echo tr) \
    xcodebuild test -project CatanBoardGenerator.xcodeproj -scheme CatanBoardGenerator \
    -destination "id=$UDID" -only-testing:CatanBoardGeneratorUITests/StoreScreenshots
done
xcrun simctl delete $UDID
```

Test, boş bir kurulumu dört oyuncu ve beş oyunla doldurur, sonra ekranları çeker.
Olağan test koşusunda atlanır.
