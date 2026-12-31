# Punta OS · 46. teknik denetim raporu

**İncelenen kaynak** `92fd7de3717660acdff9cc1c980142ae6d54554c` üzerine çalışma ağacındaki 20 değiştirilmiş dosya. Git HEAD, [45. inceleme](Punta-Inceleme-45.md) ile aynı. Bulguları yeniden üretirken yalnız commit kimliğini kullanmak yerel düzeltmeleri dışarıda bırakır.

**Yerel farkın kimliği** `git diff --binary HEAD | sha256sum` çıktısı `624e4be563af218909c118af1698f55191309d2fdf0ec06a36f7381e44af6f99`. Bu değer izlenmeyen raporları kapsamaz.

## 1. Karar

**3 kritik, 6 orta, 1 düşük öncelikli bulgu.** İlk doğrulanması gereken senaryolar harici monitör çıkarıldığında oturum açılışı, özel sekme bağlamının oluşturulamaması ve üstteki pencerenin süreç kimliği okunamadığında dosya teslimidir.

Önceki iki kritik bulgu için önemli ilerleme var. Finder artık bekleyen veya kısmi teslimden sonra ikinci hedefe geçmiyor. WM iki kilit yayın kanalı da başarısız olduğunda görünür uyarı üretiyor. Aşağıda bu işlemlerin farklı aşamalarında kalan riskler ayrılmıştır.

Bu denetim kaynak kodu ve yazma gerektirmeyen kontrollerle sınırlıdır. Önem dereceleri olası etkiyi ifade eder. Siyah ekran, yanlış dosya teslimi, özel oturum verisinin normal profilde işlenmesi veya bellek hatası çalışma zamanında gözlenmedi. YouTube tam ekran durmasının güncel durumu doğrulanmadı.

## 2. Önceki 10 bulgunun durumu

