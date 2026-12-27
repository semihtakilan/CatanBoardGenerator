# App Store'a çıkış

Tablefolk'u App Store'a göndermek için gerekenler bu klasörde. Uygulamanın kendisi
hazır: paket kimliği, gizlilik bildirimi, şifreleme beyanı, ikon ve iki dil yerinde.

| Bilgi | Değer |
|---|---|
| Telefondaki ad | Tablefolk |
| Mağazadaki ad | Tablefolk: Board Game Night (en), Tablefolk: Kutu Oyunu Gecesi (tr) |
| Paket kimliği (Bundle ID) | `com.semihtakilan.boardnight` |
| SKU | `boardnight-ios` |
| Ana dil | English (U.S.), ek diller: Turkish, English (U.K.) |
| Cihaz | Yalnızca iPhone, dikey, iOS 17 ve üstü |
| Sürüm | 1.2 (mağazada 1.1) |

Paket kimliği ilk yüklemeden sonra değiştirilemez.

## 1. Hesaptaki durum

Uygulama 1.1'e kadar "Board Night" adını taşıdı. O ad mağazada başka bir hesapta kullanıldığı için App Store Connect onu
kabul etmedi; mağazada "Board Night: Island Setup" yazıyordu. Yeni ad 26 Aralık 2026'da 1.2 taslağına girildi ve
iki dilde de kabul edildi; mağazada 1.2 yayınlanınca görünür. Paket kimliği, SKU, iCloud
kapsayıcısı ve imzalama profili eski adla kalır.

Yapılanlar:

- Kimlik `com.semihtakilan.boardnight` kayıtlı, uygulama kaydı açık (SKU `boardnight-ios`).
- Ad, alt başlık, kategoriler (Utilities, Entertainment), açıklama, anahtar kelimeler,
  tanıtım metni ve adresler iki dilde girildi; altışar tanıtım görseli yüklendi.
- Yaş derecelendirme soruları "yok" diye cevaplandı, fiyat ücretsiz, bütün ülkeler açık.
- İnceleme notları girildi (iletişim bilgileri hariç).
- Derleme yüklendi ve 1.0 sürümüne bağlandı.
- Content Rights: "üçüncü taraf içerik yok" diye cevaplandı (5. bölüm).
- Gizlilik ve destek sayfaları yayında (GitHub Pages, dal `main`, klasör `/docs`):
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
| Issuer ID ve takım kimliği | `~/.appstoreconnect/issuer_id`, `~/.appstoreconnect/team_id` |

Sertifika ve profil 22 Aralık 2027'ye kadar geçerli. API anahtarı bulutta yönetilen
sertifikaları kullanamadığı için (o yetki Admin rolü ister) sertifika API üzerinden
oluşturuldu. Bu klasörü başka bir Mac'e taşımadan orada yükleme yapılamaz; kaybolursa
developer.apple.com → Certificates altından sertifikayı iptal edip yenisini oluşturmak
yeterli, yayındaki uygulama etkilenmez.

## 2. App Store Connect'teki sorulara cevaplar

Bunlar uygulamanın bugünkü davranışına göre doğru cevaplardır.

**App Privacy (gizlilik etiketleri).** "Do you or your third-party partners collect
data from this app?" → **No**. Etiket "Data Not Collected" olur. Uygulama hiçbir veriyi
dışarı göndermez; hesap, analiz ve reklam yoktur. Parti dışındaki tek ağ isteği, açılışta ve arka plandan dönüşte Apple'ın kendi
servisine yapılan sürüm sorgusudur.

