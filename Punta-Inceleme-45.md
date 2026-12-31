# Punta OS · 45. teknik denetim raporu

**İncelenen sürüm** `92fd7de3717660acdff9cc1c980142ae6d54554c`  
**Karşılaştırma** `9c87530` · [44. rapor](Punta-Inceleme-44.md) · [43. rapor](Punta-Inceleme-43.md)  
**Kapsam** 17 dosyadaki değişiklikler ve bunlara doğrudan bağlı WM, GNUstep, Finder, Dock, menü, oturum, ekran, CEF ve test yolları. Önceki rapor da değişen dosya sayısına dahil.

## 1. Karar

**2 kritik, 7 orta ve 1 düşük öncelikli bulgu var.** Önce Finder’ın bir bırakma olayını birden fazla hedefte işlemesini önleyin. Ardından WM ile MenuServer’ın aynı çalışma dizinini kullandığını ve ekran kilidi isteğinin sessizce kaybolmadığını doğrulayın.

44. rapordaki iki kritik sorunun doğrudan nedenleri kaynakta giderilmiş. Ctrl+Alt+L artık sürükleme filtresinden önce değerlendiriliyor. Alt+Tab ana olay döngüsüne taşınmış. Kilit isteğinin sonraki teslim aşamasında ayrı bir sorun sürüyor.

Bu bir kaynak denetimidir. Bulguların önem derecesi olası etkiye göre belirlendi. Gerçek dosya taşınması, kilitlenme, çökme veya veri kaybı gözlenmedi. YouTube tam ekran durmasının düzelip düzelmediği açık. Mevcut denetim çekirdek IRQ işleyicisi veya özel bağlayıcı betiği hakkında sonuç vermiyor.

## 2. Önceki 14 bulgunun karşılaştırması

| Önceki ID | Kaynakta görülen değişiklik | Durum |
|---|---|---|
| P44-01 | Kilit önceliği ve dört modifier kombinasyonu eklendi. | Önceki neden giderilmiş. Teslim için P45-02 |
| P44-02 | Alt+Tab ana olay döngüsünde, yakalama sonucu kontrol ediliyor. | Kaynakta giderilmiş |
| P44-03 | Bırakılan düğme başlatan düğmeyle karşılaştırılıyor. | Kaynakta giderilmiş. İptal için P45-03 |
| P44-04 | Etkin ve ondalıklı hızlar okunuyor. Oturumda hızsız tekrar denemesi var. | Kaynakta giderilmiş, fiziksel doğrulama açık |
| P44-05 | Yapay ekran işaretlenip kayıttan dışlanıyor. | Önceki neden giderilmiş. Gerçek çıkış doğrulaması için P45-04 |
| P44-06 | Önceki düzen ve otomatik kurtarma deneniyor. | Kısmi, P45-04 |
| P44-07 | Kapanış yeniden çağrılabiliyor, bekleme sekiz saniye. | Kısmi, P45-05 |
| P44-08 | Popup sayaçları ve açık pencere listesi eklendi. | Kısmi, P45-06 |
| P44-09 | Oluşturma reddinde bırakma sayısı izleniyor. | Sahiplik doğrulanmadı, P45-07 |
| P44-10 | UID, süreç durumu, ad ve varsa başlangıç zamanı kontrol ediliyor. | Seçim iyileşmiş, teslim anı için P45-08 |
| P44-11 | Çalışan hedef için alındı kaydı ve kısmi hata bildirimi eklendi. | Kısmi, P45-01 ve P45-08 |
| P44-12 | Uzak eşitlik çağrısı kaldırılmış, bağlantı karşılaştırması korumalı. | Kaynakta giderilmiş |
| P44-13 | Yalnız temizleme hedefleri SDK kontrolünden muaf. | Kaynakta giderilmiş, BUILD-07 bekliyor |
| P44-14 | Teslim sonuçları, bozuk kayıt yönetimi ve süreç içi tekrar kontrolü eklendi. | Kısmi, P45-09 ve P45-10 |

