# Punta OS · Dokuzuncu kontrol raporu

17 Aralık 2026 · Git `7fea417` · ISO 22.37 · [Önceki rapor](Punta-Inceleme-8.md)

**Önceki 12 başlatıcı uyuşmazlığı güncel ISO'da giderilmiş.** 17 paketin tamamında kayıtlı çalıştırılabilir dosya adı, paket içindeki gerçek dosya ve .desktop hedefi eşleşiyor. Yeni kurucu kaynakla aynı. Bu sonuçlar henüz gerçek disk kurulumu veya yükseltme onayı vermiyor.

## Hangi sürüm sınandı?

İlk kontrolde `1782882` ile 20.49 imajı incelendi. Çalışmaya devam edildiğinde kaynak ve imaj yenilenmişti. Sekizinci rapor korunarak testler 22.37 imajı için tekrarlandı. Aşağıdaki sonuçlar bu yeni sürüme aittir. Yerel main ve origin/main izleme kaydı `7fea417` gösteriyordu. Uzak sunucudan veri çekilmedi.

| Kontrol | Sonuç |
|---|---|
| ISO dosyası | iso/out/punta-os-live-amd64.iso |
| ISO SHA-256 | `fcabcd6a9c00784fe2743bfe2e90876cccd5b2d535efa039bffc82505e2bb5e8` |
| Kurulum betiği SHA-256 | `901fadc32c36475236aaf8d652afe93942f364cac091a45b2907ac3c0ba935e0` |
| ISO içeriği | 13 Punta uygulaması, 4 çekirdek servis, 14 ayar modülü |
| Paketlerdeki doğrudan bağımlılıklar | 17 dosyanın istediği 14 farklı paylaşımlı kütüphane adı imajda bulundu |

Sağlama dosyası göreli yol içeriyor ve ISO dizininde `sha256sum -c` geçti. xorriso ve unsquashfs ile imajın içinden çıkarılan kurulum betiği Git HEAD ve çalışma kopyasıyla birebir eşleşti. SDK aracı, Türkçe ve İngilizce tablolar, Git'teki 1.159 PNG ile Kurulum ve Disk İzlencesi ikonları da kaynakla aynı. Dosya karşılaştırması tüm ikili dosyaların yeniden üretilebilirliğini kanıtlamıyor.

## Otomatik test sonuçları

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Başarılı kayıt | 86 | 87 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

Çalışma dizininde `make test` ve `python3 tests/run_tests.py --strict` çalıştırıldı. Ayrıca Git arşivinden açılan temiz `7fea417` kopyasında mevcut Debian derleme başlıklarıyla katı test tekrarlandı. Üç koşu da 87 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. 16 hedefte uyarı sürüyor. İlk üç sırada Fener (27), Menü Sunucusu (24) ve Web (20) var.

## Kapatılan bulgular ve ek denemeler

### Uygulama başlatıcıları

[Test betiği](tests/run_tests.py) kaynak plist dosyalarının NSExecutable değerini GNUmakefile içindeki APP_NAME ile karşılaştırıyor. Buna ek olarak gerçek imajda üretilen Info-gnustep.plist, .desktop ve çalıştırma izni denetlendi. İmajın openapp betiğindeki dosya arama bölümü çıkarılan paket dizinlerinde yalnızca bulma modunda çalıştırıldı. **Önceki imajda 5/17 olan başarı 17/17 oldu.** Bu deneme uygulama pencerelerini açmadı.

### EFI seçimi ve fstab yazımı

- [Kurulum betiği](PuntaInstaller/punta-install-backend) 166–290 ve 606–616 arasındaki karar koduyla **64 ek deneme geçti**. İki EFI bölümü bulunan diskte eksik, yinelenen, bilinmeyen veya belirsiz kayıtlar reddedildi. Tek geçerli UUID ve boşluklu PARTLABEL doğru ikinci bölümü seçti. Aday sırası, lsblk ve parted yolları, findmnt ve yedek awk okuyucusu değiştirildi. Donanım, aygıt listesi ve bölüm uygunluğu benzetildi.
- 708–716. satırlardaki yeni TARGET_ROOT kullanımı geçici dizinlerde **6 denemede** sınandı. Yükseltmede dolu fstab korundu, boş veya eksik dosya oluşturuldu. Temiz kurulumda üç durumda da yeni dosya yazıldı. TARGET_MNT için ayrılan diğer dizine yazılmadı. Gerçek sistemin /etc/fstab dosyasına dokunulmadı.

## Git dışında kalan değişiklikler

Kontrol sırasında dört izlenen dosyada değişiklik ve 48 yeni ikon dosyası vardı. Bunlar kullanıcıya ait çalışma kopyasında korundu. Yeni sürüm kapsamına alınacaksa Git'e eklenip yeni imajda tekrar denetlenmeli.

