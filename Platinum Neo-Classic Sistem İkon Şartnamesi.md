# Platinum Neo-Classic Sistem İkonları Tasarım Şartnamesi

- **Sürüm:** 3.0 (Punta OS / PuntaGEMINI — Nihai Üretim)
- **Kapsam:** İşletim Sistemi Çekirdek Arayüz İkon Seti (`16 px` – `192 px`)
- **Estetik Yönelim:** Mac OS 7 / Mac OS 8 (Platinum) Renk Mirası + Organik Yuvarlatılmış İzometrik Vektör (`32–192 px`) & Flat Sade Sistem Sembolleri (`16–24 px`)
- **Hedef Çalışma Zamanı:** `PuntaIcons/PuntaIconLoader.h` ve `Punta Icons/` çoklu boyutlu PNG ikon havuzu

---

## 1. Amaç ve Tasarım Felsefesi

Bu şartname, Punta OS'un tüm dosya yöneticisi, masaüstü, depolama, donanım, belge ve sistem araçları ikonlarında görsel bütünlük sağlamak amacıyla hazırlanmıştır. Tasarım dili, klasik 90'lar masaüstü işletim sistemlerinin sıcak, donanımsal ve dokunsal kimliğini korurken; modern ekranlara uygun pürüzsüz vektör geometrisi kullanır.

- **Büyük ve orta boyutlarda (`32 px` – `192 px`):** 30° izometrik projeksiyon ile fiziksel nesne hissi ve derinlik vurgulanır.
- **Küçük liste, menü ve panel boyutlarında (`16 px` – `24 px`):** İzometrik kırılma ve bulanıklığı önlemek için **flat (önden düz / ortografik)** ve sadeleştirilmiş tasarım dili uygulanır.

---

## 2. Izgara, Perspektif ve Geometri Kuralları

### 2.1. Perspektif ve Yönelim

- **İzometrik Katman (`32 px` – `192 px`):**
  - **Standart Açı:** Tüm üç boyutlu nesneler `30°` standart izometrik projeksiyon ile çizilir.
  - **Bakış Yönü:** Nesnelerin ön/ana kimlik yüzeyi (klasör etiketi, monitör ekranı, sürücü portları) sol ön düzleme bakar.
  - **Form Özgürlüğü:** Her nesne zorla küp formuna sokulmaz; ancak tüm nesneler aynı izometrik eksenlere ve ortak zemin düzlemine oturur (ör. klasörler dikey ince prizma, ayarlar yatay kontrol plakası, sunucular kompakt kübik kasa).
- **Flat Katman (`16 px`, `24 px`):**
  - **Projeksiyon:** Tamamen önden düz (ortografik 2D) çizilir; 30° yan/üst derinlik yüzeyleri kaldırılır.
  - **Piksel Hizalama:** Tüm yatay ve dikey kenarlar tam piksel ızgarasına (`0.5 px` stroke merkezi) oturtulur.

### 2.2. Artboard, Güvenli Alan ve Hedef Boyutlar (Punta OS Uyumlu)

`PuntaIconLoader.h` çalışma zamanı kovalarıyla (`16x16`, `24x24`, `32x32`, `48x48`, `96x96`, `192x192`) tam tam-sayı bölünebilirlik sağlamak için ana çalışma alanı **`192 × 192 px`** olarak sabitlenir (`192`, tüm hedef boyutların ortak tam katıdır).

| Hedef Boyut | Ölçek Oranı | Güvenli Alan (Aktif) | Kenar Boşluğu | Tasarım Modu |
| :--- | :---: | :---: | :---: | :--- |
| **`192 × 192 px`** | `1×` (Master) | `168 × 168 px` | `12 px` | LOD 1 — İzometrik (Vitrin) |
| **`96 × 96 px`** | `1/2×` | `84 × 84 px` | `6 px` | LOD 1 — İzometrik (Vitrin) |
| **`48 × 48 px`** | `1/4×` | `42 × 42 px` | `3 px` | LOD 2 — İzometrik (Masaüstü) |
| **`32 × 32 px`** | `1/6×` | `28 × 28 px` | `2 px` | LOD 2 — İzometrik (Kompakt) |
| **`24 × 24 px`** | `1/8×` | `20 × 20 px` | `2 px` | LOD 3 — **Flat / Sade** |
| **`16 × 16 px`** | `1/12×` | `14 × 14 px` | `1 px` | LOD 3 — **Flat / Sade** |

