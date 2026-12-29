# Punta OS · 44. teknik denetim raporu

**İncelenen sürüm** `9c87530df60f24eff7d36f843bae1216f881453c`  
**Karşılaştırma** `b8abe2e` · [43. inceleme, çalışma kuralları ve 60 kabul testi](Punta-Inceleme-43.md)  
**Yöntem** Salt okunur statik kod ve regresyon analizi

## 1. Karar ve kapsam

**2 kritik, 9 orta ve 3 düşük öncelikli bulgu açık.** Sürüm onayından önce özellikle sürükleme sırasında ekran kilidinin çalıştığı ve Alt+Tab işleminin pencere yöneticisini beklemede bırakmadığı gösterilmeli.

Karşılaştırmada 43. rapor dahil 15 dosyada 899 satır eklendi ve 302 satır çıkarıldı. Denetim sırasında izlenen dosyalarda commit edilmemiş değişiklik yoktu. Taşıma ve boyutlandırma ana olay döngüsüne taşınmış. Menü hedefi, dosya teslimi, ekran düzeni ve CEF kapanışı için ek doğrulama gerekiyor.

Önem derecesi olası etkiyi gösterir. Bulguların çalışma zamanındaki sonuçları bu incelemede gözlenmedi. Özellikle P44-09 ve P44-12 doğrulanması gereken risklerdir. YouTube tam ekran durmasının nedeni ve güncel sürümdeki durumu açık kalıyor.

## 2. Önceki 16 bulgunun durumu

| Kimlik | Konu | Kaynak incelemesi |
|---|---|---|
| F01 | Fare yakalama başarısızlığı | Yakalama ve düğme kontrolleri eklendi. |
| F02 | Taşıma ve boyutlandırmada iç döngüler | Ana olay döngüsüne geçildi. Alt+Tab ayrı değerlendirildi. |
| F03 | X11 özellik uzunluğu | Biçim ve öğe sayısı kontrolleri mevcut. |
| F04 | Kısayol kaybı | Kısmi. Kuyruk eklendi, kilit isteği kuyruğa ulaşmadan atlanabiliyor. |
| F05 | Menü ve istemci hedefi | Kısmi. Birlikte yayımlama var, proxy karşılaştırması açık. |
| F06 | CEF oluşturma ve geç callback | Kısmi. Başarısızlık yolu eklendi, sahiplik doğrulanmalı. |
| F07 | CEF kapanışı | Kısmi. Ana döngü çalışıyor, zaman aşımı ve popup takibi açık. |
| F08 | Bellek ayırma | İncelenen ayırmalarda NULL kontrolleri mevcut. |
| F09 | Dock üzerinden çoklu teslim | Kısmi. Tek PID seçiliyor, kimlik doğrulaması eksik. |
| F10 | Sürükle-bırak sonucu | Kısmi. Kaynak maskesi dikkate alınıyor, teslim doğrulanmıyor. |
| F11 | Hareket birleştirme | Kuyruk başındaki ardışık hareketlerle sınırlandı. |
| F12 | Ekran düzeni | Kısmi. Komut sonucu izleniyor, yeniden sorgulama ve geri alma eksik. |
| F13 | Sinyal işleyicisi | Önceki yığın izi çağrıları kaldırıldı. |
| F14 | CEF SDK seçimi | Kısmi. Tam SDK ölçütleri ortaklaştırıldı, temizleme yolu açık. |
| F15 | İlk nesne dosyasına göre derleme | Tüm nesneler ortak başlık zamanı ile karşılaştırılıyor. |
| F16 | Dosya isteği kuyruğu | Kısmi. UTF-8 kontrolü iyileştirildi, dosya işlemlerinin sonuçları eksik. |

Yedi bulgunun temel düzeltmesi kaynakta mevcut. Dokuz bulgu kısmen giderilmiş. Çalışma zamanı kabulü ayrıca yapılmalı.

## 3. Teknik bulgular

### [KRİTİK] P44-01 · Pencere sürüklenirken ekran kilidi isteği atlanıyor