**Age Rating.** Bütün içerik sorularına "None" / "No"; yalnızca "User-Generated Content"
ve "Messaging and Chat" partiler yüzünden **evet** (7. bölüm). Sonuç: 4+.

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
| `metadata/en-US/`, `metadata/en-GB/`, `metadata/tr/` | Mağaza metinleri: ad, alt başlık, tanıtım metni, açıklama, anahtar kelimeler, sürüm notu, adresler. Dosya adları fastlane düzeninde. |
| `marketing/en-US/`, `marketing/tr/` | Mağazaya yüklenen tanıtım görselleri (1320 × 2868), altışar tane. Manzara bir görselden ötekine devam eder. |
| `screenshots/en-US/`, `screenshots/tr/` | Uygulamanın ham ekran görüntüleri (1320 × 2868), beşer tane. Tanıtım görsellerindeki telefonların içine bunlar girer. `photos/`: örnek anıların resimleri. |
| `editor/` | Tanıtım görsellerinin kaynağı ve düzenleyicisi. Nasıl çalıştığı `editor/README.md` içinde. |
| `review_notes.txt` | İnceleme ekibine notlar (İngilizce). |

**Arama metinleri nasıl seçildi (27 Aralık 2026).** Apple ad, alt başlık ve anahtar kelimeleri birlikte
arar: bir kelime üçünden yalnızca birinde geçer, anahtar kelimeler 100 baytı aşmaz ("ı", "ş" iki bayttır).
Alt başlık insanların yazdığı söz öbeğini taşır ("score keeper", "puan sayacı"). `en-GB` metinleri `en-US` ile
aynıdır; Türkiye, Birleşik Krallık ve Avrupa mağazaları Amerikan İngilizcesini değil bunu kullandığı için vardır.
Biri değişince öbürünü de değiştir.

Adda, alt başlıkta, açıklamada ve görsellerde hiçbir kutu oyununun ya da yayıncının adı
geçmez; açıklamanın sonunda bağımsızlık notu vardır. Tek istisna anahtar kelimelerdir:
sahibinin isteğiyle `catan` ve `colonist` eklendi (bkz. 5. bölüm). Açıklamanın ilk satırı,
Yunus'a ithaf, sahibinin isteğidir: metin yenilense de yerinde kalır.

## 4. Derlemeyi yüklemek

```
Tools/appstore_upload.sh
```

Anahtarın kimliği, Issuer ID ve takım kimliği `~/.appstoreconnect` içinden okunur
(`private_keys/AuthKey_<KEY ID>.p8`, `issuer_id`, `team_id`); istenirse `ASC_KEY_ID`,
`ASC_ISSUER_ID`, `ASC_TEAM_ID` ile de verilebilir.

Betik Release arşivini imzasız alır, arşivdeki uygulamayı dağıtım sertifikası ve
uygulamanın yetkileriyle (iCloud, push) imzalar, App Store profiliyle dışa aktarır ve
**yüklemeden önce** dışa aktarılan uygulamada iCloud kapsayıcısının, üretim ortamının ve
push yetkisinin bulunduğunu denetler; biri eksikse yüklemez. `ASC_SKIP_UPLOAD=1` bu
denetimden sonra durur. (İmzalama klasörü yoksa Xcode'un bulut imzalamasını dener; bu,
Admin rolünde bir API anahtarı ister.) Derleme numarası yükleme anının tarih ve saatidir,
böylece her yükleme bir öncekinden büyük numara alır. Yüklenen derleme birkaç dakika içinde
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

- *Uygulama ikonu:* masa başında bir baykuş. Bu uygulama için kodla (SVG) çizildi; görsel üretim
  modeli kullanılmadı, basılı setin resimlerini içermiyor.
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
  TEST_RUNNER_SAMPLE_PHOTOS=$PWD/AppStore/screenshots/photos TEST_RUNNER_STORE_SHOTS=$L \
  TEST_RUNNER_SHOTS_DIR=$PWD/AppStore/screenshots/$([ $L = en ] && echo en-US || echo tr) \
    xcodebuild test -project CatanBoardGenerator.xcodeproj -scheme CatanBoardGenerator \
    -destination "id=$UDID" -only-testing:CatanBoardGeneratorUITests/StoreScreenshots
