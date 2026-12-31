# Punta OS · 47. teknik denetim raporu

**İncelenen sürüm** `92fd7de3717660acdff9cc1c980142ae6d54554c` üzerine 25 yerel dosyadaki değişiklikler. HEAD’e göre 2.351 satır eklenmiş, 565 satır kaldırılmış. [46. inceleme](Punta-Inceleme-46.md) ile HEAD aynı, çalışma ağacı farklı. Sayılar 46. incelemeden sonraki değişiklik miktarını göstermiyor.

**İzlenen kaynak farkının kimliği** `git diff --binary HEAD | sha256sum` sonucu `b11ff21fa9118053b20822112e51ce861bbac6453dad8ae34a87958255d4bd5f`. Önceki raporda kaydedilen farkın özeti `624e4be5…` ile başlıyordu. Önceki yerel durum ayrı commit olmadığı için karşılaştırma o rapordaki kod yolları üzerinden yapıldı.

## 1. Sonuç

**2 kritik, 6 orta ve 1 düşük öncelikli bulgu.** Önce çalışma dizini kullanılamadığında Player ve ekran kilidinin davranışını düzeltin. Ardından özel sekmelerin hata yollarını, sürükle-bırak hedefini ve ekran düzeninin doğrulanmasını sınayın.

46. rapordaki üç kritik yol için doğrudan düzeltmeler mevcut. Ekran planlayıcısı bağlı kalan tek kapalı ekranı yeniden etkinleştirmeyi deniyor. Özel sekme bağlamı oluşturulamadığında genel profil ile devam edilmiyor. Kimliği okunamayan üst pencere arkadaki hedefe geçişi engelliyor.

**Kanıt sınırı** Bir ekran düzeni uyuşmazlığı betik benzetiminde gösterildi. Diğer bulgular kaynak akışına dayanıyor. Gerçek oturumda çökme, kilit aşılması, dosya kaybı veya serbest bırakılmış belleğe erişim gözlenmedi. Bu rapor ISO ya da fiziksel GPU için sürüm onayı vermiyor.

## 2. Önceki on bulgu

