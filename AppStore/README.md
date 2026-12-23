# App Store'a çıkış

Board Night'ı App Store'a göndermek için gerekenler bu klasörde. Uygulamanın kendisi
hazır: paket kimliği, gizlilik bildirimi, şifreleme beyanı, ikon ve iki dil yerinde.

| Bilgi | Değer |
|---|---|
| Telefondaki ad | Board Night |
| Mağazadaki ad | Board Night: Island Setup (iki dilde de aynı) |
| Paket kimliği (Bundle ID) | `com.semihtakilan.boardnight` |
| SKU | `boardnight-ios` |
| Ana dil | English (U.S.), ek dil: Turkish |
| Cihaz | Yalnızca iPhone, dikey, iOS 17 ve üstü |
| Sürüm | 1.0 |

Paket kimliği ilk yüklemeden sonra değiştirilemez.

## 1. Hesaptaki durum

"Board Night" adı mağazada başka bir hesapta kullanıldığı için App Store Connect onu
kabul etmedi. Mağaza adı bu yüzden "Board Night: Island Setup"; telefonun ana ekranında
yine "Board Night" yazar. Mağaza adı her sürümle birlikte değiştirilebilir.

Yapılanlar:

- Kimlik `com.semihtakilan.boardnight` kayıtlı, uygulama kaydı açık (SKU `boardnight-ios`).
- Ad, alt başlık, kategoriler (Utilities, Entertainment), açıklama, anahtar kelimeler,
  tanıtım metni ve adresler iki dilde girildi; altışar tanıtım görseli yüklendi.
- Yaş derecelendirme soruları "yok" diye cevaplandı, fiyat ücretsiz, bütün ülkeler açık.
- İnceleme notları girildi (iletişim bilgileri hariç).
- Derleme yüklendi ve 1.0 sürümüne bağlandı.
- Content Rights: "üçüncü taraf içerik yok" diye cevaplandı (5. bölüm).
- Gizlilik ve destek sayfaları yayında (GitHub Pages, dal `initial-import`, klasör `/docs`):
  - Destek: https://semihtakilan.github.io/CatanBoardGenerator/
  - Gizlilik: https://semihtakilan.github.io/CatanBoardGenerator/privacy.html

  Uygulamanın ayarlar sayfasındaki "Gizlilik politikası" bağlantısı da bu adrese gider
  (`AboutLine.privacyPolicy`). Depo adı değişirse adres de değişir.

Sana kalanlar (App Store Connect'te, API ile yapılamıyor ya da senin bilgin gerekiyor):

1. **App Privacy.** "Data Not Collected" (2. bölümdeki cevap) ve "Publish".
2. **App Review Information.** Ad, telefon, e-posta.
3. **Copyright.** `2026 <adın>`.

### Anahtarlar ve imzalama

Hiçbiri depoda değil; hepsi yalnızca senin kullanıcının okuyabildiği klasörlerde:

| Ne | Nerede |
|---|---|
| App Store Connect API anahtarı | `~/.appstoreconnect/private_keys/AuthKey_<KEY ID>.p8` |
| Apple Distribution sertifikası ve özel anahtarı | `~/.appstoreconnect/signing/dist.p12` ve `signing.keychain-db` (parolası `keychain_password` dosyasında) |
| App Store profili "Board Night App Store" | `~/.appstoreconnect/signing/` ve Xcode'un profil klasörü |

Sertifika ve profil 22 Aralık 2027'ye kadar geçerli. API anahtarı bulutta yönetilen
sertifikaları kullanamadığı için (o yetki Admin rolü ister) sertifika API üzerinden
oluşturuldu. Bu klasörü başka bir Mac'e taşımadan orada yükleme yapılamaz; kaybolursa
developer.apple.com → Certificates altından sertifikayı iptal edip yenisini oluşturmak
yeterli, yayındaki uygulama etkilenmez.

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
Cevap: hayır (`DOES_NOT_USE_THIRD_PARTY_CONTENT`), girildi. Dayanağı 5. bölümde.

**App Review Information.** Sign-in required: kapalı. Notlar: `review_notes.txt`
dosyasının içeriği. İletişim bilgilerini (ad, telefon, e-posta) kendin gir. Notların son
maddesi görsellerin geliştiriciye ait olduğunu söyler.

**Copyright.** `2026 <adın>`.

## 3. Bu klasörde ne var

| Dosya | Ne |
|---|---|
| `metadata/en-US/`, `metadata/tr/` | Mağaza metinleri: ad, alt başlık, tanıtım metni, açıklama, anahtar kelimeler, sürüm notu, adresler. Dosya adları fastlane düzeninde. |
| `marketing/en-US/`, `marketing/tr/` | Mağazaya yüklenen tanıtım görselleri (1320 × 2868), altışar tane. Manzara bir görselden ötekine devam eder. |
| `screenshots/en-US/`, `screenshots/tr/` | Uygulamanın ham ekran görüntüleri (1320 × 2868), yedişer tane. Tanıtım görsellerindeki telefonların içine bunlar girer. |
| `editor/` | Tanıtım görsellerinin kaynağı ve düzenleyicisi. Nasıl çalıştığı `editor/README.md` içinde. |
| `review_notes.txt` | İnceleme ekibine notlar (İngilizce). |

Adda, alt başlıkta, açıklamada ve görsellerde hiçbir kutu oyununun ya da yayıncının adı
geçmez; açıklamanın sonunda bağımsızlık notu vardır. Tek istisna anahtar kelimelerdir:
sahibinin isteğiyle `catan` ve `colonist` eklendi (bkz. 5. bölüm).

## 4. Derlemeyi yüklemek

```
ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx ASC_TEAM_ID=XXXXXXXXXX \
  Tools/appstore_upload.sh
```

Betik Release arşivini imzasız alır, `~/.appstoreconnect/signing` içindeki dağıtım
sertifikası ve profille imzalar ve App Store Connect'e yükler. (O klasör yoksa Xcode'un
bulut imzalamasını dener; bu, Admin rolünde bir API anahtarı ister.) Derleme numarası yükleme anının tarih ve saatidir, böylece her
yükleme bir öncekinden büyük numara alır. Yüklenen derleme birkaç dakika içinde
TestFlight sekmesinde görünür.

