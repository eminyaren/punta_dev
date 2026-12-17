# Punta OS: Marka ve İsimlendirme Kuralı

Bu projenin resmi ve tek adı **Punta** / **Punta OS**'tur. Eski prototip marka adı (kodu, arayüzü, betikleri ve belgeleri kapsayacak şekilde) **hiçbir yerde** kullanılmayacaktır.

1. **Kaynak Kod, Dosya ve Dizin Adları (Sıfır Eski Marka Kuralı):**
   - Tüm dizinler, dosya adları, ikili (binary) adları, `Makefile`/`GNUmakefile` hedefleri, betikler, sınıf/fonksiyon/makro adları (`Punta*`, `punta*`, `PUNTAL(...)`), tema adı (`Punta.theme` / `PuntaTheme`), pencere yöneticisi (`puntawm`), sistem servisleri (`punta-session`, `punta-dm`, `punta-automount`, `punta-run-as-root`, `punta-askpass`, `punta-polkit-agent`), SDK (`punta-build`) ve ayar anahtarları **yalnızca `Punta` / `punta`** önekiyle adlandırılır.
   - Kaynak kodun hiçbir yerinde (yorumlar dahil) eski prototip adı, öneki veya kısaltması kullanılamaz. (Yalnızca mevcut yerel çalışma klasörünün dosya sistemi yolu istisnadır.)
   - Bu kural [tests/run_tests.py](file:///home/eminyaren/OS7GEMINI/tests/run_tests.py) içindeki otomatik regresyon testiyle (`make test`) zorunlu olarak denetlenir.
2. **Kullanıcı Arayüzü & Paket Meta Verileri:**
   - Pencere başlıklarında, menülerde, uyarı diyaloglarında, `*Info.plist` dosyalarında ve yerelleştirme tablolarında (`PuntaLocalization/tr.strings`, `PuntaLocalization/en.strings`) yalnızca **Punta** / **Punta OS** ve kanonik uygulama adları kullanılır.
3. **Belgeler, Raporlar ve Yanıtlar:**
   - Tüm plan belgelerinde, durum raporlarında, `README.md` içinde ve kullanıcıya verilen yanıtlarda sistem adı her zaman **Punta** veya **Punta OS** olarak yazılır.
   - Uygulamalar ve servisler her zaman kanonik Punta adlarıyla anılır: **Fener (`Lighthouse.app`)**, **Web (`Web.app`)**, **Oynatıcı (`Player.app`)**, **Ayarlar (`Settings.app`)**, **Dock (`Dock.app`)**, **Menü Sunucusu (`MenuServer.app`)**, **Giriş Ekranı (`Greeter.app`)**, **Kurulum (`Installer.app`)**, **Disk İzlencesi (`DiskUtility.app`)**, **Notlar (`Notes.app`)**, **Önizleme (`Preview.app`)**, **Terminal (`Terminal.app`)**, **Arşiv (`Archive.app`)**, **Ekran Görüntüsü (`Screenshot.app`)**, **Etkinlik (`Activity.app`)**, **Takvim (`Calendar.app`)**, **Yazılım (`Software.app`)**.
4. **Marka & Fener (`Lighthouse`) İkon Koruması:**
   - **Fener (`Lighthouse`)** dosya yöneticisinin ikonu (`Punta Icons/*/file_manager.png`) ve `Punta Icons/brand/` altındaki marka amblemleri Punta OS'un görsel kimliğinin parçasıdır; kullanıcı açıkça istemedikçe toplu ikon güncellemelerinde asla üzerine yazılmaz veya değiştirilmez.
