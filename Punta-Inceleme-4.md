# Punta OS · Dördüncü kontrol raporu

17 Aralık 2026 · Git `0c753b6` · [Üçüncü rapor](Punta-Inceleme-3.md)

**Yeni ISO, güncel kurulum betiğini içeriyor.** Önceki imajdaki eski kurucu sorunu kapandı. Yükseltme sırasında EFI bölümünün yeniden seçilmesi hâlâ risk taşıyor. Gerçek kullanıcı verisi bulunan diskte yükseltmeden önce aşağıdaki doğrulama eksikliğini giderin.

## Kaynak ve imaj eşleşmesi

Yerel main ve origin/main izleme kaydı aynı commit'i gösteriyor. Uzak sunucudan veri çekilmedi. İnceleme başında PuntaInstaller ve PuntaDiskUtility dizinlerindeki iki GNUmakefile değiştirilmiş, InstallerInfo.plist ve DiskUtilityInfo.plist henüz Git'e eklenmemişti. Testler bu çalışma ağacında çalıştı. Bu dört dosyaya dokunulmadı.

| Doğrulama | Sonuç |
|---|---|
| ISO dosyası | iso/out/punta-os-live-amd64.iso · 17 Aralık 19.57 |
| ISO SHA-256 | `ec7becda1f0dffbb389016827d24894b3948e0c38dbf83af00a705962783c35c` · sağlama dosyasıyla eşleşti |
| Kurulum betiği SHA-256 | `a06f5c764c31ac817d19c90982ee3232cde0791769a3e69a75e461fb324d8d4a` · ISO, çalışma dizini ve Git HEAD aynı |
| Önyükleme kataloğu | BIOS ve UEFI girdileri mevcut |
| Canlı dosya sistemi | 13 Punta uygulaması, 3 ek uygulama bağlantısı, 4 çekirdek servis, 14 ayar modülü ve çalıştırılabilir punta-build mevcut |

İmajdan xorriso ile /live/filesystem.squashfs, ardından unsquashfs ile /usr/local/sbin/punta-install-backend okundu. [ISO betiği](iso/build_punta_iso.sh) 247–254 kaynakla derleme dizinini karşılaştırıyor. Bu kontrolde son imajın içeriği de ayrıca karşılaştırıldı. Eşleşme kurulum betiği için geçerli. Tüm ikili dosyaların aynı kaynaktan üretildiğini kanıtlamıyor.

## Testler ve önceki bulgular

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Katı testte başarılı kayıt | 78 | 82 |
| Başarısız / atlanan | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 82 başarılı kayıt ve sıfır çıkış koduyla bitti. Uyarılar 16 hedefte. Bazı testler yalnızca kaynak metni arıyor. Örneğin EFI ön kontrolünün çağrı sayısı kontrol ediliyor, tüm akışlar çalıştırılmıyor.

- [Kurulum betiği](PuntaInstaller/punta-install-backend) 231, 251 ve 258'de EFI ön kontrolü artık yükseltme, bölüm kurulumu ve yan yana kurulumda disk yazımından önce çağrılıyor.
- Önceki rapordaki iki bölümlü sentetik örnek geçti. Normal FAT veri bölümü atlandı ve gerçek EFI sistem bölümü seçildi.
- [Bağımsız kurulum](vm/install_punta.sh) 257 ve 377 için kullanıcı değişikliği yapmayan bir deneme çalıştırıldı. Punta_USER tanımsızken punta, tanımlıyken deneme seçildi. Önceki tanımsız değişken hatası tekrarlanmadı.

## Açık bulgular

### 1. Yüksek · Yükseltmede doğrulanmış EFI hedefi sonradan değişebiliyor

