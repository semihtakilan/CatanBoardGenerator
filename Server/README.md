# Sunucu

Partinin Supabase üzerindeki tarafı: profiller, partiler ve bir partinin paylaştıkları.
Telefon saymaya ve çizmeye devam eder; sunucu yalnızca saklar, "şu numaradan sonra ne
değişti?" sorusunu yanıtlar ve herkesi `PartyRules`'un kurallarına uydurur.

## İçindekiler

| Dosya | Ne |
|---|---|
| `supabase/migrations/…_party.sql` | Tablolar, değişiklik numaraları, kurallar, işlevler |
| `supabase/migrations/…_photos.sql` | Fotoğraf deposu ve kuralları |
| `supabase/tests/` | Kuralların testleri |

## Kurallar, kısaca

- Partide olmayan hiçbir satırı ve hiçbir fotoğrafı göremez.
- Üyenin kendi oyuncusu yalnızca onundur; misafiri partideki herkes değiştirir.
- Anıyı ekleyen, yorumu yazan değiştirir. Kimse başkası adına yazamaz.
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
