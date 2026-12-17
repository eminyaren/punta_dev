# Punta OS inceleme raporu · 17 Aralık 2026

**Karar — Gerçek diske kurulumu erteleyin.** En önemli sorun, eksik veya tanınmayan kurulum modunun disk silme işlemine dönüşebilmesi. Aşağıdaki satırlar inceleme anındaki çalışma kopyasına aittir.

## Kapsam ve mevcut durum

README, üç proje kuralı, ikon şartnamesi ve saha notları esas alındı. Kaynak ağacında 17 uygulama ve servis hedefi, 14 ayar modülü, pencere yöneticisi, ortak kit, SDK, ISO ve kurulum betikleri var. Uygulama ana kaynaklarında ortak kit içe aktarımı mevcut. Şartnamenin 6.2 tablosundaki PNG adları altı boyutta bulundu. Görsel uygunluk ayrıca incelenmeli.

İnceleme başında Git 296 silinmiş, 660 değiştirilmiş ve 156 izlenmeyen yol gösterdi. Bunlar kayıp dosya sayısı olarak yorumlanmamalı. Yeni kurulum betiği, ISO betiği ve PuntaKit/PuntaSecurity.h henüz izlenmiyor. Yalnız izlenen değişiklikleri kaydetmek eksik bir sürüm üretir. Dağıtım öncesinde temiz bir kopyadan derleme doğrulanmalı.

## Kurulumu engelleyen bulgular

| Öncelik | Kanıt ve sonuç | Düzeltme ve kabul ölçütü |
|---|---|---|
| Kritik | PuntaInstaller/punta-install-backend 28, 47, 155–192, 372–393. Varsayılan mod erase. Diğer üç dala girmeyen değerler de wipefs ve yeni GPT oluşturma yoluna düşüyor. Hedef disk ve diğer kontroller geçerse hatalı yapılandırma veri kaybına yol açabilir. | Mod zorunlu olsun. Yalnız açıkça onaylanan erase silme yapabilsin. Boş ve bilinmeyen modlarda disk komutlarından önce durulduğunu test edin. |
| Kritik | Aynı betik 90–110, 167–185, 475–488. Koruma hedef diski kontrol ediyor. Seçili bölümün o diske ait olduğu doğrulanmadan ROOT_PART olarak atanıp biçimlendiriliyor. | Bölümün ana diskini doğrulayın. İki sanal diskte uyuşmayan seçim hiçbir yazma yapmadan reddedilmeli. |
| Kritik | iso/build_punta_iso.sh 139 ile kurulum betiği 492–506, 560–607. Temiz kurulum canlı sistemin hesap verisini kopyalıyor. Canlı sudo kuralı kaldırılıyor ancak sabit root parolasını kilitleyen veya değiştiren adım görünmüyor. Yükseltmede hesap dosyaları hariç tutuluyor. | Hedefte root parola girişini kilitleyin veya yeni parola belirletin. Temiz kurulum sonrası hesap durumunu doğrulayın. |
| Yüksek | PuntaInstaller/main.m 626–635, 733–764 ve arka uç 578–606. Ad ve parola doğrudan yetkili kabuk komutunun metnine ekleniyor. Kesme işareti geçerli girdiyi bozabilir. Parola süreç argümanlarına da giriyor. | Veriyi komut metninden ayırın. Parolayı standart girdiden aktarın. Kesme işaretli ad ve parola ile kurulumu sınayın. |
| Yüksek | Arka uç 700–724. GRUB kurulumları, initramfs üretimi ve update-grub hataları yok sayılıyor. Başarılı bir önyükleme yolu kalmasa da DONE üretilebilir. | Geçerli bir önyükleme yolu ve yapılandırma zorunlu olsun. Başarısızlıkta arayüz başarı göstermemeli. BIOS ve UEFI ayrı sınanmalı. |

## Derleme ve test

- **ISO üretimi yanlış başarı bildirebilir.** iso/build_punta_iso.sh 46–56, 175, 225–233. cleanup ana kabukta set +e çalıştırıyor. Sonraki hatalar otomatik durdurmayı kaybediyor. Bağların kaldırıldığı doğrulanmadan çalışma dizini siliniyor. Temizliği alt kabukta sınırlayın, bağlı dizin varsa durun ve imaj üretimi başarısızsa sıfırdan farklı kod döndürün. İncelemede dev, dev/pts, proc, sys ve run bağlıydı. Nedeni doğrulanmadı. Bu dizinleri bağlıyken elle silmeyin.
- **Uygulama derlemesi bozuk.** Makefile 7, 26–30, 41–47. Dış döngüdeki app değişkeni iç bash sürecine aktarılmıyor. Zararsız deneme olan `env -u app make apps MAKE=echo` 17 kez dizinsiz `-C` üretti. clean döngüsü de aynı yapıda. Dizini konumsal argüman olarak geçirin ve ilk hatada döngüyü durdurun. Bu sonuç üst Makefile içindir.
- **Test özeti eksik.** make test sıfır koduyla tamamlandı. 11 betik sözdizimi, pencere yöneticisi C sözdizimi, 457 kullanılan çeviri anahtarı ve API varlık kontrolleri geçti. tests/run_tests.py 222–232 GNUstep AppKit başlıklarını bulamayınca Objective-C aşamasını atladı. README'deki 36 dosya doğrulanmadı. Sürüm testinde atlama başarısız sayılmalı. Sözdizimi kontrolüne bağlama ve uygulama açılışı eklenmeli.
- **Yerelleştirme ve belgeler.** İngilizce 626, Türkçe 625 anahtar. Yalnız İngilizcede bulunan Restart apps to apply language anahtarı en.strings 77. Kullanılan anahtarlarda eksik saptanmadı. Marka ve dizin kuralları aynı marka adını hem zorunlu tutuyor hem yasaklıyor. Kuralları tek anlamlı hale getirin.

## Donanım ve açık işler

Punta_sistem _testleri dosyasında RX580 ile 1024×768 açılış, Intel/GTX 1050 sisteminde ikinci ekrana masaüstünün genişlememesi, Dock'un iki ekran arasında kalması ve Bluetooth eşleşmesinde beyaz pencere kaydedilmiş. Bunlar önceki gözlemler. Güncel sürümde yeniden üretilmedi.

PuntaPrefPanes/PuntaNetwork/PuntaNetworkPane.m 391–421, 468–484 içinde tarama sonrası ve elle yenilemede cihaz başına iki saniye zaman aşımı olan sorgular sıralı çalışıyor. Arayüzün beklemesi mümkün. Liste sorgularını arka plana alın ve çok cihazlı ortamda seçim ile eşleşmeyi tekrar sınayın. Bu bulgu eşleşme hatasının nedenini tek başına kanıtlamıyor.

README yol haritasında GPU ve video doğrulaması, Almanca, Fransızca, Rusça, Gorm paleti ve SDK belgeleri açık. Önce kurulum ve derleme sorunları, sonra geçici sanal disklerde kurulum, yükseltme ve yeniden açılış, ardından fiziksel donanım testleri ele alınmalı.

Mevcut ISO incelenen kaynakla eşleştirilmedi. ISO üretimi, disk işlemleri, sanal makine açılışı ve fiziksel donanım testi yapılmadı. Kaynak kod değiştirilmedi.
