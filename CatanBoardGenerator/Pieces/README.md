# Tahta parçalarının görselleri

Uygulama tahtayı iki görünümde çizer. Her görünümün görselleri bu klasördedir;
dosyayı aynı adla değiştirmek, uygulamadaki parçayı değiştirmek için yeterlidir.

## 3D set — bizim baskı setimiz

Bu görseller, setin baskı dosyalarından (`Catan_baski_paketi` içindeki 3MF plakaları)
bilgisayarda üretildi: her parça kendi modeli ve kendi filament rengiyle, masaya
70° yukarıdan bakılarak çizildi.

Her parça iki boyda var. Adı `_hd` ile biten, iki kat ayrıntılı kopyadır (milimetre başına
10 piksel, pullarda 20): harita iyice yakınlaştırılınca yüklenir, harita yeniden sığınca
bırakılır. Böylece yakınlaştırma yalnızca kullanılırken bellek harcar. Bir parçayı
değiştirirsen ikisini birden değiştir.

Çizen program `Tools/set3d_render.swift` (SceneKit, sabit ortografik kamera). Girdisi her
parçanın 3MF plakasından çıkarılmış üçgenleri ve renkleridir; dosya biçimi programın
başında yazıyor.

| Dosya | Ne |
| --- | --- |
| `set3d_tile_<arazi>_<n>.png` | Çerçevesinin içinde bir karo. Her tasarım ayrı dosya: orman 1–6, tepe 1–5, tarla 1–6, mera 1–6, dağ 1–5, çöl 1–2. 420 × 550 piksel (`_hd`: 840 × 1100); görselin ortası çerçevenin masadaki ortasıdır. |
| `set3d_token_<sayı>.png` | Sayı pulu, tam üstten. 2–12 (7 yok). 270 × 270 piksel (`_hd`: 540 × 540). |
| `set3d_port_<tür>_d<0–5>.png` | Liman parçası, geniş kenarı altı yönden birine bakacak şekilde. `d0`: kara sağda; sonra saat yönünün tersine altıda bir tur. 240 × 280 piksel (`_hd`: 480 × 560). |

Arazi adları: `forest` (orman), `hills` (tepe), `fields` (tarla), `pasture` (mera),
`mountains` (dağ), `desert` (çöl). Liman türleri: `any` (3:1) ve beş kaynak.

Tasarımların sırası (`<n>`), uygulamada kurulum adımında gösterilen adla aynıdır:

- Orman: Oduncu kampı, Kadim ağaç, Haydut kampı, Druid çemberi, Ağaç köyü, Karanlık çamlık
- Tepe: Kızıl kanyon, Kaya kemeri, Peri bacaları, Tuğla harmanı, Kızıl uçurum
- Tarla: Yel değirmeni, Hasat günü, Harman yeri, Beylik kulesi, Güvercinlik, Ulu meşe
- Mera: Yumuşak tepeler, Taş duvarlar, Koç kayası, Sürü yolu, Yalnız meşe, Çoban
- Dağ: İkiz kuleler, Maden ocağı, Dağ kapısı, Ejder ini, Bin iğne
- Çöl: Kumul denizi, Kervan

## Klasik — düz karton tahta

`classic_tile_<arazi>.png`: krem kenarlıklı, boyama tarzında karolar (600 × 693 piksel).
Bunlar bu uygulama için çizilmiş özgün resimlerdir; kutu oyununun kendi çizimleri değildir.
Hepsi projenin kökündeki `Tools/classic_tiles.py` ile üretilir; betik hiçbir fotoğraf ya da
tarama kullanmaz, resmi rastgele sayılardan kurar:

| Dosya | Ne |
| --- | --- |
| `classic_tile_mountains.png` | Soldan ışık alan, mor-lacivert gölgeli karlı sıradağ. |
| `classic_tile_pasture.png` | Yumuşak fırçalı çayır; koyun sürüleri, kayalar, küçük bir gölcük. |
| `classic_tile_desert.png` | Soluk kumullar ve birkaç kuru çalı. |
| `classic_tile_hills.png` | Aşı boyası kil tepeleri, koyu bir çukur, kurutma sehpaları ve tuğla yığınları. |
| `classic_tile_fields.png` | İki blok buğday ve aralarında demetlerin dizildiği anız. |
| `classic_tile_forest.png` | Bir açıklığın çevresinde yapraklı ağaçlar, birkaç çam ve sararan ağaç. |
| `classic_sea.jpg` | Uzun, yatay fırça darbeli mavi deniz (1024 × 1024). Dikişsiz tekrar eder; tahta onu çerçevenin üstüne döşer. |

Başka bir kompozisyon için tohum sayısını değiştir (şimdiki resimler `--seed 7`):
`python3 Tools/classic_tiles.py forest CatanBoardGenerator/Pieces/classic_tile_forest.png --seed 23`

Kendi karolarının fotoğrafını kullanmak istersen, karoyu tam üstten çekip altıgen
şeklinde kırparak aynı adla buraya koyman yeterli (PNG ya da JPEG).

Deniz resmi aynı betikle üretilir:
`python3 Tools/classic_tiles.py sea CatanBoardGenerator/Pieces/classic_sea.jpg`

Klasik görünümde sayı pulları, kıyı (sığlık, köpük, ince kum şeridi, çakıllar, kayalar),
ahşap iskeleler ve yelkeninde oranı yazan liman gemileri kodla çizilir. Kıyıdaki kum,
iki karo arasındaki kum kadar geniştir (`ClassicShore.beach`); adanın kendi kıyısını izler
ve her ada için hep aynı çıkar.

## Liman simgeleri (iki görünümde de)

`resource_<arazi>.png` (320 × 320, saydam zemin): limanın neyi takas ettiğini gösteren
resimler. Kendi kaynak kartlarımızın ortasındaki nesnelerden kesildi:

| Dosya | Kaynak | Resim |
|---|---|---|
| `resource_forest` | Odun | kütükler |
| `resource_hills` | Tuğla | tuğla yığını |
| `resource_pasture` | Yün | koyun |
| `resource_fields` | Buğday | buğday demeti |
| `resource_mountains` | Maden | kaya |

3D görünümde yuvarlak rozetin, klasik görünümde geminin yelkeninin üstünde durur; 3:1
limanlar yazıyla gösterilir. Bir kartı değiştirirsen simgeyi yeniden üret:

```
swiftc -O Tools/resource_icons.swift -o /tmp/resource_icons
/tmp/resource_icons <kart resmi> CatanBoardGenerator/Pieces/resource_forest.png 0.2 0.3 0.6 0.35
```

Son dört sayı nesnenin kart üzerindeki yerini verir (soldan, üstten, genişlik, yükseklik;
resmin oranı olarak). Nesne, macOS'un konu ayırma özelliğiyle arka plandan ayrılır.

## Görseli olmayan parça

Bir görsel silinirse uygulama o parçayı düz renkle çizer; hiçbir şey bozulmaz.
