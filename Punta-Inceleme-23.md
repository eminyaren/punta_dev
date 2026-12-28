# Punta OS · 23. inceleme · Fener, Terminal ve masaüstü kararlılığı

19 Aralık 2026 · [22. inceleme](Punta-Inceleme-22.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

## Sonuç

Güncel Git tabanı `58c14b23c97823fa1f2cb48b4aceacfb8d47876a`. Önceki referans `440cfec` sonrasında 14 dosya değişmiş. Çöp Kutusu, kimlik doğrulama sonrası pencere odağı, Lucide simgeleri, Terminal başlatma ve sütun görünümündeki paketler üzerinde çalışılmış.

İncelemede Çöp Kutusu'nda veri kaybına yol açabilecek üç kod yolu ve Terminal'i Burada Aç işlevinde yanlış uygulama yolu bulundu. Talep üzerine bunlar ve ilişkili gerilemeler yerel kaynaklarda giderildi. Güncel yerel kopya normal ve katı testlerde 111/111 kontrolü geçti. Yeni imajda çalışma zamanı kabulü bekleniyor.

## Giderilen bulgular

| Öncelik | Bulgu | Uygulanan düzeltme |
|---|---|---|
| Yüksek | Çöp Kutusu içindeyken araç çubuğundaki boşaltma düğmesi doğrudan silme yapıyordu. Alt klasörlerde de bu kod yoluna giriliyordu. | Boşaltma ortak onay penceresine yönlendirildi. Varsayılan düğme İptal. Silinemeyen öğelerin geri yükleme bilgileri korunuyor ve hata bildiriliyor. |
| Yüksek | Alt klasördeki bir öğeye ait bağımsız .trashinfo kaydı yokken aynı adlı başka bir öğenin bilgisi kullanılabiliyordu. Harici bir Çöp Kutusunda eksik kayıt da yerel kutudaki aynı adlı kayda düşüyordu. | Yalnızca Çöp Kutusu köklerindeki doğrudan öğeler geri yükleniyor. Meta veri kendi kutusundan okunuyor. Sütun seçimi gerçek seçili dosya yolu üzerinden işleniyor. |
| Orta | Terminal'i Burada Aç eski `PuntaTerminal.app` yolunu ve `PuntaTerminal` süreç adını kullanıyordu. Kurulum betiği bunları kaldırıyor. | Kanonik `/Applications/Terminal.app` ve `Terminal` süreç adı kullanılıyor. Çalışırken dizin bildirimi gönderiliyor. 1024 baytlık yol tamponunun sessiz kısaltması kaldırıldı. |
| Orta | `trash://../info` gibi yollar sanal kökün dışına çıkabiliyordu. Kutuda sıradan yapıştırma ve yeniden adlandırma geri yükleme kayıtlarını geçersiz bırakabiliyordu. | Sanal yolun çözülmüş hedefi kökle karşılaştırılıyor. Kutudaki yapıştırma ve yeniden adlandırma akışları kapatıldı. |
| Orta | Fener'de uygulama simgesi İngilizce tür metnine bağlıydı. Türkçe çeviride uygulama klasör gibi çizilebiliyordu. Ayrıca kaybolan dosyada başarısız stat/lstat sonrasında değişiklik tarihi okunuyordu. | Simge türü yapısal uygulama alanlarından okunuyor. Dizin taramasında artık erişilemeyen veya kaybolmuş öğeler atlanıyor. Sütun görünümünde paketler için Enter, çift tıklama ve bağlamdaki Aç işlemi aynı açma mantığını kullanıyor. |
| Orta | Pencerenin yok edilmesi tek başına sürecin bittiği varsayımına yol açıyordu. kill(pid, 0) sonucunda EPERM de süreç kapanması sayılıyordu. | Sürecin bulunamadığı ESRCH sonucu aranıyor. X11 PID özelliğinin türü ve biçimi doğrulanıyor. Geçici kimlik doğrulama pencereleri için odak geri yükleme davranışı korunuyor. |

İlgili kaynaklar

- [PuntaKit.h — ortak Çöp Kutusu işlemleri](PuntaKit/PuntaKit.h:303), [geri yükleme denetimi](PuntaKit/PuntaKit.h:334), [Terminal başlatma](PuntaKit/PuntaKit.h:826).
- [PuntaFinder/main.m — sanal yol](PuntaFinder/main.m:4958), [boşaltma](PuntaFinder/main.m:4997), [geri yükleme](PuntaFinder/main.m:5094) ve [onay](PuntaFinder/main.m:5223).
- [PuntaTermSession.m — çalışma dizini](PuntaTerminal/PuntaTermSession.m:87), [puntawm/client.c — odak](puntawm/client.c:626), [PuntaMenuServer/main.m — süreç kontrolü](PuntaMenuServer/main.m:3818).
- [tests/run_tests.py — regresyon denetimleri](tests/run_tests.py:871).

Çöp Kutusu araç çubuğu ve genel boşaltma düğmesi artık aynı onaylı işlemi kullanıyor. Bu işlem bağlı disklerdeki Çöp Kutularını da kapsıyor ve onay penceresindeki adet bunu yansıtıyor.

## Doğrulama

| Kontrol | Git tabanı | Düzeltmeler sonrası |
|---|---:|---:|
| Katı test | 109/109 | 111/111 |
| Normal test | — | 111/111 |
| Objective-C sözdizimi | 36/36 | 36/36 |
| Objective-C uyarıları | 119 | 116 |
| C pencere yöneticisi | — | Derleme ve bağlama başarılı, 6 kullanılmayan parametre uyarısı |
| Dil dosyaları | — | Her dilde 941 kayıt, kullanılan 878 anahtar mevcut |

ISO derlemesinin kullandığı yerel chroot'ta AppKit başlıkları o anda hazır değildi. Bu nedenle testler kaynakların geçici kopyasında ve önceki ISO'dan çıkarılmış geliştirme başlıklarıyla yürütüldü. Yeni imajın kendi kütüphaneleriyle tam uygulama derlemesi bu raporun kapsamı dışında kaldı.

Ek yalıtılmış test sonuçları

- [Çöp Kutusu dosya işlemleri](Punta-Inceleme-23/trash-results.txt) — Aynı adlı alt öğenin geri yükleme bilgisine erişimi engellendi. Üst düzey öğe doğru konuma taşındı. Harici kutu yerel kutunun meta verisini tüketmedi. Yazma izni olmayan klasörde boşaltma başarısız oldu ve bilgi dosyası kaldı. İzin geri verilince ikisi de silindi.
- [Fener sanal yol ve tür testi](Punta-Inceleme-23/finder-results.txt) — Geçerli alt yol kabul edildi, üst dizine ve dışarı işaret eden sembolik bağlantıya geçiş reddedildi. Türkçe tür metni uygulamanın tanınmasını bozmadı.
- [Terminal başlatma testi](Punta-Inceleme-23/terminal-results.txt) — Sistem çağrıları ve bildirim merkezi taklit edilerek boşluk ve tek tırnak içeren dizinle doğru komut ve çalışan süreç için bildirim doğrulandı.
- [Terminal çalışma dizini testi](Punta-Inceleme-23/cwd-results.txt) — 1455 baytlık geçici dizin yoluna gerçek chdir işlemi başarıyla geçildi. Tam Terminal penceresi bu testte açılmadı.
- Lucide fontunda kaynakta belirtilen 53 glif kodu HarfBuzz üzerinden karşılaştırıldı ve adların tamamı eşleşti.
- [Normal test kaydı](Punta-Inceleme-23/normal.txt) ve [katı test kaydı](Punta-Inceleme-23/strict.txt).

## QEMU kurulum testinin durumu

Yeni Git güncellemesi bilgisi gelmeden önce 22. raporun referans ISO'suyla iki QEMU makinesi açıldı. Ayrı 32 GB qcow2 diskler, 3 GiB RAM ve iki sanal işlemci kullanıldı. Her iki canlı oturumda grafik giriş ve gerçek kurulum sihirbazının karşılama ekranına ulaşıldı. Firmware, ayrı ISO aygıtı ve boş hedef disk doğrulandı. [Ön kontrol kaydı](Punta-Inceleme-23/eski-iso-on-kontrol.txt).

Yeni ISO hazırlanırken önceki imajla yapılan denemeler kapatıldı. Disk bölümleme veya BIOS/UEFI önyükleyici kurulumu başlatılmadı. İki kurulumun tamamlanması, ISO çıkarıldıktan sonraki iki açılış, kurulu sistemlerdeki machine-id karşılaştırması ve masaüstü etkileşimleri açık. Fiziksel donanım testleri de bekliyor.

## Yerel çalışma durumu

Yedi izlenen dosyada yeni yerel düzeltmeler var. Git tabanı ve yereldeki origin/main aynı commit'i gösteriyor. `git diff --check` temiz. Bu düzeltmeler henüz commit edilmedi. Devam eden ISO derlemesi kaynak kopyasını daha önce aldıysa bu değişiklikleri içermeyebilir. Yeni imajın kaynak eşleşmesi doğrulanırken bu nokta özellikle kontrol edilmeli.

Yerel değişikliklerin `git diff` SHA-256 özeti aşağıdadır.

`1b8f1fcfde84fcffdd8c331b9052559dcfa8729f81fa666b756aa55328413d49`
