# Punta OS · 29. inceleme

20 Aralık 2026 · [28. rapor](Punta-Inceleme-28.md) · HEAD `7cafd51` ve çalışma dizinindeki üç dosya (+180/−29). İncelenen git diff SHA-256 değeri `73d4f0203758c8c5ab7a1ab3c5c8988f22131af3041e562fe789c39ce4b7d57a`.

**Yayın önerisi** — GPU hatasından dönüşte kalan ortam ayarlarını ve iki bağlantı taşıma sorununu düzeltin. Yeni ISO üzerinde gerçek görüntüleme ve yeniden başlatma testini tamamlayın.

## Önceki bulgular

| Konu | Durum | Kanıt |
|---|---|---|
| SHM tampon boyutu | Kaynakta giderildi | [Web](PuntaWeb/main.m) 1485–1498 artık EGL boyutlarını bufW ve bufH üzerine yazmıyor. Önceki yanlış yeniden kullanım yolu kapanmış. Fiziksel GPU ve AddressSanitizer doğrulaması yapılmadı. |
| Kalıcı EGL hatası | Kısmen giderildi | 463–495 ve 1485–1498 doku ve çizim hatalarını denetliyor. Beş ardışık başarısız karede yeniden başlatma çağrılıyor. 3745–3775 özel sekmeleri dışarıda tutarak normal sekme adreslerini kaydediyor. 4862–4864 artık yalnızca 1 değerinde yazılım modunu zorluyor. Aşağıdaki ortam sorunu sürüyor. |
| Göreli bağlantılar | İlk örnek geçti, iki sınır durumu açık | [Oturum betiği](vm/punta-session) ile geçici HOME altında eski yer imi bağlantısı taşımadan önce ve sonra aynı içeriği verdi. |
| render üyeliği | Önceki kapsam ve sessiz hata sorunları büyük ölçüde giderildi | [Kurucu](PuntaInstaller/punta-install-backend) 824–845 ev dizini ve kabuk filtresi, üyelik kontrolü ve uyarılar ekliyor. Taklit hesaplarla yalnızca masaüstü hesabı seçildi ve usermod hatası bildirildi. Filtre etkileşimli kabuk kullanan hizmet hesaplarını kesin olarak ayıramaz. Gerçek hesaplar değiştirilmedi. |
| Derleme testi | Açık | [Testler](tests/run_tests.py) 438 ve 945 hâlâ -fsyntax-only ve MAKE=echo kullanıyor. GNUstep ortamında gerçek derleme ve bağlama adımı eklenmeli. |

## Ek deneylerde doğrulanan sorunlar

### 1. Yüksek öncelik · Yeniden başlatmada GPU ayarları kalıyor

[PuntaWeb/main.m](PuntaWeb/main.m) 3767–3775 ve 4877–4905. Temiz ortamda kodun setenv satırlarını çalıştıran küçük bir C programı ile exec sonrası yazılım dalı sınandı. WEBKIT_SKIA_ENABLE_CPU_RENDERING değeri 0 kaldı. GST_PLUGIN_FEATURE_RANK içinde vavp9dec ve vah264dec hâlâ MAX. İkinci çağrılarda üzerine yazma kapalı olduğu için ilk süreçteki değerler korunuyor. Bu deney ayar tutarsızlığını doğruluyor. Tarayıcının yeniden çöktüğünü göstermiyor.

Kurtarma sırasında uygulamanın koyduğu değerleri temizleyin veya yeniden hesaplayın. Kullanıcının açık VA-API tercihini ayrı tutun. Normal GPU başlangıcı ve kurtarma sonrası ortamı aynı testte karşılaştırın.

### 2. Orta öncelik · Çakışmada bağlantı yanlış içeriği açıyor

[vm/punta-session](vm/punta-session) 60–88 ve 147–149. Yeni konumda farklı yer imleri varken eski dosya yedekte kaldı ama ona bağlı data/link yeni dosyaya yöneldi. Okunan değer old iken new oldu. Hedefin varlığı içerik eşleşmesini kanıtlamıyor. Yalnızca başarıyla taşınan veya aynı içeriğe sahip olduğu doğrulanan hedefleri eşleyin. Çakışan bağlantıyı özgün dosyayla birlikte yedekte tutun.

### 3. Orta öncelik · Sonradan taşınan hedefe bağlantı kayboluyor

[vm/punta-session](vm/punta-session) 76–79 ve 149–151. data/link → ../cache/file başlangıçta okunabildi. data dizini cache dizininden önce işlendiği için yeni hedef henüz yoktu. Bağlantı yedekte kaldı, hedef daha sonra taşındı ve etkin dizinde bağlantı bulunamadı. Önce tüm normal dosyaları, ardından bağlantıları taşıyın. Çözülemeyenleri yedekleyip bildirin.

## Doğrulama kayıtları

[Normal](Punta-Inceleme-29/normal.txt) ve [strict](Punta-Inceleme-29/strict.txt) çalıştırmalarında 114’er kontrol geçti. Web sözdizimi kontrolünde 20 uyarı var. git diff --check temiz. [Ek deney betiği](Punta-Inceleme-29/kontrol.sh) ve [çıktı](Punta-Inceleme-29/deney.txt) bu kaynak sürümüne ait. Betik satır numaralarına bağlıdır. Son iki çıktı satırı sırasıyla Skia ve GStreamer değerleridir.

Mevcut ISO sağlama toplamı doğrulandı ve 28. raporla aynı. Yeni ISO üretilmedi. Güncel kaynak için tam uygulama derlemesi, gerçek yükseltme ve fiziksel GPU üzerinde sekme kurtarma bu incelemede doğrulanmadı.
