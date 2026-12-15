# Punta Operating System

**Punta OS**; alt çekirdek/sistem temeli olarak **Debian 13 (Trixie)** üzerinde çalışan, **GNUstep (Objective-C / AppKit)** yerel uygulama ekosistemi, sıfırdan C + Cairo ile geliştirilen **os7wm** pencere yöneticisi, tek merkezli üst menü sunucusu ve **Lighthouse / Fener** dosya yöneticisiyle bütüncül bir masaüstü işletim sistemi ortamıdır.

> [!IMPORTANT]
> **Mimari Prensip (Çekirdek Bağımsızlığı & Punta Dizin Hiyerarşisi):**
> Linux bu sistemde yalnızca üzerine inşa edilen alt/çekirdek katmanıdır. Bu nedenle tüm Punta uygulamaları ve servisleri dağıtıma özgü yollar yerine **Punta sistem hiyerarşisini** kullanır:
> - `/Applications` — Kullanıcı uygulamaları (kanonik Punta `.app` paketleri: `Web.app`, `Notes.app`, `Terminal.app`, `Settings.app`, `DiskUtility.app`, `Player.app`, `Preview.app`, `Activity.app`, `Archive.app`, `Calendar.app`, `Screenshot.app`, `Software.app`, Live ortamda `Installer.app` — arayüzde `OS7Localization` üzerinden seçili dile göre maskelenir)
> - `/Library/CoreServices` — Çekirdek masaüstü servisleri (`Lighthouse.app`, `Dock.app`, `MenuServer.app`, `Greeter.app`)
> - `/Library/PreferencePanes` — Sistem Ayarları modülleri (14 `.prefPane`)
> - `/Library/Themes` — Sistem teması (`OS7Theme`)
> - `/Library/Icons` — Çoklu boyutlu Punta ikon seti (`48x48`, `96x96`, `192x192`, `brand`)
> - `/Library/Localization` — Merkezi çoklu dil tabloları (`en.strings`, `tr.strings`)
> - `/Library/Wallpapers` ve `~/Library/Wallpapers` — Duvar kağıtları
> - `/Library/Preferences` — Sistem geneli yapılandırmalar (`language.conf`, `display.conf`, `displays.conf`)
> - `/Users` ve `/Users/Shared` — Kullanıcı ev dizinleri ve paylaşılan alan
> - `/Volumes` — Kök disk (`/Volumes/Punta`), otomatik bağlanan optik/USB diskler ve ağ paylaşımları
> - `$XDG_RUNTIME_DIR/punta` (`0700`) — Oturum içi IPC, soket, monitör geometrisi ve geçici çalışma dosyaları

---

## Temel Bileşenler & Proje Yapısı

### Çekirdek Masaüstü & Ortak API
- **`os7wm/`**: C + Cairo tabanlı X11 pencere yöneticisi (reparenting, WindowShade, çoklu monitörde monitör başına ekranı kaplama / gerçek çerçevesiz tam ekran [üst bar + Dock gizleme], `WM_TRANSIENT_FOR` modal pencere hizalama, 4 sanal masaüstü, çift yönlü odak ve çökme kurtarma, EWMH desteği).
- **`OS7Kit/`**: Tüm uygulamaların kullandığı ortak sistem API'si (`OS7FileOps.h` atomik dosya motoru + `FICLONE` + `copy_file_range` + `xattr`, harici disk `.Trash-<UID>` çöp izolasyonu ve çoklu disk Çöp Boşaltma/Geri Koyma, `os7TruncateMiddle()` uzun dosya adı kısaltma, `OS7Security.h` kabuk/arşiv güvenliği + `os7RuntimeDir()`, `OS7Localize.h` yerelleştirme + çoklu dil Punta uygulama adı maskeleme, `OS7Sound.h` uyarı sesi sentezleyici, `OS7Screen.h`, `OS7Thumbnails.h`, `OS7DirWatcher.h`).
- **`OS7Theme/`**: Merkezi tema motoru, global sağ tık/açılır menü penceresi, standartlaştırılmış Uygulama Menüsü, birleşik kaydırıcılar (`NSSliderCell`), standart **Punta Info Paneli** ve yerel Aç/Kaydet iletişim kutusu (`OS7FileDialog.m`).
- **`OS7Auth/`**: Yerel grafik parola istemi (`os7-askpass`) ve `libpolkit-agent-1` tabanlı yerli Polkit kimlik doğrulama ajanı (`punta-polkit-agent`).
- **`OS7Icons/` & `Punta Icons/`**: Çoklu boyutlu Punta simge seti, sembolik bağlantı rozeti, dinamik medya/disk türü algılama (`cd_rom`, `usb_hdd`, `hdd`, Live CD/USB tespiti) ve dosya türü/özel klasör eşleme yükleyicisi.
- **`OS7Localization/`**: Merkezi Türkçe (`tr.strings`) ve İngilizce (`en.strings`) dil tabloları.
- **`plymouth/`**: Punta OS açılış ekranı (Plymouth) teması.

