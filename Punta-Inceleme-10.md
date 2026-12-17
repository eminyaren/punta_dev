# Punta OS · Onuncu kontrol raporu

17 Aralık 2026 · Git `d1b00c2` · ISO 23.53 · [Önceki rapor](Punta-Inceleme-9.md)

**Yeni imajda sabit makine kimliği sorunu giderilmiş.** İmajın kendi aracı iki ayrı geçici sistem kökünde farklı kimlikler üretti. Yükseltme mevcut kimlikleri koruyor. Dolayısıyla eski sürümden aynı kimlikle kurulmuş iki makine güncellendiğinde çakışma kendiliğinden çözülmüyor.

## Kaynak ve imaj

İnceleme başında Git çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösterdi. Uzak sunucudan veri çekilmedi. `git diff --check 7fea417 HEAD` sorun bildirmedi.

| Kontrol | Sonuç |
|---|---|
| İmaj | iso/out/punta-os-live-amd64.iso · 17 Aralık 23.53 |
| ISO SHA-256 | `3bcd4fc73b17c4d43ace62b62a7bb0dd6faeec3e9f20280076baf1bc4638c7fe` |
| Kurucu SHA-256 | `4694835fa5b2c08bc9fc04658fefad83bb8c1e78a7f1e948f9848be5dd27fe43` |
| Paketler | 17 uygulama ve servis, 14 ayar modülü |
| Önyükleme kataloğu | BIOS ve UEFI girdileri mevcut |

Göreli yollu sağlama dosyasıyla `sha256sum -c` geçti. xorriso ve unsquashfs ile son imajdan çıkarılan kurucu çalışma kopyasıyla birebir aynı. 17 pakette de NSExecutable değeri, gerçek çalıştırılabilir dosya, çalıştırma izni ve .desktop hedefi uyumlu.

## Makine kimliği doğrulaması

| Senaryo | Gözlem |
|---|---|
| Dağıtım imajı | /etc/machine-id sıfır bayt. /var/lib/dbus/machine-id doğru şekilde /etc/machine-id dosyasına bağlı. |
| Canlı açılış | QEMU seri konsolunda systemd rastgele bir kimlik başlattığını bildirdi. |
| İki ayrı geçici sistem kökü | İki farklı, 32 haneli onaltılık kimlik üretildi. Kimlik değerleri rapora yazılmadı. |
| Aynı araç ikinci kez çalıştırıldığında | Her iki kimlik de değişmeden kaldı. |
| İki geçici hedefin yükseltilmesi | Sistem kimliği ve D-Bus bağlantısı korundu. Deneme dosyası başarıyla kopyalandı. |
| İki eski kurulumda aynı kimlik | İki kopyada da aynı kimlik korundu. |
| Önceden farklı sistem ve D-Bus kimlikleri | İkisi de korundu, tutarsızlık devam etti. |