done
xcrun simctl delete $UDID
```

Test uygulamayı boşaltır, dört oyuncu ve sekiz oyun gecesiyle doldurur, sonra ekranları çeker.
Olağan test koşusunda atlanır.

Bunlar ham görüntülerdir. Mağazaya yüklenen tanıtım görsellerini yenilemek için ardından
`AppStore/editor` içinde `pnpm export` çalıştır
(`editor/README.md`), sonra `marketing/` altındaki dosyaları App Store Connect'e yükle.

## 7. Sürüm 1.1: partiler (iCloud)

1.1 ile gelen parti özelliği verisini iCloud'da (CloudKit) tutar: parti, kuranın özel
veritabanında bir kayıt bölgesidir ve bağlantıyla paylaşılır.

**Hesapta yapılanlar (23 Aralık 2026):**

- Kimlikte (`com.semihtakilan.boardnight`) iCloud (CloudKit) ve Push Notifications açık;
  `iCloud.com.semihtakilan.boardnight` kapsayıcısı oluşturuldu ve kimliğe bağlandı.
  (Kapsayıcı API ile oluşturulamıyor: developer.apple.com → Identifiers → iCloud
  Containers. Kapsayıcılar silinemez.)
- Yetkiler değişince eski App Store profili geçersiz oldu; aynı adla ("Board Night App
  Store") yenisi oluşturuldu ve `~/.appstoreconnect/signing` içine kondu.
- CloudKit şeması (`Player`, `Memory`, `Comment`) geliştirme ortamında uygulamanın kendi
  denemesiyle oluştu ve CloudKit Console'dan **üretim ortamına alındı**.
  `CloudKit/schema.ckdb` aynı alanları yazar. Yeni bir alan eklenirse: önce geliştirme
  ortamında o alan dolu bir kayıt kaydedilmeli (aşağıdaki deneme bunu yapar), sonra
  Console → **Deploy Schema Changes**. Atlanırsa mağazadaki uygulama o kaydı kaydedemez.
- App Store Connect'te 1.1 sürümü açıldı; açıklama, sürüm notu ve inceleme notları yüklendi.
- Yaş derecelendirme: "User-Generated Content" ve "Messaging and Chat" 1.1 için **evet**
  (üyeler birbirine yorum yazıyor). Derece 4+ kaldı.
- Bu Mac, hesaba geliştirme cihazı olarak kayıtlı (aşağıdaki deneme için).

**Gerçek iCloud denemesi (tek hesapla).** `Party/PartySelfTest.swift` yalnızca geliştirme
derlemesinde vardır. `PARTY_SELFTEST` başlatma değeriyle açılınca gerçek iCloud'da bir parti
kurar, oyuncuları, fotoğraflı ve tahtalı bir anıyı ve bir yorumu gönderir, sunucuya ne
ulaştığını okur, düzenler, siler ve partiyi kapatır; her adımı sistem günlüğüne
(`selftest` kategorisi) yazar. iCloud'a girişli bu Mac'te ("Designed for iPhone")
çalıştırıldı: bütün adımlar geçti. Bu, kurucu tarafını kanıtlar.

**Denenmemiş olan: katılan taraf.** Davet bağlantısını ikinci bir Apple hesabıyla açıp
katılmak yalnızca iki ayrı hesapla denenebilir. İncelemeye göndermeden önce TestFlight'ta
bakılacaklar: bağlantıyla katılma ve "Sen hangisisin?"; fotoğraflı ortak anının öbür
telefona düşmesi; iki yönde yorum; anıyı düzenleme ve silme; uçak modunda ekleyip sonra
bağlanma; üyenin ayrılması; kurucunun partiyi kapatması; "Bildir" ve "Bu üyeyi gizle".

**App Store Connect cevapları (1.1):**

- *App Privacy:* "Data Not Collected" kalır. Parti verisi kullanıcıların kendi iCloud'unda
  durur, geliştirici erişemez; Apple'ın tanımına göre bu "toplama" değildir. "Bildir"
  kullanıcının kendi gönderdiği bir e-postadır.
- *Kural 1.2 (kullanıcı içeriği):* başkasının yorumunda ve anısında "Bildir" ve "Bu üyeyi
  gizle" vardır; parti kurma ve katılma ekranları saldırgan içerik paylaşılmayacağını
  söyler. Bildirimler geliştirici e-postasına gider (`PartyReport.contact`; adres destek
  ve gizlilik sayfalarında da yazılı). İnceleme notları bildirimlerin 24 saat içinde
  cevaplanacağını söyler: gelen bildirimlere bakmak sana düşer.

**Nasıl çalışır (kod):** kurallar `Packages/BoardCore/Sources/BoardCore/Party.swift`
(birim testli), telefonun verisiyle parti arasındaki köprü `Party/PartyStore.swift`, iCloud
tarafı `Party/CloudParty.swift` (`CKSyncEngine`), testlerin sahte partisi
`Party/PartyTransport.swift` içindeki `FakeParty` (`PARTY_TEST` başlatma değeriyle seçilir).

## 8. Sürüm 1.2: sayaç

**Oyun adları (sahibinin kararı, 25 Aralık 2026).** Uygulamanın içinde araçlar ve anılar
oyunun adıyla anılır: "Catan", "Flip 7", "Harmonies" (Oyunlar kartları, anı damgaları, oyun seçimi).
Oyunlar sekmesinin altında uygulamanın resmî olmadığını söyleyen bir not durur. Mağaza
adı, alt başlık ve açıklama genel kalır. Mağaza görsellerinde de bu adlar geçmez:
Oyunlar ekranı kullanılmaz, örnek anıların oyunları "Ada gecesi" ve "Kart gecesi"dir. Adlar tek yerde durur: `CatanBoardGenerator/Games.swift` (`GameKind.name`).

1.2 ilk iki sekmeyi tek bir **Oyunlar** sekmesinde toplar: her oyunun aracı bir karttır
(ada kurulumu, puan sayacı) ve seçince içine girilir; uygulama her zaman bu listede
açılır. Yeni olan araç, kart oyunu için puan sayacıdır. İlk puan kâğıdı Flip 7'nin
kurallarını sayar. Uygulamanın içinde bu ad yalnızca hangi oyunun sayıldığını söyler;
mağaza adında, alt başlıkta, açıklamada ve ekran görüntülerinde **geçmez** ("kart oyunları
için sayaç" denir). Sayaç kart dağıtmaz, çekmez: oyun gerçek kartlarla oynanır.

**Harmonies puan kâğıdı (25 Aralık 2026; sahibinin kararıyla 1.2 ile çıkacak).** Üçüncü kart:
oyun sonunda her oyuncu tek ekranda tahtasındaki pullara dokunarak sayar (ağaçlar 1/3/7, dağlar 1/3/7, tarla grubu 5,
bina 5, su: A yüzünde en uzun nehir 2-5-8-11-15 ve sonrası +4, B yüzünde ada başına 5,
hayvan ve ruh kartlarının puanları), toplamı uygulama yapar. Puanlar eşitse hayvan küpleri
sorulur; onlar da eşitse kural zaferi paylaştırır, anıya yazılacak ismi grup seçer. Kurallar
`Packages/BoardCore/Sources/BoardCore/Harmonies.swift` içinde, ekranlar
`Screens/HarmoniesScreen.swift` ve `Screens/HarmoniesSheetView.swift`. Anı aynı `game` ve
`scores` alanlarını kullanır (yeni CloudKit alanı yok); puan tablosu tur yerine kalem kalem
yazılır (`Scoreboard.rows`). Resmî kural kitabı okunamadı (dosya çok büyüktü); puanlar
ikincil kaynaklardan alındı, uzun ağacın 7 puan olduğunu sahibi doğruladı. Hayvan kartları
için hazır sayı düğmeleri 32 kartın puan basamaklarından üretilir (`Harmonies.animalCards`;
iki bağımsız liste bütün basamaklarda aynı). Sürüm notu ve inceleme notu bu aracı da
anlatır.

**Yayından önce yapılacaklar:**

- **CloudKit şeması: yapıldı.** Partide paylaşılan anı iki yeni alan taşır: `game` (hangi
  oyun) ve `scores` (puan tablosu). Sahibi 26 Aralık 2026'da ikisini üretim ortamına aldı.
- **Derleme.** 1.2 taslağına ad, metinler, inceleme notu ve altışar görsel girildi (26 Aralık
  2026). Taslağa bağlı derleme (`202612251517`) hâlâ eski ad ve tasarımla; `main`'den yenisi
  yüklenip onunla değiştirilmeli.
- 1.1 kullanan bir parti üyesi, 1.2'den gelen sayaç anısını kazananı ve oyuncularıyla
  görür; puan tablosunu göremez (alanları tanımaz). Veri bozulmaz.

**Nasıl çalışır (kod):** puan kuralları ve oyunun bitişi
`Packages/BoardCore/Sources/BoardCore/Counter.swift` (birim testli); süren oyun
`Counter/CounterStore.swift` ile telefonda saklanır (uygulama kapanınca kaybolmaz);
ekranlar `Screens/CounterScreen.swift` ve `Screens/HandSheet.swift`; anıdaki puan
görünümleri `Screens/ScoreViews.swift`. Anının `game` ve `scoreData` alanları isteğe
bağlıdır: eski anılar ada oyunu sayılır.

## 9. Sürüm 1.3: Okey, 101 ve Cascadia

- **Okey ve 101** Oyunlar yolunda tek durakta ve kâğıttaki **yazboz** gibidir: oyuncular (eşliyse
  eşler) sütun, eller satır. İlk hâli her elde "kim bitti, nasıl bitti, elde ne kaldı" diye
  soruyordu; sahibi "o kadar kimse uğraşmaz" dediği için kaldırıldı (27 Aralık 2026). Okey'de
  bitirenin adına bir dokunuş eli yazar (−2; −4 ve −8 ayrı tuş), 101'de sayılar peş peşe yazılır.
  Eller üstten aşağı, cezalar altta parça parça durur; toplam ikisinin altındadır. Ceza el
  sürerken sütunundaki +101'e dokunarak yazılır, dokunup düzeltilir ya da silinir. Okey'de
  gösterge de aynı yere yazılır. Yazboz kural bilmez: katlamayı, el sayısını, oyunun ne zaman bittiğini masa söyler. Model
  `BoardCore/Yazboz.swift`, ekran `Screens/YazbozPad.swift`; iki oyunun yazbozu ayrı saklanır
  (`yazboz.v2`).
- **Cascadia** oyun sonu puan kâğıdıdır (`cascadia.v1`). Resmî kitapçık okunamadı (dosya büyük);
  A–D ve aile kartlarının puanları birbirini tutan iki ikincil kaynaktan, orta kart tek
  kaynaktan. Tek kişilik oyun ve Landmarks eklentisi yok.
- **Paylaşılan galibiyet.** Eşler ve sonuna kadar eşit kalanlar birlikte kazanır. Adlar anının
  `scores` alanındaki `winners` listesindedir: yeni CloudKit alanı yoktur. 1.2 kullanan bir parti
  üyesi yalnızca ilk kazananı görür, 101'de sıralamayı da yüksekten düşüğe dizer.
- **Görseller** `Design/draw_games.py` ile çizilir.
- **Adlar.** Cascadia adı mağaza metinlerinde ve görsellerinde geçmez. Okey ve 101 geleneksel
  oyunlardır, adları geçer.
