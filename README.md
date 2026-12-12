# Punta Operating System

**Punta OS**; alt çekirdek/sistem temeli olarak **Debian 13 (Trixie)** üzerinde çalışan, **GNUstep (Objective-C / AppKit)** yerel uygulama ekosistemi, sıfırdan C + Cairo ile geliştirilen **os7wm** pencere yöneticisi, tek merkezli üst menü sunucusu ve **Lighthouse / Fener** dosya yöneticisiyle bütüncül bir masaüstü işletim sistemi ortamıdır.

> [!IMPORTANT]
> **Mimari Prensip (Çekirdek Bağımsızlığı & Punta Dizin Hiyerarşisi):**
> Linux bu sistemde yalnızca üzerine inşa edilen alt/çekirdek katmanıdır. Bu nedenle tüm Punta uygulamaları ve servisleri dağıtıma özgü yollar yerine **Punta sistem hiyerarşisini** kullanır:
> - `/Applications` — Sistem ve kullanıcı uygulamaları (`.app` paketleri)
> - `/Library/PreferencePanes` — Sistem Ayarları modülleri (`.prefPane`)
> - `/Library/Themes` — Sistem teması (`OS7Theme`)
> - `/Library/Icons` — Çoklu boyutlu Punta ikon seti (`48x48`, `96x96`, `192x192`, `brand`)
> - `/Library/Localization` — Merkezi çoklu dil tabloları (`en.strings`, `tr.strings`)
> - `/Library/Wallpapers` ve `~/Library/Wallpapers` — Duvar kağıtları
> - `/Library/Preferences` — Sistem geneli yapılandırmalar (`language.conf`, `display.conf`)
> - `/Users` ve `/Users/Shared` — Kullanıcı ev dizinleri ve paylaşılan alan
> - `/Volumes` — Harici diskler ve ağ bağlantıları
> - `$XDG_RUNTIME_DIR/punta` (`0700`) — Oturum içi IPC, soket ve geçici çalışma dosyaları

---

## Temel Bileşenler & Proje Yapısı

### Çekirdek Masaüstü & Ortak API
- **`os7wm/`**: C + Cairo tabanlı X11 pencere yöneticisi (reparenting, WindowShade, çift yönlü odak ve çökme kurtarma, EWMH desteği).
- **`OS7Kit/`**: Tüm uygulamaların kullandığı ortak sistem API'si (`OS7FileOps.h` atomik dosya motoru + `FICLONE` + `xattr`, `OS7Security.h` kabuk/arşiv güvenliği + `os7RuntimeDir()`, `OS7Localize.h` yerelleştirme, `OS7Sound.h` uyarı sesi sentezleyici, `OS7Screen.h`, `OS7Thumbnails.h`, `OS7DirWatcher.h`).
- **`OS7Theme/`**: Merkezi tema motoru, global sağ tık/açılır menü penceresi, standart **Punta Info Paneli** ve yerel Aç/Kaydet iletişim kutusu (`OS7FileDialog.m`).
- **`OS7Auth/`**: Yerel grafik parola istemi (`os7-askpass`) ve `libpolkit-agent-1` tabanlı yerli Polkit kimlik doğrulama ajanı (`punta-polkit-agent`).
- **`OS7Icons/` & `Punta Icons/`**: Çoklu boyutlu Punta simge seti, sembolik bağlantı rozeti ve dosya türü/özel klasör eşleme yükleyicisi.
- **`OS7Localization/`**: Merkezi Türkçe (`tr.strings`) ve İngilizce (`en.strings`) dil tabloları.
- **`plymouth/`**: Punta OS açılış ekranı (Plymouth) teması.

### Masaüstü Kabuğu & Yerel Uygulamalar
- **`OS7Greeter/`**: Grafik giriş ekranı (dil seçimi, oturum açma ve deneme kilidi).
- **`OS7MenuServer/`**: Tek merkezli üst menü çubuğu, klavye navigasyonu, hızlı arama, sistem tepsisi (ses, ağ, klavye, pil, saat), ekran kilidi ve güvenli kapatma/zorla kapatma.
- **`OS7Dock/`**: Uygulama çubuğu (sürükle-bırak ile dosya açma ve çöpe atma, otomatik gizlenme, dinamik boyut, canlı pencere önizleme).
- **`OS7Finder/` (Lighthouse / Fener)**: Masaüstü ve dosya yöneticisi (Simge, Liste, Ayrıntılı Liste ve Miller Sütun görünümleri, canlı önizleme, gizli dosya aç/kapa, sembolik bağlantı rozeti, kalıcı silme, ağ paylaşımı).
- **`OS7Settings/` & `OS7PrefPanes/`**: Tek merkezli Sistem Ayarları (13 `.prefPane` modülü: Ekran, Ses, Ağ, Klavye/Dil, Tarih & Saat, Kullanıcılar, Güç, Sistem/Disk, Yazı Tipleri, Duvar Kağıdı, Masaüstü & Bar, Fare, İnternet).
- **`OS7Web/`**: WPE WebKit + GStreamer + PipeWire tabanlı yerel web tarayıcısı.
- **`OS7Terminal/`**: Yerel terminal uygulaması.
- **`OS7Notes/`**: Sekmeli, sözdizimi renklendirmeli metin ve kod düzenleyici.
- **`OS7Preview/`**: Görsel ve belge görüntüleyici.
- **`OS7Player/`**: Medya oynatıcı.
- **`OS7Archive/`**: Zip-slip korumalı arşiv yöneticisi.
- **`OS7Screenshot/`**: Ekran görüntüsü ve işaretleme aracı.
- **`OS7Activity/`**: Sistem ve süreç izleyici.
- **`OS7Calendar/`**: Takvim uygulaması.
- **`OS7Software/`**: Paket ve uygulama yöneticisi.
- **`sdk/` & `OS7Kit/PuntaSDK.h`**: Punta OS Geliştirici SDK'sı (`os7build` / `punta-build` CLI, `HelloPunta` şablon uygulaması, `/Library/SDK`).
- **`tests/`**: Otomatik doğrulama ve hijyen test paketi (`make test`).

---

## Donanım, Performans & Test

- **Gerçek Donanım & Düşük RAM:** `punta-zram.service` (otomatik sıkıştırılmış RAM takası), `OS7Web` donanımsal GPU/VA-API algılama + disk önbellekli medya tamponu + Uyuyan Sekmeler, yerleşik **Bluetooth Yöneticisi** (`OS7Settings → Ağ → Bluetooth`) ve oturum açılışında otomatik çift ekran (`xrandr`) desteği.
- **Otomatik Testler:**
  ```bash
  make test
  ```

---

## Yol Haritası (Sıradaki Adımlar)
- **Punta Kurulum Sihirbazı (`OS7Installer`):** Live ortamdan SSD/HDD'ye grafik kurulum.
- **İsteğe Bağlı `Punta Recovery` Bölümü (~2 GB, varsayılan açık):** İnternet ve USB olmadan açılışta (`Esc`/`Shift`) onarım ve sıfırdan temiz kurulum.
- **Başlangıç Diski (`Startup Disk`):** Ayarlar → Sistem içinden UEFI (`efibootmgr`) / GRUB2 açılış diski seçme ve Kurtarma Modunda yeniden başlatma.
- **Küçük Boy İkonlar (`16x16`, `24x24`):** İleride eklenecek tamamlayıcı Punta simge boyutları.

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
