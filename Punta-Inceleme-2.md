# Punta OS · İkinci durum raporu

17 Aralık 2026 · Önceki rapor [Punta-Inceleme.md](Punta-Inceleme.md) · İncelenen sürüm, 27da96b üzerindeki yerel çalışma kopyasıdır.

**Karar — Gerçek diske kurulumu erteleyin.** Kurulum modu ve disk eşleşmesi için eklenen korumalar sınanan durumlarda çalıştı. Ancak bölüm biçimlendirme onayı kullanıcıyı yanıltıyor ve hesap kurulumunda sistem hesapları korunmuyor. Bu sorunlar fiziksel donanım beklemeden düzeltilebilir.

## Öncelikli açık bulgular

### 1. Kritik · Seçili bölümün silineceği son onayda belirtilmiyor

[PuntaInstaller/main.m](PuntaInstaller/main.m) 347–351, 717, 781–787 ve 807–816. Doğrudan bölüm seçildiğinde özet tüm diskin silineceğini söylüyor. Son onay ise mevcut işletim sisteminin korunacağını söylüyor ve yalnız diski gösteriyor. [Kurulum betiği](PuntaInstaller/punta-install-backend) 199–209 ve 511 seçilen bölümü ext4 olarak biçimlendiriyor. O bölümdeki dosyalar kaybolur. Bu bulgu kod akışından çıkarıldı.

**Kabul ölçütü** — Dört kurulum modu ayrı özet ve onay metinlerine sahip olmalı. Bölüm modunda tam bölüm adı, boyutu ve içindeki tüm verilerin silineceği iki ekranda da görünmeli. Geçici sanal diskte iptalin hiçbir yazma yapmadığı, onayın yalnız hedef bölümü biçimlendirdiği sınanmalı.

### 2. Kritik · Kullanıcı adı mevcut bir sistem hesabıyla çakışabiliyor

[PuntaInstaller/main.m](PuntaInstaller/main.m) 744–759 ve [kurulum betiği](PuntaInstaller/punta-install-backend) 80–89, 609–650. Adın biçimi kontrol ediliyor. Hesap zaten varsa oluşturma atlanıyor ancak grup, ev dizini ve parola işlemleri sürüyor. Özellikle root adı kabul ediliyor. 628. satırdaki kilitlemeden sonra 650. satırda aynı hesaba parola atanabiliyor. Ayrıca root kilidi ve grup üyeliği başarısızlıkları yok sayılıyor.

**Kabul ölçütü** — Disk değişikliklerinden önce ayrılmış adları ve hedef sistemdeki hesap çakışmalarını reddedin. Canlı kullanıcı için izin verilen geçişi açıkça tanımlayın. Kurulum sonunda root parola kilidini ve yeni kullanıcının yönetim yetkisini doğrulayın. Başarısızlıkta kurulum tamamlandı mesajı verilmemeli.

### 3. Yüksek · Eldeki ISO güncel düzeltmelerin kanıtı değil

Yerel dosya zamanlarına göre iso/out/punta-os-live-amd64.iso saat 18.02, kurulum ve ISO betikleri 18.48 tarihli. ISO içeriği kaynakla eşleştirilmedi. Önceki rapor dahil inceleme başında Git 296 silinmiş, 660 değiştirilmiş ve 157 izlenmeyen yol gösterdi. Her iki betik de izlenmeyenler arasında. Sürüm için gerekli dosyaları kayda alın, temiz kopyadan yeni ISO üretin ve kaynak sürümüyle SHA-256 özetini birlikte saklayın.

## Önceki raporla karşılaştırma

