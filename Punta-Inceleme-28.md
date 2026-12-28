# Punta OS · 28. inceleme

20 Aralık 2026 · `7cafd51` · [Önceki inceleme](Punta-Inceleme-27.md)

**Yayın önerisi** — Yeni EGL yolunu varsayılan olarak dağıtmadan önce tampon boyutu hatasını düzeltin ve çalışma sırasında görüntüleme hatalarından dönüşü doğrulayın. İnceleme son değişikliklere, oturum taşımasına, kurulum betiğine ve proje testlerine odaklandı.

## 1. Yüksek · PuntaWeb yanlış boyutta bellek tamponunu yeniden kullanabilir

[PuntaWeb/main.m](PuntaWeb/main.m) satır 1466–1469, 1536–1576 ve 1620–1624. EGL karesi geldiğinde kod, SHM için ayrılmış pixelBuf ve frameRep nesnelerini koruyor ancak bunların boyutunu izleyen bufW ve bufH değerlerini EGL boyutlarıyla değiştiriyor. Sonraki SHM karesi EGL ile aynı boyuttaysa yeniden ayırma kontrolü eski tamponu yeterli sayıyor. Daha büyük görüntünün kopyalanması ayrılmış alanı aşabilir.

Bu bulgu kaynak incelemesine dayanıyor. Aynı görünümde bu sırayla farklı kare türlerinin gelmesi fiziksel GPU üzerinde doğrulanmadı. SHM boyutlarını yalnızca başarılı SHM tahsisinde güncelleyin. Boyut değişimi sırasında iki görüntüleme yolu arasında geçişi AddressSanitizer ile sınayın.

## 2. Yüksek · Kalıcı EGL hatasında görüntü geri gelmeyebilir

[PuntaWeb/main.m](PuntaWeb/main.m) satır 444–477, 1458–1476 ve 4790–4806. makeCurrent veya swap başarısız olunca yüzey temizleniyor. Sonraki karede yeniden oluşturma deneniyor. Ancak etkin kare işleyicisi çizim sonucunu kullanmadan kareyi tamamlıyor. Kalıcı arızada yazılım moduna geçiş yok. Ayrıca doku aktarımı ve çizim için GL hata denetimi yok. Başarılı swap tek başına içeriğin çizildiğini doğrulamıyor.

Ardışık hataları sayın ve sınır aşılınca sekme durumunu koruyarak yazılım modunda yeniden başlatma sunun. Geçici hata, kalıcı hata ve sürücü bağlamının kaybını ayrı sınayın. Mevcut elle başlatma seçeneği PUNTA_WEB_SOFTWARE=1. Satır 4777 değişkenin varlığını denetlediğinden 0 değeri de GPU yolunu kapatıyor.

## 3. Orta · Ayar taşıması göreli bağlantıyı bozuyor

[vm/punta-session](vm/punta-session) satır 27–45 ve 89–95. Geçici HOME altında gerçek taşıma işlevleriyle tekrarlandı. PuntaWeb/data/link başlangıçta ../bookmarks.plist üzerinden okunabiliyordu. Taşıma yer imlerini Preferences/PuntaWebBookmarks.plist olarak yeniden adlandırdı, bağlantı ise eski göreli hedefi korudu. [Deney kaydı](Punta-Inceleme-28/tasima.txt) dosyanın kaldığını ve bağlantının bozulduğunu gösteriyor.

Taşınan hedeflerin yeni yollarını eşleyin. Hedefi doğrulanamayan bağlantıyı yedekte tutup kullanıcıya bildirin. Testte taşıma öncesi ve sonrası bağlantı üzerinden okunan içeriği karşılaştırın.

## 4. Orta · Yükseltmede render grubu üyeliği fazla geniş ve hatalar sessiz

[PuntaInstaller/punta-install-backend](PuntaInstaller/punta-install-backend) satır 822–837. Her iki yükseltme dalında da 1000–65533 arasındaki tüm yerel hesaplar seçiliyor. Bu aralıkta oturum açmayan hizmet hesapları da bulunabilir. Grup yoksa işlem atlanıyor, usermod hataları bastırılıyor. Böylece yükseltme başarılı görünürken amaçlanan kullanıcı GPU erişiminden yoksun kalabilir.

Hedef masaüstü hesaplarını açıkça belirleyin, üyeliği işlemden sonra doğrulayın ve başarısızlıkları kurulum günlüğüne yazın. Gerçek kullanıcı veya grup ayarları değiştirilmedi.

## 5. Test kapsamı ve sürüm doğrulaması

- [Normal](Punta-Inceleme-28/normal.txt) ve [strict](Punta-Inceleme-28/strict.txt) çalıştırmalarında 114’er kontrol geçti. Web için 20, MenuServer için 26 derleyici uyarısı var. [Test betiği](tests/run_tests.py) satır 438 ve 945 sözdizimini ve uygulama dizinlerini kontrol ediyor. MAKE=echo alt derlemeleri çalıştırmıyor. CI içinde GNUstep ortamında gerçek derleme ve bağlama adımı ekleyin.
- Geçici kaynak kopyalarıyla [Web](Punta-Inceleme-28/PuntaWeb.txt) ve [MenuServer](Punta-Inceleme-28/PuntaMenuServer.txt) derlemeleri ana ortamda GNUstep common.make bulunamadığı için başlamadı. Testlerin kullandığı ISO hazırlık kökünde GNUstep başlıkları mevcut. Bu turda bağlama doğrulanamadı.
- ISO için sha256sum -c başarılı. Özet önceki incelemeyle aynı (`c6b0ab88d4c43b369572a22a529127ff8d8621bffe4010b58d876c3562f92ca5`). [Önceki ikili karşılaştırmasına](Punta-Inceleme-27/iso-karsilastirma.txt) göre bu ISO yeni EGL yolunu içermiyor. Yeni ISO üretimi, fiziksel GPU ve uçtan uca kurulum testleri yapılmadı.