## 5. Yayından önce karar verilecekler

**Marka.** Uygulamanın adında, alt başlığında, anahtar kelimelerinde, açıklamasında ve
ekran görüntülerinde başka bir oyunun ya da yayıncının tescilli adı geçmemeli. Apple
bunu 5.2.1 maddesiyle reddeder; yayıncılar da sonradan kaldırma talebi gönderebilir.
Bu klasördeki metinler buna göre yazıldı, mağazaya giden paketin içinde de o ad yok.
Anahtar kelimeler bilerek bunun dışında: sahibinin kararıyla `catan` ve `colonist`
eklendi (kullanıcı görmez, aramada eşleşir). İnceleme bunları 2.3.7 ya da 5.2.1 ile
geri çevirirse `metadata/*/keywords.txt` dosyalarından ikisini silip yerine
`resources,ports` (tr: `kaynak,liman,karo`) koymak yeter.
Geriye kalan iki yer: depo adı (gizlilik sayfasının adresinde görünür) ve Xcode
projesinin adı (kullanıcı görmez). Depoyu `BoardNight` olarak yeniden adlandırırsan
gizlilik ve destek adresleri de değişir: `metadata/*/` altındaki üç adres dosyası ile
`AboutLine.privacyPolicy` yeni adrese çevrilmeli.

**Görsellerin hakları.** Mağazaya çıkan her görselin sana ait ya da lisanslı olması
gerekir:

- *Uygulama ikonu:* gece denizinde altıgen ada karosu. Bir görsel üretim modeliyle
  (Creative Claw hesabınla) üretildi; basılı setin resimlerini içermiyor. Hizmetin
  üretilen görsellerin ticari kullanımına izin verdiğini plan koşullarından doğrula.