| Konu | Güncel durum | Kanıt ve kalan doğrulama |
|---|---|---|
| Eksik veya hatalı mod | Sınanan durumlar geçti | Betik 28, 69–75. Testler boş ve bilinmeyen modu doğrulama kesitinde reddetti. |
| Disk ve bölüm eşleşmesi | Yardımcı işlev sınandı | Betik 119–135, 186, 199, 240. Sahte lsblk çıktısıyla doğru eşleşme kabul edildi. Farklı disk, bilinmeyen ana disk, canlı disk ve çalışan sistem diski reddedildi. Gerçek bölümleme yapılmadı. |
| Canlı root parolası | Kısmen giderildi | Kilit eklendi. Hesap çakışması ve hata denetimi ikinci bulguda açıklandı. |
| Ad ve parola aktarımı | Önceki kabuk alıntılama sorunu giderildi | Ad konumsal argüman, parola standart girdi üzerinden aktarılıyor. main.m 632–646 geçici yapılandırma yazma ve chmod sonuçlarını kontrol etmiyor. Başarısızlıkta işçi başlatılmamalı. |
| GRUB | Kodda iyileştirildi | Betik 746–817 başarı ve dolu grub.cfg arıyor. UEFI ortamında EFI bölümü yoksa BIOS dalına geçilebiliyor. UEFI için geçerli EFI bölümü ve gerçek yeniden açılış ayrıca doğrulanmalı. |
| ISO hata yönetimi | Kodda düzeltildi | iso/build_punta_iso.sh 46–69, 188–189, 240–244. Temizlik alt kabukta, bağlar ve çıktı kontrol ediliyor. İnceleme sırasında iso/work altında etkin bağ görülmedi. |
| Uygulama derleme döngüsü | Denemeler geçti | Makefile 27–30. MAKE=echo ile 17 dizin aktarıldı. MAKE=false ile ilk hatada durdu. Tam derleme yapılmadı. |
| Bluetooth | Kodda iyileştirildi | PuntaPrefPanes/PuntaNetwork/PuntaNetworkPane.m 393–511. Liste sorguları arka planda, arayüz güncellemesi ana iş parçacığında. Eşleşme doğrulanmadı. |
| Çeviri ve kurallar | Çeviri farkı kapandı | İki dilde 627 kayıt var. Marka kuralı güncel. .agent/rules/punta-paths-and-lifecycle.md satır 11 hâlâ aynı markayı hem istiyor hem yasaklıyor. |

## Test sonuçları

- `make test` ve `python3 tests/run_tests.py --strict` geçti. Katı koşuda 76 PASS kaydı, sıfır atlama ve sıfır hata var. Bunların bir bölümü yalnızca kaynak metinde ifade arıyor.
- 11 kabuk betiği ve pencere yöneticisi C sözdizimi denetimi geçti. Önceki incelemede atlanan 36 Objective-C hedefi bu kez denetlendi. Bunlar bağlama veya uygulama açılış testi değil.
- Objective-C derleyicisi 167 uyarı üretti. Bunların 46'sı uyumsuz işaretçi türüyle ilgili. Ortak başlıklar birden çok hedefte sayıldığı için toplam benzersiz hata sayısını göstermez. İlk olarak PuntaKit/PuntaFileOps.h 721 ve 737'de yöntem bildirimi sırasını, 1406'da hata parametresinin türünü düzeltin.
- tests/run_tests.py 172 ve 181, katı modda bile C önkoşulları eksikse doğrudan SKIP yazabiliyor. Bu koşuda C denetimi çalıştı. Gelecekteki sürüm testlerinde bu iki dal da skip_or_fail kullanmalı.

## Sonraki doğrulama sırası

1. Bölüm onayı ve hesap çakışması için otomatik gerileme testleri ekleyin. Dört kurulum modunda ekran metni ile arka uç hedefini karşılaştırın.
2. Yeni ISO ile geçici sanal disklerde temiz kurulum, bölüm kurulumu, yan yana kurulum ve yükseltme deneyin. Önceden kaydedilen deneme dosyalarını, kullanıcı yetkilerini, BIOS ve UEFI açılışını kontrol edin.
3. Fiziksel donanımda RX580 doğal çözünürlüğü, Intel/GTX 1050 ikinci ekranı, Dock konumu, iki ekranda masaüstü işlemleri ve Bluetooth eşleşmesini yeniden sınayın. Önceki saha notları güncel hata doğrulaması sayılmadı.

Bu incelemede kaynak kod değiştirilmedi. ISO üretilmedi, sanal veya fiziksel diske kurulum yapılmadı.
