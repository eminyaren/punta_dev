# Punta OS · 26. inceleme · Yerel düzeltmelerin doğrulanması

20 Aralık 2026 · [25. inceleme](Punta-Inceleme-25.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

## 1. Genel değerlendirme

25. rapordaki altı bulgunun tamamı için kaynak düzeyinde değişiklik yapılmış. Yeni testlerle birlikte normal ve Strict kontrol paketleri 113/113 başarılı. Saat dilimi kapsamı geri kazanılmış, Web'in bellek ayırma hatası giderilmiş ve pencere yöneticisi ekran topolojisi değişikliklerini RandR bildirimleri üzerinden izliyor.

Kullanıcı verilerinin korunmasına ilişkin önceki yüksek öncelikli bulgu önemli ölçüde kapanmış. Hata durumunda özgün ayar dosyaları artık yedekte korunuyor. Dosya taşıma ve duvar kâğıdı içe aktarmanın hata yollarında iki veri bütünlüğü sorunu, önizleme önbelleğinde bir sınır durumu ve kurucu kapasite doğrulamasında bir tutarsızlık bulundu.

| Kaynak bilgisi | Değer |
|---|---|
| HEAD | `5c80010c5e200841acfd58153808cb2a812ae302` |
| Yerel değişiklikler | 10 izlenen dosya, 226 eklenen ve 63 çıkarılan satır |
| Yerel Git diff SHA-256 | `2eec38dedaaf3967be7f165f3006bb590fef33e880516fcfe220d11a29d3efda` |
| Git diff --check | Başarılı |
| Yeni ISO | Derlenmedi |

Güncel inceleme çalışma dizinindeki commitlenmemiş düzeltmeleri kapsıyor. Önceki ISO bu düzeltmeler için çalışma zamanı kanıtı oluşturmuyor. Fiziksel donanım önceliği sürüyor. Bu turda yeni bir sanal makine veya fiziksel donanım testi yürütülmedi.

## 2. Önceki raporun bulguları

| 25. rapor bulgusu | Güncel durum | Kanıt |
|---|---|---|
| Aynı toplam çözünürlükle monitör düzeninin değişmesi | Kaynak düzeyinde düzeltildi, donanım doğrulaması bekliyor | RandR olay aboneliği ve geometri güncellemesi eklendi. puntawm derlenip Xrandr ile bağlandı. |
| Web SHM bellek ayırma hatası | Yalıtılmış işlev testiyle düzeltildiği doğrulandı | malloc ve bitmap oluşturma hatalarında eski kare korundu, WPE kare iade çağrıları yürütüldü. |
| Eski ayar ve yer imi dosyalarının kaybı | Esas sorun giderildi, hata yolu kısmen açık | Farklı içerikli kaynaklar yedekte tutuluyor, yeni dosyalar taşınıyor. Yarım kopyanın hedefte kalması mümkün. |
| Duvar kâğıdı önizleme önbelleği | Büyük ölçüde düzeltildi | Dosya boyutu ve değişiklik zamanı anahtara eklendi, içe aktarma/silme önbelleği temizliyor. Gecikmiş yükleme sınır durumu açık. |
| Saat dilimi seçeneklerinin azalması | Düzeltildi | İki saat dilimi tablosunun birleşimi UTC ile 419 seçenek sağlıyor, önceki 106 eksik seçenek geri dönüyor. |
| Disket/geçersiz kurulum diski | Disket düzeltildi, kapasite sınırı tutarsız | Disket ve çok küçük aygıtlar eleniyor. Arayüz 4 milyar bayt, kurulum motoru 6144 MiB kullanıyor. |

### 2.1. Çoklu monitör

[puntawm/main.c](puntawm/main.c#L203) RandR ekran, CRTC ve çıkış bildirimlerine abone oluyor. [puntawm/events.c](puntawm/events.c#L339) bu bildirimler üzerine ekran geometrisini yeniden hesaplıyor. Böylece toplam ekran alanı aynı kalırken oluşan topoloji değişikliklerinin yakalanması sağlanmış.

Pencere yöneticisinin dört kaynak dosyası geçici bir dizinde derlendi ve ikili dosyanın `libXrandr.so.2` bağımlılığı doğrulandı. Ana derleme betiğinde `libxrandr-dev` zaten mevcut. Bu doğrulama mevcut geliştirme sisteminin kitaplıkları ve önceki ISO hazırlama dizinindeki Xrandr başlığı ile gerçekleştirildi.

[Derleme ve bağlama kaydı](Punta-Inceleme-26/puntawm-derleme.txt)

### 2.2. Web kararlılığı

[PuntaWeb SHM kare güncellemesi](PuntaWeb/main.m#L883) yeni bellek arabelleği ve bitmap başarıyla hazırlanırsa eski kareyi bırakıyor. Önceki WPE wl_shm render altyapısı korunmuş.

Güncel yöntem GNUstep Foundation üzerinde yalıtılarak WPE/Wayland çağrıları ve bitmap başlangıcı kontrollü test karşılıklarıyla çalıştırıldı.

- malloc başarısızlığında önceki kare ve boyutlar korundu.
- Bitmap oluşturma başarısızlığında önceki kare korundu.
- Geçersiz satır uzunluğunda görüntü verisine yazılmadı.
- Başarılı yeni karede boyutlar ve piksel dönüşümü doğru güncellendi.
- Dört senaryoda da SHM erişimi kapatıldı ve WPE'ye kareyi bırakma/tamamlama çağrıları ulaştı.

Bu işlev kontrolleri gerçek WPE render performansını veya video oynatma kalitesini ölçmüyor. Kullanıcının GTX 1050 dizüstündeki olumlu gözlemi geçerliliğini koruyor. Son düzeltmenin fiziksel sistemdeki etkisi yeni ISO ile görülebilecek.

[Web işlev testi kaydı](Punta-Inceleme-26/web-dogrulama.txt)

### 2.3. Saat dilimleri

[Tarih ve Saat paneli](PuntaPrefPanes/PuntaDateTime/PuntaDateTimePane.m#L194) iki zoneinfo tablosunu birleştirip tekilleştiriyor ve toplu menü oluşturma yaklaşımını koruyor. Önceki ISO hazırlama dizinindeki tablolarda 418 ve 312 kayıt bulundu. UTC ile birleşim 419 seçenek ve 106 geri kazanılmış saat dilimi içeriyor. Amsterdam, Oslo, Stockholm ve İstanbul doğrulandı.

[Saat dilimi kontrolü](Punta-Inceleme-26/saat-dilimi-dogrulama.txt)

## 3. Kalan bulgular

### P2 · Orta · Kesintiye uğrayan ayar taşıması etkin dizinde yarım dosya bırakabiliyor

**Konum** [vm/punta-session](vm/punta-session#L26), [yedekleme işlevi](vm/punta-session#L49)

Yeni taşıma işlevi doğrudan etkin hedefe `cp -a` yapıyor. Kopyalamanın başarısız olması halinde kaynak korunuyor ve ilk dizin yedekleniyor. Başarısız kopyalama sırasında yaratılmış hedef dosya ise silinmiyor veya geri alınmıyor.

Geçici dizindeki gerçek taşıma bloğuna kontrollü bir kopyalama hatası verildi. Kopyalama komutu hedefe eksik içerik yazdı ve hata koduyla çıktı.

| Dosya | Test sonrası içerik |
|---|---|
| Etkin Library/Preferences/Demo.plist | partial |
| Defaults.punta-backup-* içindeki Demo.plist | complete-original |

Özgün verinin yedekte tutulması önceki rapora göre doğru bir ilerleme. Buna rağmen uygulama sonraki açılışta bozuk ayar dosyasını okuyabilir. Dosyayı aynı hedef dizindeki geçici bir ada kopyalayıp doğruladıktan sonra atomik biçimde yayımlamak ve başarılı yayın gerçekleşene kadar kaynağı korumak sorunu kapatır. Aynı anda hedef oluşması durumunda onun da korunması gerekir.

[Tekrarlanabilir hata testi kaydı](Punta-Inceleme-26/tasima-dogrulama.txt)

### P2 · Orta · Aynı adlı duvar kâğıdının başarısız içe aktarımı eski görseli silebiliyor

**Konum** [PuntaWallpaperPane.m](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L1205)

İçe aktarma mevcut hedef görseli önce siliyor, ardından yeni kaynağı kopyalıyor. Kaynak artık erişilebilir değilse veya kopyalama başarısız olursa eski görsel de kalmıyor. Kod bu durumda kullanıcının seçtiği özgün yolu duvar kâğıdı olarak kaydediyor.

Gerçek dosya işlemi bloğu, geçici dizinde mevcut hedef ve erişilemeyen kaynak kullanılarak sınandı. Başarısız kopyalama sonrasında önceki kitaplık dosyasının artık bulunmadığı doğrulandı.

Önce yeni görseli geçici dosyaya kopyalayıp doğrulamak, ardından mevcut görseli değiştirmek ve ayarı yalnız başarılı işlem üzerine güncellemek uygun olur.

[Duvar kâğıdı hata testi kaydı](Punta-Inceleme-26/duvar-kagidi-dogrulama.txt)

### P3 · Düşük · Geç tamamlanan duvar kâğıdı küçük resmi eski içeriği geri getirebiliyor

**Konum** [önbellek anahtarı](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L479), [arka plan yüklemesinin tamamlanması](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L499)

Yeni anahtar dosya yolu, saniye hassasiyetindeki değişiklik zamanı ve dosya boyutundan oluşuyor. Aynı saniyede eşit boyutlu başka bir dosya yazıldığında iki anahtar eşleşebiliyor. Önbellek temizlendikten sonra önceki görselin gecikmiş yükleme bildirimi eski içeriği önbelleğe yeniden yazabiliyor.

Güncel Objective-C işlevleri, geçici dosya ve temsili görsel nesneleriyle çalıştırıldı. İki eşit boyutlu içerik aynı saniyenin farklı nanosaniyelerinde kaydedildi. Anahtarlar eşleşti ve gecikmiş yükleme eski içeriği önbelleğe yerleştirdi. Grafik ekranda çizim yapılmadı.

Dosyanın nanosaniye hassasiyetindeki değişiklik zamanı ve kimliği anahtara katılabilir. İçe aktarma ve silme sırasında artırılan bir önbellek nesil sayacıyla daha önce başlatılmış yüklemeler de geçersiz kılınabilir.

Ayrıca mevcut 64 kayıt sınırı tutulmuş, arka plan yükleme iş parçacığı sayısına ayrı bir sınır henüz eklenmemiş. Çok büyük duvar kâğıdı koleksiyonları kararlılık testlerinde değerlendirilebilir.

[Önizleme hata testi kaydı](Punta-Inceleme-26/duvar-kagidi-dogrulama.txt)

### P3 · Düşük · Kurucunun disk kapasitesi filtresi kurulum motoruyla eşleşmiyor

**Konum** [PuntaInstaller/main.m](PuntaInstaller/main.m#L188), [punta-install-backend](PuntaInstaller/punta-install-backend#L534)

Disket, RAM disk, NBD ve benzeri aygıtların listeden çıkarılması doğru. Ancak arayüz 4.000.000.000 bayt ve üzerindeki diskleri kapasite açısından kabul ediyor. Silerek kurulum motoru en az 6144 MiB (6.442.450.944 bayt) istiyor.

5 GiB, yani 5120 MiB'lik desteklenen bir disk, arayüz filtresini geçerken silerek kurulumun kapasite kontrolünde reddedilecek. Eşikler güncel kaynaklardan çıkarılıp örnek kapasite üzerinde karşılaştırıldı. Gerçek disk üzerinde işlem yapılmadı.

Kurulum modu, aygıt türü ve kapasite sınırlarının arayüz ile kurulum motorunda uyumlu tutulması kullanıcıya daha erken ve doğru geri bildirim verir.

[Kurucu kapasite kontrolü](Punta-Inceleme-26/kurucu-kapasite.txt)

## 4. Genel doğrulama sonuçları

| Kontrol | Sonuç |
|---|---|
| Normal test | 113/113 başarılı |
| Strict test | 113/113 başarılı |
| Objective-C sözdizimi | 36/36 başarılı |
| Objective-C uyarıları | 117, önceki incelemeyle aynı sayı |
| Önceki rapor için yeni otomatik kontroller | 2/2 başarılı |
| puntawm derleme ve bağlama | Başarılı, 6 kullanılmayan parametre uyarısı |
| Web bellek ve kare hata işlevi | 4/4 başarılı |
| Git diff kontrolü | Başarılı |
| Yeni kurulum/ISO doğrulaması | Yeni ISO hazırlanmadığından bekliyor |

[Normal test kaydı](Punta-Inceleme-26/normal.txt) · [Strict test kaydı](Punta-Inceleme-26/strict.txt)

## 5. Kararlılık dönemi ve fiziksel test öncelikleri

Önceki fiziksel testlerde GTX 1050 ve 24 GB RAM'li dizüstü sistemin günlük kullanımda düzgün çalıştığı, ikinci monitör sorunlarının büyük ölçüde çözüldüğü bildirildi. WebKit altyapısı denemeleri geri alınarak çalışan WPE sürümü korundu. Önceki sanal ortamda CPU tüketimi ve YouTube oynatma/ileri sarma tutarlılığındaki olumlu gözlemler kullanıcı bildirimine dayanıyor.

Güncel düzeltmelerin ardından fiziksel test sırası şu şekilde devam edebilir.

1. Eski kullanıcı dizinli bir test profilinde normal taşıma, mevcut dosya çakışması ve kontrollü kopyalama hatası.
2. İkinci monitörü çıkarıp takma, ana ekranı değiştirme ve aynı toplam çözünürlükle ekranların yerini değiştirme. Menü, Dock ve pencere konumlarını kontrol etme.
3. Aynı adlı duvar kâğıdını değiştirme, başarısız içe aktarma ve paneli yeniden açma.
4. Mevcut WPE Web sürümünde aynı videoda kodek, CPU kullanımı, düşen kare sayısı, ileri-geri sarma ve tam ekran davranışını ölçme.

**Sonuç** — 25. raporun en önemli sistem kararlılığı sorunlarında ilerleme var. Bu turda yüksek öncelikli yeni bir bulgu belirlenmedi. Kalan dört bulgunun ikisi veri bütünlüğüyle ilgili olduğundan yeni ISO öncesinde giderilmesi önerilir. Fiziksel doğrulamalar tamamlandığında düzeltmelerin çalışma zamanı kararlılığı değerlendirilebilir.

Bu incelemede proje kaynakları değiştirilmedi, Git işlemiyle commit veya gönderim yapılmadı ve ISO yeniden derlenmedi. Rapor ile doğrulama kayıtları oluşturuldu.