- **İkonlar.** [PuntaIconLoader.h](PuntaIcons/PuntaIconLoader.h#L154) Users, Library ve Volumes dizinlerini yeni ikonlara eşliyor. Altı boyuttaki toplam 18 çalışma zamanı PNG dosyası 22.37 imajında bulunmuyor. Kalan 30 dosya tasarım setindeki PNG ve SVG kaynakları.
- **Web.** [Web kaynak kodunda](PuntaWeb/main.m#L1457) imleç ve indirme penceresi davranışları değişmiş. Sözdizimi denetimi geçti. İmajda bu değişikliklerin çalıştığı doğrulanmadı.
- **Pencere yöneticisi.** [client.c](puntawm/client.c#L377) yerel kopyada her çerçeve için bir ok imleci oluşturuyor. Yeniden boyutlandırma imleci de 441. satırda pencere başına oluşturuluyor. İlgili XFreeCursor çağrısı bulunmuyor. Çok sayıda pencere açılıp kapandığında X sunucusunda kaynak birikmesi riski var. İmleçleri ortak kullanın veya pencereye atadıktan sonra sahip olunan referansı bırakın. Bu statik inceleme bulgusu, canlı kaynak ölçümü yapılmadı. Ek ok imleci değişikliği Git sürümünde yok.
- **README.** Test, kurulum ve ISO açıklamalarında yerel güncellemeler var.

## Yeni bulgu · Makine kimliğinin kopyalanma riski

**Kurulum önceliği yüksek.** SquashFS içinde /etc/machine-id ve /var/lib/dbus/machine-id dolu iki normal dosya. İkisinde de aynı 32 haneli kimlik var. Değeri rapora kaydetmedim. İki ayrı geçici dizine çıkarıldıklarında da aynı kimlik kaldı.

[Kurulum betiği](PuntaInstaller/punta-install-backend#L665) temiz kurulumda SquashFS içeriğini doğrudan hedefe çıkarıyor. Betikte kurulum başına yeni kimlik üretimi görülmedi. Bu nedenle farklı kurulumların aynı kimliği taşıma riski var. [Yükseltme akışı](PuntaInstaller/punta-install-backend#L628) /etc/machine-id dosyasını koruyor ancak /var/lib/dbus/machine-id için aynı koruma yok. Çalışır durumdaki iki kurulum karşılaştırılmadığı için ilk açılıştan sonraki sonuç henüz doğrulanmadı.

**Kabul ölçütü** — Temiz kurulumlarda hedefe özgü kimlik oluşturulmalı. D-Bus ile sistem aynı kimliği kullanmalı. Yükseltmede mevcut kimlik korunmalı. Aynı ISO'dan iki geçici diske kurulum yaparak kimliklerin farklı olduğunu, yeniden başlatma ve yükseltme sonrasında değişmediğini doğrulayın.

## Önyükleme · VirtualBox testi başarılı, QEMU sonucu belirsiz

**VirtualBox — Kullanıcı testi.** Kullanıcı, sistemin VirtualBox üzerinde sorunsuz çalıştığını bildirdi. Önyükleme modu ve diske kurulum kapsamı belirtilmedi. QEMU denemesindeki siyah ekranı genel bir açılış hatası olarak sınıflandırmak için yeterli kanıt yok.

**QEMU — Yerel deneme.**

ISO kataloğunda BIOS ve UEFI önyükleme girdileri mevcut. QEMU 10.2.2 ile iki ayrı sanal makinede yazılımsal TCG, qemu64, iki sanal işlemci, 2 GiB RAM ve varsayılan grafik modu kullanıldı. Ağ ve yazılabilir hedef disk bağlanmadı. Her iki makinede GRUB ve Punta açılış ekranı görüldü. Yaklaşık 200. saniyedeki son görüntüler siyahtı. İki QEMU süreci de SIGTERM ile sona erdi (143). Grafik giriş ve masaüstü gözlenmedi. Bu gözlem tek başına kalıcı kilitlenme veya fiziksel donanım arızası göstermiyor.

Ayrı bir tanılama denemesinde aynı imajın çekirdek ve initrd dosyaları doğrudan başlatıldı. Seri konsolda ldconfig.service en az 76 saniye çalıştıktan sonra tamamlandı. Sistem temel servisleri başlatmayı sürdürdü. Bu gecikme siyah ekranın nedeni olarak doğrulanmadı. Tanılama denemesi de grafik giriş doğrulanmadan sona erdi.

**Dağıtım öncesi öncelik** — Geçici disklerde temiz kurulum, yükseltme, benzersiz makine kimliği ve hedef dışındaki EFI bölümlerinin korunduğunu sınayın. QEMU uyumluluğu ayrıca değerlendirilebilir. Siyah ekran tekrarlanırsa punta-dm, Xorg ve Greeter günlüklerini birlikte inceleyin.

Bu incelemede ben fiziksel donanım veya diske kurulum testi yapmadım. Mevcut ISO yeniden üretilmedi. Kaynak kod ve yerel kullanıcı değişiklikleri korunarak rapor ayrı dosyaya yazıldı.
