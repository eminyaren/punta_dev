# Punta OS · On birinci kontrol raporu

18 Aralık 2026 · Git `d1b00c2` ve yerel değişiklikler · ISO 00.18 · [Önceki rapor](Punta-Inceleme-10.md)

**Yeni ISO bütünlük ve paket kontrollerinden geçti.** Makine kimliği düzeltmesi korunuyor. Web imlecinin görünüm dışındayken güncellenmesi engellenmiş. Sekme kapanırken veya fare hızla geri döndüğünde bekleyen yanıtların nasıl işlendiği hâlâ sınanmalı. Bu incelemede yeni bir kritik kurulum hatası saptanmadı.

## Sürüm ve yeniden üretilebilirlik

Yerel main ve origin/main izleme kaydı hâlâ `d1b00c2` gösteriyor. Uzak sunucudan veri çekilmedi. İnceleme başında PuntaActivity/main.m, PuntaWeb/main.m ve README.md kayıt dışı değişiklikler içeriyordu. Onuncu rapor izlenmiyordu. `git diff --check` sorun bildirmedi.

**Dağıtım öncesi öncelik** — Önceki ISO ile karşılaştırılan 17 uygulama ve servis çalıştırılabilir dosyasından yalnız Web ve Activity değişmiş. Yeni Web dosyasında yerel kodda eklenen isMouseInside ve webkit_web_view_terminate_web_process adları mevcut. Yeni imajı yalnız commit numarasıyla tanımlamak yetersiz. Kaynak değişikliklerini Git'e kaydedip yayımlanacak imajın özetini ilgili commit ile eşleştirin.

| Denetim | Sonuç |
|---|---|
| İmaj | iso/out/punta-os-live-amd64.iso · 18 Aralık 00.18 |
| ISO SHA-256 | `34ee94bc6982b4cf5cda1a9c486bb16f6c09c91281d98dfb9763a58562898eb5` |
| Kurucu SHA-256 | `4694835fa5b2c08bc9fc04658fefad83bb8c1e78a7f1e948f9848be5dd27fe43` |
| Başlatıcılar | 17/17 paket adı, NSExecutable, .desktop hedefi ve çalıştırma izni uyumlu |
| İçerik | 14 ayar modülü mevcut. 1.177 PNG ve iki dil dosyası kaynakla birebir aynı. |
| Önyükleme kataloğu | BIOS ve UEFI girdileri mevcut |

Sağlama dosyasıyla `sha256sum -c` geçti. Kurucu ISO içindeki SquashFS dosyasından çıkarıldı. Çalışma kopyası ve önceki kurucuyla özeti aynı.

## Test sonuçları

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Katı testte başarılı kayıt | 89 | 89 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` yerel değişikliklerle ayrı ayrı 89 başarılı kayıt ve sıfır çıkış koduyla tamamlandı. [README](README.md#L66) artık bu sayıyla uyumlu. 16 hedefte uyarı sürüyor. Fener 27, Menü Sunucusu 24 ve Web 20 uyarıyla ilk üç sırada.

**Ek EFI denemeleri** — İmajdan çıkarılan kurucuyla 64 karar senaryosu geçti. İki bölüm sırası, iki otomatik arama yolu, iki fstab okuma yolu ve sekiz kayıt durumu denendi. Tek geçerli hedef seçildi, belirsiz ve çelişkili kayıtlar reddedildi. Aygıt listesi, fiziksel bölüm doğrulaması ve UEFI ortamı benzetildi. Bu denemeler disk yazımı içermiyor.

## Makine kimliği

- İmajda /etc/machine-id boş. /var/lib/dbus/machine-id bu dosyaya bağlı.
- İmajın systemd aracı ve kendi kütüphaneleriyle iki geçici sistem kökünde farklı kimlikler üretildi. İkinci çalıştırmada her ikisi de sabit kaldı.
- [Kurucunun rsync bölümü](PuntaInstaller/punta-install-backend#L628) geçici hedeflerde çalıştırıldı. Deneme dosyası kopyalandı, iki kimlik ve D-Bus bağlantıları korundu.
- **Eski kurulumlar için sınırlama devam ediyor.** Aynı kimliği taşıyan iki eski hedef yükseltme sonrasında da aynı kaldı. Sistem ve D-Bus kimliklerinin önceden farklı olduğu örnekte de farklılık korundu. Yalnız doğrulanmış çakışmalar için ayrı onarım gerekir. Normal yükseltmede kimliği koruma davranışı sürdürülmeli.

## Açık kod bulguları

### Orta · Web imleci için geç gelen yanıtlar

[PuntaWeb/main.m](PuntaWeb/main.m#L1459) fare çıkışında durumu sıfırlıyor ve yanıt geldiğinde isMouseInside kontrolü yapıyor. Bu, önceki raporda belirtilen görünüm dışına çıkış durumunu ele alıyor. Ancak 1477–1517 arasında istek sırası kontrol edilmiyor. Fare çıkıp farklı bir konumdan geri girdiğinde eski yanıt yeniden geçerli sayılabilir. Sekme kapanışında 784–835 ve 2656–2664 arasında görünüm kapatılıyor. Bekleyen imleç isteğine iptal nesnesi verilmiyor ve geri çağrı doğrudan görünüm referansını kullanıyor.

**Öneri** — İstekleri güncel görünüm ve sıra numarasıyla eşleştirin. Kapanışta ve uykuya geçerken bekleyen yanıtları geçersiz kılın. Metinden bağlantıya hızlı geçiş, çıkıp tekrar girme ve sorgu sırasında sekme kapatma senaryolarını sınayın. Bu statik incelemedir. Görsel hata veya çökme yeniden üretilmedi.

Web önbellek modu ve süreç sonlandırma davranışı da değişmiş. Yeni çağrının imajdaki WPEWebKit kütüphanesinde bulunduğu doğrulandı. Değişikliklerin bellek tüketimi ve diğer açık sekmeler üzerindeki etkisi ölçülmedi.

### Düşük · Etkinlik menüsünde sabit İngilizce metin

[Etkinlik menüsü](PuntaActivity/main.m#L169) uygulama başlığını artık dil tablosundan alıyor. 174. satırda Info Panel... hâlâ doğrudan İngilizce veriliyor. [Türkçe karşılığı](PuntaLocalization/tr.strings#L69) mevcut. Bu satırda da PUNTAL kullanılması ve Türkçe oturumda görünür metnin doğrulanması önerilir.

## Kapsam

Bu turda kaynak kod değiştirilmedi ve ISO yeniden üretilmedi. BIOS/UEFI katalog kontrolü yapıldı. Yeni imaj sanal makinede başlatılmadı. Önceki VirtualBox gözlemi bu imaja aktarılmadı. Tam disk kurulumu, yeniden başlatma, fiziksel donanım ve etkileşimli Web testi açık doğrulama adımlarıdır.