## 3. Bulgular

### [KRİTİK] P45-01 · Finder aynı bırakmayı arkadaki hedefte tekrar işleyebilir

- **Konum** [PuntaKit/PuntaFileOps.h:2150–2169](PuntaKit/PuntaFileOps.h#L2150), [2205–2209](PuntaKit/PuntaFileOps.h#L2205), [PuntaFinder/main.m:2035–2064](PuntaFinder/main.m#L2035), [PuntaTheme/PuntaTheme.m:1445–1463](PuntaTheme/PuntaTheme.m#L1445)
- **Sorun** Alıcı dosyaları işledikten sonra onay yazıyor. Gönderici 400 ms içinde onay alamazsa veya kısmi kabul varsa `NO` döndürüyor. Finder bu sonucu hedef bulunmamış gibi değerlendirip aynı koordinattaki Finder penceresini ve masaüstü öğelerini deniyor. Kısmi çöp işlemi de aynı dönüş değerini kullanıyor.
- **Olası etki / regresyon** Öndeki uygulama dosyayı açarken alttaki klasöre ayrıca aktarım başlayabilir. Kullanıcının seçmediği hedefe taşıma veya kopyalama riski var. Gerçekleşmesi pencere yerleşimine ve zamanlamaya bağlı.
- **Önerilen çözüm yönü** Hedef bulunamadı, reddedildi, bekliyor, kısmi ve tamamlandı sonuçlarını ayır. Yalnız hedef bulunmadığında başka hedef ara. İstek gönderildiğinde hedefi sabitle. Geç gelen onayı işlem kimliğiyle sonuçlandır ve temizle.
- **Test** DND-17–19

### [KRİTİK] P45-02 · WM ve MenuServer farklı dizinlerden kilit isteği işleyebilir

- **Konum** [puntawm/puntawm.h:135–145](puntawm/puntawm.h#L135), [puntawm/events.c:7–46](puntawm/events.c#L7), [PuntaKit/PuntaSecurity.h:41–58](PuntaKit/PuntaSecurity.h#L41), [PuntaMenuServer/main.m:4197–4205](PuntaMenuServer/main.m#L4197)
- **Sorun** WM mutlak bir XDG yolu varsa onu seçiyor. Dizin oluşturma ve yol uzunluğu hatalarını denetlemiyor. GNUstep tarafı sahiplik ve dizin türünü kontrol edip başka dizine dönebiliyor. Örneğin artık bulunmayan bir XDG üst dizininde WM iki kaydı da oluşturamayabilir. Kilit bayrağı ve kısayol kuyruğunun yayınlanamadığı çağırana bildirilmiyor.
- **Olası etki / regresyon** Ctrl+Alt+L algılansa bile oturum açık kalabilir. Geçerli standart dizinde sorun gözlendiğine dair kanıt yok.
- **Önerilen çözüm yönü** İki taraf için aynı dizin seçimi ve doğrulama kurallarını kullan. Yol kesilmesini, oluşturmayı ve atomik yayını denetle. İki kanal da başarısızsa kullanıcıya kilidin uygulanmadığını bildir.
- **Test** MENU-11–12 ve MENU-01

### [ORTA] P45-03 · Büyütülmüş CSD penceresi Escape ile başlangıç durumuna dönmüyor

- **Konum** [puntawm/events.c:314–320](puntawm/events.c#L314), [398–401](puntawm/events.c#L398), [646–669](puntawm/events.c#L646), [1022–1025](puntawm/events.c#L1022)
- **Sorun** İlk harekette büyütme kaldırılıyor ve `orig_x/y/w/h` yeni geometriyle değiştiriliyor. İptal bu değerleri kullanıyor. Başlangıçtaki büyütme durumu saklanmıyor. CSD boyutlandırması da büyütme bayrağını temizliyor.
- **Olası etki / regresyon** Escape veya istemcinin iptal mesajı fareyi bıraksa da pencere normal boyutta kalabilir.
- **Önerilen çözüm yönü** Başlangıç geometrisi ve büyütme durumunu hareket hesabında kullanılan değişkenlerden ayrı sakla. İptalde WM durumu ile görünür geometriyi birlikte geri yükle.
- **Test** WM-21–22

### [ORTA] P45-04 · Etkin olmayan monitör doğrulanmış ekran sayılıyor

- **Konum** [PuntaDisplayPane.m:536–548](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L536), [560–611](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L560), [659–664](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L659), [959–965](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L959), [1200–1234](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L1200)
- **Sorun** Bağlı fakat etkin geometrisi olmayan çıkış da 1024×768 başlangıç değerleriyle listeye ekleniyor. Doğrulama isim ve yapay ekran işaretini kontrol ediyor. Boş mod daha sonra `--auto` üretiyor. Geri alma sonrasında yalnızca bağlı çıkış görülmesi taramanın başarılı sayılmasına yetiyor.
- **Olası etki / regresyon** Kapalı monitör başka bir ayar uygulanırken açılabilir. Etkin görüntü yokken kurtarma başarılı sanılabilir.
- **Önerilen çözüm yönü** Bağlı ve etkin durumlarını ayır. Kapalı çıkışı açıkça koru. Kurtarmayı en az bir geçerli etkin geometriyle doğrula. Başarısız kurtarmada önceki mod adını gerçekleşmiş gibi yayımlama.
- **Test** SYS-15–16

### [ORTA] P45-05 · Son bekleme süresi dolunca CEF kapanışı yine tamamlanmayabilir

- **Konum** [PuntaCEFBridge.m:609–649](PuntaWeb/PuntaCEFBridge.m#L609), [PuntaWeb/main.m:2613](PuntaWeb/main.m#L2613), [2672–2675](PuntaWeb/main.m#L2672)
- **Sorun** Her çağrı en fazla sekiz saniye bekleyip canlı nesne kalırsa kapanıyor durumunda dönüyor. Son çağrıdan sonra ana program sonucu kontrol etmeden sıfırla çıkıyor. Sayaçların sonradan sıfırlanması sonlandırmayı kendiliğinden tetiklemiyor.
- **Olası etki / regresyon** Yavaş kapanışta profil ve alt süreç temizliği tamamlanmadan süreç çıkabilir. Önceki beş saniyelik test bu sınırı kapsamıyor.
- **Önerilen çözüm yönü** Çıkışı son kapanış bildirimiyle koordine et. Sonlandırmanın tamamlandığını çağırana bildir. Süre sınırı aşılırsa açık hata ve tanı bilgisi üret.
- **Test** WEB-18

### [ORTA] P45-06 · Popup kaydı ile kapanış listesinin alınması yarışıyor

- **Konum** [PuntaCEFBridge.m:355–371](PuntaWeb/PuntaCEFBridge.m#L355), [612–619](PuntaWeb/PuntaCEFBridge.m#L612), [853–869](PuntaWeb/PuntaCEFBridge.m#L853)
- **Sorun** Popup, çalışıyor durumunu liste kilidinden önce okuyor. Bu kontrol ile listeye ekleme arasında ana iş parçacığı kapanışa geçip listeyi kopyalayabilir. Liste yalnız ilk durum geçişinde toplanıyor.
- **Olası etki / regresyon** Sayaçta yer alan bir popup kapatma isteğini kaçırabilir ve P45-05’i tetikleyebilir. Zamanlamaya bağlı bir risk.
- **Önerilen çözüm yönü** Liste kilidi altında durumu yeniden kontrol et. Kapanış başlamışsa listeye eklemeden kilidi bırak ve popup’ı kapat. CEF çağrılarını kilit dışında tut.
- **Test** WEB-19

### [ORTA] P45-07 · İki CEF nesnesinin sahipliği tek sayaçtan çıkarılıyor

- **Konum** [PuntaCEFBridge.m:704–708](PuntaWeb/PuntaCEFBridge.m#L704), [739](PuntaWeb/PuntaCEFBridge.m#L739), [1556–1578](PuntaWeb/PuntaCEFBridge.m#L1556)
- **Sorun** Herhangi bir istemci bırakma çağrısı `cefRelsSeen` değerini artırıyor. Oluşturma reddinde bu değer hem istemci hem özel oturum bağlamı için bırakma kararını belirliyor. Sayaç hangi referansın bırakıldığını veya ayrı bağlamın sahipliğini göstermiyor.
- **Olası etki / regresyon** SDK hata yoluna bağlı olarak fazla veya eksik bırakma riski var. Bellek sızıntısı ya da çift serbest bırakma doğrulanmadı.
- **Önerilen çözüm yönü** Kullanılan CEF 150 sürümünde her iki nesnenin sahiplik sözleşmesini ayrı doğrula. Başarılı, erken reddedilen ve geç reddedilen oluşturmalarda her nesnenin referans dengesini ölç.
- **Test** WEB-20 ve WEB-15

### [ORTA] P45-08 · Finder ve Dock farklı teslim ölçütleri kullanıyor

- **Konum** [PuntaKit/PuntaFileOps.h:2126–2169](PuntaKit/PuntaFileOps.h#L2126), [2212–2222](PuntaKit/PuntaFileOps.h#L2212), [PuntaDock/main.m:861–902](PuntaDock/main.m#L861), [PuntaTheme/PuntaTheme.m:1453–1463](PuntaTheme/PuntaTheme.m#L1453)
- **Sorun** Finder’ın Dock simgesi yolu uygulama çalışsa bile doğrudan `openapp` başlatıyor. Dock’un kendi çalışan uygulama yolundaki onay akışını atlıyor. Soğuk başlatmada da görev nesnesi başarı sayılıyor. Onaylı yolda ise son süreç doğrulaması ad ve başlangıç zamanı olmadan yapılıyor. Onaydaki PID ve toplam dosya sayısı karşılaştırılmıyor.
- **Olası etki / regresyon** Aynı simgeye farklı kaynaklardan bırakma farklı sonuç verebilir. Açılmayan dosya başarılı görünebilir. PID yeniden kullanımına karşı ilk seçimdeki kontrol teslim boyunca korunmuyor.
- **Önerilen çözüm yönü** Finder ve Dock için tek teslim akışı kullan. Hedef kimliğini ve beklenen dosya sayısını onayla eşleştir. Başlatıcı çalıştıktan sonra uygulamanın kabulünü ayrıca izle.
- **Test** DND-20–21

### [ORTA] P45-09 · Tek örnek kilidi açılamadığında uygulama birincil sayılıyor

- **Konum** [PuntaSDK.h:198–211](PuntaKit/PuntaSDK.h#L198), [PuntaNotes/main.m:1164–1171](PuntaNotes/main.m#L1164)
- **Sorun** Kilit dosyası açılamazsa `PuntaHandoffPrimaryAcquired` dönüyor. Ayrıca ilk dosyayı başka sürece gönderen Notes kalan her dosya için kilidi yeniden almayı deniyor. Birincil süreç arada kapanırsa yeni edinilen kilit sonucu döngüde işlenmiyor.
- **Olası etki / regresyon** Birden fazla birincil süreç açılabilir. Çoklu dosya isteğinde arada kalan dosya açılmadan ikinci süreç başarıyla çıkabilir.
- **Önerilen çözüm yönü** Açma hatasını kilit ediniminden ayır. Yalnız gerçek kilit çekişmesinde teslim yoluna gir. Çoklu isteği tek karar altında işle veya birincil rolü devralınca kalan dosyaları yerelde aç.
- **Test** SYS-17–18

### [DÜŞÜK] P45-10 · Tüketilen istek anahtarları süreç boyunca birikiyor

- **Konum** [PuntaSDK.h:121–145](PuntaKit/PuntaSDK.h#L121), [157–191](PuntaKit/PuntaSDK.h#L157)
- **Sorun** Başarıyla silinen veya ayrılan kayıtların inode ve yol anahtarları da statik kümeye ekleniyor. Küme temizlenmiyor. Silme ve yeniden adlandırmanın birlikte başarısız olduğu kayıtlar için koruma yalnız süreç ömrüyle sınırlı.
- **Olası etki / regresyon** Uzun oturumda bellek tüketimi toplam istek sayısıyla büyür. Diskte kalmış istek yeniden başlatma sonrasında tekrar işlenebilir.
- **Önerilen çözüm yönü** Yalnız kuyrukta kalmış kayıtları izle. Kaybolan anahtarları temizle. Yeniden başlatma garantisi gerekiyorsa kalıcı işlem kimliğiyle tekrarları ayır.
- **Test** SYS-19–20

## 4. Denetimde yapılan kontroller

| Kontrol | Sonuç ve sınır |
|---|---|
| Git farkı ve izlenen dosyaların durumu | Başlangıçta izlenen dosyalarda yerel değişiklik yoktu. 44. rapor hariç kaynak farkı için `git diff --check` geçti. |
| WM sözdizimi | `gcc -fsyntax-only -Wall -Wextra -I/usr/include/cairo -idirafter iso/work/chroot/usr/include puntawm/{main,events,client,render}.c` geçti. Beş kullanılmayan parametre uyarısı vardı. XRandR başlığı için mevcut ISO çalışma ağacından yararlanıldı. Bağlama yapılmadı. |
| Oturum ve kurulum betikleri | `bash -n` ile [vm/punta-session](vm/punta-session) ve [vm/install_punta.sh](vm/install_punta.sh) geçti. |
| 44. rapora eklenen beş kaynak kontrolü | [tests/run_tests.py:1034–1102](tests/run_tests.py#L1034) içindeki beş koşul kaynak metinleri üzerinden ayrı değerlendirildi. Beşi de doğru döndü. Tam test betiği çalıştırılmadı. |
| GNUstep, CEF, grafik oturumu, bellek denetimi, ISO ve fiziksel GPU | Çalıştırılmadı. Önceki ISO’dan bu sürüme sonuç aktarılmadı. |

Kaynak kontrolleri belirli sembollerin, ifadelerin ve bazı yorumların varlığına bakıyor. Örneğin `cefRelsSeen` değişkeninin bulunması referans dengesini kanıtlamıyor. Sürüm kararı için aşağıdaki davranış testleri gerekiyor.

## 5. Ek kabul testleri

[43. rapordaki 60](Punta-Inceleme-43.md) ve [44. rapordaki 24](Punta-Inceleme-44.md) senaryoya 18 test eklendi. **Toplam 102 davranış testi planlandı. Bu incelemede hiçbiri çalıştırılmadı.** Aşağıdaki sonuçlar kabul ölçütleridir.

| Kimlik | Senaryo | Kabul ölçütü |
|---|---|---|
| DND-17 | Öndeki uygulama arkasına Finder klasörü yerleştir. Onayı 600 ms geciktir. | Yalnız öndeki uygulama işler. Kaynak ve arkadaki klasör değişmez. |
| DND-18 | Öndeki uygulama iki dosyadan birini kabul etsin. | Kısmi sonuç görünür, başka hedef denenmez. |
| DND-19 | Geçici dosyaların bir bölümünü çöpe taşıma başarısız olsun. | Başarısız öğeler yerinde kalır, başka hedefe aktarılmaz. |
| DND-20 | Çalışan uygulamanın simgesine Finder ve Dock yollarından ayrı ayrı bırak. | Tek alıcı aynı dosya bazlı sonucu bildirir. |
| DND-21 | Başlatıcı çalışsın fakat uygulama dosyayı reddetsin. Ayrı denemede yanlış PID veya toplam içeren onay kullan. | İki durumda da başarı bildirilmez. |
| MENU-11 | Ayrılmış oturumda artık mevcut olmayan XDG üst diziniyle kilit iste. | Her iki süreç aynı geçerli dizini seçer ve kilit doğrulanır. |
| MENU-12 | İki bildirim kanalının da yazılamadığı durumu benzet. | Sessiz başarısızlık olmaz, kilit durumu açıkça bildirilir. |
| WM-21 | Büyütülmüş CSD penceresini sürükle ve Escape kullan. | İlk geometri, büyütme bayrağı ve geri yükleme boyutu korunur. |
| WM-22 | Büyütülmüş CSD penceresinde boyutlandırmayı istemci iptal mesajıyla bitir. | Başlangıç durumu geri gelir ve fare serbest kalır. |
| SYS-15 | İkinci monitör bağlı fakat kapalıyken ana ekran ayarını değiştir. | Kapalı çıkış kendiliğinden etkinleşmez. |
| SYS-16 | Kurtarma sorgusunda bağlı fakat etkin geometrisi olmayan çıkışlar döndür. | Kurtarma başarı sayılmaz, kullanılabilir düzen yeniden denenir. |
| SYS-17 | Geçici profilde kilit dosyası açma hatası benzet. | Kilit alınmış kabul edilmez ve ikinci birincil süreç başlamaz. |
| SYS-18 | Üç Notes dosyasının ilk tesliminden sonra birincil süreci kapat. | Kalan dosyalar devralınır veya teslim edilemeyenler açıkça bildirilir. |
| SYS-19 | Uzun ömürlü alıcıya 10.000 kısa istek gönder. | Başarıyla temizlenen kayıtlar bellekte birikmez. |
| SYS-20 | Silme ve yeniden adlandırma hatasından sonra alıcıyı yeniden başlat. | Önceden tüketilen istek ikinci kez açılmaz. |
| WEB-18 | Son kapanış çağrısının sekiz saniyelik sınırını aşan bir istemci benzet. | Sonlandırma bir kez tamamlanır veya kapanış hatası açıkça raporlanır. |
| WEB-19 | Popup durum kontrolü ile liste kaydı arasına kontrollü kapanış yerleştir. | Popup kapanır, iki sayaç da sıfıra iner. |
| WEB-20 | Normal ve özel oturumda oluşturmayı farklı aşamalarda reddet. | İstemci ve bağlam sayaçları ayrı ayrı dengelenir, geçersiz bellek erişimi görülmez. |

## 6. Düzeltme yapacak AI için kurallar ve sıra

Önceki iki raporun çalışma kuralları geçerlidir. Bu belge kaynak değişikliği veya test çalıştırma yetkisi vermez. Yetki verilen sonraki çalışmada şu sırayı izleyin.

1. **P0 · P45-01 ve P45-02.** İlk olarak ayrılmış grafik oturumunda geç onay ve kilit teslim hatasını kaydedin. Gerçek kullanıcı dosyaları ve oturumu üzerinde hata benzetmeyin.
2. **P1 · P45-03 ve P45-04.** İlk pencere durumunu ve çıkışların etkinlik bilgisini ayrı koruyun. İptal sonrası görünür geometriyi ve WM bayraklarını birlikte denetleyin.
3. **P1 · P45-05–07.** CEF sayaçlarını nesne türü ve olay sırasıyla kaydedin. Sabit bekleme süresini artırarak veya sözleşmesi doğrulanmamış bırakma çağrıları ekleyerek sorunu kapatmayın.
4. **P1 · P45-08 ve P45-09.** Tek teslim işleminde tek hedef kullanın. İstek kimliği, alıcı kimliği ve dosya sonuçlarını birlikte doğrulayın.
5. **P2 · P45-10.** Uzun oturum ve yeniden başlatma davranışlarını ayrı ölçün.
6. **Kabul.** Her bulgu için eski ve yeni sürüm, ortam, test kimliği, başarılı deneme sayısı, kanıt ve kalan riski kaydedin. Geçti, kaldı, engellendi ve çalıştırılmadı durumlarını ayırın. WEB-10–12 ve WEB-17 ile fiziksel video doğrulamasını ayrıca raporlayın.

Bu denetimde yalnızca rapor dosyası oluşturuldu. Kaynak kodu, testler ve ISO değiştirilmedi.
