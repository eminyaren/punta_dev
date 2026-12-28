# Punta OS · 22. inceleme · ZRAM ve tema düzeltmeleri

19 Aralık 2026 · [Önceki inceleme](Punta-Inceleme-21.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

## İncelenen sürüm

- Git kaydı `440cfec21f613cb3e5ef5c25829165dba319347a`. Yerel main ile yerelde kayıtlı origin/main aynı. İzlenen dosyalar temiz. Önceki sürüme göre dört dosya değişti.
- `iso/out/punta-os-live-amd64.iso` dosyasının SHA-256 değeri yan dosyayla eşleşti. ISO’daki ZRAM birimi, tema yapılandırması ve PuntaKit başlıkları kaynakla karşılaştırıldı. Tüm ikili dosyalar için yeniden üretilebilir derleme doğrulaması yapılmadı.

`c48f958e37c8bcaeb34eaf518962402e248b62958603a569f8f8f3c59ee740b6`

## Kaynak ve derleme kontrolleri

| Kontrol | Sonuç |
|---|---|
| make test ve katı test | Her çalıştırmada 109 kontrol geçti. Hata ve atlama yok. |
| Objective-C | 36 sözdizimi kontrolü geçti. 114 uyarı sürüyor. |
| Pencere yöneticisi | Geçici temiz kopyada derleme ve bağlama geçti. Altı kullanılmayan parametre uyarısı görüldü. |
| Artımlı derleme | [Makefile](puntawm/Makefile#L18) bağımlılığı düzeldi. Geçici kopyada yalnızca PuntaThemeConfig.h zamanı değiştirildiğinde make yalnız render.c dosyasını yeniden derledi ve puntawm programını bağladı. |
| Tema | [Sistem renk paleti](PuntaTheme/PuntaTheme.m#L1865) ile [standart düğmeler](PuntaTheme/PuntaTheme.m#L1941) artık ilgili merkezi renk ve yarıçap değerlerini kullanıyor. Önceki sabit değer bulgusu incelenen kodda kapandı. Görsel tutarlılık için değişik bir paletle yeni masaüstü oturumu henüz sınanmadı. |

## Açılış sıralaması

[Kurulum betiğindeki ZRAM birimi](vm/install_punta.sh#L349) ISO’daki etkin birimle birebir eşleşiyor. ZRAM artık systemd-modules-load.service sonrasında ve swap.target öncesinde sıralanıyor. Önceki local-fs.target bağımlılığı kaldırılmış. ISO’daki tmp.mount takas hedefinden sonra ve yerel dosya sistemlerinden önce çalışacak şekilde tanımlı. Böylece önceki dört birimli döngü kırılmış durumda.

### Çalışma zamanı kanıtı

Varsayılan grafik açılış ekranı ilk iletilerin tamamını göstermediği için ek bir tanılama oturumu açıldı. Aynı ISO’dan çıkarılan çekirdek ve initrd, ISO bağlıyken QEMU’ya doğrudan verildi. Seri konsol ve systemd durum iletileri etkinleştirildi. Bu oturum yalnızca erken açılış sırasını doğrulamak için kullanıldı.

[Seri konsoldan ilgili satırlar](Punta-Inceleme-22/acilis-kaydi.txt) aşağıdaki sırayı doğruluyor.

1. Çekirdek /dev/zram0 üzerinde 1009472 KiB takas alanını 100 önceliğiyle etkinleştirdi.
2. punta-zram.service tamamlandı ve swap.target hedefine ulaşıldı.
3. tmp.mount ile /tmp başarıyla bağlandı.
4. local-fs.target hedefine ulaşıldı.

Bu kayıtta önceki döngü uyarısı yok. **21. rapordaki yüksek öncelikli açılış bulgusu kapandı.** Kayıt, 2 GiB bellekli bu sanal makineye ait. Farklı bellek boyutlarında ZRAM kapasitesi değişebilir.

## Grafik açılış ve kapsam

QEMU’da yazılımsal emülasyon, iki sanal işlemci, 2 GiB RAM, standart VGA ve ağsız, sabit disksiz yapılandırma kullanıldı. ISO’nun varsayılan canlı ortamı hem [BIOS](Punta-Inceleme-22/bios.png) hem de [UEFI / OVMF](Punta-Inceleme-22/uefi.png) ile grafik giriş ekranına ulaştı. Parola girilmeden sanal makineler kapatıldı.

Önceki üç bulgu için incelenen düzeltmeler doğrulandı. Bu turda yeni bir açılış engeli görülmedi. Sonraki kararlılık adımı boş sanal diske kurulum, ISO çıkarıldıktan sonra iki kez yeniden başlatma ve machine-id sürekliliği kontrolüdür. Masaüstü etkileşimleri, sekme tıklama alanları ve fiziksel donanım bu turda sınanmadı. Projenin kaynak kodu, Git kayıtları ve ISO değiştirilmedi.
