# Punta OS · Üçüncü kontrol raporu

17 Aralık 2026 · Git `6ec4cfc` · [Önceki rapor](Punta-Inceleme-2.md)

**Karar — Eldeki ISO'yu gerçek diske kurulumda kullanmayın.** Güncel kodun testleri geçti. Dağıtım klasöründeki imajın eski kurulum betiğini içerdiği doğrudan doğrulandı. Güncel kaynakta da iki UEFI sorunu ve bağımsız kurulum yolunda bir değişken hatası var.

## Git ve test sonuçları

İnceleme başında çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösteriyordu. Uzak sunucudan yeni veri çekilmedi. Kurulum ve ISO betikleri artık Git takibinde. Marka kuralındaki çelişki giderilmiş.

| Ölçüm | Önceki kontrol | Güncel kontrol |
|---|---:|---:|
| Katı testte başarılı kayıt | 76 | 78 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Objective-C uyarısı | 167 | 114 |
| Türkçe / İngilizce kayıt | 627 / 627 | 633 / 633 |

Hem `make test` hem `python3 tests/run_tests.py --strict` sıfır çıkış koduyla tamamlandı. 16 hedefte uyarı kaldı. En çok uyarı Fener (27), Menü Sunucusu (24) ve Web (20) kaynaklarında. Ortak başlıklar tekrar sayılabilir. C önkoşulları eksik olduğunda katı testin başarısız olması için gereken değişiklik yapılmış. Testlerin bir kısmı metin kontrolü yapıyor. Derleme, bağlama ve masaüstü açılışı bu sonuçlarla doğrulanmıyor.

## Önceki bulguların durumu

- **Bölüm onayı kodda düzeltildi.** [Kurulum arayüzü](PuntaInstaller/main.m) 804–813 ve 850–854 artık hem özette hem son onayda bölüm adı, boyutu ve veri kaybını belirtiyor. Türkçe karşılıklar da mevcut. Ekranlar canlı çalıştırılmadı.
- **Hesap çakışması için koruma eklendi.** [Kurulum betiği](PuntaInstaller/punta-install-backend) 80–91 ve 624–676. Beş ayrılmış adın reddi test edildi. Mevcut hesaplar canlı kullanıcı geçişi dışında reddediliyor. Root kilidi ve sudo üyeliği kontrol ediliyor. Sabit listede olmayan hesap çakışmaları hâlâ biçimlendirmeden sonra saptanıyor. Kaynak imajdaki hesapları disk yazımından önce kontrol etmek gerekir.
- **Yapılandırma yazma denetimi eklendi.** Arayüz 645–655 yazma ve dosya izni sonuçlarını kontrol ediyor.
- **UEFI koruması kısmi.** EFI bölümü bulunamadığında BIOS yoluna geçiş kaldırılmış. Kontrolün zamanlaması ve doğru bölümü seçme işlemi aşağıda açıklandı.

## Açık bulgular ve kabul ölçütleri

### 1. Kritik · Dağıtım imajındaki kurucu eski

`iso/out/punta-os-live-amd64.iso` içinden xorriso ile canlı dosya sistemi, ardından unsquashfs ile `/usr/local/sbin/punta-install-backend` okundu. İmaj bağlanmadı veya çalıştırılmadı. Betiğin 28. satırında varsayılan mod hâlâ erase. 392. satırda disk imzalarını silen işlem var. Güncel zorunlu mod ve ana disk doğrulamaları bu kopyada yok.

| Dosya | SHA-256 |
|---|---|
| Mevcut ISO | `5f093d2d5f59e052463339ab815f896b7827a19e4d59d95f2284da7366b804ad` |
| ISO içindeki betik | `314d0dfa37548c3aaed908aead71fa5ad8f15b6688505ab0014ea6203311263d` |
| Git çalışma kopyasındaki betik | `b9574ce624c40bb3b4a0b330f1373051bc34eced822d6f98838ac922b94689e6` |

Düzeltmelerden sonra temiz kaynakla yeni imaj üretin. İmajın içinden çıkarılan kurucunun özeti o derlemenin kaynak betiğiyle eşleşmeden sürümü yayımlamayın.

### 2. Yüksek · UEFI önkoşulu biçimlendirmeden sonra denetleniyor

[Kurulum betiği](PuntaInstaller/punta-install-backend) 217–224 seçili bölüm modunda EFI bölümünü arıyor. Bulamazsa işlem 517. satırda hedefi ext4 olarak biçimlendirebiliyor. Eksik EFI bölümü ancak 822–825'te hata oluşturuyor. Kurulum başarısız olurken önceki veriler silinmiş olabilir. Bu bulgu kod akışına dayanıyor.

UEFI modunda seçili bölüm ve yükseltme işlemlerinde geçerli EFI sistem bölümünü ilk yazmadan önce doğrulayın. EFI bölümü olmayan sanal diskte işlem durmalı ve hedef bölümün özeti değişmemeli.

### 3. Yüksek · Yükseltme yanlış EFI bölümünü seçebiliyor

Betik 197. satırda ilk vfat dosya sistemini veya EFI türündeki ilk bölümü kabul ediyor. Betikteki awk ifadesini iki yapay kayıtla çalıştırdım. İlk sıradaki normal FAT veri bölümü /dev/vda1 seçildi. Gerçek EFI bölümü /dev/vda2 idi. Çevrimdışı yükseltme 488–489'da bu seçimi /boot/efi altına bağlıyor.

Bölüm türü ve dosya sistemi birlikte doğrulanmalı. Birden çok aday varsa hedef sistemin kayıtlı EFI bağlama bilgisi dikkate alınmalı. Testte FAT veri bölümü değişmeden kalmalı.

### 4. Yüksek · Bağımsız kurulum varsayılan kullanıcıyla durabiliyor

[vm/install_punta.sh](vm/install_punta.sh) satır 2 tanımsız değişkenlerde çıkışı etkinleştiriyor. 258. satır TARGET_USER için varsayılan belirliyor ancak 378. satır doğrudan Punta_USER kullanıyor. İki satırı kullanıcı değiştirme komutu yerine boş bir işlevle sınadım. Punta_USER tanımsızken çıkış kodu 1 ve hata `Punta_USER: unbound variable` oldu. Makefile içindeki install hedefi bu değişkeni sağlamıyor. ISO betiği ise 166. satırda sağlıyor.

378. satırda doğrulanmış TARGET_USER değerini kullanın. Değişkenin tanımlı ve tanımsız olduğu iki koşulu da otomatik teste ekleyin.

## Kapsam

Kaynak değiştirilmedi. Yeni ISO üretilmedi. Disk biçimlendirme, sanal makine kurulumu ve fiziksel donanım testleri yapılmadı. RX580, çoklu monitör, Dock konumu ve Bluetooth eşleşmesi için önceki saha bulguları doğrulama bekliyor.
