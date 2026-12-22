# Mağaza görselleri

App Store'daki altı tanıtım görselinin kaynağı. Görseller `../marketing/` klasörüne
çıkar: `en-US/` ve `tr/`, altışar tane, 1320 × 2868 (6,9 inç iPhone).

Arka plan tek bir geniş resimdir (`art/panorama.png`): gece denizi ve altıgen adalar.
Altı parçaya bölünür, bu yüzden mağazada yan yana duran görsellerde manzara birinden
ötekine kesilmeden devam eder. Telefonların içindeki ekranlar uygulamanın gerçek
görüntüleridir (`../screenshots/`), buradaki `public/screenshots/apple/iphone/en` ve
`tr` o klasörlere bağlantıdır.

## Çalıştırmak

Node 20.9 ya da yenisi gerekir.

```
pnpm install
pnpm dev --port 3311        # http://localhost:3311
```

Tarayıcıda açılan düzenleyicide başlıklar, telefonların yeri ve boyutu elle
değiştirilebilir. Her değişiklik `app-store-screenshots.json` dosyasına kaydolur.
Düzenleyicideki **Export bundle** düğmesi bütün boyutları bir zip olarak indirir.

Mağaza klasörünü tek komutla yenilemek için (düzenleyici açıkken, ikinci bir uçbirimde):

```
pnpm exec playwright install chromium-headless-shell   # yalnızca ilk sefer
pnpm export                                            # ../marketing/ altına yazar
```

## Neyi nerede değiştirirsin

| Ne | Nerede |
|---|---|
| Başlıklar, etiketler, telefonların yeri | Düzenleyici, ya da `app-store-screenshots.json` |
| Telefonların içindeki ekranlar | `../screenshots/` (yeniden çekmek için `../README.md`, 6. bölüm) |
| Arka plan | `art/panorama.png`, sonra `pnpm slice` (Pillow ister) |
| Renkler | `src/lib/constants.ts` içindeki `board-night` teması |
| Yazı tipi | `public/fonts/imported/baloo2.woff2` (Baloo 2, SIL Open Font License) |

## Notlar

- Telefon çerçevesi: `public/frames/` klasörü depoda yok, çünkü Apple'ın çerçeve
  görselleri yeniden dağıtılamıyor. Klasör yoksa düzenleyici kendi çizdiği çerçeveyi
  kullanır. Aynı çerçeveyi isteyen
  `~/.claude/skills/app-store-screenshots/template/public/frames/iphone-portrait.png`
  dosyasını `public/frames/` altına kopyalar.
- Manzara bir görsel modeliyle üretildi; hiçbir kutu oyununun parçası ya da çizimi yok.
- Düzenleyici, [app-store-screenshots](https://www.parthjadhav.com/products/app-store-screenshots)
  şablonundan kuruldu. Şablona eklenenler: `board-night` teması, yazı tipinin bütün
  kalınlıklarını açan tek satır, `scripts/` klasörü.