### Masaüstü Kabuğu & Yerel Uygulamalar
- **`OS7Greeter/`** (`/Library/CoreServices`): Grafik giriş ekranı (dil seçimi, oturum açma ve deneme kilidi).
- **`OS7MenuServer/` (`MenuServer.app`)** (`/Library/CoreServices`): Tek merkezli üst menü çubuğu, klavye navigasyonu, Spotlight hızlı arama (`Ctrl+Space`), sistem tepsisi (ses, ağ, klavye, pil/parlaklık, saat), bildirim geçmişi + tam ekranda otomatik Rahatsız Etme (Auto-DND), ekran kilidi ve güvenli kapatma/zorla kapatma.
- **`OS7Dock/` (`Dock.app`)** (`/Library/CoreServices`): Uygulama çubuğu (sürükle-bırak ile dosya açma ve çöpe atma, otomatik gizlenme, dinamik boyut, birincil monitör hizalama, canlı pencere önizleme).
- **`OS7Finder/` (`Lighthouse.app` — Fener)** (`/Library/CoreServices`): Masaüstü ve dosya yöneticisi (Simge, Liste, Ayrıntılı Liste ve Miller Sütun görünümleri, büyük dizinler için `O(görünür)` sanal çizim, bağlam duyarlı üst `Görünüm` menüsü, kenar çubuğu sağ tık + disk çıkarma `Eject`, `Sunucuya Bağlan...`, canlı önizleme, gizli dosya aç/kapa, sembolik bağlantı rozeti, kalıcı silme).
- **`OS7Settings/` (`Settings.app`) & `OS7PrefPanes/`**: Tek merkezli Sistem Ayarları (**14 `.prefPane` modülü**: Ekran, Ses, Ağ + Bluetooth, Klavye/Dil, Tarih & Saat + Saat Dilimi, Kullanıcılar, Güç, Sistem/Disk, **Başlangıç Diski (`OS7StartupDisk`)**, Yazı Tipleri, Duvar Kağıdı, Masaüstü & Bar, Fare, İnternet).
- **`OS7Installer/` (`Installer.app`)**: Grafik **Punta Kurulum Sihirbazı** (Dil/Klavye/Saat Dilimi seçimi, Diski Sil, Yanına Kur / Dual-Boot, Doğrudan Bölüm Seçerek Kur, isteğe bağlı ~2 GB **Punta Recovery** bölümü, UEFI + BIOS desteği ve varsayılan gizli / `Esc`-`Shift` ile açılan grafik GRUB2 önyükleyici).
- **`OS7DiskUtility/` (`DiskUtility.app`)**: Görsel **Disk İzlencesi** (orantılı disk çubuğu, Büyüt/Küçült `ext4`/`NTFS`, çoklu dosya sistemi `ext4`/`FAT32`/`exFAT`/`NTFS`/`Linux Swap`, Bağla/Ayır, `.img.gz` bölüm yedeği alma/geri yükleme, **bekleyen işlemler kuyruğu** ve yeni bölüm tablosu önizlemeli güvenli onay penceresi).
- **`OS7Web/` (`Web.app`)**: WPE WebKit + GStreamer + PipeWire tabanlı yerel web tarayıcısı.
- **`OS7Terminal/` (`Terminal.app`)**: Yerel terminal uygulaması.
- **`OS7Notes/` (`Notes.app`)**: Sekmeli, sözdizimi renklendirmeli metin ve kod düzenleyici.
- **`OS7Preview/` (`Preview.app`)**: Görsel ve belge görüntüleyici.
- **`OS7Player/` (`Player.app`)**: `mpv` X11 alt pencere tabanlı medya oynatıcı (gerçek tam ekran + otomatik gizlenen alt kontrol çubuğu, video üstü tek tık Oynat/Duraklat & çift tık Tam Ekran, `Space`/`Esc`/`←`/`→` kısayolları, açılır Oynatma Listesi + otomatik sıradaki parça, Medya Bilgisi penceresi, müzik modunda gömülü/klasör Albüm Kapağı ve 24 çubuklu canlı Spektrum/VU-Metre).
- **`OS7Archive/`**: Zip-slip korumalı arşiv yöneticisi.
- **`OS7Screenshot/`**: Ekran görüntüsü ve işaretleme aracı.
- **`OS7Activity/`**: Sistem ve süreç izleyici.
- **`OS7Calendar/`**: Takvim uygulaması.
- **`OS7Software/`**: Paket ve uygulama yöneticisi.
- **`sdk/` & `OS7Kit/PuntaSDK.h`**: Punta OS Geliştirici SDK'sı (`os7build` / `punta-build` CLI, `HelloPunta` şablon uygulaması, `/Library/SDK`).
- **`tests/`**: Otomatik doğrulama ve hijyen test paketi (`make test`).

