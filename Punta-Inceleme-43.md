# Punta OS · 43. inceleme · Düzeltme raporu, AI kuralları ve kabul testleri

**Kaynak sürümü** `b8abe2e4a9fd5357da66b2f2b74b51ce04bc0acd` · [Önceki inceleme](Punta-Inceleme-42.md)

**Durum** Statik incelemede 4 kritik, 9 orta ve 3 düşük öncelikli bulgu belirlendi. Aşağıdaki 60 test planlandı. Bu incelemede derleme, ISO açılışı, grafik oturum veya donanım testi yapılmadı. 42. rapordaki ISO sonuçları bu sürümü doğrulamaz.

İlk hedef, pencere taşırken masaüstünün yanıt vermeye devam etmesi ve ekran kilidi isteğinin kaybolmamasıdır. Aynı aşamada X11 özellikleri okunurken bellek sınırları korunmalıdır. Ardından menü hedefi, CEF yaşam döngüsü, dosya teslimi ve ekran ayarları birlikte sınanmalıdır.

**Kapsam ve kanıt sınırı** GNUstep uygulamaları, X11 pencere yöneticisi, CEF 150, oturum servisleri ve derleme bağlantıları incelendi. Satırlar yukarıdaki sürüme aittir. Kodda görülen işlemler ile olası çalışma zamanı sonuçları ayrı yazıldı. Çekirdek IRQ işleyicisi veya özel bağlayıcı betiği kaynaklı bir arıza saptanmadı. POSIX sinyalleri kullanıcı alanında ele alındı. YouTube tam ekran durmasının nedeni bu incelemeyle kesinleşmedi. Önceki WPE ayarları güncel CEF için çözüm kabul edilmemelidir.

## 1. Teknik bulgular

### [KRİTİK] F01 · Fare yakalama başarısızken bekleme

