# Punta Operating System

**Punta OS**; alt çekirdek/sistem temeli olarak **Debian 13 (Trixie)** üzerinde çalışan, **GNUstep (Objective-C / AppKit)** yerel uygulama ekosistemi, sıfırdan C + Cairo ile geliştirilen kendi pencere yöneticisi, tek merkezli üst menü sunucusu ve **Lighthouse / Fener** dosya yöneticisiyle bütüncül bir masaüstü işletim sistemi ortamıdır.

> [!IMPORTANT]
> **Mimari Prensip (Çekirdek Bağımsızlığı & Punta Dizin Hiyerarşisi):**
> Linux bu sistemde yalnızca üzerine inşa edilen alt/çekirdek katmanıdır. Bu nedenle tüm Punta uygulamaları ve servisleri dağıtıma özgü yollar yerine **Punta sistem hiyerarşisini** kullanır:
> - `/Applications` — Kullanıcı uygulamaları (kanonik Punta `.app` paketleri: `Web.app`, `Notes.app`, `Terminal.app`, `Settings.app`, `DiskUtility.app`, `Player.app`, `Preview.app`, `Activity.app`, `Archive.app`, `Calendar.app`, `Screenshot.app`, `Software.app`, Live ortamda `Installer.app` — arayüzde seçili dile göre maskelenir)
> - `/Library/CoreServices` — Çekirdek masaüstü servisleri (`Lighthouse.app`, `Dock.app`, `MenuServer.app`, `Greeter.app`)
> - `/Library/PreferencePanes` — Sistem Ayarları modülleri (14 `.prefPane`)
> - `/Library/Themes` — Punta sistem teması
> - `/Library/Icons` — Çoklu boyutlu Punta ikon seti (`16x16`, `24x24`, `32x32`, `48x48`, `96x96`, `192x192`, `brand`)
> - `/Library/Localization` — Merkezi çoklu dil tabloları (`en.strings`, `tr.strings`)
> - `/Library/Wallpapers` ve `~/Library/Wallpapers` — Duvar kağıtları
> - `/Library/Preferences` — Sistem geneli yapılandırmalar (`language.conf`, `display.conf`, `displays.conf`)
> - `/Users` ve `/Users/Shared` — Kullanıcı ev dizinleri (`Desktop`, `Documents`, `Downloads`, `Library`, `Library/Defaults`) ve paylaşılan alan
> - `/Volumes` — Kök disk (`/Volumes/Punta`), otomatik bağlanan optik/USB diskler ve ağ paylaşımları
> - `$XDG_RUNTIME_DIR/punta` (`0700`) — Oturum içi IPC, soket, monitör geometrisi ve geçici çalışma dosyaları

---

## Temel Bileşenler & Proje Yapısı

### Çekirdek Masaüstü & Ortak API
- **Punta Pencere Yöneticisi (C + Cairo / X11):** Reparenting, WindowShade, çoklu monitörde monitör başına ekranı kaplama / aktif ekrana yaslama (`Ctrl+Alt+Sol/Sağ`) / gerçek çerçevesiz tam ekran (üst bar + Dock gizleme), `WM_TRANSIENT_FOR` modal pencere hizalama, 4 sanal masaüstü, çift yönlü odak ve çökme kurtarma, EWMH desteği.
- **Punta Sistem Çerçevesi (Kit & HAL):** Tüm uygulamaların kullandığı ortak sistem API'si — atomik dosya motoru (`FICLONE` + `copy_file_range` + `xattr`), harici disk `.Trash-<UID>` çöp izolasyonu ve çoklu disk Çöp Boşaltma/Geri Koyma, uzun dosya adı kısaltma, kabuk/arşiv güvenliği, `noexec` medya uygulama başlatıcısı, ortak modal/CUPS yazıcı diyalogları, yerelleştirme + çoklu dil uygulama adı maskeleme, uyarı sesi sentezleyici, ekran geometrisi, küçük resim önbelleği ve `inotify` dizin izleyici.
- **Punta Tema Motoru:** Merkezi tema, global sağ tık/açılır menü penceresi, standartlaştırılmış Uygulama Menüsü, birleşik kaydırıcılar, standart **Punta Info Paneli** ve yerel Aç/Kaydet iletişim kutusu.
- **Punta Kimlik Doğrulama:** Yerel grafik parola istemi ve `libpolkit-agent-1` tabanlı yerli Polkit kimlik doğrulama ajanı (`punta-polkit-agent`).
- **Punta İkon & Font Sistemi:** Çoklu boyutlu Punta simge seti (`16x16`..`192x192`), sembolik bağlantı rozeti, dinamik medya/disk türü algılama (`cd_rom`, `usb_hdd`, `hdd`, Live CD/USB tespiti) ve `/Library/Fonts` + `~/Library/Fonts` bağımsız yazı tipi mimarisi (**Inter**, **IBM Plex Sans**, **JetBrains Mono**).
- **Merkezi Yerelleştirme:** Türkçe (`tr.strings`) ve İngilizce (`en.strings`) dil tabloları.
- **Açılış Ekranı (`plymouth/`):** Punta OS açılış ekranı (Plymouth) teması.