### 2.3. Ortak Zemin Çizgisi, Optik Hacim ve Rozet (Overlay) Güvenliği

- **Ortak Zemin Çizgisi (Baseline):** İzometrik ikonların alt temas noktası `192 px` tuvalde **`y = 174 px`** eksenine oturtulur; yan yana dizilen uzun ve alçak ikonlar aynı zeminde durur.
- **Optik Hacim Oranları (`168 px` güvenli alan içinde):**
  - Dikey ince nesneler (`folder`, `trash`, `file`): ~%90 yükseklik.
  - Kübik/kare nesneler (`nas`, `terminal`, `package`): ~%82 yükseklik/genişlik.
  - Alçak/yatay nesneler (`hdd`, `usb_hdd`, `settings`): ~%95 genişlik.
- **Kısayol (Symlink) Rozet Güvenli Bölgesi:** `PuntaIconLoader.h` (`puntaDrawSymlinkBadgeInRect`) kısayol okunu ikonun **sol alt köşesine** (~%30 genişlikte) çizer. Bu nedenle LED, durum ışığı, önemli port veya klasör mührü gibi ayırt edici detaylar sol alt köşeye yerleştirilmez.

### 2.4. Kontur, Organik Köşe Yuvarlatma ve Gradyan Kuralları

Tüm vektör konturlarında **`stroke-linejoin="round"`** ve **`stroke-linecap="round"`** zorunludur. Keskin/kübik çokgen köşeler yerine tüm dış kasa, kapak, ekran ve oluk kenarlarında yumuşak Bezier yuvarlatma (`quadratic/cubic`) ve yüzeylerde hafif doğrusal gradyan gölgelendirme uygulanır.

| Boyut | Dış Kontur (`#464646`) | İç Ayrım (`#787878`) | Dış Köşe Radius | İç Panel Radius |
| :--- | :---: | :---: | :---: | :---: |
| **`192 px`** | `2.2 px` | `1.0 – 1.2 px` | `8 – 12 px` | `5 – 7 px` |
| **`96 px`** | `1.5 px` | `0.8 px` | `4 – 6 px` | `2.5 – 3.5 px` |
| **`48 px`** | `1.25 px` | `0.7 px` | `2.5 – 3.5 px` | `1.5 – 2 px` |
| **`32 px`** | `1.1 px` | `0.6 px` (yalnızca ana kenar) | `1.5 – 2 px` | `1 px` |
| **`24 px` (Flat)** | `1.4 px` | `1 px` (opsiyonel) | `2.5 – 3 px` | `1.2 – 1.6 px` |
| **`16 px` (Flat)** | `1 px` | Yok | `1.5 – 1.8 px` | `0.8 – 1 px` |

---

## 3. Işık, Gölge ve Renk Sistemi

### 3.1. Aydınlatma Modeli ve Platinum Pah Parıltısı

- **Işık Kaynağı (`32–192 px`):** Sol üst arka çaprazdan gelen sabit stüdyo ışığı.
- **Yüzey Tonlaması:**
  1. **Üst Yüzeyler:** En parlak ton (ışığı doğrudan alır).
  2. **Sol Ön Yüzeyler:** Orta / ana ton.
  3. **Sağ Yan Yüzeyler:** En koyu gölge tonu.
- **Platinum Kenar Parıltısı (Specular Bevel — `48–192 px`):** Klasik Mac OS 8 dokunsallığını vermek için üst yüzey ile sol ön yüzeyin birleştiği iç kırılım kenarına **`#FFFFFF` (%65–75 opaklık)** renginde ince bir parlak pah (`1.5 px` @192 px, `1 px` @96/48 px) eklenir.
- **Kabartma / Oyma Mühür (Deboss — `48–192 px`):** Klasör ön kapağındaki koyu mavi (`#5C5C8A`) piktogram mühürlerinin okunabilirliğini artırmak için sağ alt kenarına `1 px` açık ton (`#B3B3DA`) kabartma parıltısı eklenir.
- **Temas Gölgesi (Contact Shadow):**
  - `192 px` / `96 px`: İkonun altında `%16–20` opaklıkta `#222222` yumuşak izometrik elips/poligon gölge (`blur: 4 px` @192 px, `2 px` @96 px). Tuval kenarından taşmamalıdır.
  - `48 px`: `%14` opaklıkta keskin veya `1 px` yumuşatılmış minimal gölge.
  - `32 px`, `24 px`, `16 px`: **Temas gölgesi kullanılmaz.**