- **Konum** [puntawm/events.c](puntawm/events.c#L221) 221–246, 353–394
- **Sorun** Klasik taşıma ve boyutlandırma yolları `XGrabPointer` sonucunu kontrol etmeden `XMaskEvent` ile bekliyor. Düğmenin hâlâ basılı olduğu doğrulanmıyor.
- **Olası etki / regresyon** Başka istemci fareyi yakaladıysa veya bırakma olayı önceden işlendi ise beklenen olay hiç gelmeyebilir. WM yanıt vermeyebilir.
- **Önerilen çözüm yönü** Yalnızca başarılı yakalama ve geçerli düğme durumunda işlemi başlat. Başarısızlıkta normal olay akışına dön. Yalnızca edinilmiş yakalamayı bırak.
- **Test** WM-01–03, WM-12

### [KRİTİK] F02 · Sürükleme sırasında pencere yaşam döngüsü

- **Konum** [puntawm/events.c](puntawm/events.c#L353) 221–246, 353–394, 694–738
- **Sorun** Klasik iç döngüler diğer olayları erteliyor. Uygulamanın kendi çerçevesini çizdiği CSD yolu ise diğer olayları iç içe `handle_event` çağrılarıyla işliyor. Bazı XID kontrolleri mevcut.
- **Olası etki / regresyon** Pencere kapanması, gizlenmesi, yeni pencere isteği veya ekran değişikliği sürüklemeyle çakışabilir. Gecikme ve geçersiz hedef riski var. Serbest bırakılmış belleğe erişim doğrulanmadı.
- **Önerilen çözüm yönü** Taşıma ve boyutlandırmayı ana döngüde tek işlem durumu ile izle. Hedefi XID üzerinden yeniden bul. Bırakma, iptal ve hedef kaybında tek temizleme yolunu çalıştır.
- **Test** WM-04–09, WM-12, SYS-04

### [KRİTİK] F03 · X11 özelliklerinde veri biçimi doğrulanmıyor

- **Konum** [puntawm/client.c](puntawm/client.c#L316) 316–323, 370–376
- **Sorun** `_GNUSTEP_WM_ATTR` ve `_MOTIF_WM_HINTS` okumalarında `AnyPropertyType` ile alınan veri, biçimin 32 olduğu doğrulanmadan `unsigned long *` olarak okunuyor. Öğe sayısı farklı biçimlerde aynı bellek uzunluğunu garanti etmez.
- **Olası etki / regresyon** Uyumsuz özellik yanlış pencere çerçevesine veya sınır dışı okumaya yol açabilir. Çökme gözlenmedi.
- **Önerilen çözüm yönü** Xlib sonucunu, veri adresini, desteklenen türü, biçimi ve erişilen son alan için gereken öğe sayısını denetle. Geçersiz veride varsayılanları koru ve Xlib belleğini bir kez serbest bırak.
- **Test** WM-10–11

### [KRİTİK] F04 · Ekran kilidi ve diğer kısayollar birbirini silebilir

- **Konum** [puntawm/events.c](puntawm/events.c#L809) 809–841 ve [PuntaMenuServer/main.m](PuntaMenuServer/main.m#L4155) 3814, 4155–4190
- **Sorun** Üretici tek bir `shortcut` dosyasını her olayda yazma kipinde açıyor. Tüketici 250 ms aralıkla okuyup siliyor. İkinci yazma ilkini ezebilir. Okuma ile silme arasındaki yeni istek de kaybolabilir.
- **Olası etki / regresyon** Ctrl+Alt+L ardından ses tuşuna basıldığında oturum açık kalabilir. Seri ses ve ekran görüntüsü komutları eksilebilir.
- **Önerilen çözüm yönü** Üretici ve tüketiciyi birlikte güncelle. Kullanıcıya özel, sıralı ve atomik teslim sağlayan bir kuyruk kullan. Dolu kuyruk veya alıcı yokluğu halinde kilit isteğini sessizce düşürme.
- **Test** MENU-01–05

### [ORTA] F05 · Menü ve komut alıcısı farklı anda değişiyor

- **Konum** [PuntaMenuServer/main.m](PuntaMenuServer/main.m#L3661) 2370–2377, 3530–3535, 3661–3715
- **Sorun** `activeClient` hemen atanıyor. Menü ağacı ve başlık yaklaşık 30 ms sonra güncelleniyor.
- **Olası etki / regresyon** Eski menüde seçilen işlem yeni sürece gidebilir. Aynı adlı süreçlerde başlık karşılaştırması yeterli olmaz.
- **Önerilen çözüm yönü** Bekleyen hedefi ayrı tut. İstemci kimliğini, menüyü ve başlığı birlikte yayımla. Eski zamanlayıcıları geçersiz kıl ve kapanan hedefe komut gönderme.
- **Test** MENU-06–10

### [ORTA] F06 · CEF tarayıcı oluşturma ve geç gelen callback

- **Konum** [PuntaWeb/PuntaCEFBridge.m](PuntaWeb/PuntaCEFBridge.m#L1340) 911–927, 1340–1408, 1582–1640
- **Sorun** Asenkron oluşturma çağrısının dönüşü işlenmiyor. Önceden atanan `cefClient` yeniden denemeyi engelleyebilir. Görünüm kapandıktan sonra gelen tarayıcı için açık bir kapatma akışı görünmüyor.
- **Olası etki / regresyon** Boş sekme, geçersiz üst pencere veya kapanmayan tarayıcı riski var. Referans bırakılması tek başına tarayıcının kapandığını kanıtlamaz.
- **Önerilen çözüm yönü** Başlatma reddedilirse geçici durumu geri al. Bekleyen oluşturmayı kapanışa dahil et. Geç gelen tarayıcıyı CEF’in uygun iş parçacığında kapat ve kapanış bildirimine kadar gerekli nesneleri tut.
- **Test** WEB-01–04

### [ORTA] F07 · CEF kapanışında ana iş parçacığı bekliyor

- **Konum** [PuntaWeb/PuntaCEFBridge.m](PuntaWeb/PuntaCEFBridge.m#L562) 562–577
- **Sorun** Ana iş parçacığı yaklaşık iki saniyeye kadar `usleep` döngüsünde bekliyor. Süre sonunda canlı istemci kalmış olsa bile `cef_shutdown` çağrılabiliyor.
- **Olası etki / regresyon** Ana döngüye gönderilen işler gecikebilir. Yavaş kapanışta erken sonlandırma riski var. Gerçek callback sırası ölçülmeli.
- **Önerilen çözüm yönü** Yeni oluşturmayı durdur. Bekleyen ve canlı tarayıcıların kapanışını olaylarla izle. Son kapanıştan sonra SDK’nın gerektirdiği iş parçacığında bir kez sonlandır. Zaman aşımını tanı bilgisi olarak kaydet.
- **Test** WEB-05–08

### [ORTA] F08 · Bellek ayırma sonucu denetlenmiyor

- **Konum** [puntawm/client.c](puntawm/client.c#L417) 417 ve [PuntaWeb/PuntaCEFBridge.m](PuntaWeb/PuntaCEFBridge.m#L812) 812, 1195, 1922
- **Sorun** Bazı `calloc` sonuçları NULL kontrolü öncesinde kullanılıyor.
- **Olası etki / regresyon** Bellek ayırma başarısızlığında WM veya Web süreci çökebilir.
- **Önerilen çözüm yönü** Her ayırmayı kullanım öncesi denetle. Kısmen edinilen kaynakları geri bırak ve çağırana uygun hata sonucu döndür.
- **Test** WM-11, WEB-09

### [ORTA] F09 · Dock birden fazla sürece dosya gönderebilir

- **Konum** [PuntaDock/main.m](PuntaDock/main.m#L878) 878–884, [PuntaTheme/PuntaTheme.m](PuntaTheme/PuntaTheme.m#L1316) 1316–1325, 1394–1422 ve [PuntaKit/PuntaFileOps.h](PuntaKit/PuntaFileOps.h#L2070) 2070
- **Sorun** Dock süreç adıyla bildirim gönderiyor. Tema hem ad hem PID dinliyor. Finder yolunda PID hedeflemesi mevcut.
- **Olası etki / regresyon** Aynı adlı iki uygulama örneği aynı bırakmayı işleyebilir.
- **Önerilen çözüm yönü** Tek canlı alıcı seç, PID ve uygulama kimliğini doğrula. Belirsiz durumda toplu gönderime geçme.
- **Test** DND-01–04

### [ORTA] F10 · Bırakma eylemi ile gerçek teslim uyuşmayabilir

- **Konum** [PuntaDock/main.m](PuntaDock/main.m#L807) 807–827, 847–897 ve [PuntaNotes/main.m](PuntaNotes/main.m#L901) 901, 1148
- **Sorun** Kaynağın sunduğu işlemler dikkate alınmadan kopyalama veya çöp için taşıma bildirilebiliyor. Başarı sonucu teslim hatasını yansıtmayabilir. Notes başlangıç kodunda ilk argüman ele alınıyor. Diğerlerini GNUstep’in ayrıca açıp açmadığı sınanmalı.
- **Olası etki / regresyon** Kaynak yanlış başarı bilgisi alabilir. Çoklu dosya açılışında eksik veya yinelenen sekmeler oluşabilir.
- **Önerilen çözüm yönü** Kaynak ve hedefin ortak eylemini seç. Gerçek kabul sonucunu döndür. Notes’un soğuk başlangıç ve çalışan süreç yollarında her dosyanın bir kez işlendiğini doğrula.
- **Test** DND-05–12

### [ORTA] F11 · Hareket birleştirme bırakma olayını aşabilir

- **Konum** [puntawm/events.c](puntawm/events.c#L236) 236, 373, 697
- **Sorun** `XCheckMaskEvent` sıradaki ilk olayla sınırlı kalmadan ilerideki hareketi alabilir.
- **Olası etki / regresyon** Bırakmadan sonraki hareket eski sürüklemeye uygulanabilir. Pencere son konumundan sıçrayabilir.
- **Önerilen çözüm yönü** Yalnızca kuyruğun başındaki ardışık ve aynı işleme ait hareketleri birleştir. İlk farklı olayda dur.
- **Test** WM-08–09

### [ORTA] F12 · Doğrulanmamış ekran düzeni kalıcılaşabilir

- **Konum** [PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L861) 861–868, 946–947, 970–971
- **Sorun** Alternatif `xrandr` çağrısının sonucu denetlenmeden istenen düzen kaydedilip yayımlanabiliyor.
- **Olası etki / regresyon** Görüntü ayarları, Dock ve menü gerçek ekran geometrisinden farklı konum kullanabilir. Sonraki oturumda sorun tekrarlanabilir.
- **Önerilen çözüm yönü** Her denemenin çıkış durumunu denetle. Etkin çıkışları yeniden sorgula. Yalnız doğrulanan düzeni kaydet. Başarısızlıkta son çalışan ayarları koru ve gerçek geometriyi arayüze yansıt.
- **Test** SYS-01–04

### [ORTA] F13 · Çökme sinyalinde güvenli olmayan işlemler

- **Konum** [PuntaKit/PuntaKit.h](PuntaKit/PuntaKit.h#L66) 66–83
- **Sorun** Sinyal işleyicisi `backtrace` ve `backtrace_symbols_fd` çağırıyor. Bu işlemlerin sinyal bağlamında güvenli çalışacağı garanti edilemiyor.
- **Olası etki / regresyon** Özellikle bellek yönetimi sırasında gelen sinyalde tanı işlemi de kilitlenebilir veya yeniden hata üretebilir.
- **Önerilen çözüm yönü** İşleyiciyi önceden açılmış tanıtıcıya sınırlı kayıt ve güvenli sonlandırmayla sınırla. Sembol çözümlemeyi süreç dışına taşı. Mevcut çökme durumunun izlenebilirliğini koru.
- **Test** SYS-05–06

### [DÜŞÜK] F14 · CEF başlıkları ve paketlenen kitaplık farklı olabilir

- **Konum** [PuntaWeb/GNUmakefile](PuntaWeb/GNUmakefile#L7) 7–12 ve [vm/install_punta.sh](vm/install_punta.sh#L115) 115–128
- **Sorun** Derleme SDK’yı başlık varlığıyla, kurulum ise kitaplık varlığıyla seçiyor. İki aday dizin farklı içerik taşıyabilir.
- **Olası etki / regresyon** Eksik veya karışık SDK ile bağlama ya da başlangıç sorunu oluşabilir. Mevcut pakette sürüm farkı kanıtlanmadı.
- **Önerilen çözüm yönü** Tek SDK kökünü iki aşamaya geçir. Başlık, kitaplık ve gerekli kaynakları birlikte doğrula. Eksik eşleşmede açık hata ver.
- **Test** BUILD-01–03

### [DÜŞÜK] F15 · Artımlı derlemede ilk nesneye bağımlılık

- **Konum** [Makefile](Makefile#L15) 15–46
- **Sorun** İlk bulunan nesnenin zamanı diğer nesnelerin güncelliğini temsil etmeyebilir. Alt derleme bağımlılıkları bazı durumlarda bunu telafi edebilir.
- **Olası etki / regresyon** Ortak başlık değişikliği bazı uygulamalara yansımayabilir. Eski nesne kullanıldığı henüz deneyle gösterilmedi.
- **Önerilen çözüm yönü** Alt derlemelerin bağımlılık takibini esas al. İlk nesneye göre modül atlama kararını kaldır veya tüm bağımlılıklar üzerinden doğrula.
- **Test** BUILD-04–06

### [DÜŞÜK] F16 · Dosya açma kuyruğunda istek kaybı

- **Konum** [PuntaKit/PuntaSDK.h](PuntaKit/PuntaSDK.h#L120) 120–129, 150–172
- **Sorun** Geçersiz içerik boş isteğe dönüşüp silinebiliyor. Yeniden adlandırma sonucu denetlenmiyor.
- **Olası etki / regresyon** Açma isteği sessizce kaybolabilir veya boş işlem oluşabilir. Önceki sürümdeki UTF-8 deneyi bu sürümde tekrarlanmalı.
- **Önerilen çözüm yönü** Yayınlama başarısını kontrol et. Geçersiz kaydı geçerli boş istekten ayır. Hatalı kaydı sınırlı biçimde ayır veya açık hata döndür. Sonraki geçerli isteği engelleme.
- **Test** SYS-07–08

## 2. Düzeltme yapacak AI için çalışma kuralları

Bu bölüm, yazma ve test yetkisi verilen sonraki çalışmada uygulanır. Belgenin hazırlanması kaynak değişikliği, derleme veya dağıtım izni vermez.

1. Başlangıçta Git sürümünü ve yerel değişiklikleri kaydet. Kullanıcının çalışmalarını koru.
2. Satır numarası kaymışsa işlevi ve çağıran modülleri güncel kodda yeniden bul. Önceden giderilmiş hatayı tekrar değiştirme.
3. Her değişikliği bir bulgu ve en az bir kabul testiyle ilişkilendir.
4. Önce eski davranışı izole ortamda kaydet. Tekrarlanamayan durumu açıkça belirt.
5. En küçük tutarlı değişikliği yap. İlgisiz dosyaları yeniden biçimlendirme.
6. Mevcut özellikleri, klavye kısayollarını, yerelleştirmeyi ve çalışan arayüz davranışını koru.
7. Hata gizlemek için donanım hızlandırmayı, çoklu ekranı, sürüklemeyi veya güvenlik kontrollerini kapatma.
8. Zamanlama hatalarını ek uyku veya daha uzun sabit gecikmeyle örtme. Olay sırasını ve iptal koşullarını tanımla.
9. WM içinde ikinci bir engelleyici olay döngüsü ekleme. Her yakalama için tek bırakma yolu sağla.
10. Asenkron sınırdan sonra pencere, süreç ve nesne kimliğini yeniden doğrula. Ömür garantisi olmayan adresleri saklama.
11. GNUstep ve CEF nesnelerinde sahipliği, callback iş parçacığını ve son bırakma noktasını belirt.
12. Bellek ve sistem çağrısı hatalarında yarım işlemi geri al. Başarısız işlemi başarılı bildirme.
13. IPC değişikliğinde üreticiyi ve tüketiciyi birlikte incele. Yetkileri, sıralamayı, yeniden başlatmayı ve geri uyumu sınamadan akışı değiştirme.
14. Deneyleri geçici kullanıcı profili ve ayrılmış grafik oturumunda yap. Gerçek kullanıcı dosyalarını, ekran düzenini ve oturumunu etkileme.
15. Kapsam dışı silme, toplu geri alma, ayrıcalıklı kurulum veya gerçek diske yazma yapma.
16. Testi geçirmek için beklenen sonucu gevşetme. Normal derlemeyi ve desteklenen sıkı denetim derlemesini ayrı kaydet.
17. Açık talimat olmadan commit, push, ISO üretimi veya dağıtım yapma.
18. Geçti, kaldı, engellendi ve çalıştırılmadı durumlarını ayır. Kanıt yoksa sorunu kapatma. Kalan riski ve geri dönüş yöntemini bildir.

### Önerilen uygulama sırası

| Aşama | Kapsam | Sonraki aşamaya geçiş ölçütü |
|---|---|---|
| 1 · P0 | F01–03, F11, F08 WM kısmı | WM-01–12 ile olay sırası, kaynak temizliği ve bellek kontrolleri |
| 2 · P0/P1 | F04–05 | MENU-01–10 ile kilit teslimi ve doğru komut hedefi |
| 3 · P1 | F06–07, F08 Web kısmı | WEB-01–12 ile oluşturma, kapanış ve tam ekran |
| 4 · P1 | F09–10 | DND-01–12 ile tek alıcı ve doğru işlem sonucu |
| 5 · P1 | F12 | SYS-01–04 ile gerçek ekran düzeni ve geri dönüş |
| 6 · P1/P2 | F13–16 | SYS-05–08 ve BUILD-01–06 ile sinyal, kuyruk ve paket tutarlılığı |

Bağımsız işler sürdürülebilir. Engellenen bir test ilgili bulgunun doğrulanmasını açık bırakır. Özellikle F04 için menüdeki görsel düzeltmeler ekran kilidi testinin yerini tutmaz.

## 3. Kabul ve regresyon testleri

**Başlangıç durumu** 60 testin tamamı çalıştırılmadı. Tablodaki son sütun beklenen sonucu tanımlar.

- **Ortam** WM ve GUI için ayrı Xvfb veya Xephyr oturumu, XTest ile tekrarlanabilir giriş, geçici HOME ve çalışma dizini kullan. Gerçek kilit ve oturum testlerini ayrılmış sanal makinede yap.
- **Ölçüm** Aynı girdiyi başlangıç ve düzeltilmiş sürümlerde tekrarla. Monoton zaman, olay sırası, XID, hedef PID, işlem sonucu ve kapanış sayaçlarını kaydet. Kişisel verileri kayıtlara alma.
- **Bellek** Desteklenen hedeflerde ASan ve UBSan ile ayrı çalıştır. Ayırma hatasını yalnızca test kapsamındaki çağrıda benzet. Üçüncü taraf çalışma zamanı uyarılarını kaynağıyla ayır.
- **Donanım** Sanal ortamda sonuç alınamayan çoklu ekran, hibrit GPU ve video yollarını uygun fiziksel sistemde ayrıca sınamak gerekir. Tarayıcı ve medya sürümünü, GPU sürücüsünü, çözünürlüğü ve etkin hızlandırmayı kaydet.
- **Tekrar** Zamanlamaya duyarlı kısa senaryoları en az 100 kez, tam ekran döngüsünü en az 20 kez tekrarlamak önerilir. Bunlar test hedefleridir. Her başarısız denemeyi toplam sayıyla raporla.

### WM · Pencere, fare ve bellek

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| WM-01 | Başka istemci fareyi tutarken klasik taşıma isteği başlat. | Yakalama reddedilir, WM sonraki olayı işler. |
| WM-02 | Aynı çakışmayı boyutlandırmada oluştur. | Geometri değişmez, diğer istemcinin yakalaması korunur. |
| WM-03 | Düğme bırakıldıktan sonra gecikmiş taşıma isteği ilet. | Yeni tıklama beklenmez, sürükleme başlamaz. |
| WM-04 | Taşınan pencereyi işlem ortasında kapat. | Hedef temizlenir, başka pencere hemen taşınabilir. |
| WM-05 | Boyutlandırılan pencereyi gizle ve yeniden göster. | Önceki işlem kendiliğinden sürmez. |
| WM-06 | Taşıma sırasında başka pencere açıp geometri isteği gönder. | Yeni pencere bırakmayı beklemeden yönetilir. |
| WM-07 | CSD taşıma sırasında iptal ve ikinci taşıma isteği gönder. | Aynı anda tek işlem vardır, eski işlem tekrar etkinleşmez. |
| WM-08 | Hareket, bırakma ve yeni hareketi tek kuyrukta sırala. | Son hareket bırakılan pencereyi oynatmaz. |
| WM-09 | Yoğun hareket sırasında hızlı bırakıp başka pencereyi sürükle. | İlk hedef sıçramaz, ikinci hedef doğru izlenir. |
| WM-10 | İki X11 özelliğini geçerli, eksik ve uyumsuz biçimlerde birim testine ver. | Geçerli çerçeve korunur, uyumsuz veri güvenle reddedilir, bellek uyarısı yoktur. |
| WM-11 | İstemci ayırmasını başarısız kıl, ardından geçerli pencere aç. | Yarım kayıt ve bellek hatası yoktur, sonraki pencere yönetilir. |
| WM-12 | Klasik ve CSD yollarında taşıma, sekiz yönde boyutlandırma, iptal ve odak değişimini tekrarla. | İmleç ve odak düzelir, takılı yakalama kalmaz. |

### MENU · Kısayollar ve menü hedefi

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| MENU-01 | Ctrl+Alt+L ardından 250 ms içinde ses tuşuna bas. | Oturum gerçekten kilitlenir, giriş kimlik doğrulaması ister. |
| MENU-02 | Sınırdan uzakta 10 ses artırma ve 4 azaltma gönder. | Alıcı 14 olayı doğru sırada işler. |
| MENU-03 | Ekran görüntüsü, arama ve sessize almayı hızla gönder. | Her komut bir kez doğru işleyiciye gider. |
| MENU-04 | İlk komutun tüketilmesi sırasında ikinci komutu gönder. | İkinci istek ilk kaydın temizliği sırasında silinmez. |
| MENU-05 | Alıcıyı durdur, kuyruk kapasitesini sına, kilit isteği gönder ve alıcıyı başlat. | Kilit sessizce kaybolmaz, teslim veya açık hata doğrulanır. |
| MENU-06 | A’dan B’ye geçerken ilk 30 ms içinde eski menüden komut seç. | Komut görünen hedefe gider veya güvenle iptal edilir. |
| MENU-07 | Aynı adlı iki süreç arasında geçip pencere kapat komutu ver. | Yalnız seçilen sürecin penceresi kapanır. |
| MENU-08 | A, B, C arasında hızlı geçiş yapıp bekle. | Son başlık, menü ve alıcı C’ye aittir. |
| MENU-09 | Bekleyen menünün sahibi güncellemeden önce kapansın. | Geç callback eski menüyü geri getirmez. |
| MENU-10 | Menü açıkken odak değiştir, ardından fare ve klavye komutlarını ayrı dene. | İki giriş yolu da görünür hedefle tutarlıdır. |

### DND · Sürükle-bırak ve dosya teslimi

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| DND-01 | Çalışan tek uygulamaya Dock üzerinden bir dosya bırak. | Dosya bir kez açılır. |
| DND-02 | Aynı adlı iki süreç açıkken seçilmiş hedefe bırak. | Yalnız seçili PID alır. |
| DND-03 | Hedef süreci seçim ile teslim arasında kapat. | İlgisiz sürece teslim ve sahte başarı yoktur. |
| DND-04 | Aynı dosyayı Finder ve Dock üzerinden ayrı ayrı aç. | Alıcı seçimi her iki yolda tutarlıdır. |
| DND-05 | Yalnız kopya sunan kaynağı kopya kabul eden hedefe bırak. | Kopyalama bildirilir, kaynak korunur. |
| DND-06 | Yalnız kopya sunan kaynağı taşıma isteyen çöpe bırak. | Ortak işlem yoksa bırakma reddedilir, kaynak durur. |
| DND-07 | Taşımaya izin veren geçici dosyayı ayrılmış çöpe bırak. | Başarı ancak taşıma gerçekleştiğinde bildirilir. |
| DND-08 | Teslim veya uygulama başlatma hatası benzet. | Kaynak başarısızlık sonucu alır, veri kaybolmaz. |
| DND-09 | Notes kapalıyken üç farklı dosyayı birlikte bırak. | Üç dosya da doğru içerikle birer kez açılır. |
| DND-10 | Aynı deneyi Notes çalışırken yap. | Soğuk başlangıçla aynı sonuç alınır. |
| DND-11 | Farklı dizinlerden aynı adlı, boşluklu ve Türkçe karakterli yolları kullan. | Tam yollar ve içerikler karışmaz. |
| DND-12 | Dock üzerinde sürüklemeyi iptal et, ardından yeniden bırak. | İlk işlem teslim edilmez, sürükleme görseli kaybolur, ikinci işlem bir kez tamamlanır. |

### WEB · CEF yaşam döngüsü ve video

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| WEB-01 | Tarayıcı oluşturma çağrısının reddedilmesini benzet. | Bekleyen durum temizlenir, hata görünür olur. |
| WEB-02 | İlk reddin ardından aynı görünümde yeniden dene. | Tek tarayıcı oluşur, sayfa yüklenir. |
| WEB-03 | Oluşturma tamamlanmadan sekmeyi kapat. | Geç gelen tarayıcı kapanır, kapalı görünüme erişilmez. |
| WEB-04 | Bekleyen oluşturma sırasında tüm pencereyi kapat. | Geçersiz üst pencere erişimi ve sahipsiz tarayıcı kalmaz. |
| WEB-05 | Birden fazla pencere ve sekme açıkken çık. | Tüm tarayıcılar kapanır, sonlandırma bir kez çalışır. |
| WEB-06 | Kapanış callback’ini iki saniyeden uzun geciktir. | Canlı tarayıcı varken sonlandırma yapılmaz, ana döngü olay işler. |
| WEB-07 | Kapanırken yeni sekme isteği ve tekrarlı çıkış gönder. | Yeni oluşturma engellenir, çift kapatma olmaz. |
| WEB-08 | Tekrarlı açma ve kapamada iş parçacıklarını, nesne ve alt süreç sayılarını izle. | Çağrı sırası SDK ile uyumludur, kapanmış tarayıcı veya artan sahipsiz süreç kalmaz. |
| WEB-09 | F08’deki üç Web ayırmasını ayrı ayrı başarısız kıl. | NULL erişimi yoktur, her kısmi işlem temizlenir. |
| WEB-10 | Yerel videoda tam ekrana girip çık, Esc ve oynatıcı düğmesini kullan. | Zaman ve görüntü kareleri ilerler, ses sürer, pencere eski boyutuna döner. |
| WEB-11 | YouTube’da aynı videoyu pencerede ve tam ekranda en az 60’ar saniye oynat. | Ağ tamponlaması ayrı kaydedilir. Oynatma zamanı, kareler ve ses ilerler, arayüz yanıt verir. |
| WEB-12 | Uygun fiziksel tek ve hibrit GPU sistemlerinde tam ekranda odak değiştir, geri dön ve sekmeyi kapat. | Video geri döner, Dock ve menü çıkışta görünür, süreç çökmez. Donanım yoksa engellendi olarak işaretle. |

Video durursa geçiş anından önce ve sonra oynatma zamanı, sunulan ve düşen kareler, tampon durumu, ses, pencere geometrisi, GPU süreci ve sürücü kayıtlarını aynı zaman çizelgesinde karşılaştır. Yerel video ile YouTube sonucunu ayrı raporla. Ağ, kod çözücü, görüntü sunumu ve odak değişimi olasılıklarını kanıt olmadan tek nedene bağlama.

### SYS · Ekran, sinyal ve istek kuyruğu

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| SYS-01 | Geçerli çift ekran düzeni uygula ve yeniden oturum aç. | Etkin, gösterilen ve kaydedilen düzenler eşleşir. |
| SYS-02 | İlk ekran çağrısı başarısız, alternatif çağrı başarılı olsun. | Yeniden okunan etkin düzen yayımlanır. |
| SYS-03 | İki ekran çağrısı da başarısız olsun. | Son çalışan ayar korunur, kullanıcıya hata bildirilir. |
| SYS-04 | Pencere sürüklenirken ikinci ekranı sanal olarak kaldır. | Pencere erişilebilir kalır, Dock ve menü doğru ekrandadır, yakalama takılmaz. |
| SYS-05 | Ayrılmış test sürecinde kontrollü çökme sinyali üret. | Süreç kilitlenmeden sonlanır, sinyal bilgisi korunur. |
| SYS-06 | Test sürecinde bellek baskısı ve tanı çıktısı hatası altında sinyal yolunu sına. | İç içe hata ve sınırsız bekleme olmaz. İşleyicideki çağrı listesini ayrıca incele. |
| SYS-07 | Geçersiz UTF-8 kaydından sonra geçerli bir açma isteği gönder. | Bozuk kayıt boş komuta dönüşmez, geçerli istek bir kez işlenir. |
| SYS-08 | Kuyruğa yayınlama sırasında yeniden adlandırma hatası benzet ve tekrar dene. | İlk hata bildirilir, yarım kayıt tüketilmez, tekrar tek teslim üretir. |

### BUILD · Derleme ve paket tutarlılığı

| Kimlik | Uygulama | Kabul ölçütü |
|---|---|---|
| BUILD-01 | Tek eksiksiz CEF SDK ile temiz derleme ve geçici paketleme yap. | Başlık ve paketlenen kitaplık aynı SDK’ya aittir. |
| BUILD-02 | İlk adayda yalnız başlık, ikinci adayda tam SDK bulundur. | Aynı tam kök seçilir veya anlaşılır hata verilir. |
| BUILD-03 | İki farklı SDK ile açık kök seçimi yap ve paket içindeki kitaplığı denetle. | Seçilen kök iki aşamada korunur, karışık paket üretilmez. |
| BUILD-04 | Ayrılmış çalışma kopyasında ortak bir başlığı değiştirip artımlı derle. | Başlığı kullanan tüm ilgili nesneler yenilenir. |
| BUILD-05 | Bir modülde ilk nesne güncelken başka bir bağımlılığı eski bırak. | Gereken nesne yeniden derlenir, modül yanlışlıkla atlanmaz. |
| BUILD-06 | Temiz ve artımlı çıktıları normal ve desteklenen sıkı seçeneklerle karşılaştır. | Yeni kritik uyarı, eksik sembol veya işlev farkı yoktur. Web paketlenen CEF ile açılır. |

## 4. Son doğrulama ve teslim

Yetki verilirse güncel sürümden üretilen ISO’nun kimliğini ve kaynak sürümünü kaydet. QEMU’da desteklenen BIOS ve UEFI yollarını ayrı değerlendir. Grafik girişten sonra pencere taşıma, menü, kilit açma, Notes’a bırakma, Web tam ekran ve oturum kapatmayı aynı oturumda sırayla dene. Desteklenmeyen veya denenmeyen ortamları açıkça işaretle. QEMU sonucu fiziksel GPU doğrulaması sağlamaz.

**Kapanış ölçütü** Her bulgu için neden, değişen dosyalar, başarısızlık öncesi kanıt, düzeltme sonrası sonuç ve ilgili regresyon testleri gösterilmelidir. Önceki hata tekrar üretilemiyorsa statik gerekçe ve test sınırı ayrıca yazılmalıdır. Açık kritik bulgu veya doğrulanmamış kritik test varsa sürüme tam onay verilmez.

### AI’ya aktarılacak görev metni

> Punta OS üzerinde bu raporun kaynak sürümünü güncel Git durumu ile karşılaştır. Çalışma yetkimin sınırlarına ve bölüm 2’deki 18 kurala uy. Sadece inceleme izni varsa dosya değiştirme ve yazan testleri çalıştırma. Düzeltme yetkisi varsa önce F01–F04 kapsamındaki riskleri ele al. Bağlantılı F08 ve F11 kontrollerini aynı akışta doğrula. Her değişikliği ilgili test kimlikleriyle eşleştir. Özellik kapatarak veya gecikme ekleyerek sonucu gizleme. CEF ve tam ekran sorunlarında gerçek ölçümlerle varsayımları ayır. Altı aşamanın sonunda aşağıdaki şablonla kanıt sun. Çalıştırmadığın testleri başarılı işaretleme. Açık talimat olmadan ISO üretme, commit veya push yapma.

### Sonuç kayıt şablonu

- **Sürüm ve ortam** Başlangıç ve sonuç Git kimliği, yerel farklar, derleyici, CEF, grafik oturumu, GPU, varsa ISO kimliği
- **Bulgu** F numarası, doğrulanan neden, değişen dosya ve işlevler, geri dönüş yöntemi
- **Kanıt** Tekrar adımları, önceki davranış, yeni davranış, günlük veya ölçüm konumu

| Test kimliği | Ortam | Önce | Sonra | Başarılı / toplam | Kanıt veya engel |
|---|---|---|---|---|---|
| İlgili kimlik | Sürüm ve cihaz | Durum | Durum | Sayı | Kayıt ve açıklama |

**Durum değerleri** Geçti · Kaldı · Engellendi · Çalıştırılmadı

**Teslim özeti** Kapanan ve açık bulguları, dört test durumunun toplamlarını, donanımda doğrulanmayı bekleyen senaryoları ve kalan kullanıcı etkisini belirt. Bir test birden fazla ortamda koşturulursa test kimliği sayısı ile toplam deneme sayısını ayrı ver.
