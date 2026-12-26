# Nasıl çalışıyoruz

`main` her zaman derlenir ve yayına hazırdır. Ona doğrudan push edilmez; her değişiklik
bir dal ve bir PR ile girer.

## Akış

```sh
git fetch origin
git switch -c harmonies-sheet origin/main --no-track   # 1. main'den dal aç
git commit                                             # 2. küçük, anlamlı commit'ler
git push -u origin harmonies-sheet                     # 3. gönder
gh pr create                                           # 4. PR aç, şablonu doldur
gh pr merge --merge                                    # 5. kontrol yeşilse birleştir
```

Birleşen dal GitHub'da kendiliğinden silinir.

## Dal

- Bir dal, bir iş. Adı işi söyler: `score-counter`, `port-icons`. Küçük harf, tire, önek yok.
- Kısa ömürlü olsun. `main` ilerlediyse PR'dan önce içine al: `git merge origin/main`.
- Bitmemiş iş için taslak PR aç: `gh pr create --draft`.

## Commit

İngilizce yazılır. Başlık emir kipindedir, büyük harfle başlar, noktayla bitmez, 72 karakteri
aşmamaya çalışır ve `feat:` gibi bir önek almaz. Kodu değil, sonucu anlatır:

```
Ask before a half-filled score sheet is thrown away

Pulling the sheet down lost a whole round without a word. It now asks first,
and "Cancel" does the same.
```

Neden değiştiği başlıktan anlaşılmıyorsa gövdeye yazılır. Her commit derlenmeli. Tasarım,
taşıma ve davranış değişikliği ayrı commit'lerde durur.

## PR

- Başlık commit başlığı gibi yazılır; açıklama şablonu doldurur.
- **Checked** yalnızca gerçekten denenenleri, **Not tried yet** denenmeyenleri söyler.
- Görünen bir şey değiştiyse ekran görüntüsü eklenir.
- Merge commit ile birleştirilir; dalın commit'leri geçmişte kalır.

## Kontroller

GitHub her PR'da `BoardCore` testlerini çalıştırır, uygulamayı ve arayüz testlerini derler
(`.github/workflows/checks.yml`). `Rules` ve `App` geçmeden
birleştirilemez.

Arayüz testleri uzun sürdüğü için orada **koşmaz**. Bir ekranı değiştirdiysen ilgili sınıfı
kendin koştur:

```sh
swift test --package-path Packages/BoardCore
xcodebuild test -project CatanBoardGenerator.xcodeproj -scheme CatanBoardGenerator \
  -destination 'platform=iOS Simulator,name=<simülatör>' \
  -only-testing:CatanBoardGeneratorUITests/HarmoniesTests
```

## Dikkat

- **Depo herkese açık.** Push edilen her dal da görünür. Anahtar, sertifika ve kişisel bilgi
  girmez; nerede durdukları `AppStore/README.md` içinde.
- **`docs/` canlıdır.** `main`'e giren hâli mağazadaki gizlilik ve destek sayfası olur.
- **Kayıtlı veriler korunur.** Uygulama kullanıcıların telefonunda; SwiftData'ya eklenen yeni
  alanlar isteğe bağlı olmalı.

## Sürüm

Yayın `main`'den yapılır. Adımlar `AppStore/README.md` içinde. Sürüm mağazada yayına girince
gönderilen commit etiketlenir:

```sh
git tag -a v1.2 -m "Board Night 1.2" <commit>
git push origin v1.2
```
