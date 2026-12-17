# Punta OS · Yedinci kontrol raporu

17 Aralık 2026 · Git `3594858` · [Altıncı rapor](Punta-Inceleme-6.md)

**Önceki iki bulgu, sınanan senaryolarda giderildi.** Boşluk içeren etiketler okunuyor ve tek bir etiket aynı diskteki iki geçerli EFI sistem bölümünü gösterdiğinde kurucu duruyor. Test ISO’su üretilebilir. Birden fazla EFI bölümü bulunan disklerde gerçek kurulum veya yükseltme öncesinde aşağıdaki iki seçim sorunu giderilmeli.

## Kapsam ve sonuçlar

İnceleme başında çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösterdi. Uzak sunucudan veri çekilmedi. Önceki sürümden bu yana kurulum betiği, test betiği ve altıncı rapor değişti. `git diff --check aa06776 HEAD` sorun bildirmedi.

| Ölçüm | aa06776 | 3594858 |
|---|---:|---:|
| Katı koşuda başarılı kayıt | 85 | 85 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 85 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. [Test betiği](tests/run_tests.py) 517–555 yeni senaryoları aynı sonuç kaydında topluyor. Uyarılar 16 hedefte sürüyor. Bu koşular tam sistem derlemesi veya açılış testi içermiyor.

## Önceki düzeltmelerin doğrulanması

[Kurulum betiği](PuntaInstaller/punta-install-backend) 205–253 ve 574–581 artık bir fstab kaydının tüm adaylarını alıyor, hedef disk ve EFI türüne göre filtreliyor ve yalnız bir geçerli bölüm kaldığında onu kabul ediyor. Boşluk karakterleri hem findmnt hem de yedek awk yolunda çözümlendi.

Proje testlerine ek olarak iki okuma yolu ve iki etiket türü (LABEL ve PARTLABEL) için aşağıdaki dört durumu sınadım. **16 denemenin tamamı beklenen sonucu verdi.**

| Adaylar | Beklenen ve gözlenen sonuç | Deneme |
|---|---|---:|
| İki geçerli EFI bölümü, ilk sıra | Reddedildi | 4 |
| Aynı iki bölüm, ters sıra | Reddedildi | 4 |
| Başka disk, sıradan FAT ve tek geçerli EFI | Yalnız geçerli bölüm seçildi | 4 |
| Başka disk ve sıradan FAT | Reddedildi | 4 |

Geçici fstab dosyalarında boşluklar `\040` ile yazıldı. Gerçek findmnt ile ve findmnt başarısızlığı taklit edilerek denendi. Blok aygıtı varlık denetimi geçici kopyada benzetildi. blkid ve lsblk kontrollü çıktı verdi. Gerçek diske bölümleme, bağlama veya GRUB yazımı yapılmadı.

## Açık bulgular

### 1. Yüksek öncelik · Açık EFI kaydı yokken ilk bölüm seçiliyor

[Kurulum betiği](PuntaInstaller/punta-install-backend) 176–188, 305, 327, 334 ve 574–584. Otomatik arama ilk uygun bölümü döndürüyor. Çevrimdışı yükseltmede fstab dosyası ya da /boot/efi kaydı yoksa bu seçim korunuyor. Seçili bölüme ve başka bir sistemin yanına kurulum da aynı aramayı kullanıyor.

**Tekrarlama** — İki geçerli GPT EFI bölümünü sahte lsblk çıktısında sıraladım. İlk sırada /dev/vda1 olduğunda bu bölüm, kayıtları ters çevirdiğimde /dev/vda2 seçildi. Seçim sırası, önyükleyicinin hangi bölüme yazılacağını etkileyebilir. Bir fstab kaydının açıkça tek bir hedef göstermesi durumunda o kayıt öncelikli kalmalı.

**Kabul ölçütü** — Açık bir hedef yoksa otomatik aramada tek geçerli aday olmalı. Birden fazla aday varsa bağlamadan ve disk değişikliğinden önce durulmalı veya kullanıcıya hedef seçtirilmeli. Aynı kontrol lsblk ve parted yollarında uygulanmalı.

### 2. Orta öncelik · İki ayrı /boot/efi satırından ilki kullanılıyor

[Kurulum betiği](PuntaInstaller/punta-install-backend) 219–231. Bir etiketin birden fazla aygıtı göstermesi artık denetleniyor. Ancak iki farklı fstab satırı aynı bağlama noktasını tanımladığında findmnt çıktısı head -n1 ile sınırlandırılıyor. Yedek awk yolu da ilk eşleşmede çıkıyor.

**Tekrarlama** — Geçici dosyaya /boot/efi için UUID=first ve UUID=second yazdım. Sistemdeki findmnt iki kaydı döndürdü. read_fstab_efi_spec yalnız UUID=first döndürdü. Sonraki denetim ikinci kaydı görmüyor.

**Kabul ölçütü** — Tüm etkin /boot/efi kayıtları okunmalı. Farklı hedefler belirten kayıtlar iki sırada da reddedilmeli. Yorum satırları ve diğer bağlama noktaları sonucu değiştirmemeli.

## ISO durumu ve sonraki doğrulama

Mevcut punta-os-live-amd64.iso dosyasının ölçülen SHA-256 özeti `ec7becda1f0dffbb389016827d24894b3948e0c38dbf83af00a705962783c35c`. Bu değer dördüncü raporda incelenen imajla aynı. Eldeki ISO son değişiklikleri doğrulamıyor.

Bu commit'teki kurulum betiğinin SHA-256 özeti `b95128351fc7e238cec53b14b5c4b3bd6b04cb3320a09407d3364a82eb2d2fb9`. Yeni imaj oluşturulduğunda içindeki betik, derlemenin yapıldığı kaynak sürümüyle karşılaştırılmalı. Ardından iki EFI bölümlü geçici sanal disklerde hedef dışındaki bölümün içeriğinin değişmediği doğrulanmalı.

Kaynak kod değiştirilmedi. Bu kontrolde ISO üretilmedi, sanal makine veya fiziksel donanım testi yapılmadı.
