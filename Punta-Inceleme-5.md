# Punta OS · Beşinci kontrol raporu

17 Aralık 2026 · Git `0871046` · [Önceki rapor](Punta-Inceleme-4.md)

**Yeni ISO öncesindeki en önemli açık konu, çalışan sistem üzerinden UEFI yükseltmesi.** Çevrimdışı yükseltme artık fstab kaydındaki bölümü doğruluyor. Çalışan sistemde ise diskte bir EFI bölümü bulunması, GRUB'un kullanacağı dizine doğru bölümün bağlandığını göstermiyor.

## Kapsam

İnceleme başında çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösterdi. Uzak sunucudan veri çekilmedi. Önceki dört yerel paketleme değişikliği Git'e alınmış. Önceki commit ile fark için git diff --check temiz çıktı.

Yeni ISO henüz üretilmedi. Önceki imaj bu sürümü doğrulamak için kullanılmadı. Kaynak kod değiştirilmedi. Gerçek diske yazma, kurulum, yükseltme, sanal makine açılışı ve fiziksel donanım testi yapılmadı.

## Otomatik kontroller

| Ölçüm | 0c753b6 | 0871046 |
|---|---:|---:|
| Katı koşuda başarılı kayıt | 82 | 84 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 84 başarılı kayıt ve sıfır çıkış koduyla tamamlandı. Uyarılar 16 hedefte sürüyor. İki yeni kontrolün biri üç farklı parted çıktısını çalıştırıyor. Diğeri fstab doğrulama çağrısını kaynak metninde arıyor. Aşağıdaki ek denemeler bu sayıların dışında.

## Dördüncü rapordaki maddeler

| Bulgu | Güncel sonuç ve kanıt |
|---|---|
| Çevrimdışı yükseltmede EFI seçimi | [Kurulum betiği](PuntaInstaller/punta-install-backend) 190–203 ve 511–531 artık adayın ana diskini, vfat dosya sistemini ve EFI bölüm türünü kontrol ediyor. Geçersiz kayıt bağlanmadan reddediliyor. |
| Yedek EFI araması | Satır 184 sondaki noktalı virgülü temizliyor. `boot, esp;`, `esp;` ve `esp, boot;` denemeleri geçti. |
| Yan yana kurulum | Erişilemeyen EFI oluşturma dalı kaldırılmış. 272–273 mevcut EFI bölümünü UEFI modunda zorunlu tutuyor. Arayüzde bu önkoşulu seçim sırasında göstermek hâlâ yararlı olur. |
| Kurulum ve Disk İzlencesi ikonları | Git'teki iki uygulama geçici dizinde derlendi ve bağlandı. Her paketin Resources/icon.tiff dosyası kendi kaynağıyla bayt düzeyinde aynı. Üretilen Info-gnustep.plist içinde NSIcon ve doğru paket kimliği mevcut. |
| Taşınabilir sağlama dosyası | [ISO betiği](iso/build_punta_iso.sh) 254 yalnız dosya adını yazıyor. Aynı satır örnek dosyayla çalıştırıldı. Örnek ve sağlama dosyası başka dizine kopyalandıktan sonra sha256sum -c geçti. Bu, yeni ISO'nun özet doğrulaması değildir. |
| GRUB menüsündeki hatalı karakter | ISO betiği 228 artık ASCII kısa çizgi kullanıyor. Ekran kontrolü yeni imajı bekliyor. |

**Paketleme ortamı.** Ana sistemde AppKit başlıkları ve bazı paketleme araçları eksikti. Git HEAD'den alınmış geçici kopyada ana sistemin GNUstep Makefiles altyapısı ile mevcut Debian derleme dizininin başlıkları, GNUstep kütüphaneleri, plmerge ve pl2link araçları kullanıldı. İki paket üretildi. Uygulamalar açılmadı. [Menü Sunucusu](PuntaMenuServer/main.m) 850–855 pil bulunmadığında pref_power istiyor. Altı boyutta PNG mevcut. Görsel sonuç henüz sınanmadı.

## Açık bulgular ve öncelik

### 1. Yüksek · Çalışan sistemde EFI bağlama noktası doğrulanmıyor

[Kurulum betiği](PuntaInstaller/punta-install-backend) 241–246, 481–511, 813–823 ve 852–853. Yerinde yükseltmede findmnt tarafından döndürülen kaynak, çevrimdışı akıştaki is_valid_efi_part kontrolünden geçmiyor. /boot/efi bağlı değilse diskte bulunan aday değişkene yazılıyor ancak bu akışta dizine bağlanmıyor. GRUB yine /boot/efi kullanıyor. Yanlış bağlama durumunda başka bir bölüm güncellenebilir. Bağlama eksikse hata sistem dosyaları değiştirildikten sonra ortaya çıkabilir. Bu değerlendirme kod akışına dayanıyor.

**Kabul ölçütü** — Dosya kopyalamadan önce UEFI modunda gerçek bağlama kaynağı doğrulansın. Yanlış disk, normal FAT bölümü ve bağlanmamış dizin senaryolarında yazma başlamamalı. Doğru bölüm bağlı olduğunda işlem devam etmeli. Gerçekten desteklenecek paylaşımlı EFI düzenleri ayrıca tanımlanmalı.

**Ek deneme** — is_valid_efi_part işlevinin geçici kopyasında fiziksel blok aygıtı koşulu boş olmayan ad kontrolüyle değiştirildi ve lsblk çıktısı taklit edildi. Sekiz senaryonun tamamı beklenen sonucu verdi. Doğru diskte vfat ile GPT EFI ve MBR 0xef kabul edildi. Normal veri türü, ext4 ve farklı diskteki dört aday reddedildi. Bu deneme işlevin çağrılmadığı yerinde yükseltme yolunu kapsamıyor.

### 2. Orta · Bazı geçerli fstab yazımları yükseltmeyi durdurabilir

Satır 513–526 UUID= değerini çözüyor ve doğrudan aygıt yolunu kabul ediyor. PARTUUID= veya LABEL= ifadesi doğrudan yol gibi ele alındığından blok aygıtı kontrolünü geçemez. Punta'nın kendi ürettiği UUID= biçimi etkilenmiyor. Bu yazımlar desteklenecekse önce aygıt yolu çözümlenmeli, ardından aynı EFI doğrulaması uygulanmalı.

## Yeni imaj için doğrulama sırası

1. ISO sağlama dosyasını farklı bir dizinde sınayın. Son imajdan çıkarılan kurulum betiğini derlemede kullanılan Git sürümüyle karşılaştırın.
2. İki uygulamanın ikonlarını ve menüdeki güç simgesini canlı oturumda kontrol edin. BIOS ve UEFI denemelerini kullanılabilir masaüstüne kadar sürdürün.
3. Geçici sanal disklerde temiz kurulum, seçili bölüm, yan yana kurulum ve yükseltme akışlarını sınayın. Yeniden açılışı ve hedef dışı bölümlerin korunduğunu doğrulayın.