### Masaüstü Kabuğu & Yerel Uygulamalar
- **`Greeter.app`** (`/Library/CoreServices`): Grafik giriş ekranı (dil seçimi, kullanıcı resimleri, oturum açma ve deneme kilidi).
- **`MenuServer.app`** (`/Library/CoreServices`): Tek merkezli üst menü çubuğu, klavye navigasyonu, Spotlight hızlı arama (`Ctrl+Space`), sistem tepsisi (ses, ağ, klavye, pil/güç `pref_power` ikonu, saat), bildirim geçmişi + tam ekranda otomatik Rahatsız Etme (Auto-DND), ekran kilidi, güvenli kapatma/zorla kapatma ve odak senkronizasyonu.
- **`Dock.app`** (`/Library/CoreServices`): Uygulama çubuğu (sürükle-bırak ile dosya açma ve çöpe atma, otomatik gizlenme, dinamik boyut, birincil monitör hizalama, canlı pencere önizleme).
- **`Lighthouse.app` (Fener)** (`/Library/CoreServices`): Masaüstü ve dosya yöneticisi (Simge, Liste, Ayrıntılı Liste ve Miller Sütun görünümleri, büyük dizinler için `O(görünür)` sanal çizim, çoklu pencerede aktif pencere takibi, bağlam duyarlı üst `Görünüm` menüsü, kenar çubuğu & masaüstü sağ tık + disk çıkarma `Eject`, `Sunucuya Bağlan...`, canlı önizleme, gizli dosya aç/kapa, sembolik bağlantı rozeti, kalıcı silme).
- **`Settings.app` & 14 Ayar Modülü:** Tek merkezli Sistem Ayarları (Ekran, Ses, Ağ + Bluetooth, Klavye/Dil, Tarih & Saat + Saat Dilimi, Kullanıcılar, Güç, Sistem/Disk, **Başlangıç Diski**, Yazı Tipleri, Duvar Kağıdı, Masaüstü & Bar, Fare, İnternet).
- **`Installer.app` (Punta Kurulum Sihirbazı):** Dil/Klavye/Saat Dilimi seçimi, 4 ayrı özet ve onay akışlı kurulum modu (**Diski Sil**, **Yanına Kur / Dual-Boot**, **Seçili Bölümü Biçimlendirerek Kur**, **Mevcut / Çalışan Punta OS'u Yerinde Yükselt & Onar**), zorunlu mod/ana-disk/sistem-hesabı/root-kilidi/UEFI-ESP ve çoklu-ESP belirsizlik korumaları, `stdin` üzerinden güvenli parola aktarımı, isteğe bağlı ~2 GB **Punta Recovery** bölümü, ISO kökünde hazır `Installer.app` ve UEFI + BIOS grafik GRUB2 önyükleyici.
- **`DiskUtility.app` (Disk İzlencesi):** Orantılı disk çubuğu, Büyüt/Küçült (`ext4`/`NTFS`), çoklu dosya sistemi (`ext4`/`FAT32`/`exFAT`/`NTFS`/`Linux Swap`), Bağla/Ayır, `.img.gz` bölüm yedeği alma/geri yükleme, **bekleyen işlemler kuyruğu** ve yeni bölüm tablosu önizlemeli güvenli onay penceresi.
- **`Web.app`:** WPE WebKit + GStreamer + PipeWire tabanlı yerel web tarayıcısı (tamamen simgesel araç çubuğu, modern açılır İndirmeler paneli, satır içi Duraklat/Devam/İptal ve dosya klasörüne gitme, gizli sekme, yer imleri ve indirme yöneticisi).
- **`Terminal.app`:** Yerel terminal uygulaması.
- **`Notes.app`:** Sekmeli, sözdizimi renklendirmeli metin ve kod düzenleyici.
- **`Preview.app`:** Görsel ve belge görüntüleyici.
- **`Player.app`:** `mpv` X11 alt pencere tabanlı medya oynatıcı (gerçek tam ekran + otomatik gizlenen alt kontrol çubuğu, video üstü tek tık Oynat/Duraklat & çift tık Tam Ekran, `Space`/`Esc`/`←`/`→` kısayolları, yeniden boyutlandırılabilir açılır Oynatma Listesi + kayıtlı `.m3u` listeler, Medya Bilgisi penceresi, müzik modunda gömülü/klasör Albüm Kapağı ve 24 çubuklu canlı Spektrum/VU-Metre).
- **`Archive.app`:** Zip-slip korumalı arşiv yöneticisi.
- **`Screenshot.app`:** Ekran görüntüsü ve işaretleme aracı.
- **`Activity.app`:** Sistem ve süreç izleyici.
- **`Calendar.app`:** Takvim uygulaması.
- **`Software.app`:** Paket ve uygulama yöneticisi.
- **Punta SDK (`sdk/` & `PuntaSDK.h`):** Punta OS Geliştirici SDK'sı (`punta-build` CLI, `HelloPunta` şablon uygulaması, `/Library/SDK`).
- **Otomatik Test Paketi (`tests/`):** Yerelleştirme, güvenlik hijyeni, kabuk sözdizimi, C/Objective-C derleme ve gerileme koruyucuları (`make test`).

---

## Donanım, Performans & Test

- **Gerçek Donanım & Çoklu Monitör:** AMD, Intel, NVIDIA, Wi-Fi ve Bluetooth donanım yazılımları (`firmware-*`), hibrit GPU (`xrandr --setprovideroutputsource`) ve **sınırsız N monitör** sürükle-bırak konumlandırma/çözünürlük ayarları (`displays.conf`).
- **Ses, Bluetooth & Otomatik Medya Bağlama:** PipeWire + WirePlumber 0.5 + `libspa-0.2-bluetooth` ile **Bluetooth A2DP/HFP ses** (`Ayarlar → Ağ → Bluetooth`), Polkit kurallarıyla şifresiz optik CD/DVD ve USB otomatik bağlama ve çıkarılan cihazların yeniden bağlanmasını önleyen koruma (`ejected_devs`).
- **Düşük RAM & Medya:** `punta-zram.service` (otomatik sıkıştırılmış RAM takası), `Web.app` donanımsal GPU algılama + disk önbellekli medya tamponu + Uyuyan Sekmeler.
- **Otomatik Testler:**
  ```bash
  make test
  python3 tests/run_tests.py --strict
  ```
  (89/89 otomatik kontrol: 633/633 birebir Türkçe/İngilizce yerelleştirme eşitliği, sözdizimi/güvenlik hijyeni, 11 kabuk betiği için `bash -n`, `puntawm` C derleme denetimi, Debian chroot başlıklarıyla 36 Objective-C hedefinin derleme doğrulaması, `*Info.plist` `NSExecutable`/`APP_NAME` eşitliği, benzersiz `machine-id`, kurulum/UEFI/multi-ESP/fstab canlı güvenlik testleri ve sıfır eski marka gerileme koruyucusu.)

---

## Yol Haritası (Sıradaki Adımlar)
- **Gerçek Donanım GPU & Video Doğrulaması:** Kurulu sistemde (NVIDIA / AMD RX580) ekran sürücüleri, kompozitör (`picom --backend glx`) ve `Web.app` YouTube oynatma kararlılığının sınanması.
- **Çoklu Dil & Geliştirici Ekosistemi:** Ek dil tabloları (`de`/`fr`/`ru`), `Gorm` için Punta bileşen paleti ve SDK dokümantasyonu.

---

## Live ISO Oluşturma ve Test

### 1. Önyüklenebilir Live ISO Derleme
Debian 13 tabanlı önyüklenebilir Punta OS Live ISO imajını oluşturmak için:
```bash
sudo bash iso/build_punta_iso.sh
```
Üretilen ISO imajı ve taşınabilir SHA-256 doğrulama dosyası:
```text
iso/out/punta-os-live-amd64.iso
iso/out/punta-os-live-amd64.iso.sha256
```

### 2. VirtualBox / QEMU ile Çalıştırma
- **VirtualBox:** 64-bit Linux (Debian 64-bit), en az **2048 MB RAM**, **EFI Etkin (Enable EFI)** seçeneğiyle `iso/out/punta-os-live-amd64.iso` dosyasını optik sürücüye bağlayıp başlatın.
- **Sistem İçi Derleme (Debian/Punta ortamında):**
  ```bash
  make all
  ```

---

## Lisans
Bu proje [LICENSE](LICENSE) dosyasında belirtilen **MIT Lisansı** ile lisanslanmıştır.