| Önceki ID | Kaynakta doğrulanan değişiklik | Kalan kontrol |
|---|---|---|
| P45-01 | [Finder](PuntaFinder/main.m#L2045) yalnız hedef yoksa başka hedef arıyor. Geç onaylar izleniyor. | Önceki geri dönüş yolu giderilmiş. Hedef seçiminde P46-03, Dock sonucunda P46-05 |
| P45-02 | [WM](puntawm/events.c#L108) dizin ve yayın hatalarını izliyor. İki kanal da başarısızsa uyarı var. | Alternatif dizin P46-04, uyarı ömrü P46-10 |
| P45-03 | [Başlangıç geometrisi, büyütme ve geri yükleme değerleri](puntawm/events.c#L428) ayrı saklanıyor. | Kaynakta giderilmiş. WM-21–22 bekliyor. |
| P45-04 | Etkin ve kapalı çıkışlar ayrılmış. Kurtarma etkin geometri arıyor. | Oturum açılışı P46-01, ekran yerleşimi P46-08 |
| P45-05 | [CEF kapanışı](PuntaWeb/PuntaCEFBridge.m#L735) sonuç ve tanı döndürüyor. [Ana uygulama](PuntaWeb/main.m#L2613) hata halinde 2 koduyla çıkıyor. | Sessiz başarı giderilmiş. Zorunlu çıkışta profil temizliği garanti edilmiyor. WEB-18 bekliyor. |
| P45-06 | [Kapanış geçişi](PuntaWeb/PuntaCEFBridge.m#L702) ve [popup kaydı](PuntaWeb/PuntaCEFBridge.m#L969) aynı kilitle korunuyor. | Önceki yarış kaynakta giderilmiş. WEB-19 bekliyor. |
| P45-07 | İstemci ekleme ve bırakma sayıları ayrılmış. Özel bağlam için ayrı kontrol eklenmiş. | P46-02 ve P46-09 |
| P45-08 | [Finder](PuntaKit/PuntaFileOps.h#L2618) ve [Dock](PuntaDock/main.m#L863) ortak teslim işlevinde birleşiyor. İstek kimliği, PID ve toplam doğrulanıyor. | Geç onayın kaynak tarafa yansıması P46-05 |
| P45-09 | Kilit hatası ayrı dönüyor. Notes toplu istek sırasında birincil rolü devralabiliyor. | Önceki teslim hatası P46-06 |
| P45-10 | Temizlenen kayıtlar bellekte kalmıyor. Silinemeyen kayıtlar kalıcı listede tutuluyor. | Geçici okuma hatası P46-07 |

## 3. Teknik bulgular

### [KRİTİK] P46-01 · Monitör çıkarılınca oturum betiği kalan bütün çıkışları kapatmayı isteyebilir

- **Konum** [PuntaDisplayPane.m:1056–1067](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L1056), [vm/punta-session:335–400](vm/punta-session#L335)
- **Sorun** Dizüstünün dahili ekranı kapalı, harici ekranı etkin kaydedilmiş olsun. Harici ekran çıkarıldığında betik onun kaydını atlıyor. Dahili ekran için `--off` ekliyor ve onu işlenmiş sayıyor. Dizinin boş olmamasını yeterli görüyor. Bu durumda tek istek `--output eDP-1 --off` olabilir. Başarılı çıkış kodu alınırsa etkin geometri yeniden sorgulanmıyor.
- **Olası etki / regresyon** X sunucusu isteği kabul ederse kullanıcı oturumu görünür ekran olmadan başlayabilir. Sunucunun bu isteği kabul edip etmeyeceği donanıma bağlıdır.
- **Önerilen çözüm yönü** Bağlı çıkışlar için planlanan etkin ekran sayısını hesapla. Sıfırsa uygun bağlı çıkışı otomatik etkinleştir. Uygulamadan sonra en az bir geçerli geometri görmeden başarılı sayma.
- **Test** SYS-21–22

### [KRİTİK] P46-02 · Özel sekme bağlamı oluşturulamazsa normal CEF bağlamı kullanılabilir

- **Konum** [PuntaCEFBridge.m:1691–1718](PuntaWeb/PuntaCEFBridge.m#L1691), [yerel CEF API başlığı:1071–1081](iso/cef-sdk/include/capi/cef_browser_capi.h#L1071)
- **Sorun** Özel sekmede `cef_request_context_create_context` NULL dönerse tarayıcı oluşturma çağrısı yine çalışıyor. Yerel SDK başlığı, NULL bağlam verildiğinde genel bağlamın kullanılacağını açıkça belirtiyor.
- **Olası etki / regresyon** Oluşturma başarılı olursa özel görünen sekme normal profilin oturum ve çerez bağlamını kullanabilir. Bu hata yolunun gerçekleşme sıklığı ölçülmedi.
- **Önerilen çözüm yönü** Özel bağlam yoksa tarayıcı oluşturmayı durdur. Geçici istemciyi güvenle bırak, bekleyen adresi koru ve kullanıcıya yeniden deneme olanağı ver. Normal profile otomatik geçiş yapma.
- **Test** WEB-21–22

### [KRİTİK] P46-03 · Süreç kimliği okunamayan üst pencerenin arkasına dosya bırakılabilir

- **Konum** [PuntaFileOps.h:1926–2004](PuntaKit/PuntaFileOps.h#L1926), [2640–2651](PuntaKit/PuntaFileOps.h#L2640), [PuntaFinder/main.m:2053–2073](PuntaFinder/main.m#L2053)
- **Sorun** Üstteki görünür pencere işaretçinin altında olsa bile pencere ve alt pencerelerinde PID bulunamazsa `wpid > 0` bloğuna girilmiyor. Döngü alttaki pencereye geçiyor. PID’si bulunan fakat kayıtlı olmayan pencere için eklenen ret kararı bu yolu kapsamıyor.
- **Olası etki / regresyon** Dosya arka plandaki uygulamaya gönderilebilir veya alttaki Finder klasöründe aktarım başlayabilir. Önceki geç onay düzeltmesi hedef seçildikten sonra devreye giriyor.
- **Önerilen çözüm yönü** Bilinen sürükleme görseli, masaüstü ve özel katmanlar ayrıldıktan sonra karşılaşılan ilk gerçek pencereyi sınır kabul et. Kimlik çözülemiyorsa hedefi reddet. Daha alttaki pencereye geçme.
- **Test** DND-22–23

### [ORTA] P46-04 · Alternatif çalışma dizini doğrulaması modüller arasında farklı

- **Konum** [puntawm/puntawm.h:155–168](puntawm/puntawm.h#L155), [PuntaSecurity.h:58–66](PuntaKit/PuntaSecurity.h#L58), [PuntaScreen.h:39–43](PuntaKit/PuntaScreen.h#L39)
- **Sorun** WM alternatif dizini doğrulayamazsa hata dönüyor. GNUstep yordamı son kontrol başarısız olsa da aynı yolu döndürüyor. Ekran yordamı bu yolu doğrulamadan oluşturuyor. WM ve GNUstep izin değişikliğini dizin türünü doğrulamadan önce deniyor.
- **Olası etki / regresyon** Geçersiz dizinde servisler farklı davranabilir. İzin değişikliği istenmeyen hedefe uygulanabilir. Menü, kilit ve ekran dosyalarının erişilebilirliği tutarsızlaşabilir.
- **Önerilen çözüm yönü** Üç yordamda aynı doğrulama ve hata sözleşmesini uygula. Sahipliği ve dizin türü doğrulanmış açık dizin tanıtıcısı üzerinden izinleri ayarla. Geçersiz yolu çağırana kullanılabilir gibi verme.
- **Test** MENU-13–14

### [ORTA] P46-05 · Dock bekleyen teslimi kaynak uygulamaya başarısız bildiriyor

- **Konum** [PuntaDock/main.m:863–864](PuntaDock/main.m#L863), [PuntaFileOps.h:2403–2429](PuntaKit/PuntaFileOps.h#L2403), [2550–2558](PuntaKit/PuntaFileOps.h#L2550)
- **Sorun** Çalışan hedefte 400 ms, yeni açılan hedefte 800 ms sonunda istek 15 saniyelik izlemeye alınabiliyor. Dock yalnız `PuntaDropCompleted` için YES döndürüyor. Bekleyen iş devam ederken kaynak ret görüyor.
- **Olası etki / regresyon** Kaynak bırakmayı iptal edilmiş gösterebilir. Sonradan dosya açılırsa kullanıcı işlemi tekrarlayıp aynı dosyayı iki kez gönderebilir.
- **Önerilen çözüm yönü** Dock’un sorumluluğunu aldığı istek ile uygulamanın nihai açma sonucunu ayır. Bekleyen işlemde kullanıcıya durum göster ve sonucu tek kez bildir. Taşımada tamamlanmadan kaynak silinmesine izin verme.
- **Test** DND-24–25

### [ORTA] P46-06 · Notes birincil rolü devralırken önceki başarısız dosyayı atlıyor

- **Konum** [PuntaSDK.h:434–461](PuntaKit/PuntaSDK.h#L434), [PuntaNotes/main.m:1164–1178](PuntaNotes/main.m#L1164)
- **Sorun** Bir dosyanın teslimi tamamen başarısızsa toplu sonuç hata oluyor. Sonraki öğede kilit edinilirse işlev yalnız kalan diziyi döndürüyor ve önceki hata durumunu birincil rol sonucuyla değiştiriyor.
- **Olası etki / regresyon** İlk dosya açılmadan ve hata kullanıcıya iletilmeden kalan dosyalar açılabilir. Bu durum dosya içeriğinin silindiği anlamına gelmez.
- **Önerilen çözüm yönü** Kesin başarısız öğeleri ayrı izle. Rol devrinde bunları teslim edilmemiş kalanlarla birlikte işle veya açıkça bildir. Onaylanmış öğeleri yeniden gönderme.
- **Test** SYS-23

### [ORTA] P46-07 · Geçici kuyruk okuma hatası tekrarı önleyen kayıtları silebilir

- **Konum** [PuntaSDK.h:195–226](PuntaKit/PuntaSDK.h#L195), [287–303](PuntaKit/PuntaSDK.h#L287), [161–167](PuntaKit/PuntaSDK.h#L161)
- **Sorun** Dizin listelemesi başarısız olduğunda mevcut anahtarlar kümesi boş kalıyor. Tek dosyanın `lstat` hatası da o kaydı küme dışında bırakıyor. Temizleme adımı okunamayanları kaybolmuş sayarak kalıcı listeden çıkarıyor.
- **Olası etki / regresyon** Daha önce işlenmiş fakat silinememiş istek, erişim geri geldiğinde yeniden açılabilir.
- **Önerilen çözüm yönü** Başarısız taramada temizlemeyi atla. Tekil kayıtları yalnız yokluğu kesinleştiğinde çıkar. Okunamayan anahtarları sonraki başarılı taramaya kadar sakla.
- **Test** SYS-24–25

### [ORTA] P46-08 · Kapalı ekran genişletme sırasında yer kaplıyor

- **Konum** [PuntaDisplayPane.m:972–982](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L972), [1145–1189](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L1145)
- **Sorun** Yatay yerleşim her bağlı ekranın genişliğini topluyor. Genişliği bilinmeyen çıkışa 1024 piksel ayırıyor. Uygulama aşamasında kapalı çıkışa `--off` veriliyor. Yansıtma ve birincil ekran seçimi de kapalı çıkışın etkinlik durumunu değiştirmiyor.
- **Olası etki / regresyon** İki etkin çıkış arasındaki kapalı ekran boşluk bırakabilir. Kapalı çıkışı birincil seçme isteği sonuçsuz kalabilir.
- **Önerilen çözüm yönü** Yerleşim hesabında yalnız etkin çıkışları kullan. Kapalı çıkış için açık etkinleştirme kararı al veya kullanılamayan işlemi devre dışı bırak. İstenen sonuçla gerçek geometriyi karşılaştır.
- **Test** SYS-26–27

### [ORTA] P46-09 · Paylaşılan CEF bağlamı için referans devri varsayılıyor

- **Konum** [PuntaCEFBridge.m:1669–1683](PuntaWeb/PuntaCEFBridge.m#L1669), [1703–1737](PuntaWeb/PuntaCEFBridge.m#L1703)
- **Sorun** Paylaşılan özel bağlamda oluşturma reddedilirse `reqCtxConsumed` kararı iki yapının boyutlarının sıfırdan büyük olmasına bağlanmış. İkisi de önceden `sizeof` ile doldurulduğundan bu dal fiilen her zaman devri kabul ediyor. Kod yorumunda CEF 150 ölçümüne atıf var. Bu incelemede ölçüm tekrarlanmadı.
- **Olası etki / regresyon** SDK bu koşullarda bağlamı devralmadan dönebiliyorsa fazladan referans kalabilir. **Sızıntı doğrulanmadı.** Bu bulgu doğrulama gerektiren bir sahiplik varsayımıdır.
- **Önerilen çözüm yönü** Kullanılan SDK sürümünde en az iki özel sekmeyle erken ve geç reddi ayrı ölç. Ölçüm desteklemeden ek bırakma çağrısı yapma. Sözleşme doğrulanırsa bunu regresyon testiyle koru.
- **Test** WEB-23 ve WEB-20

### [DÜŞÜK] P46-10 · Kilit hatası uyarısının süresi X olayına bağlı

- **Konum** [puntawm/events.c:10–17](puntawm/events.c#L10), [69–70](puntawm/events.c#L69), [704](puntawm/events.c#L704), [puntawm/main.c:220–237](puntawm/main.c#L220)
- **Sorun** Dört saniyelik uyarının süresi yalnız olay işleyicisi çağrıldığında kontrol ediliyor. Ana döngüdeki bekleme zaman aşımı tek başına bu denetimi tetiklemiyor.
- **Olası etki / regresyon** Olay gelmeyen oturumda uyarı ekranda kalabilir. Dört saniye dolmadan başarılı bir tekrar yapılırsa önceki hata görünmeye devam edebilir.
- **Önerilen çözüm yönü** Süre kontrolünü ana döngünün zaman aşımında da çalıştır. Gerçek kilit durumu doğrulandığında eski uyarıyı kaldır.
- **Test** MENU-15

## 4. Gerçekleştirilen kontroller

| Kontrol | Sonuç ve sınır |
|---|---|
| Git çalışma ağacı | İzlenen 20 dosyanın yerel farkı incelendi. Başlangıç ve son karşılaştırmada fark özeti aynıydı. `git diff --check HEAD` geçti. |
| WM C sözdizimi | `gcc -fsyntax-only -Wall -Wextra -I/usr/include/cairo -idirafter iso/work/chroot/usr/include puntawm/{main,events,client,render}.c` geçti. Dört dosyada hata ve uyarı yok. Mevcut ISO çalışma ağacındaki XRandR başlıkları kullanıldı. Bağlama yapılmadı. |
| Oturum betiği | `bash -n vm/punta-session` geçti. Gerçek XRandR komutu yürütülmedi. |
| Python ve kaynak denetimleri | [tests/run_tests.py:1034–1178](tests/run_tests.py#L1034) ayrıştırıldı. 44. ve 45. raporlar için eklenen beşer metin koşulu ayrı değerlendirildi. 10/10 koşul sağlandı. Tam test betiği çalıştırılmadı. |
| SDK sözleşmesi | Yerel CEF başlığındaki NULL bağlam davranışı kontrol edildi. İkili kitaplık ve özel profil çalışma zamanı sınanmadı. |
| Kapsam dışı kalan doğrulamalar | GNUstep derlemesi, bellek denetleyicileri, grafik oturum, QEMU, ISO ve fiziksel GPU testleri çalıştırılmadı. |

Metin koşulları işlev adları veya ifadelerin kaynağa eklendiğini gösterebilir. Örneğin `--off` desteği kontrolü, tüm çıkışların aynı anda kapanmayacağını kanıtlamaz. Bu değişikliklerde doğrudan çekirdek IRQ işleyicisi veya özel bağlayıcı betiği incelenmedi.

## 5. Ek kabul testleri

[43. rapor](Punta-Inceleme-43.md), [44. rapor](Punta-Inceleme-44.md) ve [45. rapor](Punta-Inceleme-45.md) toplam 102 davranış testi içeriyor. Aşağıdaki 17 senaryoyla toplam **119 test** planlanmıştır. Bu incelemede davranış testleri çalıştırılmadı. Son sütun beklenen sonucu gösterir.

| Test | Senaryo | Kabul ölçütü |
|---|---|---|
| SYS-21 | Dahili ekran kapalı ve harici ekran etkin kaydedilsin. Harici ekran olmadan oturum aç. | Dahili ekran etkinleşir, giriş sonrası masaüstü görünür. |
| SYS-22 | XRandR başarı kodu dönsün fakat sorguda etkin geometri bulunmasın. | Oturum kullanılabilir ekranı doğrular veya açık kurtarma hatası bildirir. |
| WEB-21 | Özel sekmede bağlam oluşturmanın NULL dönmesini benzet. | Genel bağlamda tarayıcı oluşturulmaz, kullanıcı hata görür. |
| WEB-22 | Aynı sekmeyi geçerli özel bağlamla yeniden dene. | Tek tarayıcı oluşur, test profilinin normal oturum çerezleri görünmez. |
| DND-22 | PID’si okunamayan görünür pencerenin arkasında dosya kabul eden uygulama kullan. | Arka uygulama dosya almaz. |
| DND-23 | Aynı senaryoyu arkada Finder klasörüyle tekrarla. | Dosya ve klasör içerikleri değişmez. |
| MENU-13 | Ayrılmış profilde XDG ve alternatif dizin için geçersiz dizin durumu benzet. | WM, ekran ve menü aynı hata kararını verir. |
| MENU-14 | Alternatif dizin türü uyumsuz olduğunda izin değişikliklerini izle. | İlgisiz nesnenin izinleri değişmez, başarısız kilit görünürdür. |
| DND-24 | Dock’a bırakılan dosyaya çalışan uygulama 600 ms sonra onay versin. | Kaynakta çelişkili ret ve başarı oluşmaz. Teslim bir kez tamamlanır. |
| DND-25 | Yeni uygulama iki saniyede başlasın. Başarı ve ret sonuçlarını ayrı dene. | Bekleyen istek her iki durumda tek nihai sonuç üretir. |
| SYS-23 | İlk Notes tesliminde yazma ve bildirim başarısız olsun. İkinci öğeden önce birincil süreç kapansın. | İlk öğe yerelde açılır veya açıkça hata bildirilir. |
| SYS-24 | Silinemeyen işlenmiş istek varken bir kez dizin listeleme hatası benzet. | Erişim geri geldiğinde istek yinelenmez. |
| SYS-25 | Aynı testi yalnız tek kaydın dosya bilgisi sorgusu başarısız olacak şekilde tekrarla. | Okunamayan anahtar korunur, diğer istekler işlenir. |
| SYS-26 | Üç bağlı ekranın ortadaki çıkışını kapat ve yatay genişlet. | Etkin iki ekran arasında hayali boşluk oluşmaz. |
| SYS-27 | Kapalı ekranı birincil seç ve yansıtmayı ayrı dene. | Ekran açıkça etkinleştirilir veya işlem anlaşılır biçimde engellenir. |
| WEB-23 | Aynı özel bağlamı paylaşan sekmelerde oluşturmayı farklı aşamalarda reddet. | Her nesnenin referans dengesi ölçülür ve son kapanış tamamlanır. |
| MENU-15 | Kilit yayın hatasından sonra X olayı üretmeden bekle. Ayrıca hızlı başarılı tekrarı dene. | Uyarı süresinde kapanır ve eski hata tekrar başarısını örtmez. |

## 6. Düzeltme yapacak AI için kurallar

Önceki raporlardaki kurallar korunur. Aşağıdaki sıra yazma ve test yetkisi verilen sonraki çalışma içindir.

1. **Yerel değişiklikleri koru.** Yalnız HEAD üzerinden düzeltme hazırlama. Güncel farkı ve satır konumlarını tekrar karşılaştır.
2. **P0 · P46-01–03.** Çıkışları kapatma, özel sekme açma ve dosya gönderme öncesinde etkin ekran, doğru bağlam ve tek hedef koşullarını doğrula.
3. **P1 · P46-04–09.** İzin ve dosya işlemlerini geçici profilde sına. Gecikmiş sonuç, reddedilmiş istek ve bilinmeyen durumu ayrı işle. Referans sahipliğini ölçmeden değiştirme.
4. **P2 · P46-10.** Uyarı ömrünü kullanıcı girdisinden bağımsız doğrula.
5. **Regresyon.** Gerçek kullanıcı verilerinde hata benzetme. Her değişiklik için önce ve sonra aynı senaryoyu çalıştır. Testi geçirmek amacıyla özellik kapatma veya beklenen sonucu gevşetme.
6. **Teslim.** Geçti, kaldı, engellendi ve çalıştırılmadı durumlarını test kimliğiyle ayrı kaydet. Özellikle WEB-10–12 ve WEB-17 için fiziksel GPU ve video bulgularını ayrıca sun. Açık izin olmadan commit, push veya ISO üretimi yapma.

Bu denetimde yalnızca 46. rapor oluşturuldu. Proje kaynakları, test betikleri ve ISO değiştirilmedi.
