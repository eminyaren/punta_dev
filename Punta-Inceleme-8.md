# Punta OS · Sekizinci kontrol raporu

17 Aralık 2026 · Git `1782882` · [Yedinci rapor](Punta-Inceleme-7.md)

**Önceki iki EFI bulgusu sınanan durumlarda kapandı.** Yeni ISO'nun sağlama değeri doğru ve içindeki kurucu Git sürümüyle aynı. Yeni bulgu, 11 uygulama ve Fener için paketlerdeki başlatma komutlarının mevcut olmayan adları kullanması. Dağıtımdan önce bu kayıtların düzeltilmesini ve kurulumun geçici sanal disklerde denenmesini öneriyorum.

## Kaynak ve imaj

İnceleme başında Git çalışma ağacı temizdi. Yerel main ve origin/main izleme kaydı aynı commit'i gösteriyordu. Uzak sunucudan veri çekilmedi. Önceki sürümden bu yana kurulum betiği, test betiği ve yedinci rapor değişti. `git diff --check 3594858 HEAD` sorun bildirmedi.

| Kontrol | Sonuç |
|---|---|
| ISO | iso/out/punta-os-live-amd64.iso · 17 Aralık 20.49 |
| ISO SHA-256 | `9df66b9751e9bf6f740a0df1874347112319a8d0e4aec41647414559a8c3cd17` |
| Kurucu SHA-256 | `5695dc90e8249d1af5c7bf957d12fbe56731d5a1f687831555b2f43be9527a88` |
| Paket sayısı | 13 Punta uygulaması, 4 çekirdek servis, 14 ayar modülü |
| Kaynakla birebir eşleşen dosyalar | Kurucu, punta-build, Türkçe ve İngilizce tablolar, Punta Icons altındaki 1.159 PNG |
| Önceki ikon sorunu | Installer ve DiskUtility paketlerinde NSIcon ile icon.tiff eşleşiyor. İki ikonun içeriği de kaynakla aynı. 16 piksel pref_power dosyası mevcut. |

ISO dizininde `sha256sum -c` geçti. Sağlama dosyasında göreli ad kullanılıyor. xorriso ile canlı dosya sistemi, unsquashfs ile paketler çıkarıldı. Kurucu doğrudan ISO'dan, çalışma dizininden ve Git HEAD'den ayrı ayrı karşılaştırıldı. 17 çalıştırılabilir dosyanın doğrudan istediği 14 farklı paylaşımlı kütüphane adı imajda mevcut. Bu kontrol çalışma zamanı uyumluluğunu tek başına doğrulamıyor.

## Otomatik testler

| Ölçüm | 3594858 | 1782882 |
|---|---:|---:|
| Başarılı kayıt | 85 | 86 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Türkçe / İngilizce kayıt | 633 / 633 | 633 / 633 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 86 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. Uyarılar 16 hedefte sürüyor. En fazla uyarı Fener (27), Menü Sunucusu (24) ve Web (20) kaynaklarında.

## EFI doğrulaması

[Kurulum betiğinde](PuntaInstaller/punta-install-backend) 177–196 birden fazla EFI sistem bölümünü ayırt ediyor. 227–252 birden fazla etkin /boot/efi kaydını reddediyor. 277–290 UEFI'de belirsiz veya eksik hedefle devam etmiyor. Çevrimdışı yükseltmede 604–619 açık kaydı önce değerlendiriyor ve ardından EFI bağlama adımına geçiyor. Seçili bölüme ve yan yana kurulumda 359–367 kontrolü biçimlendirme ve küçültmeden önce yapıyor.

**ISO içinden çıkarılan betikle 64 ek karar denemesi geçti.** Her durum iki aygıt sırası, lsblk ve parted yolları, gerçek findmnt ve yedek awk okuyucusu ile çalıştırıldı. Bu 64 deneme proje test sayısına dahil değil.

| İki EFI bölümlü diskte senaryo | Sonuç | Deneme |
|---|---|---:|
| fstab dosyası yok veya etkin EFI kaydı yok | Seçim reddedildi | 16 |
| İki etkin EFI kaydı, iki farklı sıra | Seçim reddedildi | 16 |
| Tek geçerli UUID veya boşluk içeren PARTLABEL | Belirtilen ikinci bölüm seçildi | 16 |
| Birden fazla adaya uyan etiket veya bilinmeyen UUID | Seçim reddedildi | 16 |

Geçici dosyalar ve betikten alınan karar blokları kullanıldı. UEFI ortamı, aygıt listeleme, etiket çözümleme ve fiziksel bölüm uygunluğu benzetildi. Gerçek diske yazılmadı. Çevrimdışı yükseltmenin fstab okuyabilmek için önce kök bölümü bağladığı dikkate alınmalı. Denemeler EFI seçiminden sonraki disk işlemlerini kapsamıyor.

## Yeni bulgu · 12 başlatıcı yanlış paket adına yöneliyor

**Öncelik yüksek.** 17 paketin 12'sinde Info-gnustep.plist içindeki NSExecutable alanı ile gerçek dosya adı farklı. Paketlerin Resources dizinindeki .desktop dosyaları da aynı hatalı adı openapp komutuna veriyor. Örneğin [WebInfo.plist](PuntaWeb/WebInfo.plist#L5) PuntaWeb değerini kullanıyor. [GNUmakefile](PuntaWeb/GNUmakefile#L3) ise Web.app/Web üretiyor.

| Etkilenen paketler | Kayıtlı ad | Mevcut ad |
|---|---|---|
| Activity, Archive, Calendar, Notes, Player, Preview, Screenshot, Settings, Software, Terminal, Web | Paket adının başına Punta eklenmiş | Paketin kendi adı |
| Fener | PuntaFinder | Lighthouse |

**Tekrarlama** — ISO'nun /usr/bin/openapp betiğindeki 156–293. satırlardaki arama mantığını, imajdan çıkarılan iki paket dizininde yalnız dosya bulma modunda çalıştırdım. .desktop hedeflerinin 5'i bulundu, 12'si bulunamadı. Paketlerin gerçek adlarını kullandığımda 17'si de bulundu. Uygulamalar bu deneyde başlatılmadı.

**Etkisi** — Bu kayıtları kullanan başlatıcılar uygulamayı bulamayabilir. [Oturum betiği](vm/punta-session#L214) önce doğrudan paket adıyla eşleşen dosyayı arıyor. Bu nedenle bulgu Fener'in veya tüm uygulamaların her yoldan açılamadığı anlamına gelmiyor.

**Düzeltme ve kabul ölçütü** — İlgili Info.plist dosyalarında NSExecutable değerlerini GNUmakefile içindeki APP_NAME ile eşleştirin. Uygulama ikon dosyalarının isimlerini koruyun. Üretilen imajda her paketin NSExecutable ve .desktop Exec hedeflerini gerçek dosyalarla karşılaştıran bir test ekleyin. 17 paketin tamamı her iki denetimden geçmeli.