**Yöntem.** [ISO betiği](iso/build_punta_iso.sh#L176) kimlik alanını boşaltıyor. [Temiz kurulum kodu](PuntaInstaller/punta-install-backend#L787) eski kimlikleri kaldırıp yenisini üretiyor ve D-Bus bağlantısını oluşturuyor. Denemede imajın systemd 257.13 aracı ve kendi kütüphaneleri kullanıldı. Geçici dizinlerde `--root` ile kimlik üretilip kurucudaki bağlantı düzeni oluşturuldu. [Yükseltme bölümünün](PuntaInstaller/punta-install-backend#L628) rsync komutu gerçek dışlama kurallarıyla geçici hedeflerde çalıştırıldı. Bu yöntem tam disk kurulumu ve yeniden başlatmayı kapsamıyor.

**Eski kurulumlar için karar.** Normal yükseltmede kimliği korumak doğru. Eski ISO ile kurulmuş makinelerde çakışma tespit edilirse yalnız etkilenen kurulumlar için ayrı bir onarım akışı öneriyorum. Yükseltmede farklı iki kimlik dosyası tespit edilirse kullanıcıya uyarı verilmeli. Her yükseltmede yeni kimlik üretmek mevcut makine kimliğini gereksiz yere değiştirir.

## Testler

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Katı testte başarılı kayıt | 87 | 89 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 89 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. [İki yeni otomatik kontrol](tests/run_tests.py#L625) kaynak metnindeki ifadeleri ve çağrı sayılarını denetliyor. Yukarıdaki kimlik denemeleri bunlara ek olarak yapıldı. 16 hedefte uyarı sürüyor. İlk üç sırada Fener (27), Menü Sunucusu (24) ve Web (20) var.

**EFI gerileme testi.** İmajdan çıkarılan kurucuyla 64 ek senaryo geçti. Otomatik arama ve fstab okuma yolları, iki farklı bölüm sırası ve sekiz kayıt durumu birleştirildi. Tek geçerli hedef seçildi. Belirsiz ve yinelenen kayıtlar reddedildi. Aygıt listesi, UEFI ortamı, etiket çözümü ve fiziksel bölüm doğrulaması benzetildi. Gerçek bölümleme yapılmadı.

## Önceki diğer bulgular

- **X11 imleçleri.** [client.c](puntawm/client.c#L377) içinde çerçeve ve yeniden boyutlandırma imleçlerinin oluşturulmasından sonra 386 ve 449. satırlarda XFreeCursor çağrılıyor. Önceki iki eksik bırakma işlemi düzeltilmiş. Uzun süreli X sunucusu kaynak ölçümü yapılmadı.
- **İkonlar.** Git'teki 1.177 PNG dosyasının tamamı imajla aynı. Users, Library ve Volumes için yeni 18 PNG dosyasının altı boyutu ve dosya bütünlüğü ayrıca kontrol edildi.
- **Web.** İmleç ve indirme penceresi değişiklikleri Git'e alınmış. Sözdizimi kontrolü geçti. [İmleç kodunda](PuntaWeb/main.m#L1457) fare görünümden çıkınca ok imleci geri yükleniyor. Önceki JavaScript isteği geç dönerse imleci yeniden değiştirebilir. Bu bir kod incelemesi bulgusu. Hızlı fare geçişleriyle arayüzde tekrar sınanmalı.
- **Belge.** [README satır 66](README.md#L66) hâlâ 87/87 gösteriyor. Ölçülen sayı 89/89.

## Açılış ve sınırlar

Önceki VirtualBox denemesinin olumlu sonucu kullanıcı tarafından bildirildi. Bu rapordaki 23.53 imajı için ayrı bir VirtualBox sonucu alınmadı.

Yeni ISO'nun çekirdeği ve initrd dosyası QEMU'da doğrudan başlatıldı. 3 GiB RAM, iki sanal işlemci ve yazılımsal TCG kullanıldı. Ağ veya yazılabilir hedef disk bağlanmadı. Canlı dosya sistemi açıldı ve systemd kimlik üretimini kayda geçirdi. QEMU süreci SIGTERM ile sona erdi (143). Son kayıtta ldconfig.service 27 saniyedir çalışıyordu. Grafik oturum gözlenmedi. Bu kayıt tek başına kilitlenme veya ldconfig arızası göstermiyor.

**Sonraki doğrulama** — Bu sürümü aynı ISO'dan iki boş sanal diske kurup ilk açılıştan sonra kimliklerin farklı, her makinede sistem ve D-Bus kimliklerinin aynı olduğunu kontrol edin. İkinci açılışta ve yükseltme sonrasında kimlikler değişmemeli. Eski imajdan gelen kurulumlarda çakışma denetimini ayrıca uygulayın.

Bu incelemede tam kurulum, fiziksel donanım ve etkileşimli masaüstü testi yapılmadı. Mevcut ISO yeniden üretilmedi. Kaynak kod değiştirilmedi.