| Kimlik | Güncel durum | Kalan doğrulama |
|---|---|---|
| P46-01 | [Oturum betiği](vm/punta-session#L348) etkin çıkış sayıyor, sıfırsa ilk bağlı ekranı seçiyor. | SYS-21 planlama benzetimi geçti. SYS-22 kısmen sınandı. P47-07 ve P47-09 açık. |
| P46-02 | [Özel bağlam yoksa](PuntaWeb/PuntaCEFBridge.m#L1737) oluşturma kesiliyor, adres yeniden deneme için tutuluyor. | Genel profile geçiş yolu kapanmış. WEB-21–22 ve P47-03–04 bekliyor. |
| P46-03 | [PID bulunamayan üst pencere](PuntaKit/PuntaFileOps.h#L2001) ret sınırı oluşturuyor. | Önceki neden giderilmiş. Olay koordinatı için P47-05. |
| P46-04 | [GNUstep](PuntaKit/PuntaSecurity.h#L43), [WM](puntawm/puntawm.h#L137) ve [ekran yardımcıları](PuntaKit/PuntaScreen.h#L20) dizin tanıtıcısı ve sahiplik kontrolü kullanıyor. | Başarısızlık artık çağıranlara yansıyor. P47-01–02. |
| P46-05 | [Dock](PuntaDock/main.m#L863) bekleyen teslimi kabul ediyor. Geç sonuçların bildirimi eklendi. | DND-24–25 grafik oturumda bekliyor. |
| P46-06 | [Toplu rol devri](PuntaKit/PuntaSDK.h#L508) kesin başarısız öğeleri kalanlarla birleştiriyor. | Önceki hata düzeltilmiş. Yalnız bildirimle teslim için P47-06. |
| P46-07 | [Tarama](PuntaKit/PuntaSDK.h#L220) ve [temizleme](PuntaKit/PuntaSDK.h#L336) hataları ayrı izliyor. | Önceki neden giderilmiş. SYS-24–25 bekliyor. |
| P46-08 | [Genişletme, yansıtma ve birincil seçim](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L1175) etkin çıkışları gözetiyor. | SYS-26–27 bekliyor. |
| P46-09 | [Sekme başına paylaşılan bağlam](PuntaWeb/PuntaCEFBridge.m#L1717) kullanılıyor. Boyuta dayalı karar kaldırılmış. | Yerel SDK sembolü doğrulandı. İşleyici ömrü için P47-08. |
| P46-10 | [WM bekleme zaman aşımı](puntawm/main.c#L234) uyarı süresini giriş olayı olmadan denetliyor. | Kaynakta giderilmiş. MENU-15 bekliyor. |

## 3. Teknik bulgular

### [KRİTİK] P47-01 · Çalışma dizini yoksa Player NULL adresi kopyalayabilir

- **Konum** [PuntaSecurity.h:95–100](PuntaKit/PuntaSecurity.h#L95), [PuntaPlayer/main.m:756–759](PuntaPlayer/main.m#L756), [797–807](PuntaPlayer/main.m#L797), [1096–1108](PuntaPlayer/main.m#L1096)
- **Sorun** Yeni `puntaRuntimeDir()` başarısızlıkta `nil` döndürüyor. Player bu durumda boş bir `ipcSockPath` ile kalabiliyor. Soket açılırsa `strncpy` kaynak adresi olarak `[ipcSockPath UTF8String]` sonucunu alıyor. Nil nesnesinde sonuç NULL. Ayrıca uzun yollar `sun_path` kapasitesine göre sessizce kesiliyor.
- **Olası etki / regresyon** Medya komutu gönderilirken geçersiz bellek erişimi oluşabilir. Uzun yolda mpv ve istemci farklı soket adresleri kullanabilir. Player dosyası değişmemiş olsa da ortak yardımcıdaki yeni hata dönüşü çağıranı etkiliyor.
- **Önerilen çözüm yönü** mpv başlatılmadan ve komut gönderilmeden önce UTF-8 yolu, boşluğu ve sonlandırıcı dahil bayt uzunluğunu denetle. Yol üretilemediyse başlatmayı durdur ve görünür hata ver. Temizlikte de geçersiz yolları atla.
- **Test** PLAYER-01–02

### [KRİTİK] P47-02 · Görünen kilit ekranı ile WM kilit durumu ayrışabilir

- **Konum** [PuntaMenuServer/main.m:2893–2909](PuntaMenuServer/main.m#L2893), [4198–4208](PuntaMenuServer/main.m#L4198), [puntawm/events.c:1161–1173](puntawm/events.c#L1161)
- **Sorun** Menü sunucusu çalışma dizini yoksa kilit işaretini yazmadan pencereyi oluşturuyor. Dizin varsa dosya yazımının sonucu denetlenmiyor. WM ise kısayolları ancak yol çözümlenip `screen_locked` görülürse engelliyor. Kilit isteğinin kuyruğa yazılması bu sonraki adımın tamamlandığını göstermiyor.
- **Olası etki / regresyon** Kullanıcı kilit ekranı görürken WM kilitli duruma geçmeyebilir. Gerçek giriş engellemesinin kapsamı grafik oturumda sınanmalı. Kimlik doğrulamanın aşıldığı doğrulanmadı.
- **Önerilen çözüm yönü** WM’nin kilit durumunu açıkça onayladığı bir akış kur. Durum yayını başarısızsa korumayı sürdür, başarısızlığı görünür bildir ve kilidi tamamlanmış kabul etme. Başarılı kimlik doğrulamasına kadar kısayol engelini koru.
- **Test** MENU-16–17

### [ORTA] P47-03 · Özel sekme adresi hata günlüğüne açık yazılıyor

- **Konum** [PuntaCEFBridge.m:1691–1697](PuntaWeb/PuntaCEFBridge.m#L1691), [1759](PuntaWeb/PuntaCEFBridge.m#L1759), [1797–1798](PuntaWeb/PuntaCEFBridge.m#L1797)
- **Sorun** Özel bağlam oluşturma başarısızlığında ve tarayıcı oluşturma reddinde tam `initURL` günlük mesajına ekleniyor. İkinci kayıt da özel sekme yolundan çağrılabiliyor.
- **Olası etki / regresyon** Özel gezintide sayfa adresi, arama terimleri ve sorgu parametreleri uygulama günlüğünde kalabilir. Gerçek günlük saklama süresi incelenmedi.
- **Önerilen çözüm yönü** Özel sekmelerde adresi günlükten tamamen çıkar. Aşama, hata kodu ve kişisel veri içermeyen işlem kimliği yeterli.
- **Test** WEB-24

### [ORTA] P47-04 · Özel bağlam hatası pencere yerleşiminde kendiliğinden yeniden deneniyor

- **Konum** [PuntaCEFBridge.m:1640–1644](PuntaWeb/PuntaCEFBridge.m#L1640), [1747–1763](PuntaWeb/PuntaCEFBridge.m#L1747), [1888–1916](PuntaWeb/PuntaCEFBridge.m#L1888), [2228–2241](PuntaWeb/PuntaCEFBridge.m#L2228), [PuntaWeb/main.m:1297–1305](PuntaWeb/main.m#L1297)
- **Sorun** Hata yolu `cefClient` değerini temizliyor ve `hasContextError` işaretini koyuyor. Sonraki pencere eşitlemesi bu işareti denetlemeden oluşturmayı yeniden çağırıyor. Geometri uygulaması da gizlenmiş X11 kapsayıcısını yeniden görünür yapabiliyor.
- **Olası etki / regresyon** Sürekli hata halinde pencere boyutlandırma veya sekme değişimi ek oluşturma denemelerine ve günlük tekrarlarına neden olabilir. Hata görünümünün örtülmesi olasılığı grafik oturumda doğrulanmalı.
- **Önerilen çözüm yönü** Hata durumunda otomatik oluşturmayı ve boş kapsayıcının yeniden gösterilmesini engelle. Kullanıcının yeniden yükleme veya yeni gezinme isteğiyle tek deneme başlat.
- **Test** WEB-25

### [ORTA] P47-05 · Bırakma hedefi olaydan sonra değişebilir

- **Konum** [PuntaFinder/main.m:2021](PuntaFinder/main.m#L2021), [3480](PuntaFinder/main.m#L3480), [PuntaFileOps.h:1910–1921](PuntaKit/PuntaFileOps.h#L1910)
- **Sorun** Finder güncel fare konumunu okuyor. Harici pencere seçimi verilen koordinatı ikinci bir canlı X11 işaretçi sorgusuyla değiştiriyor. Dock ve harici uygulama aynı bırakma için farklı noktaları değerlendirebilir.
- **Olası etki / regresyon** Kullanıcı bırakmanın hemen ardından imleci hareket ettirirse gecikmiş işlem başka pencereyi seçebilir. Bu risk, üst pencere PID kontrolünden önce oluşuyor.
- **Önerilen çözüm yönü** Bırakma olayındaki konumu bir kez kök ekran koordinatlarına dönüştür. Bütün hedeflerde aynı noktayı kullan. XRandR dönüşümünü güncel geometriyle yap.
- **Test** DND-26–27

### [ORTA] P47-06 · Notes yalnız bildirimle gelen dosyayı başka bir istek varken atlayabilir

- **Konum** [PuntaSDK.h:419–452](PuntaKit/PuntaSDK.h#L419), [519–530](PuntaKit/PuntaSDK.h#L519), [PuntaNotes/main.m:851–881](PuntaNotes/main.m#L851)
- **Sorun** A isteği kuyruğa alınmışken B için disk yazımı başarısız olup yalnız bildirim ulaşabilir. B bildirimi önce işlenirse alıcı A’yı kuyruktan tüketiyor. `handledAny` doğru olduğundan B’nin bildirimdeki yolunu işlemiyor. Bildirim gönderen süreç de bu teslimi kesin hata saymıyor.
- **Olası etki / regresyon** Açılması istenen dosyalardan biri sessizce eksik kalabilir. Bu senaryo rol devri düzeltmesinden bağımsızdır.
- **Önerilen çözüm yönü** Kuyruk ve bildirime aynı istek kimliğini ekle. Yalnız o kimlik daha önce işlendiyse bildirimi atla. Kuyruk yazımı başarısız olan istek için alıcı onayı veya açık hata sonucu üret.
- **Test** SYS-28–29

### [ORTA] P47-07 · Oturum betiği yanlış ekran etkin kaldığında da düzeni başarılı sayıyor

- **Konum** [vm/punta-session:321–333](vm/punta-session#L321), [411–434](vm/punta-session#L411)
- **Sorun** `_has_active_xrandr_geom` herhangi bir bağlı çıkışta yeterli boyutta geometri bulunca başarılı dönüyor. Planlanan çıkış adı ve kapalı kalması gereken ekranlar sonuçla karşılaştırılmıyor.
- **Olası etki / regresyon** Harici ekrana geçiş gerçekleşmemiş olsa bile betik `_APPLIED_MULTI=1` diyebilir. Farklı çıkışın etkin kaldığı benzetimde bu karar gözlendi. Gerçek X sunucusunun aynı yanıtı verdiği iddia edilmiyor.
- **Önerilen çözüm yönü** En az bir görünür ekran koşulunu koru. İstenen ve gerçekleşen çıkışları ayrıca karşılaştır. Görüntü kullanılabilir fakat düzen farklıysa kısmi sonucu kaydet ve çalışan ekranı kapatma.
- **Test** SYS-30–31

### [ORTA] P47-08 · CEF bağlam işleyicisinin ömrü geçici sayaç farkından çıkarılıyor

- **Konum** [PuntaCEFBridge.m:365–400](PuntaWeb/PuntaCEFBridge.m#L365), [1702–1715](PuntaWeb/PuntaCEFBridge.m#L1702), [1721–1735](PuntaWeb/PuntaCEFBridge.m#L1721)
- **Sorun** Temel ve sekmeye özel işleyicide, oluşturma çağrısı sırasında gözlenen ekleme ve bırakma farkı negatif değilse iki kez yerel bırakma yapılıyor. Net sıfır, hem hiç devir yapılmadığını hem CEF’in bir referans alıp devredilen diğerini bıraktığını gösterebilir. İki sayacın ayrı okunması da tek bir tutarlı an sağlamıyor.
- **Olası etki / regresyon** İkinci sıranın kullanılan CEF sürümünde gerçekleşmesi halinde işleyici erken serbest kalabilir. Bu bir sahiplik riski. Gerçek callback dizisi, çift bırakma veya çökme doğrulanmadı.
- **Önerilen çözüm yönü** Bağlam ile işleyicinin sahiplik kurallarını ayrı doğrula. Başarılı oluşturma, erken ret ve gecikmiş kapanışta adres bazında referans izini kaydet. Ölçüm olmadan bırakma sayısını değiştirme.
- **Test** WEB-26–27

### [DÜŞÜK] P47-09 · Ekran kurtarma işareti başlatılmamış değişkene bağlı

- **Konum** [vm/punta-session:484–492](vm/punta-session#L484), [594–602](vm/punta-session#L594)
- **Sorun** Kurtarma hatası işareti için `PUNTA_RT` okunuyor. Betikte bu isimle atama yok. Daha sonra farklı isimli `_PUNTA_RT` tanımlanıyor. Ayrıca normal yedek düzen doğrudan görüntü sağlarsa eski hata işaretini temizleyen dal atlanabiliyor.
- **Olası etki / regresyon** Dış ortam değişken sağlamadığında metin günlüğü oluşsa da durum dosyası oluşmaz. Bazı başarılı açılışlarda eski hata bilgisi kalabilir.
- **Önerilen çözüm yönü** Ekran işlemlerinden önce tek doğrulanmış çalışma dizini tanımla. Bütün çıkış yollarında işareti son doğrulanmış duruma göre güncelle.
- **Test** SYS-32

## 4. Gerçekleştirilen kontroller

| Kontrol | Sonuç |
|---|---|
| Yerel kaynak farkı | `git diff --check HEAD` geçti. İncelenen farkın özeti tekrar kontrol edildi. |
| Pencere yöneticisi | `gcc -fsyntax-only -Wall -Wextra -I/usr/include/cairo -idirafter iso/work/chroot/usr/include puntawm/{main,events,client,render}.c` dört dosyada uyarısız geçti. Bağlama yapılmadı. |
| Oturum betiği | `bash -n vm/punta-session` geçti. |
| Python ve kaynak kontrolleri | [tests/run_tests.py:1034–1242](tests/run_tests.py#L1034) ayrıştırıldı. 44, 45 ve 46. raporlara ait beşer kaynak metni koşulu ayrı değerlendirildi. 15/15 sağlandı. Tam test betiği çalıştırılmadı. |
| Yerel CEF uyumluluğu | [SDK başlığında](iso/cef-sdk/include/capi/cef_request_context_capi.h#L391) ve `nm -D iso/cef-sdk/Release/libcef.so` çıktısında `cef_request_context_cef_create_context_shared` bulundu. Sembol varlığı, referans ömrünü doğrulamıyor. |

### Ekran planlayıcısı için dört izole deney

Betikteki 321–333 ve 348–434. satırlar bellekte ayrı Bash sürecine verildi. Kayıtlı düzen standart girdiden okundu. Gerçek XRandR yerine yalnız komutları gösteren ve önceden belirlenen sorgu yanıtlarını veren bir işlev kullanıldı. Her deneyde kayıtlı eDP-1 kapalı, HDMI-1 ise 1920×1080 ve 60 Hz idi.

| Deney | Bağlı çıkışlar ve benzetilen sorgu | Gözlenen karar | Değerlendirme |
|---|---|---|---|
| A | Yalnız eDP-1 bağlı ve etkin | eDP-1 otomatik ve birincil seçildi, sonuç 1 | SYS-21 planlama kısmı geçti. |
| B | Yalnız eDP-1 bağlı, etkin geometri yok | İki denemeden sonra sonuç 0 | SYS-22 için yanlış başarı önlendi. Sonraki kurtarma komutları çalıştırılmadı. |
| C | İki çıkış bağlı, yalnız HDMI-1 etkin | eDP-1 kapalı ve HDMI-1 etkin planlandı, sonuç 1 | Beklenen çıkış eşleşti. |
| D | İki çıkış bağlı, yalnız eDP-1 etkin | Aynı plan için sonuç 1 | İstenen düzen eşleşmedi. P47-07 yeniden üretildi. |

Sonuç 1, betikteki `_APPLIED_MULTI` değeridir. Dördüncü deneydeki hata oturum betiğinin kararına aittir. Fiziksel monitörler üzerinde işlem yapılmadı.

## 5. Ek kabul testleri

[43](Punta-Inceleme-43.md), [44](Punta-Inceleme-44.md), [45](Punta-Inceleme-45.md) ve [46](Punta-Inceleme-46.md) numaralı raporlardaki 119 senaryoya aşağıdaki 15 test ekleniyor. Toplam **134 davranış senaryosu** bulunuyor. Tablodaki son sütun kabul ölçütüdür. SYS-30’un karar hatası betik benzetiminde görüldü. Tam grafik kabul testleri çalıştırılmadı.

| Kimlik | Senaryo | Kabul ölçütü |
|---|---|---|
| PLAYER-01 | İki çalışma dizini de kullanılamazken medya aç ve Player’ı kapat. | NULL erişimi yok, hata görünür, geçersiz soketle mpv başlamaz. |
| PLAYER-02 | Soket yolunu bayt sınırında ve bir bayt üzerinde dene. | Geçerli yol iki uçta aynıdır, uzun yol kesilmeden reddedilir. |
| MENU-16 | Ayrılmış oturumda kilit işareti yazma hatası benzet. | Kilit penceresi ve WM durumu tutarlı, hata kullanıcıya bildirilir. |
| MENU-17 | Otomatik kilit sırasında çalışma dizini erişimini kaybet ve geri getir. | Kimlik doğrulamasına kadar kısayol engeli korunur. |
| WEB-24 | Test adresinde benzersiz sahte sorgu değeriyle iki oluşturma hatasını tetikle. | Özel adres ve sorgu değeri günlüklerde bulunmaz. |
| WEB-25 | Özel bağlam hatasından sonra yeniden boyutlandır, sekme değiştir ve bir kez yenile. | Hata görünür kalır. Yalnız açık deneme isteği yeni oluşturma başlatır. |
| DND-26 | Bırakmadan hemen sonra imleci komşu pencereye taşı. | İlk bırakma konumundaki hedef tek alıcıdır. |
| DND-27 | Aynı hareketi Dock sınırı ve birden fazla monitörde dene. | Dock ve pencere seçimi aynı olay koordinatını kullanır. |
| SYS-28 | A kuyruktayken B yalnız bildirimle gelsin ve B bildirimi önce işlensin. | İki dosya birer kez açılır veya B’nin hatası bildirilir. |
| SYS-29 | Alıcı başlatılırken yalnız bildirim gönderilebilsin. | Onaysız teslim başarı kabul edilmez. |
| SYS-30 | HDMI-1 istenirken sorguda yalnız eDP-1 etkin görünsün. | Görüntü korunur, tam düzen başarısı bildirilmez. |
| SYS-31 | Doğru ekran etkinleşsin fakat hızsız ikinci deneme farklı hız seçsin. | Gerçekleşen hız ve kısmi sonuç kaydedilir. |
| WEB-26 | Temel ve paylaşılan bağlam işleyicilerinde başarı ve erken ret referanslarını ölç. | Her işleyici son kullanımından sonra bir kez serbest kalır. |
| WEB-27 | Birden fazla özel sekmeyi gecikmiş callback sırasında kapat. | Geçersiz erişim yok, kapanıştan sonra işleyici sayaçları başlangıç değerine döner. |
| SYS-32 | Dışarıdan çalışma dizini değişkeni vermeden kurtarma hatasını ve sonraki başarılı açılışı benzet. | Hata işareti doğru yerde oluşur ve başarıdan sonra temizlenir. |

## 6. Düzeltme yapacak AI için sıra ve kurallar

Önceki raporların çalışma kuralları geçerlidir. Bu belge sonraki düzenleme, kurulum veya dağıtım çalışması için kendiliğinden izin vermez.

1. Yerel farkı koru. Yalnız HEAD üzerinden değişiklik hazırlama. Çağıran modülleri de incele.
2. **P0** Önce P47-01 ve P47-02 için geçici profilde hata benzetimi yap. Gerçek kullanıcı kilidini, medya oturumunu ve dosyalarını etkileme.
3. **P1** Özel sekme günlüklerini temiz tut. CEF sahipliğini ölçmeden referans bırakma sayısını değiştirme. Ardından dosya teslimi ve ekran düzenini doğrula.
4. **P2** Kurtarma işaretini her başarı ve hata yolunda denetle. Kaynakta bir ismin geçmesini davranış kanıtı sayma.
5. Her düzeltmeyi aynı koşullarda önce ve sonra çalıştır. Sonuçları geçti, kaldı, engellendi ve çalıştırılmadı olarak ayır. Testleri gevşetme, özellikleri kapatarak hatayı gizleme.
6. GNUstep hedefleri, bağlama, bellek denetleyicileri, grafik oturum, fiziksel GPU, YouTube tam ekran, QEMU ve ISO bu incelemede doğrulanmadı. Yetki verilen sonraki çalışmada ilgili sonuçları ayrı kaydet. Açık izin olmadan commit, push veya ISO üretimi yapma.

Yalnızca bu rapor dosyası oluşturuldu. Proje kaynakları, test betikleri ve ISO değiştirilmedi.
