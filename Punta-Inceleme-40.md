# Punta OS · 40. inceleme · YouTube tam ekranda duruyor

22 Aralık 2026 · [39. rapor](Punta-Inceleme-39.md) · Git `5e6996bb0f6a98c2ffcb5004eebb0176c86792a5`

**Sorun açık.** Eldeki kayıtlar oynatıcının duraklaması, veri beklemesi ve görüntünün yenilenmemesi arasında ayrım yapmaya yetmiyor. İncelenen ISO’da çözücü listesini çıkaracak araç eksik. Web’in mevcut tanı kodu da tam ekran geçişini veya duraklama olayını kaydetmiyor. Bir sonraki testte önce bu iki boşluğu kapatmak en yararlı adım.

## Hangi sürüm incelendi?

- e7ed9b2 özel sekme adresini süreç sonlanma günlüğünden çıkardı. Normal sayfalarda yalnızca alan adı yazılıyor. Bekleyen tam ekran girişini Esc ile iptal etme denetimi eklendi. Hibrit GPU sıralaması değişti.
- c066cde ile WEBKIT_GST_USE_PLAYBIN3 varsayılanı 1 oldu. cc08cfe ile eklenen CSS tam ekran denemesi 5e6996b ile geri alındı. c066cde ile mevcut Web kaynağı arasındaki tek fark yorum satırı. Son durumda yerel WPE tam ekran yolu kullanılıyor.
- ISO sağlama toplamı geçti. SHA-256 `23ae16224532e7bf8b4bdefad5b328428e2d8f2df0bb8d3f15d404e43f4a14be`. [Squashfs incelemesinde](Punta-Inceleme-40/iso.txt) Web ikilisi ISO hazırlık dizinindekiyle aynı. Playbin3 ve hibrit sıralama metinleri var. Tanı betiği de çalışma diziniyle birebir eşleşiyor. Test edilen fiziksel makinenin aynı ikiliyi çalıştırdığı doğrulanmadı.

## Bulgular

### 1. Yüksek tanı önceliği · Durma anı kayda girmeyebilir

[Web 1144–1166 ve 1301](PuntaWeb/main.m) yalnızca PUNTA_WEB_DIAGNOSTICS=1 iken YouTube olaylarını standart çıktıya yazıyor. [Kaynak içindeki JavaScript ile yapılan deney](Punta-Inceleme-40/medya.py) playing, waiting ve stalled olaylarının dinlendiğini, pause ve fullscreenchange olaylarının dinlenmediğini [doğruladı](Punta-Inceleme-40/medya.txt). Deneyde sahte medya nesnesi kullanıldı. Hiç olay üretmeyen bir donmada periyodik ölçüm de yok. [Tanı betiği](vm/punta-web-diag) PuntaWeb.log dosyasını okuyor. Standart çıktıdaki PuntaMedia satırlarını doğrudan toplamıyor.

Tam ekran geçişinden önce ve sonraki 20 saniye boyunca saniyede bir zaman damgası, currentTime, paused, readyState, tamponun oynatma noktasından sonraki süresi, videoWidth/Height ve kare sayaçlarını kaydedin. fullscreenchange olayını document üzerinde ayrı işleyin. Mevcut HTMLMediaElement filtresi bu olayın hedefini reddedebilir. Aynı zaman çizelgesine WPE kare alma, başarılı EGL sunumu ve kare onayı sayaçlarını ekleyin. URL veya sayfa metni kaydetmeyin.

### 2. Orta · ISO’daki GStreamer tanı bölümü sessizce boş kalıyor

[vm/punta-web-diag 21–35](vm/punta-web-diag) her aygıt için vainfo çalıştırıyor. Ardından gst-inspect-1.0 va çağrısının hatasını gizliyor. ISO’da vainfo ve libgstva.so var, gst-inspect-1.0 yok. Bu durumda boş liste donanım çözücüsü bulunmadığını göstermiyor. ISO paketlerine gstreamer1.0-tools ekleyin. Araç eksikse raporda açıkça belirtin. Kayıtlı çözücü listesinin yanı sıra oynatma sırasında seçilen çözücüyü ve aygıtı kaydedin.

### 3. Orta · VA-API karşılaştırması kesin aygıt seçimini göstermiyor

[Web 5132–5169 ve 5226–5250](PuntaWeb/main.m). [Geçici aygıt deneyi](Punta-Inceleme-40/gpu.sh) D128 nouveau ve D129 i915 düzeninde Intel adlarının MAX, genel adların PRIMARY olduğunu gösterdi. VAAPI=0 ile seçilen D129 ve genel adlar NONE oluyor. [Ters düzende](Punta-Inceleme-40/gpu.txt) ise D128 seçildiğinde VAAPI=0 yalnızca genel adları kapsıyor. D129'a özel çözücüler kayıtlıysa bunlar dışlanmıyor. Önceden ayarlanmış GST_PLUGIN_FEATURE_RANK da korunuyor. Bu yüzden VAAPI=0 tek başına yazılımsal çözme kanıtı sayılmamalı.

### 4. İncelenecek olasılık · Tam ekran onayı pencere boyutu kesinleşmeden gönderiliyor

[Web 121–150, 2135–2149, 3758–3793 ve 4084–4089](PuntaWeb/main.m). X11 isteğinin ardından mevcut pencere ölçüsüyle yerleşim yapılıyor ve WPE’ye giriş tamamlandı bildirimi gönderiliyor. Pencere yöneticisinden yeni boyut geldiğinde yerleşim yeniden hesaplanıyor. Bu akış ara boyut üretebilir. Videonun durmasına yol açtığı kanıtlanmadı. X11 isteği, WPE onayı, son pencere boyutu ve ilk yeni kare zamanlarını birlikte ölçün.

## Sonraki fiziksel deney

Aynı videoyu aynı noktadan ve aynı pencere boyutundan başlatın. Önce kaliteyi sabitleyin, sonra otomatik kaliteyle aynı geçişi tekrarlayın. Her denemede sesin sürüp sürmediğini ve Esc sonrası oynatmanın dönüp dönmediğini kaydedin. Ardından yalnızca VA-API seçimini değiştirin ve kullanılan çözücüyü doğrulayın.

| Durma anında gözlem | Önce incelenecek bölüm |
|---|---|
| paused doğru ve pause olayı var | Oynatıcı ve sayfa olayları |
| paused yanlış, süre ilerlemiyor, tampon tükeniyor | Ağ, MSE ve kalite geçişi |
| Tampon dolu, süre ve çözülen kareler duruyor | GStreamer ve video çözücü |
| Süre ve video kareleri ilerliyor, görüntü sabit | WPE, EGL ve pencere boyutlandırması |

## Doğrulama sınırları

[Normal](Punta-Inceleme-40/normal.txt) ve [strict](Punta-Inceleme-40/strict.txt) testlerde 120’şer kontrol geçti. [Web derleme ve bağlama](Punta-Inceleme-40/web.txt) başarılı. Sözdizimi taramasında 20 uyarı var. Git diff --check temiz. Çalışma ortamında /dev/dri yok. Fiziksel YouTube oturumu ve olay anına ait medya kaydı incelenemedi. Yeni ISO üretilmedi, uygulama kaynakları değiştirilmedi.
