# Sunucu

Partinin Supabase üzerindeki tarafı: profiller, partiler ve bir partinin paylaştıkları.
Telefon saymaya ve çizmeye devam eder; sunucu yalnızca saklar, "şu numaradan sonra ne
değişti?" sorusunu yanıtlar ve herkesi `PartyRules`'un kurallarına uydurur.

## İçindekiler

| Dosya | Ne |
|---|---|
| `supabase/migrations/…_party.sql` | Tablolar, değişiklik numaraları, kurallar, işlevler |
| `supabase/migrations/…_photos.sql` | Fotoğraf deposu ve kuralları |
| `supabase/migrations/…_photo_owners.sql` | Fotoğrafı yalnızca ekleyen ya da kurucu siler |
| `supabase/migrations/…_lookups.sql` | Hesap silinirken kullanılan iki indeks |
| `supabase/tests/` | Kuralların testleri |

## Kurallar, kısaca

- Partide olmayan hiçbir satırı ve hiçbir fotoğrafı göremez.
- Üyenin kendi oyuncusu yalnızca onundur; misafiri partideki herkes değiştirir.
- Anıyı ekleyen, yorumu yazan değiştirir. Kimse başkası adına yazamaz.
- Fotoğrafı ekleyen siler; kurucu partinin her fotoğrafını silebilir.
- Partiye linkle girilir. Linki kurucu yeniler, üyeyi kurucu çıkarır; kurucu ayrılınca parti kapanır.
- Telefon hiçbir satırı silemez: silinen satır boş bir kabuk olarak kalır ki diğer telefonlar duysun.

## Değişiklik numaraları

Her yazma, partinin bir sonraki numarasını alır (`seq`). Sayarken partinin kendi satırı
kilitlenir; böylece bir numara, altındakiler yerine oturmadan görünmez. Telefon
`changes(parti, son_numara)` diye sorar, en çok 200 değişiklik alır ve `upto`'dan devam eder.

Bir satırı değiştiren telefon, elindeki sürümün numarasını da söyler
(`… where id = … and seq = …`). Satır o arada değiştiyse hiçbir şey yazılmaz; telefon
yenisini alır ve "son değişiklik kazanır" kuralını uygular.

## Test

```sh
Server/supabase/tests/run.sh
```

Geçici bir yerel Postgres kurar, dosyaları uygular, testleri koşturur ve arkasını toplar.
Hesap ve internet gerekmez; `initdb`, `pg_ctl` ve `psql` gerekir (`brew install postgresql@17`).

`tests/stub.sql`, bir Supabase projesinin kendiliğinden getirdiklerinin yerini tutar:
roller, hesap tablosu, `auth.uid()` ve deponun iki tablosu. Bu yüzden testler kuralları
sınar; Supabase'in giriş ve dosya hizmetlerini sınamaz. Onlar gerçek projede denenir.

## Gerçek projede

Test projesi `tablefolk-test` (Frankfurt). Dosyalar oraya uygulanır, sonra iki hesapla denenir:

1. SQL Editor'da `tests/live_accounts.sql` çalıştırılır (içindeki parola değiştirilerek).
   İki deneme hesabı açar; e-posta gönderilmez.
2. Betik çalıştırılır:

   ```sh
   SUPABASE_URL=https://<ref>.supabase.co SUPABASE_KEY=<publishable key> \
   CHECK_PASSWORD=<parola> Server/supabase/tests/live.py
   ```

Betik gerçek girişle oturum açar, satırları API üzerinden, fotoğrafları depolama
hizmeti üzerinden dener (boyut sınırı, dosya türü, yabancının hiçbir şeye erişememesi)
ve sonunda fotoğrafları da hesapları da siler. Canlı projede çalıştırılmaz.

## Supabase'in kendi getirdikleri

- Depodaki bir dosyanın satırı SQL ile silinemez; Supabase bunu engeller. Dosya yalnızca
  depolama hizmeti üzerinden silinir. Bu yüzden parti kapanırken ya da hesap silinirken
  telefon **önce** fotoğrafları siler: parti gittikten sonra o dosyalara hiçbir üye
  erişemez ve sahipsiz kalırlar. Sahipsizleri süpürecek iş, hizmet anahtarıyla çalışmak
  zorundadır.
- Dosyayı kimin yüklediğini (`owner_id`) depolama hizmeti yazar; silme kuralı ona bakar.
- Yeni bir dosyayı projeye uygulayan araç, sürüm numarasını uygulandığı andan verir.
  Dosyanın adı o numarayla aynı olmalıdır, yoksa `supabase db push` ikisini ayrı sayar.