- **Koyu Zemin & Seçili Durum Testi:** Tüm ikonlar hem klasik Platinum gri (`#DDDDDD`), hem koyu masaüstü duvar kağıdı (`#2B3A4A`), hem de seçili Finder vurgusu üzerinde okunabilirlik testinden geçmelidir.

### 3.2. Resmi Renk Paleti (HEX Kodları)

| Renk Grubu | Kullanım Alanı | Açık Ton (Üst) | Orta Ton (Sol / Flat Ana) | Koyu Ton (Sağ / Detay) |
| :--- | :--- | :---: | :---: | :---: |
| **Platin Gri** | Donanım kasaları, diskler, monitörler | `#EEEEEE` | `#D9D9D9` | `#A9A9A9` |
| **Klasör Mavisi** | Klasörler, dizinler, arşivler | `#B3B3DA` | `#8787B3` | `#5C5C8A` |
| **Krem / Karton** | Belgeler, klasör içi sayfalar, paketler | `#FDFDFD` | `#EFE3B8` | `#D4C38B` |
| **Koyu Antrasit** | Ekranlar, dış konturlar, derin oyuklar | `#4A4A4A` | `#3B3B3B` | `#222222` |

### 3.3. Sistem Vurgu Renkleri

- **Aktif Durum / Terminal İmleci (Yeşil):** `#548700` (Parlak LED çekirdeği / vurgusu: `#87B387`)
- **Uyarı / Paket Bandı (Mercan Kırmızı):** `#C46D6D`
- **Ağ ve Bağlantı (Camgöbeği):** `#87B3B3`

---

## 4. Çekirdek İkon Envanteri ve Görsel Tanımları

### 4.1. Dosya ve Klasörler

1. **Standart Klasör (`folder-default` → `folder`):** Yüksek okunabilirlik için **karşıdan görünüm (2.5D)** klasik Mac OS Platinum klasörü. Üst sol kulakçıklı lavanta-mavi gradyan gövde, üstten hafif taşan krem belge kenarı ve ön kapakta kıvrık köşeli beyaz belge amblemi. (`16/24 px`: sade düz klasör silüeti.)
2. **Özel Dizin Klasörleri:** Standart klasör gövdesi üzerine `#5C5C8A` koyu mavi renkte basılı (`#B3B3DA` kabartmalı) tek renkli piktogram mühürleri:
   - `folder-home` (`home`): Ev silüeti
   - `folder-desktop` (`desktop`): Masaüstü/monitör çerçevesi
   - `folder-docs` (`documents`): Belge yaprağı
   - `folder-downloads` (`download`): Aşağı yönlü indirme oku
   - `folder-music` (`music`): Müzik notası
   - `folder-pictures` (`pictures`): Dağ/güneş çerçevesi
   - `folder-videos` (`videos`): Film şeridi / oynat simgesi
   - `folder-applications` (`applications`): Uygulama `A` / araç kalemi-cetvel simgesi
   - `folder-system` (`system`): Sistem kontrol plakası / çekirdek simgesi
3. **Genel Belge ve Metin Dosyaları:**
   - **Genel Dosya (`file-generic` → `file`, `unknown`):** Yüksek okunabilirlik için **karşıdan görünüm (2.5D)** dik krem/beyaz sayfa (`#FFFDF8` → `#F2E9CC`), sağ üst köşede katlı kıvrım ve hafif sayfa kalınlığı.
   - **Metin Dosyası (`file-text` → `file_txt`, `file_md`):** Kıvrık sayfa üzerinde `#A9A9A9` yatay metin satırları.
   - **Uzantı Rozetli Dosya Şablonu (`file_<ext>`):** `Punta Icons/` altındaki 141 uzantı ikonu aynı karşıdan belge şablonunu kullanır; alt orta bölgeye kategori renginde (`#C46D6D` belge/ofis, `#8787B3` arşiv/paket, `#6A9A9A` kod/web, `#548700` betik, `#B58952` görsel/font, `#8B6E9E` ses/video, `#555555` ikili/sistem) yatay uzantı rozeti yerleştirilir (`32/24/16 px` boyutlarda mikro metin yerine yalnızca kategori renk bandı gösterilir).