---

## Donanım, Performans & Test

- **Gerçek Donanım & Çoklu Monitör:** AMD, Intel, NVIDIA, Wi-Fi ve Bluetooth donanım yazılımları (`firmware-*`), hibrit GPU (`xrandr --setprovideroutputsource`) ve **sınırsız N monitör** sürükle-bırak konumlandırma/çözünürlük ayarları (`OS7Display` + `displays.conf`).
- **Ses, Bluetooth & Otomatik Medya Bağlama:** PipeWire + WirePlumber 0.5 + `libspa-0.2-bluetooth` ile **Bluetooth A2DP/HFP ses** (`OS7Settings → Ağ → Bluetooth`), `os7-automount` + Polkit kurallarıyla şifresiz optik CD/DVD ve USB otomatik bağlama.
- **Düşük RAM & Medya:** `punta-zram.service` (otomatik sıkıştırılmış RAM takası), `OS7Web` donanımsal GPU algılama + disk önbellekli medya tamponu + Uyuyan Sekmeler.
- **Otomatik Testler:**
  ```bash
  make test
  ```

---

## Yol Haritası (Sıradaki Adımlar)
- **Gerçek Donanım GPU & Video Doğrulaması:** Kurulu sistemde (NVIDIA / AMD RX580) ekran sürücüleri, kompozitör (`picom --backend glx`) ve `Web` tarayıcı YouTube oynatma kararlılığının sınanması.
- **Küçük Boy İkonlar (`16x16`, `24x24`):** Araç çubuğu, liste ve kenar çubuğu için tamamlayıcı küçük boy Punta simge seti.
- **Çoklu Dil & Geliştirici Ekosistemi:** Ek dil tabloları (`de`/`fr`/`ru`), `Gorm` için `OS7Kit` bileşen paleti ve SDK dokümantasyonu.

---

## Live ISO Oluşturma ve Test

### 1. Önyüklenebilir Live ISO Derleme
Debian 13 tabanlı önyüklenebilir Punta OS Live ISO imajını oluşturmak için (Debian/Ubuntu veya Fedora host üzerinde):
```bash
sudo bash iso/build_os7_iso.sh
```
Üretilen ISO imajı:
```text
iso/out/punta-os-live-amd64.iso
```

### 2. VirtualBox / QEMU ile Çalıştırma
- **VirtualBox:** 64-bit Linux (Debian 64-bit), en az **2048 MB RAM**, **EFI Etkin (Enable EFI)** seçeneğiyle `iso/out/punta-os-live-amd64.iso` dosyasını optik sürücüye bağlayıp başlatın.
- **Sistem İçi Derleme (Debian/Punta ortamında):**
  ```bash
  sudo bash vm/install_os7.sh
  ```
  veya kök dizindeki `Makefile` ile:
  ```bash
  make all
  ```

---

## Lisans
Bu proje [LICENSE](LICENSE) dosyasında belirtilen **MIT Lisansı** ile lisanslanmıştır.