- **Konum** [puntawm/events.c:844–845](puntawm/events.c#L844), [893–895](puntawm/events.c#L893), [puntawm/main.c:180–181](puntawm/main.c#L180)
- **Sorun** `KeyPress` işleyicisi `mr_state.mode != MR_NONE` durumunda kilit kontrolüne gelmeden çıkıyor. Ctrl+Alt+L yalnızca `ControlMask | Mod1Mask` ile kaydediliyor. Num Lock ve Caps Lock ek maske oluşturduğunda olay WM’ye ulaşmayabilir.
- **Olası etki / regresyon** Kullanıcı kilit istediği halde oturum açık kalabilir. Aynı erken çıkış sürükleme sırasında Escape ve diğer WM kısayollarını da engelliyor.
- **Önerilen çözüm yönü** Kilit isteğini genel sürükleme filtresinden önce işle. Yakalamayı bırak ve kilidi başlat. Kilit tuşu maskelerini destekle. Escape için açık iptal davranışı tanımla.
- **Test** WM-13–15, WM-20, MENU-01

### [KRİTİK] P44-02 · Alt+Tab ana olay döngüsünü bekletiyor

- **Konum** [puntawm/events.c:391–450](puntawm/events.c#L391), `show_alttab_hud()`
- **Sorun** `XGrabKeyboard()` sonucu kontrol edilmiyor. İç döngü `XMaskEvent` ile yalnız tuş olaylarını bekliyor. Beklenen çıkış olayı gelmezse süre sınırı yok.
- **Olası etki / regresyon** Pencere açılışı, kapanışı ve XRandR değişiklikleri gecikebilir. Klavye yakalaması başarısızsa WM uzun süre yanıtsız kalabilir. Tam kilitlenme henüz gözlenmedi.
- **Önerilen çözüm yönü** Yakalama sonucunu denetle. Alt+Tab seçimini ana döngüde XID üzerinden izle. İptal, hedef kaybı ve ekran değişikliklerinde edinilmiş yakalamayı ve seçim penceresini temizle.
- **Test** WM-16–18

### [ORTA] P44-03 · Başka bir fare düğmesi sürüklemeyi bitirebilir

- **Konum** [puntawm/events.c:321–359](puntawm/events.c#L321), [563–569](puntawm/events.c#L563)
- **Sorun** Başlangıçta ilk üç düğmeden herhangi birinin basılı olması yeterli. Başlatan düğme saklanmıyor ve her `ButtonRelease` işlemi tamamlıyor.
- **Olası etki / regresyon** Sol düğmeyle taşırken sağ düğmeyi bırakmak pencereyi erken sabitleyebilir. Tekerlek olayları da sınanmalı.
- **Önerilen çözüm yönü** Başlatan düğmeyi `MoveResizeState` içinde sakla. Eşleşen bırakma olayında işlemi tamamla.
- **Test** WM-19, WM-12

### [ORTA] P44-04 · Yenileme hızı yeniden taramada kayboluyor

- **Konum** [PuntaDisplayPane.m:528–602](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L528), [879–881](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L879), [903–924](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L903), [vm/punta-session:350](vm/punta-session#L350) ve [391](vm/punta-session#L391)
- **Sorun** `_scanXrandr` her çıkışın `rate` alanını boş başlatıyor. Yıldızlı satırdan yalnız çözünürlüğü alıyor. Ayar uygulandıktan sonra yeniden taranan bu dizi kaydediliyor. Oturum betiği boş değer için `--rate` kullanmıyor.
- **Olası etki / regresyon** Seçilen 75, 120 veya 144 Hz sonraki oturumda korunmayabilir. Birden fazla ekranın ayrı hızları kaybolabilir.
- **Önerilen çözüm yönü** Her çıkışın yıldızla işaretlenen etkin frekansını ondalık hassasiyetiyle ayrıştır ve doğrulanan değeri kaydet.
- **Test** SYS-09–11

### [ORTA] P44-05 · Başarısız sorgu varsayılan ekranı kalıcılaştırabilir

- **Konum** [PuntaDisplayPane.m:603–617](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L603), [879–885](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L879)
- **Sorun** Tarama geçerli çıkış bulamazsa 1024×768 boyutlu `Virtual-1` ekleniyor. Önceki ayar komutu başarılıysa sonraki sorgu başarısız olsa bile bu sonuç yayımlanıp kaydedilebiliyor.
- **Olası etki / regresyon** Gerçek düzenin üzerine yanlış veri yazılabilir. Dock ve menü hatalı konuma yerleşebilir.
- **Önerilen çözüm yönü** Tarama başarısını ayrı döndür. Arayüzdeki varsayılan görünümü kalıcı kayıttan ayır. Sorgu başarısızsa son doğrulanmış düzeni koru.
- **Test** SYS-12, SYS-03

### [ORTA] P44-06 · Çözünürlüğü geri alma sonucu denetlenmiyor

- **Konum** [PuntaDisplayPane.m:1051–1064](PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m#L1051)
- **Sorun** `onRevertResolution:` onay penceresini kapatıyor ve önceki düzen için `_applyLayout:` dönüşünü kullanmadan tamamlanma işlemini planlıyor.
- **Olası etki / regresyon** Onay sırasında monitör çıkarılırsa önceki düzen uygulanamayabilir ve kullanıcı kullanılabilir görüntüden yoksun kalabilir.
- **Önerilen çözüm yönü** Geri alma sonucunu kontrol et. Gerekirse bağlı çıkışlarda desteklenen bir düzene dön, sonucu doğrula ve hatayı bildir.
- **Test** SYS-13

### [ORTA] P44-07 · Zaman aşımı CEF sonlandırmasını kalıcı olarak atlayabiliyor

- **Konum** [PuntaCEFBridge.m:562–584](PuntaWeb/PuntaCEFBridge.m#L562), [PuntaWeb/main.m:2596–2614](PuntaWeb/main.m#L2596), [2672](PuntaWeb/main.m#L2672)
- **Sorun** Üç saniye sonra canlı istemci varsa işlev `cef_shutdown()` çağrılmadan dönüyor. Önceden değiştirilen `gCefInitialized` ve `gCefShuttingDown` sonraki çağrının tamamlanmasını engelliyor.
- **Olası etki / regresyon** Ana süreç profil yazma, alt süreç ve GPU kaynaklarının kontrollü kapanışı tamamlanmadan çıkabilir.
- **Önerilen çözüm yönü** Çalışıyor, kapanıyor ve kapandı durumlarını ayır. Son istemci kapandığında uygun iş parçacığında tek sonlandırma yap. Zaman aşımını kaydet ve bekleyen kapanışın tamamlanabilmesini sağla.
- **Test** WEB-13, WEB-05–08

### [ORTA] P44-08 · CEF popup istemcileri canlı istemci sayacında yok

- **Konum** [PuntaCEFBridge.m:698–724](PuntaWeb/PuntaCEFBridge.m#L698), [817–845](PuntaWeb/PuntaCEFBridge.m#L817), [1214–1218](PuntaWeb/PuntaCEFBridge.m#L1214)
- **Sorun** Normal istemcilerin artırdığı `gCefLiveClients` sayacı OAuth ve `window.opener` için kullanılan `PuntaPopupCefClient` nesnelerini kapsamıyor.
- **Olası etki / regresyon** Popup hâlâ açıkken sayaç sıfıra ulaşabilir. Gerçek kapanış sırası ölçülmeli.
- **Önerilen çözüm yönü** Popup oluşturma ve kapanış bildirimlerini de izle. Sonlandırma kararına bütün tarayıcıları dahil et.
- **Test** WEB-14

### [ORTA] P44-09 · CEF oluşturma reddinde referans sahipliği belirsiz

- **Konum** [PuntaCEFBridge.m:1423–1441](PuntaWeb/PuntaCEFBridge.m#L1423)
- **Sorun** Oluşturma öncesinde `pcc_add_ref` çağrılıyor. Reddedilen istekte uygulama bir kez `pcc_release` çağırıyor. CEF 150’nin hata yolunda devraldığı referansı bırakıp bırakmadığı bu incelemede doğrulanmadı.
- **Olası etki / regresyon** Referans kalırsa canlı istemci sayacı düşmeyebilir ve P44-07 tetiklenebilir. Bellek sızıntısı kesinleşmedi.
- **Önerilen çözüm yönü** Kullanılan SDK’nın sahiplik sözleşmesini doğrula. Başarılı ve reddedilen oluşturmalarda referansları ölç. Çift serbest bırakma riskinden dolayı kanıt olmadan ikinci bir bırakma çağrısı ekleme.
- **Test** WEB-15, WEB-01–02

### [ORTA] P44-10 · Dock eski veya yanlış PID seçebilir

- **Konum** [PuntaDock/main.m:807–836](PuntaDock/main.m#L807), [920–930](PuntaDock/main.m#L920), [594 ve devamı](PuntaDock/main.m#L594)
- **Sorun** Yeni çözümleyici pencere kayıtlarındaki ada ve `kill(pid, 0)` sonucuna dayanıyor. Bu kontrol güncel sürecin uygulama kimliğini ve zombi durumunu doğrulamıyor. Aynı dosyadaki `puntaFirstAlivePidForProcName` daha kapsamlı kontroller içeriyor.
- **Olası etki / regresyon** Çökme sonrası kalan kayıt, yeniden kullanılan PID veya zombi süreç yüzünden dosya ilgisiz bir alıcıya gidebilir veya açılmayabilir.
- **Önerilen çözüm yönü** Ortak doğrulama kullan. UID, gerçek süreç adı, süreç durumu ve mümkünse başlangıç zamanını kontrol et.
- **Test** DND-13–14, DND-02–03

### [ORTA] P44-11 · Sürükle-bırak sonucu gerçek teslimi göstermiyor

- **Konum** [PuntaDock/main.m:899–944](PuntaDock/main.m#L899), [PuntaTheme.m:1389–1417](PuntaTheme/PuntaTheme.m#L1389)
- **Sorun** Bildirimin gönderilmesi, başlatıcı görevin oluşması veya çöp işleminde tek dosyanın taşınması başarı sayılıyor. Alıcı, dosya açma çağrılarının sonuçlarını değerlendirmiyor.
- **Olası etki / regresyon** Dosyaların bir kısmı veya tamamı açılmadan başarılı işlem bildirilebilir.
- **Önerilen çözüm yönü** İstek kimliği ve dosya bazında alıcı sonucu kullan. Kısmi başarıyı ayrı bildir. Uygulama başlatma ile dosya kabulünü ayrı izle.
- **Test** DND-15–16, DND-07–10

### [DÜŞÜK] P44-12 · Menü istemcisi karşılaştırmasında uzak çağrı riski

- **Konum** [PuntaMenuServer/main.m:3665–3689](PuntaMenuServer/main.m#L3665)
- **Sorun** Bekleyen bağlantı kontrol edildikten sonra `[activeClient isEqual: pendingClient]` istisna koruması dışında çağrılıyor. GNUstep proxy nesnesinin bu karşılaştırmayı uzaktan gerçekleştirip gerçekleştirmediği doğrulanmalı.
- **Olası etki / regresyon** Uygulama kapanırken menü geçişi gecikebilir veya istisna oluşabilir.
- **Önerilen çözüm yönü** Yerel, kararlı bir istemci kimliği kullan. Gereken uzak çağrılarda bağlantı kopmasını işle.
- **Test** MENU-07–10, özellikle karşılaştırma anında bağlantı kopması

### [DÜŞÜK] P44-13 · CEF SDK denetimi temizleme hedefini engelliyor

- **Konum** [PuntaWeb/GNUmakefile:8–11](PuntaWeb/GNUmakefile#L8), [vm/install_punta.sh:107–125](vm/install_punta.sh#L107)
- **Sorun** SDK bulunmazsa Makefile ayrıştırılırken hata oluşuyor. Bu kontrol `clean` için de geçerli. Kurulum betiği aday SDK seçimini tamamlamadan temizleme çağrısı yapıyor.
- **Olası etki / regresyon** SDK taşındığında veya kaldırıldığında Web derleme kalıntıları standart hedefle temizlenemeyebilir.
- **Önerilen çözüm yönü** SDK zorunluluğunu SDK kullanan hedeflerle sınırla. Gerekirse SDK seçimini temizleme öncesine al.
- **Test** BUILD-07, BUILD-01–03

### [DÜŞÜK] P44-14 · Dosya açma kuyruğunda hata sonuçları eksik

- **Konum** [PuntaSDK.h:124–145](PuntaKit/PuntaSDK.h#L124), [178–195](PuntaKit/PuntaSDK.h#L178)
- **Sorun** Bozuk kaydı ayıran `rename` ve tüketilen kaydı silen `unlink` denetlenmiyor. Yayınlama hatası kayda geçse bile çağıran başarılı kuyruk teslimini yalnız bildirimden ayıramıyor.
- **Olası etki / regresyon** Silinemeyen kayıt yeniden işlenebilir. Alıcı hazır değilken yayınlanamayan istek kaybolabilir. Günlükte başarısız taşıma başarılı görünebilir.
- **Önerilen çözüm yönü** Dosya işlemlerini doğrula. Kuyruğa alındı, yalnız bildirim gönderildi ve teslim başarısız sonuçlarını ayır. Yeniden denemede yinelenen teslimi önle.
- **Test** SYS-14, SYS-07–08

## 4. Mimari değerlendirme ve öncelik

| Aşama | Bulgular | Öncelik ve kabul ölçütü |
|---|---|---|
| 1 | P44-01–03 | P0 · Kilit isteği korunur, Alt+Tab ana döngüyü durdurmaz, doğru düğme işlemi bitirir. |
| 2 | P44-04–06 | P1 · Etkin ekran düzeni ve hız korunur, geri alma doğrulanır. |
| 3 | P44-07–09 | P1 · CEF normal ve popup pencereleri kontrollü kapatır, referanslar dengelenir. |
| 4 | P44-10–11 | P1 · Dock tek doğru alıcıyı seçer, gerçek dosya sonucu bildirilir. |
| 5 | P44-12–14 | P2 · Menü bağlantı kaybı, SDK olmadan temizleme ve kuyruk hataları yönetilir. |
| 6 | Tüm modüller | 84 kabul testi ve uygun fiziksel donanımda doğrulama |

Notes çoklu dosya desteği ve ortak başlıkların derleme kontrolü iyileşti. Sinyal işleyicisinden önceki yığın izi çağrıları kaldırıldı. İncelenen değişikliklerde yeni bir tampon taşması veya serbest bırakılmış belleğe erişim doğrulanmadı. İncelenen yollar Linux kullanıcı alanında çalışıyor. Çekirdek IRQ veya özel bağlayıcı betiği kaynaklı bir hata saptanmadı.

## 5. Ek kabul ve regresyon testleri

[43. rapordaki 60 test](Punta-Inceleme-43.md) korunur. Aşağıdaki 24 yeni senaryo ile toplam 84 test planlanmıştır. **Bu denetimde hiçbiri çalıştırılmadı.** Tablodaki sonuçlar kabul ölçütleridir.

| Kimlik | Senaryo | Beklenen sonuç |
|---|---|---|
| WM-13 | Pencere taşırken Ctrl+Alt+L | Oturum kilitlenir ve açılışta kimlik doğrulaması gerekir. |
| WM-14 | Boyutlandırırken Ctrl+Alt+L | Fare yakalaması bırakılır ve oturum kilitlenir. |
| WM-15 | Num Lock ve Caps Lock için dört açık ve kapalı kombinasyonu dene. | Kilit her durumda çalışır. |
| WM-16 | Alt+Tab sırasında seçili uygulamayı kapat. | WM olayları işler, kapanan hedefe odak vermez. |
| WM-17 | Alt+Tab sırasında klavye yakalamasını başarısız kıl. | WM beklemeye girmez ve seçim penceresi temizlenir. |
| WM-18 | Alt+Tab sırasında bir ekranı kaldır. | Menü ve pencere düzeni güncellenir. |
| WM-19 | Sol düğmeyle sürüklerken sağ düğmeyi bırak ve tekerleği dene. | Sol düğme bırakılana kadar taşıma sürer. |
| WM-20 | Sürükleme sırasında Escape kullan. | İşlem iptal edilir, yakalama kalmaz. |
| SYS-09 | 144 Hz seç ve yeniden oturum aç. | Etkin 144 Hz ayarı korunur. |
| SYS-10 | İki ekranda 60 ve 120 Hz kullan. | İki frekans bağımsız korunur. |
| SYS-11 | 59,94 Hz destekleyen ekran kullan. | Etkin frekans doğru okunur ve kaydedilir. |
| SYS-12 | Ayar uygulandıktan sonraki XRandR sorgusunu başarısız kıl. | Varsayılan ekran kalıcı ayarlara yazılmaz. |
| SYS-13 | Çözünürlük onayı sırasında monitör çıkar ve süreyi geçir. | Kullanılabilir görüntü geri gelir. |
| SYS-14 | Tüketilen kuyruk kaydının silinememesini benzet. | Aynı istek yeniden teslim edilmez, hata görünürdür. |
| WEB-13 | CEF kapanışını beş saniye geciktir. | Kapanış tamamlanır, süreç erken çıkmaz. |
| WEB-14 | OAuth popup açıkken Web’i kapat. | Bütün tarayıcılar kontrollü kapanır. |
| WEB-15 | Tarayıcı oluşturmayı art arda 100 kez reddet. | Canlı istemci sayacı başlangıç değerine döner. |
| WEB-16 | Uyuyan sekmeyi hızla yeniden etkinleştir. | Eski callback yeni tarayıcıyı bozmaz. |
| WEB-17 | YouTube tam ekrandayken Alt+Tab ile çıkıp geri dön. | Video kareleri, ses ve giriş olayları çalışmaya devam eder. |
| DND-13 | Eski pencere kaydı ve yeniden kullanılan PID ile bırakma dene. | Yanlış süreç dosya almaz. |
| DND-14 | Zombi sürece ait kaydı hedef olarak sun. | Geçersiz hedef reddedilir. |
| DND-15 | Üç geçici dosyadan yalnız ikisinin taşınabilmesini sağla. | Kısmi başarı ve başarısız dosya bildirilir. |
| DND-16 | Dosya açmayı desteklemeyen uygulamaya bırak. | Başarı bildirilmez. |
| BUILD-07 | SDK bulunmayan ayrılmış çalışma kopyasında Web temizleme hedefini çağır. | Eski derleme çıktıları temizlenebilir. |

[tests/run_tests.py:963](tests/run_tests.py#L963) hareket birleştirme denetimi kaynakta belirli ifadeleri arıyor. Olay sırası ayrıca gerçek grafik oturumunda ölçülmeli. Tam ekran deneyinde ağ tamponlaması, oynatma zamanı, sunulan kareler, ses ve odak olayları aynı zaman çizelgesinde kaydedilmeli.

## 6. Düzeltme yapacak AI için ek kurallar

[43. rapordaki 18 çalışma kuralı](Punta-Inceleme-43.md) geçerlidir. Aşağıdaki kurallar ileride yetki verilen düzeltme çalışması içindir.

1. WM içinde yeni engelleyici olay döngüsü oluşturma.
2. Alt+Tab, taşıma ve boyutlandırmayı ana olay döngüsünde yönet.
3. Geçici GUI durumlarında ekran kilidi isteğini koru.
4. Fare işlemini başlatan düğmenin kimliğini sakla.
5. XRandR sorgu başarısızlığını geçerli düzen olarak kabul etme.
6. Yenileme hızı bilgisini silerek hatayı gizleme.
7. CEF yaşam döngüsünde popup ve normal tarayıcıların tamamını izle.
8. Referans sahipliğini doğrulamadan ek `release` çağrısı koyma.
9. Zaman aşımında CEF kapanışını sessizce atlama.
10. PID doğrulamasını yalnız `kill(pid, 0)` sonucuna dayandırma.
11. Dosya tesliminde kısmi ve tam başarıyı ayır.
12. Kaynak metni kontrollerini davranış testleriyle destekle.
13. Donanım hızlandırmasını veya çalışan özellikleri kapatarak regresyonları gizleme.
14. Her düzeltmeden sonra bağlantılı eski kabul testlerini de çalıştır.
15. Çalıştırılmamış testleri başarılı gösterme.

## 7. Denetim kaydı

| İşlem | Sonuç |
|---|---|
| Git farkı ve önceki 16 bulgunun kaynak karşılaştırması | Tamamlandı |
| `bash -n vm/install_punta.sh` | Geçti |
| Kaynak değişikliklerinde `git diff --check` | Geçti |
| GNUstep derlemesi, ASan ve UBSan | Çalıştırılmadı |
| Grafik oturumu ve 84 kabul testi | Çalıştırılmadı |
| QEMU, ISO ve fiziksel GPU | Çalıştırılmadı |

İnceleme salt okunur yürütüldü. Ardından kullanıcının talebiyle yalnızca bu rapor kaydedildi. Kaynak kodu değiştirilmedi.