- *3D görünüm:* basılı setin baskı dosyalarından üretilen resimler. Dosyalar uygulama
  sahibinin kendi tasarımı (22 Aralık 2026'da kendisi belirtti).
- *Liman simgeleri:* kaynak kartlarından kesildi. Kartlar da sahibinin kendi tasarımı.
- *Klasik görünüm:* karolar ve deniz bu uygulama için çizildi; bir yayıncının
  çizimlerinin kopyası değil.

Content Rights cevabı buna dayanır. İleride başkasının tasarımı olan bir görsel eklenirse
cevabı da değiştir; hakkından emin olmadığın bir görseli eklememek, mağazadan kaldırılma
riskinden ucuzdur.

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

Bunlar ham görüntülerdir. Mağazaya yüklenen tanıtım görsellerini yenilemek için ardından
`AppStore/editor` içinde `pnpm dev --port 3311` ve `pnpm export` çalıştır
(`editor/README.md`), sonra `marketing/` altındaki dosyaları App Store Connect'e yükle.

## 7. Sürüm 1.1: partiler (iCloud)

1.1 ile gelen parti özelliği verisini iCloud'da (CloudKit) tutar: parti, kuranın özel
veritabanında bir kayıt bölgesidir ve bağlantıyla paylaşılır. Kod hazır; aşağıdakiler
hesap tarafında yapılmadan gerçek telefonlarda çalışmaz ve mağazaya yüklenemez.

**Yapılacaklar, sırayla:**

1. **iCloud kapsayıcısı ve yetkiler.** Kimliğe (`com.semihtakilan.boardnight`) iCloud
   (CloudKit) ve Push Notifications yetkileri eklenmeli, `iCloud.com.semihtakilan.boardnight`
   kapsayıcısı oluşturulup kimliğe bağlanmalı. En kolayı: projeyi Xcode'da aç, hedef →
   Signing & Capabilities, takımını seç; yetki dosyası (`BoardNight.entitlements`) zaten
   projede olduğu için Xcode eksikleri kendi kaydeder. Elle: developer.apple.com →
   Identifiers → iCloud Containers → "+", sonra uygulamanın kimliğinde iCloud → Configure.
2. **Yeni App Store profili.** Yetkiler değişince eski "Board Night App Store" profili
   geçersiz olur; aynı adla yenisi oluşturulup `~/.appstoreconnect/signing` içine konmalı.
   `Tools/appstore_upload.sh` arşivi imzasız alıp dışa aktarırken imzalıyor: yetkilerin
   (iCloud, push) imzalı pakete girdiği ilk yüklemede `codesign -d --entitlements -` ile
   doğrulanmalı.
3. **CloudKit şeması.** Kayıt türleri (`Player`, `Memory`, `Comment`) `CloudKit/schema.ckdb`
   dosyasında. Geliştirme ortamına iki yoldan girer: iCloud'a girişli bir cihazda Xcode'dan
   çalıştırıp bir parti kurmak, fotoğraflı bir anı ve bir yorum eklemek (türler kendiliğinden
   oluşur) ya da `xcrun cktool import-schema` ile dosyayı içe aktarmak. Sonra CloudKit
   Console → kapsayıcı → **Deploy Schema Changes to Production**. TestFlight ve mağaza
   derlemeleri üretim ortamını kullanır: bu adım atlanırsa parti orada çalışmaz.
   (Şema dosyası elle yazıldı, `cktool validate-schema` ile henüz doğrulanmadı.)
4. **İki hesapla deneme (TestFlight).** Simülatördeki testler iCloud yerine geçen sahte bir
   parti kullanır; gerçek paylaşım yalnızca iki ayrı Apple hesabıyla denenebilir. Bakılacaklar:
   parti kurma ve davet bağlantısı; ikinci telefonda bağlantıyla katılma ve "Sen hangisisin?";
   fotoğraflı ortak anının öbür telefona düşmesi; iki yönde yorum; anıyı düzenleme ve silme;
   uçak modunda ekleyip sonra bağlanma; üyenin ayrılması; kurucunun partiyi kapatması.
5. **App Store Connect cevapları.** 2. bölümdeki cevaplar 1.0 içindir; 1.1 gönderilmeden
   gözden geçir:
   - *App Privacy:* parti verisi kullanıcının kendi iCloud'unda durur, geliştirici erişemez.
     Apple'ın tanımına göre bu "toplama" sayılmaz, etiket "Data Not Collected" kalabilir;
     göndermeden önce Apple'ın güncel tanımıyla bir kez daha karşılaştır.
   - *Age Rating:* artık üyeler birbirine yorum yazabiliyor. Ankette kullanıcıların ürettiği
     içerik ya da mesajlaşma sorulursa cevap "evet"tir (yalnızca davetli kişiler arasında).
   - *İnceleme notları:* `review_notes.txt` parti bölümüyle güncellendi.
   - *Açıklama ve sürüm notu:* `metadata/` altında iki dilde güncellendi; mağazaya yeni
     sürümle birlikte gider.

**Nasıl çalışır (kod):** kurallar `Packages/BoardCore/Sources/BoardCore/Party.swift`
(birim testli), telefonun verisiyle parti arasındaki köprü `Party/PartyStore.swift`, iCloud
tarafı `Party/CloudParty.swift` (`CKSyncEngine`), testlerin sahte partisi
`Party/PartyTransport.swift` içindeki `FakeParty` (`PARTY_TEST` başlatma değeriyle seçilir).