### 4.2. Depolama ve Sürücüler

4. **Dahili Sabit Disk (`drive-internal` → `hdd`):** Yuvarlatılmış köşeli alüminyum kasa. Üst yüzeyde işlenmiş **anahtar deliği (platter + aktüatör)** kabartması ve köşe vidaları; alt gövde sol ön yüzünde SATA portu ve yeşil aktiflik LED'i (`#548700` / `#89D66A`).
5. **NAS / Ağ Depolama (`drive-nas` → `nas`):** Kompakt kübik sunucu kasası. Sol ön yüzde dikey havalandırma ızgaraları, disk kızak çizgileri ve sağ üst köşede yeşil durum LED'i.
6. **Harici Taşınabilir Disk (`drive-external` → `usb_hdd`):** İnce uzun taşınabilir disk kutusu, sol ön yüzünde USB portu ve camgöbeği (`#87B3B3`) durum şeridi.
7. **Optik Medya (`drive-optical` → `cd_rom`):** Sadece tek başına parlak platin CD/DVD diski; şeffaf merkez mil deliği ve hafif yanardöner lavanta/camgöbeği çapraz yansıma.

### 4.3. Sistem Araçları ve Uygulama Paketleri

8. **Sistem Ayarları (`system-settings` → `settings`):** Çark içermeyen, yuvarlatılmış köşeli ince platin kontrol plakası. Üzerinde iki adet hap kanallı (pill groove) kaydırma çubuğu, mercan/gri kademe çizgileri ve yeşil durum LED'i. (`16/24 px`: düz plaka üzerinde 2 yatay kaydırma çubuğu.)
9. **Terminal (`app-terminal` → `terminal`):** Kaba CRT monitör yerine **yatık, ince platin çerçeveli flat ekran paneli**. Gömülü parlak koyu antrasit ekran (`#222222`) üzerinde klasik ince başlık şeridi ve `#89D66A` yeşil `>_` komut istemi. (`16/24 px`: ayaksız düz terminal ekranı içinde `>_`.)
10. **Çöp Kutusu (`system-trash-empty` → `trash`, `system-trash-full` → `trash_full`):** Alta doğru hafif daralan **silindirik, dikey oluklu metalik gri hazne** ve yuvarlak parlak ağız halkası. Dolu durumunda koyu hazne içinden yükselen pastel renkli (mercan, krem, mint-camgöbeği, lavanta) buruşuk kağıtlar görünür.
11. **Paket Yöneticisi (`system-package` → `package`):** Mercan kırmızı (`#C46D6D`) güvenlik bandıyla mühürlenmiş krem karton kutu; ön yüzde beyaz kargo etiketi bulunur.
12. **Uygulama ve Sistem Paketleri:**
    - `app`: Vites kutusu gibi arka arkaya **dik duran 3B izometrik dişli çarklar** (platin + lavanta).
    - `app_web`: Camgöbeği 3B dünya küresi üzerinde beyaz fare oku.
    - `bundle`: Lavanta bantlı platin paket kutusu üzerinde 3B uygulama çarkı.
    - `framework`: Aralarında camgöbeği ayırıcı halkalar bulunan üst üste dizilmiş 3 metalik disk.

### 4.4. Ağ, Medya ve Donanım (Genişletme Seti)

13. **Ağ ve İnternet (`system-network` → `network`):** Üstteki monitör önde/üstte olacak şekilde eşit aralıklı **yonca (üçgen) düzeninde 3 kompakt platin monitör**.
14. **Ses ve Multimedya (`system-audio` → `audio`):** Koyu antrasit hoparlör konili kompakt platin stüdyo monitörü.
15. **Güvenlik ve Kilit (`system-security` → `security`):** Platin gövdeli, kalın metal kelepçeli izometrik asma kilit (`16/24 px`: düz önden asma kilit).

---

## 5. Çoklu Çözünürlük (LOD) Sadeleştirme Kuralları

