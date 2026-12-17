# Punta OS · Altıncı kontrol raporu

17 Aralık 2026 · Git `aa06776` · [Önceki rapor](Punta-Inceleme-5.md)

**Karar — Test ISO’su derlenebilir.** Önceki yüksek öncelikli yerinde yükseltme sorunu sınanan durumlarda giderildi. Birden fazla EFI bölümü olan sistemlerde gerçek yükseltmeden önce belirsiz etiketlerin otomatik seçilmesini önleyin.

## Kapsam ve sonuçlar

İnceleme başında çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösterdi. Uzak sunucudan veri çekilmedi. `0871046` sonrasında yalnız kurulum betiği, test betiği ve önceki rapor değişmiş. `git diff --check 0871046 HEAD` temiz çıktı.

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Katı koşuda başarılı kayıt | 84 | 85 |
| Başarısız / atlanan | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 85 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. Uyarılar 16 hedefte sürüyor. Fener 27, Menü Sunucusu 24 ve Web 20 uyarıyla ilk üç sırada. Ortak başlıklardaki uyarılar birden fazla hedefte sayılabilir.

## Önceki iki bulgunun durumu

**Yerinde UEFI yükseltmesi — Sınanan durumlar geçti.** [Kurulum betiği](PuntaInstaller/punta-install-backend) 190–203 ve 253–270, çalışan sistemde /boot/efi kaynağının mevcut olmasını, hedef diske ait olmasını, vfat dosya sistemini ve EFI bölüm türünü denetliyor. Ret işlemi 560. satırdaki sistem kopyalamasından önce gerçekleşiyor.

**fstab desteği — Temel biçimler geçti.** Aynı betiğin 205–215 ve 535–548. satırlarında UUID, PARTUUID, LABEL, PARTLABEL ve doğrudan aygıt yolu çözümleniyor. Bulunan adayın EFI doğrulaması korunmuş. Etiketler için aşağıdaki iki durum açık kaldı.

## Ek denemeler

[Proje testleri](tests/run_tests.py) 511–540 iki EFI doğrulama çağrısının kaynakta varlığını arıyor ve beş standart biçimi taklit edilmiş blkid ile deniyor. Aşağıdaki 14 senaryo ayrıca çalıştırıldı. Bunlar 85 kayda dahil değil.

| Akış | Senaryo sayısı | Gözlem |
|---|---:|---|
| Yerinde | 2 | Doğru diskte vfat ile GPT EFI ve MBR 0xef kabul edildi. |
| Yerinde | 4 | Bağlı olmayan dizin, yanlış ana disk, sıradan FAT veri bölümü ve ext4 reddedildi. |
| Çevrimdışı | 5 | Beş standart gösterim beklenen aygıtı seçti. |
| Çevrimdışı | 1 | Bulunamayan PARTUUID reddedildi. |
| Çevrimdışı | 1 | Boşlukları kodlanmış PARTLABEL çözülemedi. |
| Çevrimdışı | 1 | Aynı etiketli iki geçerli adaydan ilk dönen seçildi. |

**Yöntem ve sınır** — Betiğin ilgili kesitleri geçici dizinde çalıştırıldı. UEFI varlığı ve blok aygıtı denetimi benzetildi. findmnt, lsblk ve blkid için kontrollü çıktılar kullanıldı. Örnek fstab ayrıca sistemin gerçek findmnt aracıyla okundu. Fiziksel diske erişilmedi. Sonuçlar kurucunun karar mantığını sınar. Gerçek aygıt algılama ve GRUB kurulumu doğrulanmadı.

## Açık bulgular

### 1. Yüksek · Aynı etiket birden fazla EFI bölümünü gösterdiğinde ilk aday seçiliyor

`resolve_fstab_dev` içinde PARTLABEL ve PARTUUID sorgularında `head -n1` kullanılıyor. Denemede aynı diskte iki geçerli EFI adayı sırasıyla /dev/vda2 ve /dev/vda1 olarak döndü. Kurucu /dev/vda2 ile devam etti. İki aday da tür ve disk denetiminden geçebileceği için kayıt tek başına doğru hedefi belirlemiyor. GRUB dosyaları istenmeyen EFI bölümüne yazılabilir. Disk yazımı yapılmadı.

**Kabul ölçütü** — Tüm adayları toplayıp disk ve EFI türüne göre süzün. Tek geçerli aday yoksa bağlamadan önce durun. İki geçerli adayın çıktı sırası ters çevrildiğinde de seçim yapılmamalı. LABEL çözümlemesini de aynı ilkeye göre sınayın.

### 2. Orta · Boşluk içeren bölüm etiketi geçerli olduğu halde reddedilebiliyor

537. satırdaki awk, `PARTLABEL=EFI\040System\040Partition` değerini kaçış karakterleriyle aktardı. Aynı dosyayı gerçek `findmnt --fstab --tab-file` ile okuduğumda `PARTLABEL=EFI System Partition` döndü. Boşluklu adı bekleyen deneme çözümleyicisi eşleşme bulamadı. Bu durumda kurulum güvenli biçimde duruyor. Punta'nın kendi oluşturduğu standart UUID kaydı bu örnekten etkilenmiyor.

**Kabul ölçütü** — fstab alanlarını kaçışları tanıyan bir ayrıştırıcıyla okuyun. Boşluklu LABEL ve PARTLABEL ile bilinmeyen etiket senaryolarını otomatik testlere ekleyin.

## Yeni ISO için doğrulama

Yeni ISO henüz derlenmedi. Önceki ISO bu sürümün kanıtı olarak kullanılmadı. Bu incelemede kaynak değiştirilmedi, uygulamalar yeniden bağlanmadı, sanal makine ve fiziksel donanım testleri yapılmadı.

Bu commit'teki `PuntaInstaller/punta-install-backend` dosyasının SHA-256 özeti `cc98f41949aeb4f551b7e624dd6cb74627eba0007063885f981f1f02c41e5101`. Aynı sürüm derlenirse son imajdaki kurucuyla karşılaştırılabilir. Kaynak değişirse derlenen sürümün özeti yeniden alınmalı.

Yeni imajda BIOS ve UEFI ile masaüstüne kadar açılışı, uygulama ikonlarını ve geçici sanal disklerde yükseltmeyi doğrulayın. İki EFI bölümlü senaryoda hedef dışındaki bölümün içeriği korunmalı.