PuntaInstaller/punta-install-backend 509–522, çevrimdışı yükseltmede hedef sistemin fstab dosyasındaki /boot/efi kaydını tercih ediyor. UUID veya aygıt yolu bir blok aygıtına karşılık geliyorsa ilk seçimi değiştiriyor. Yeni adayın EFI bölüm türü ve FAT dosya sistemi yeniden doğrulanmıyor. Başka bir diske ait bir aday da kabul edilebilir. Eski veya hatalı kayıt varsa GRUB yanlış bölüme yazılabilir. Bu sonuç kaynak incelemesine dayanıyor.

**Kabul ölçütü** — Bağlamadan önce son adayı doğrulayın. İkinci diskteki sıradan FAT bölümüne işaret eden bir fstab ile işlem yazmadan durmalı. Bilinçli olarak paylaşılan bir EFI bölümü varsa hedef açıkça gösterilmeli.

### 2. Orta · Yedek EFI araması bayrak sırasına bağlı

Betik 184'teki find_efi_part işlevi lsblk sonuç vermediğinde parted çıktısına geçiyor. Gerçek işlevi sahte komut çıktılarıyla çalıştırdım. Aşağıdaki örneklerde disk işlemi yapılmadı.

| Bayrak alanı | Sonuç |
|---|---|
| `boot, esp;` | Bölüm bulunamadı |
| `esp;` | Bölüm bulunamadı |
| `esp, boot;` | /dev/vda1 bulundu |

Satır sonundaki noktalı virgül ayrıştırılmalı. Üç sıra da aynı sonucu vermeli. Bu kusur yalnız yedek yolu etkiliyor.

### 3. Orta · Yan yana kurulumda EFI oluşturma dalı erişilemiyor

UEFI modunda mevcut EFI bölümü yoksa 258. satır işlemi durduruyor. Aynı koşulda 395–405 arasında yeni EFI bölümü oluşturması beklenen dal çalışamıyor. Mevcut davranış veri yazımını durdurduğu için koruyucu. Mevcut EFI bölümü zorunluysa arayüz bunu seçimden önce bildirmeli ve erişilemeyen kod kaldırılmalı.

### 4. Orta · İki uygulama paketinde ikon kaynağı eksik

ISO içindeki Installer.app ve DiskUtility.app paketlerinin Resources/Info-gnustep.plist kayıtları NSIcon için icon.tiff istiyor. İki Resources dizininde de bu dosya yok. Çalışma dizinindeki GNUmakefile değişiklikleri ikonları ve yeni plist dosyalarını kaynak listesine alıyor. Bu değişiklikler sonraki imajda doğrulanmalı. Genel ikon gösterilip gösterilmediği arayüzde sınanmadı.

### 5. Düşük · Sağlama dosyası mutlak yol içeriyor

Mevcut konumda sha256sum -c başarılı. ISO ve sağlama dosyası başka dizine taşınırsa denetim eski konuma bakar. Sağlama dosyasını çıktı dizininde yalnız ISO adıyla üretin ve farklı dizinde doğrulayın.

## QEMU önyükleme denemesi ve sınırlar

QEMU 10.2.2, yazılımsal TCG, iki sanal işlemci ve 2048 MiB RAM kullanıldı. Ağ ve yazılabilir hedef disk bağlanmadı. Varsayılan grafik modunda BIOS ile 66. saniyede, OVMF UEFI ile 100. saniyede Punta logosu ve ilerleme çubuğu görüldü. İki deneme de bu aşamada sonlandırıldı. Bu gözlem masaüstünün açıldığını veya sistemin takıldığını göstermiyor. BIOS menüsünde Graphical sonrasındaki uzun çizgi soru işareti olarak göründü (iso/build_punta_iso.sh 228).

ISO içindeki punta-build ile sdk/punta-build SHA-256 değerleri de eşleşti. Fiziksel donanım, diske kurulum, yükseltme ve kurulu ortamın yeniden açılışı sınanmadı. Öncelik son EFI adayını doğrulamak, ardından geçici sanal disklerle kurulum ve yükseltme testlerinde hem hedefi hem diğer bölümlerin korunduğunu kontrol etmek.