| Kademe | Boyutlar | Projeksiyon | Görsel Kurallar ve Kısıtlamalar |
| :--- | :--- | :--- | :--- |
| **LOD 1: Vitrin** | `192 px`, `96 px` | **30° İzometrik** | Tüm detaylar açıktır: Köşe vidaları, havalandırma yarıkları, `1 px` Platinum pah parıltıları, mühür kabartmaları, kademe çizgileri ve yumuşak temas gölgesi tam uygulanır. |
| **LOD 2: Masaüstü** | `48 px`, `32 px` | **30° İzometrik (Sade)** | Mikro detaylar (köşe vidaları, ince kademe çizgileri, sık ızgaralar) kaldırılır. LED ışıkları, ana portlar ve ön kapak mühürleri korunur. `48 px`'te hafif gölge; `32 px`'te temas gölgesi kaldırılır. |
| **LOD 3: Liste / Panel** | `24 px`, `16 px` | **Flat (2D Ortografik)** | **İzometrik derinlik, yan yüzeyler, kabartmalar ve temas gölgesi tamamen kapatılır.** Önden düz sade silüet, `1 px` (`16 px`) / `1.5 px` (`24 px`) piksel-hizalı `#3B3B3B` kontur ve 1–2 ana Platinum renk bloğu ile maksimum okunabilirlik sağlanır. |

---

## 6. Dosya Adlandırma, Rasterizasyon ve `PuntaIconLoader` Eşleme Standardı

### 6.1. Kaynak ve Çıktı Formatı

- **Kaynak Dosyalar (Vektör):** Katmanlı SVG (`.svg`), renk profili **sRGB IEC61966-2.1**. Her ikon için en fazla 3 kaynak dosya üretilir:
  - `sources/lod1/<kanonik-ad>.svg` (`192 × 192` → `192x192` ve `96x96` PNG üretir)
  - `sources/lod2/<kanonik-ad>.svg` (`48 × 48` → `48x48` ve `32x32` PNG üretir)
  - `sources/lod3/<kanonik-ad>.svg` (`24 × 24` veya `16 × 16` flat → `24x24` ve `16x16` PNG üretir)
- **Çalışma Zamanı Çıktısı (Punta OS):** Şeffaf arka planlı, 8-bit RGBA PNG dosyaları, doğrudan `Punta Icons/<boyut>/<sistem_adi>.png` yoluna aktarılır (ör. `rsvg-convert` veya `resvg` ile).

### 6.2. Kanonik Ad → Punta OS (`PuntaIconLoader.h`) Eşleme Tablosu

| Kanonik Şartname Adı | Punta OS Dosya Adı (`Punta Icons/<boyut>/`) | Kategori |
| :--- | :--- | :--- |
| `folder-default` | `folder.png` | Klasör |
| `folder-home` | `home.png` | Özel Dizin |
| `folder-desktop` | `desktop.png` | Özel Dizin |
| `folder-docs` | `documents.png` | Özel Dizin |
| `folder-downloads` | `download.png` | Özel Dizin |
| `folder-music` | `music.png` | Özel Dizin |
| `folder-pictures` | `pictures.png` | Özel Dizin |
| `folder-videos` | `videos.png` | Özel Dizin |
| `folder-applications` | `applications.png` | Özel Dizin |
| `file-generic` | `file.png`, `unknown.png` | Belge |
| `file-text` | `file_txt.png`, `file_md.png` | Belge |
| `drive-internal` | `hdd.png` | Depolama |
| `drive-nas` | `nas.png` | Depolama |
| `drive-external` | `usb_hdd.png` | Depolama |
| `drive-optical` | `cd_rom.png` | Depolama |
| `system-settings` | `settings.png` | Sistem |
| `system-trash-empty` | `trash.png` | Sistem |
| `system-trash-full` | `trash_full.png` | Sistem |
| `system-network` | `network.png` | Ağ |
| `app-generic` | `app.png` | Uygulama |
| `app-web` | `app_web.png` | Uygulama |
| `system-bundle` | `bundle.png` | Sistem Paketi |
| `system-framework` | `framework.png` | Sistem Paketi |
| `app-terminal` | `terminal.png` (veya uygulama ikonu) | Uygulama |
| `system-package` | `package.png` | Sistem |
| `system-audio` | `audio.png` | Medya |
| `system-security` | `security.png` | Güvenlik |
