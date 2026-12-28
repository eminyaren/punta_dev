# Punta OS · 24. inceleme · BIOS ve UEFI kalıcı kurulum

19 Aralık 2026 · [23. inceleme](Punta-Inceleme-23.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

## İncelenen sürüm

- Git `b1a4606b2ac25979e74b71839449f08f56efc3a2`. Yerel main ile yerelde kayıtlı origin/main eşleşiyor. İzlenen kaynak dosyalar temiz.
- ISO SHA-256 `522885c34e4441415c98582ee15d0776f7bf2c0098b1bfe6732c8d645296d552`. Yan dosya doğrulandı. ISO içindeki PuntaKit başlıkları ve kurulum betiği kaynakla birebir aynı.
- [Katı test kaydı](Punta-Inceleme-24/strict-guncel.txt) 111/111 başarılı. 36 Objective-C sözdizimi kontrolü geçti ve 116 uyarı sürüyor.

## Kurulum yöntemi

QEMU 10.2.2, TCG, dört sanal işlemci, 4 GiB RAM, iki ayrı boş 32 GiB qcow2 disk ve ağsız yapılandırma kullanıldı. Kurulum motoru ISO'dan çalıştırıldı. Sihirbazın yazdığı 0600 biçimli yapılandırma dosyası ile `erase` modu, ayrı test hesapları ve 2 GiB Recovery seçeneği kullanıldı. Önceki imajda kurulum sihirbazı hesap ekranına kadar sınanmıştı. Bu imajda grafik sihirbazın bütün tıklamaları bu turun kapsamına alınmadı.

BIOS canlı tanılama açılışında ISO'daki özgün çekirdek ve initrd doğrudan QEMU'ya verildi. UEFI'de bu tanılama yöntemi live-premount sonrasında ilerlemeyince normal ISO GRUB açılışı kullanıldı. Seri konsol ve multi-user hedefi yalnızca geçici GRUB argümanlarıyla etkinleştirildi. Her iki canlı ortamın firmware türü, ISO aygıtı /dev/sr0 ve bağımsız boş hedef diski /dev/vda doğrulandı.

## Kurulum sonuçları

| Kontrol | BIOS | UEFI |
|---|---|---|
| Kurulum betiği çıkış kodu | 0 | 0 |
| GPT, BIOS boot, EFI, Recovery, kök | Başarılı | Başarılı |
| GRUB yükleme | i386-pc başarılı | x86_64-efi ve removable başarılı |
| Recovery | Üç dosya mevcut, GRUB menü kaydı mevcut | Üç dosya mevcut, GRUB menü kaydı mevcut |
| Kök parola durumu | Kilitli | Kilitli |
| Yeni kullanıcı ve sudo grubu | p2bios | p2uefi |
| Canlı sudo yetkisi, canlı kullanıcı ve kurucu uygulaması | Kaldırıldı | Kaldırıldı |

Kurulumdan sonra yalnız test kapsamındaki seri getty hizmeti kurulu disklerde etkinleştirildi. Diskler normal firmware üzerinden başlatıldı. ISO ve doğrudan çekirdek seçeneği çıkarıldı.

## Kurulu sistemin açılış sonuçları

20 Aralık 2026 tarihinde tamamlanan ve gözlenen kısım.

| Kontrol | BIOS | UEFI |
|---|---|---|
| ISO'suz ilk açılış ve grafik oturum | Başarılı | Başarılı |
| Yeni hesapla parola ve sudo | Başarılı | Başarılı |
| İlk yeniden başlatma | Başarılı | Başarılı |
| İkinci yeniden başlatma | Başarılı | Başlatıldı, son kullanıcı girişi doğrulanmadı |
| Machine-ID sürekliliği | Üç açılışta aynı | İki doğrulanan açılışta aynı |
| Belge SHA-256 ve GNUstep ayarı | Üç açılışta aynı | İki doğrulanan açılışta aynı |
| /tmp ve ZRAM | Etkin | Etkin |
| Başarısız systemd birimi | 0 | 0 |

Kurulu iki imajın kimlikleri farklıydı. BIOS için `25a81660e5544ae880abe30a5bff35dc`, UEFI için `8d6db09c84cb4092aff1fadbc715c455`. UEFI BootCurrent 0005, PuntaOS girdisiydi.

Kaydedilen [BIOS masaüstü](Punta-Inceleme-24/bios-kurulu-masaustu.png), [UEFI giriş ekranı](Punta-Inceleme-24/uefi-kurulu-giris.png) ve [UEFI masaüstü](Punta-Inceleme-24/uefi-kurulu-masaustu.png) kurulu disk oturumlarına ait. Son seri konsol kayıtları çalışma sırasında doğrulanmıştı. Geçici konsol dosyaları sonraki oturumda mevcut değildi.

Kullanıcının kararıyla sanal makine testleri sonlandırıldı ve fiziksel makine testlerine geçildi. Ağ, bütün grafik kurucu akışı, Recovery'den açılış ve diğer kurulum modları ayrı kabul kapsamı olarak kaldı.
