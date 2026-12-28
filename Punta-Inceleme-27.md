# Punta OS · 27. inceleme · Web ve fiziksel GPU kararlılığı

20 Aralık 2026 · [26. inceleme](Punta-Inceleme-26.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

## 1. Genel değerlendirme

PuntaWeb'de video oynatma davranışını teşhis edebilmek için önemli ilerleme kaydedilmiş. VP9 kullanımına izin verilmiş, H.264 karşılaştırma seçeneği eklenmiş, WebKit bellek eşikleri düzeltilmiş ve DRM render grubu canlı kullanıcı ile yeni kurulumlara tanımlanmış. Yeniden boyutlandırma bildirimleri de gereksiz tekrardan arındırılmış.

Bu değişikliklerin üzerine fiziksel GPU'larda EGL/GLES tabanlı yeni bir görüntü sunum katmanı geliştiriliyor. Normal ve Strict testler ile gerçek derleme başarılı. Bununla birlikte kontrollü hata testleri, donanımlı görüntüleme yolunun başarısız olduğunda yazılım yoluna dönme mekanizmasının tamamlanması gerektiğini gösteriyor. Özellikle bu bölüm yeni ISO öncesinde öncelikli.

Fiziksel testlerde kullanıcı tarafından Web konusunda ilerleme bildirildi. GPU hızlandırma sorunlarının hangi sürücü, kodek, çözünürlük ve makinede oluştuğuna ilişkin yeni bir ölçüm kaydı paylaşılmadığından bu turda fiziksel başarı oranı belirlenemedi.

## 2. İncelenen kaynak ve ISO

| Bilgi | Durum |
|---|---|
| Git HEAD | `cf8ef024b8e94c58255a29f8657c14b760e13df4` |
| HEAD açıklaması | Enable GStreamer VA-API hardware decode on real GPUs & fix PuntaWeb right-click menu |
| Commitlenmemiş kaynak değişiklikleri | 5 dosya, 604 eklenen ve 42 çıkarılan satır |
| Yerel Git diff SHA-256 | `5b4834b822181991d273659a49c44b3e76053c426cc7d6d254eeca5fc380cec7` |
| ISO SHA-256 | `c6b0ab88d4c43b369572a22a529127ff8d8621bffe4010b58d876c3562f92ca5` |
| ISO sağlama toplamı | Eşleşti |
| ISO'daki Web ikilisi | WPE ve WPEBackend-fdo bağımlılıkları var. Yeni EGL/GLES sunum katmanı ve `PUNTA_WEB_SOFTWARE` seçeneği yok. |
| Güncel kaynaktan derlenen Web ikilisi | WPE, WPEBackend-fdo, EGL, GLESv2, X11 ve Xext ile başarıyla bağlanıyor. |

ISO'nun squashfs içindeki Web ve MenuServer ikilileri çıkarıldı ve ISO hazırlama dizinindeki ikililerle SHA-256 değerleri karşılaştırıldı. İkisi de eşleşti. Mevcut ISO daha önceki Web sürümünü içerdiğinden, çalışma dizinindeki yeni EGL yolu için fiziksel doğrulama yeni derleme ile yapılmalıdır. Bu incelemede ISO yeniden hazırlanmadı.

[ISO ikili dosya karşılaştırması](Punta-Inceleme-27/iso-karsilastirma.txt) · [ISO dosyası](iso/out/punta-os-live-amd64.iso)

## 3. Önceki raporun durumu

| 26. rapor bulgusu | Güncel durum |
|---|---|
| Kesintili ayar taşımasında etkin dizinde yarım dosya kalması | Atomik geçici dosya yolu eklendi ve mevcut otomatik hata testi başarılı. Eşzamanlı hedef oluşmasında yeni bir sınır durumu bulundu (4.4). |
| Başarısız duvar kâğıdı aktarımında eski görselin silinmesi | Geçici kopya ve atomik rename eklendi. Önceki kayıp yolu kaynak düzeyinde giderilmiş. |
| Gecikmiş duvar kâğıdı önizlemesi | Nanosaniye değişiklik zamanı, inode ve önbellek nesil sayacı eklendi. Önceki sınır durumuna yönelik düzeltme mevcut. |
| Kurucu kapasite farkı | Arayüz eşiği 6.442.450.944 bayta güncellendi, kurulum motorundaki 6144 MiB ile eşleşiyor. |

[Atomik taşıma ve önceki rapor kontrolleri](Punta-Inceleme-27/strict.txt) · [Duvar kâğıdı içe aktarma](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L1215) · [Kurucu kapasitesi](PuntaInstaller/main.m#L188)

### Web tarafındaki doğrulanan ilerleme

- Bellek yönetimi eşiği çağrı sırası ISO hazırlama dizinindeki gerçek WPE WebKit kitaplığı ile doğrulandı. Conservative 0,60, strict 0,85 ve kill 0,0 değerlerinin üçü de başarıyla uygulanıyor.
- Canlı ISO kullanıcısının artık `video` ve `render` gruplarına üye olduğu doğrudan squashfs içindeki grup dosyasından doğrulandı. Yeni kurulum ve Kullanıcılar paneli üzerinden oluşturulan hesaplarda da render üyeliği tanımlanıyor.
- Web video teşhis kodu ve H.264 karşılaştırma bayrağı korunmuş. Varsayılan kodek kısıtı AV1'i engelliyor, VP9 ve H.264 seçimine izin veriyor.
- WPE boyut bildirimi artık daha önce gönderilmiş pencere ölçülerine göre yinelenmekten kaçınıyor.

[Bellek eşikleri](Punta-Inceleme-27/bellek-esikleri.txt) · [ISO kullanıcı grupları](Punta-Inceleme-27/iso-kullanici-gruplari.txt) · [Video teşhis kodu](PuntaWeb/main.m#L1005) · [Boyut gönderme kontrolü](PuntaWeb/main.m#L1517)

## 4. Yeni bulgular

### 4.1. P1 · Yüksek · EGL başlangıcı ve sonradan oluşan görüntüleme hatalarında otomatik dönüş tamamlanmamış

[Başlangıç doğrulaması](PuntaWeb/main.m#L243) EGL bağlamını yüzeysiz ve küçük bir pbuffer yüzeyi ile sınamaya çalışıyor. İki `eglMakeCurrent` denemesi de başarısız olduğunda renderer sorgusu atlanıyor. Fonksiyon buna rağmen WPE EGL başlangıcına devam edebiliyor ve başarı bildiriyor.

[Gerçek X11/EGL yüzeyi oluşturulurken](PuntaWeb/main.m#L376) yüzey oluşturma veya GL kaynaklarını hazırlama başarısız olsa bile süreç genelindeki `gWebUseEGL` açık kalıyor. `puntaWebInitGLResources()` dönüş değeri kontrol edilmiyor. Geçerli yüzey kaldığı durumda aynı boyuttaki sonraki yerleşim çağrısında GL kaynakları yeniden hazırlanmıyor. [Görüntü çizme işlevi](PuntaWeb/main.m#L394) eksik yüzey, program veya başarısız bağlamda görüntüyü çizmeden dönüyor.

Güncel kaynak işlevleri kontrollü test karşılıkları ile çalıştırıldı.

| Hata koşulu | Gözlenen sonuç |
|---|---|
| Her iki EGL make-current denemesi başarısız | Renderer sorgulanmadı, WPE EGL başlangıcı çağrıldı ve EGL modu başarı bildirdi. |
| llvmpipe renderer döndü | Yazılım yoluna uygun şekilde dönüldü. |
| WPE EGL başlangıç işlevi başarısız | EGL modu kapatıldı. |
| X11 pencere yüzeyi oluşturulamadı | Yüzey yok, EGL modu açık. |
| GL shader/kaynak hazırlama başarısız | Yüzey var, EGL modu açık. Aynı geometriyle iki yerleşimde yalnız ilk hazırlama denendi. |

Bu sonuçlar, GPU tanılama ve başlangıç hatası senaryolarını kanıtlıyor. Gerçek ekran kartında yüzey veya shader arızasının meydana geldiğini kanıtlamıyor. Oluşması halinde beyaz/siyah Web alanı, eski kare veya hiç güncellenmeyen görüntü ortaya çıkabilir.

Başarı kararını renderer, bağlam ve gerekli GL kaynakları doğrulandıktan sonra vermek gerekiyor. Çalışma sırasında yüzey veya GL işlemi başarısız olursa kontrollü kurtarma uygulanmalı. WPE'nin EGL ve SHM arabellek bırakma işlevleri farklı olduğundan mevcut sekmelerin altyapısı güvenli biçimde yeniden kurulmalı, yalnız global bir bayrak değişikliğiyle devam edilmemeli.

[EGL başlangıç hata testi](Punta-Inceleme-27/egl-baslangic.txt) · [EGL yüzey ve kaynak hata testi](Punta-Inceleme-27/egl-yuzey.txt)

### 4.2. P2 · Orta · EGL içinde gelen SHM kareleri etkin biçimde gösterilmeyebiliyor

[EGL arka ucu](PuntaWeb/main.m#L1113) hem EGL görüntüsü hem SHM arabelleği geri çağrısı kabul ediyor. [SHM işlevinde](PuntaWeb/main.m#L1419) yeni piksel arabelleği oluşturuluyor, ancak önceki EGL görüntüsü tutulmaya devam ediyor. [drawRect](PuntaWeb/main.m#L1523) EGL görüntüsü mevcutsa yeni SHM bitmap'ini çizmek yerine eski EGL görüntüsünü yeniden çiziyor.

Kaynak yöntemini temsili EGL görüntüsü ve yeni SHM bitmap nesnesiyle çalıştırdım. EGL çizimi bir defa çağrıldı, SHM çizimi sıfır defa çağrıldı. Ayrıca ayrı opak X11 alt penceresi etkin kalırsa GNUstep görünümüne yapılan SHM çiziminin üstünü örtebilir.

Her sekmenin son başarılı kare tipi açıkça takip edilmeli. SHM karesi etkin görüntü olduğunda EGL görüntüsünün bırakılması ve EGL alt penceresinin uygun biçimde gizlenmesi gerekir. Ardından EGL'e yeniden geçildiğinde aynı mekanizma ters yönde güvenli biçimde yürütülebilir.

[SHM çizim önceliği testi](Punta-Inceleme-27/egl-shm.txt)

### 4.3. P2 · Orta · Sekme değişiminde önceki sekmenin EGL görüntüsü kalabiliyor

[selectTabAtIndex](PuntaWeb/main.m#L3311) normal NSView görünürlüğünü değiştiriyor ve aktif sekmedeki EGL görüntüsünü yeniden çiziyor. [redrawCurrentEGLImage](PuntaWeb/main.m#L1412) yeni sekmenin henüz EGL karesi yoksa herhangi bir çizim yapmıyor. Global X11 alt penceresi bu sırada önceki sekmenin görüntüsünü tutuyor.

Geçici Objective-C testinde ilk sekme bir görüntüye sahipti. İkinci sekmeye geçildiğinde birinci görünüm gizlendi, ikinci sekme etkinleşti fakat sunulan EGL görüntüsü birinci sekmeye ait olarak kaldı. Bu durum özellikle yeni açılan veya uykudan uyandırılan sekmeler ve özel sekmeden normal sekmeye geçiş açısından önem taşıyor.

Aktif sekme değişirken önceki sunum içeriği geçersiz kılınmalı. Yeni sekme henüz kare üretmediyse boş yükleme yüzeyi gösterilmeli. Aktif sekmenin ilk geçerli karesi geldiğinde alt pencere yeniden görüntülenebilir.

[EGL sekme geçişi hata testi](Punta-Inceleme-27/egl-sekme.txt)

### 4.4. P2 · Orta · Eski ayar taşımasında eşzamanlı sembolik bağlantı oluşması özgün verinin kaybına yol açabiliyor

[Oturum taşıma işlevi](vm/punta-session#L26) önce geçici dosyaya kopyalıyor ve `mv -n` ile hedefe yayımlıyor. Bu düzeltme normal kopyalama hatalarındaki yarım dosya sorununu kapatıyor.

Ancak taşımadan hemen önce farklı bir süreç hedef konumda sembolik bağlantı oluşturursa `mv -n` hedefi değiştirmeden başarı durumu döndürebiliyor. Sonraki kontrol hedefin yalnızca sembolik bağlantı olduğunu görürse içeriği karşılaştırmadan kaynağı siliyor.

Geçici dizinde gerçek taşıma işlevi çalıştırıldı. Hedefin son varlık kontrolü ile `mv -n` arasındaki eşzamanlı oluşum kontrollü olarak simüle edildi. Özgün kaynağın silindiği, hedefte ise farklı ve geçersiz bir sembolik bağlantının kaldığı doğrulandı.

| Test sonucu | Değer |
|---|---|
| İşlev çıkış kodu | 0 |
| Özgün ayar dosyası mevcut | Hayır |
| Hedef sembolik bağlantı | Evet |
| Hedefte özgün veri | Hayır |

Kaynak, yalnız geçici dosyanın gerçekten yayımlandığı ve hedefin kaynak türü ve içeriğiyle doğrulanabildiği durumda silinmeli. Sembolik bağlantıların hedef değerleri de ayrı olarak doğrulanmalı. Normal taşıma ve önceki kopyalama hatası kontrolleri başarıyla geçmeye devam ediyor.

[Yarış durumunun hata testi](Punta-Inceleme-27/tasima-yaris-durumu.txt)

### 4.5. P3 · Düşük · Mevcut sistem yükseltmelerinde DRM render üyeliği eksik kalabilir

[Kurulum motoru](PuntaInstaller/punta-install-backend#L766) yeni hesapların render grubuna alınmasını sağlıyor. Canlı kullanıcının üyeliği ISO içinde de doğrulandı. Ancak [yükseltme yolu](PuntaInstaller/punta-install-backend#L630) mevcut kullanıcı ve grup dosyalarını koruyor. Render üyeliği ekleme adımları temiz kurulum kolunda bulunuyor.

Eski sistemini yükselten mevcut masaüstü kullanıcıları render grubuna daha önce eklenmemişse, GPU aygıtı erişimi eski durumunda kalabilir. Var olan masaüstü hesapları için kontrollü üyelik geçişi ve yeniden oturum açma davranışı değerlendirilmelidir. Bu bulgu kullanıcıların halihazırda üye olduğu sistemleri etkilemez.

### 4.6. P3 · Düşük · Hibrit GPU tanımlama kapsamı ve tanı ayrımı sınırlı

[GPU tespiti](PuntaWeb/main.m#L4647) yalnız renderD128 ve renderD129 aygıtlarına erişimi kontrol ediyor. Kart sürücüsü için card0–card3 adları taranıyor. Erişilebilir render aygıtıyla saptanan kart sürücüsünün aynı aygıta ait olduğu bağlanmıyor. Üç ve üzeri grafik aygıtı olan veya farklı numaralandırılan sistemlerde bu yaklaşım yanlış seçim yapabilir.

Ayrıca [başlangıç seçimi](PuntaWeb/main.m#L4688) EGL başarısına bağlı olarak hem görüntü sunumunu hem GStreamer donanım çözücü önceliğini birlikte değiştiriyor. Varsayılan olarak EGL başarısızlığında VA-API de kapatılıyor. GPU çözme ve GPU görüntü sunumu ayrı bileşenler olduğu için fiziksel testlerde bu iki davranışı ayrı değerlendirebilmek yararlı olur. Mevcut `GST_PLUGIN_FEATURE_RANK` dışarıdan değiştirilebiliyor, `PUNTA_WEB_SOFTWARE=1` ise tüm yazılım yönüne dönüşü kolaylaştırıyor.

## 5. Web performansı ve Menü Sunucusu

| Bileşen | Güncel davranış |
|---|---|
| WPE SHM | Varsayılan 30 FPS, `PUNTA_WEB_FPS` ile 15–60 arası ayarlanabiliyor. |
| GLib olay işleme | 16 ms zamanlayıcı, en fazla 256 iterasyon ve 10 ms bütçe. |
| EGL görüntüleme | WPE EGL görüntüsü GLES2 dokusuna bağlanıyor, X11 alt penceresinde sunuluyor. |
| VA-API | Donanım dalında modern VP9/H.264 VA çözücüleri MAX önceliğine sahip. |
| Web teşhisi | Medya olayları, kare ve düşen kare sayısı, arabellek durumu, medya hatası ve sayfa konsol kayıtları. |
| Menü Sunucusu | Uzak menü bağlantılarına kısa istek/yanıt zaman aşımı ve hata yakalama eklendi. |
| Ortak uygulama altyapısı | SIGPIPE nedeniyle beklenmeyen süreç sonlanmasını azaltmak için sinyal yok sayılıyor. |

ISO'daki gerçek GStreamer kitaplığıyla MAX önceliğinin 2147483647 olarak uygulandığı doğrulandı. İzole ortamda fiziksel GPU bulunmadığından `vavp9dec` ve `vah264dec` yüklenmedi. Bu sonuç donanım çözücülerinin fiziksel kartta başarıyla seçildiği anlamına gelmez, öncelik gösteriminin doğru olduğunu doğrular.

Menü Sunucusundaki değişiklikler gerçek GNUstep hedef ortamında başarıyla derlendi. Uygulamanın yanıt vermediği durumda menü barının ne ölçüde duyarlı kaldığı fiziksel çalışma zamanı testi gerektiriyor.

[GStreamer öncelik testi](Punta-Inceleme-27/gstreamer-rank.txt) · [Menü Sunucusu derleme kaydı](Punta-Inceleme-27/menu-server-derleme.txt) · [Web derleme kaydı](Punta-Inceleme-27/web-derleme.txt)

## 6. Test sonuçları

| Kontrol | Sonuç |
|---|---|
| Normal test | 113/113 başarılı |
| Strict test | 113/113 başarılı |
| Objective-C sözdizimi | 36/36 başarılı |
| Objective-C uyarıları | 119, 26. incelemeden 2 fazla |
| Güncel Web derleme ve bağlama | Başarılı |
| Güncel MenuServer derleme ve bağlama | Başarılı |
| Bellek eşikleri, gerçek WPE API | Başarılı |
| ISO sağlama toplamı | Başarılı |
| EGL ve taşıma hata yolları | Dört kontrollü bulgu grubu doğrulandı |
| Fiziksel grafik/oynatma testi | Kullanıcı tarafından yürütülüyor, bu turda bağımsız ölçüm yapılmadı |

[Normal test çıktısı](Punta-Inceleme-27/normal.txt) · [Strict test çıktısı](Punta-Inceleme-27/strict.txt)

## 7. Bir sonraki fiziksel kararlılık turu

1. Yeni EGL başlangıç ve çalışma zamanı hata yollarını kapatmak, SHM sunumunu ve geçerli sekme görüntüsünü güvenli biçimde yönetmek.
2. Atomik taşıma işlevinin eşzamanlı sembolik bağlantı durumunu düzeltmek.
3. Yeni Web sürümünü fiziksel GTX 1050/Intel hibrit sisteminde ve varsa Radeon sisteminde sınamak. Gerçek render sürücüsü, seçilen kodek ve donanım çözücüsü loglarda kayıt altına alınmalı.
4. Aynı video, seçilmiş aynı çözünürlük ve aynı pencere ölçüsünde normal başlangıç ile `PUNTA_WEB_SOFTWARE=1` başlangıcını karşılaştırmak. Her çalışmada ileri-geri sarma, tam ekran, sekme değiştirme, pencere boyutlandırma ve ikinci ekran üzerinde oynatma doğrulanmalı.
5. `PUNTA_WEB_DIAGNOSTICS=1` ve gerektiğinde GStreamer element kayıtlarını kullanarak düşen kareler, arabellek, medya hatası ve CPU tüketimini karşılaştırmak.

**Sonuç** — PuntaWeb'in hata teşhisi, DRM izinleri ve kontrol edilebilir performans davranışında somut ilerleme var. Yeni EGL yaklaşımı başarıyla derleniyor, ancak yüksek öncelikli başlangıç ve çalışma zamanı geri dönüş bulgusu nedeniyle kararlılık doğrulamasına ihtiyacı var. Fiziksel testlere güncel ikiliyle devam edilmeli.

Bu incelemede proje kaynaklarına müdahale edilmedi, Git güncellenmedi ve işletim sistemi ISO'su yeniden derlenmedi. Sanal makine testi yapılmadı. Bütün kontrollü hata testleri geçici dizinlerde, gerçek kullanıcı ayarlarını veya diskleri değiştirmeden yürütüldü.
