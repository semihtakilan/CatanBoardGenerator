# Mağaza görselleri

App Store'daki altı tanıtım görselinin kaynağı. Görseller `../marketing/` klasörüne
çıkar: `en-US/` ve `tr/`, altışar tane, 1320 × 2868 (6,9 inç iPhone).

Altı görsel tek bir oyun gecesidir ve kahramanı telefon değil, oyunlardır: baykuş ne
oynanacağını sorar, ada ekrandan yükselir, kartlar telefonun çevresine açılır, orman masada
büyür, gece mandalla ipe asılır, kazanan kütüğe çıkar. `art/scenes.py` sahneleri kurar.

Arkadaki manzara uygulamanın kendi sahnelerinden (`Design/World`) birleştirilir, gökyüzü
soldan sağa akşamdan geceye döner; onu `art/panorama.py` çizer. Telefonların içindekiler
uygulamanın gerçek ekranlarıdır (`../screenshots/`).

## Çalıştırmak

Python 3, Pillow ve numpy ister; çizimi playwright'ın başsız Chrome'u yapar.

```
pnpm install
pnpm exec playwright install chromium-headless-shell   # yalnızca ilk sefer
pnpm panorama                                          # manzara değiştiyse
pnpm export                                            # ../marketing/ altına yazar
```

`pnpm dev --port 3311` ile açılan düzenleyicide telefonların düz dizildiği önceki set durur.
`pnpm export:editor http://localhost:3311 <klasör>` onu verilen klasöre çıkarır; klasör
verilmezse mağaza görsellerinin üstüne yazar.

## Neyi nerede değiştirirsin

| Ne | Nerede |
|---|---|
| Başlıklar, sahneler, telefonların yeri | `art/scenes.py` |
| Telefonların içindeki ekranlar | `../screenshots/` (yeniden çekmek için `../README.md`, 6. bölüm) |
| Arka plan, baykuş | `art/panorama.py`, sonra `pnpm panorama` (Pillow ve numpy ister) |
| Yazı tipi | `public/fonts/imported/tablefolkcarved.woff2`: Inknut Antiqua ExtraBold, kenarları `art/carve_font.py` ile oyulmuş (SIL Open Font License) |

## Notlar

- Telefon çerçevesi: `public/frames/` klasörü depoda yok, çünkü Apple'ın çerçeve
  görselleri yeniden dağıtılamıyor. `scenes.py` çerçeve olmadan çalışmaz; kullanacak olan
  `~/.claude/skills/app-store-screenshots/template/public/frames/iphone-portrait.png`
  dosyasını `public/frames/` altına kopyalar.
- Görsellerde başka bir oyunun adı geçmez: ekranlar buna göre seçildi, örnek anıların
  oyun adlarını grup koymuş gibi yazıyoruz (`StoreScreenshots.swift`).
- Düzenleyici, [app-store-screenshots](https://www.parthjadhav.com/products/app-store-screenshots)
  şablonundan kuruldu. Şablona eklenenler: `tablefolk` teması, yazı tipinin bütün
  kalınlıklarını açan tek satır, başlıkların satır aralığı, `scripts/` klasörü.
