# Punta OS · 41. inceleme · ISO öncesi kaynak kontrolü

[40. rapor](Punta-Inceleme-40.md) sonrası altı commit · `5e6996b..e9c5ba2c4e7e254fc337a4e2cc4d23e73c6b5549` · 11 dosya, 324 ekleme ve 101 silme. İzlenen kaynaklarda yerel değişiklik yok.

**Önce Notes dosya yönlendirmesini ve Web tam ekran onayını düzeltmenizi öneriyorum.** Notes başka dizindeki aynı adlı dosyayı açabilir. Web’de bir önceki geçişin zamanlayıcısı yeni geçişi erken onaylayabilir. Derlemeler ve otomatik testler geçti. YouTube’un tam ekranda durması fiziksel ortamda yeniden sınanmadığı için sorun açık.

## 1. Yüksek · Notes yanlış dosyayı açabilir

[Notes 1123–1128](PuntaNotes/main.m) ikinci sürecin ilk argümanını olduğu gibi [tek örnek yardımcısına](PuntaKit/PuntaSDK.h) iletiyor. Çalışan süreç 845–855. satırlarda göreli yolu kendi çalışma dizininde arıyor. A klasöründe çalışan Notes’a B klasöründen note.txt gönderildiğinde A/note.txt varsa yanlış içerik açılabilir. Yoksa yalnızca pencere öne geliyor. Yanlış dosya kaydedilirse kullanıcı istemediği bir belgeyi değiştirebilir.

[İki dizin deneyi](Punta-Inceleme-41/deney.txt) aynı göreli yolun iki farklı içeriğe karşılık geldiğini gösterdi. GNUstep süreçleri arasında gerçek dosya açma sınanmadı. Gönderen süreçte göreli yolu mutlak yola çevirin. İki klasörde aynı isimli dosya, yalnızca gönderen klasöründe bulunan dosya ve boşluklu yol ile sınayın.

**İkinci risk** — İlk süreç kilidi main içinde alıyor, alıcıyı pencere oluşturulduktan sonra 873–877. satırlarda kaydediyor. Arada gelen tek seferlik bildirim kaybolabilir. İkinci süreç teslimi doğrulamadan başarıyla çıkıyor. Soğuk başlangıçta iki dosyanın peş peşe açılmasını sınayın. Teslim onayı veya başlangıçta okunacak bir istek kuyruğu kullanın.

## 2. Orta · Web’de eski zamanlayıcı yeni geçişi onaylayabiliyor

[Web 2161–2203 ve 4139–4144](PuntaWeb/main.m). Pencere boyutu değiştiğinde bekleyen onay gönderiliyor. 150 ms sonrasına kurulan yedek çağrı ise iptal edilmiyor ve hangi geçiş için kurulduğunu taşımıyor. Her çağrı aynı pendingFullscreenAck alanını okuyor.

| Model zamanı | Olay |
|---|---|
| 0 ms | Tam ekrana giriş istendi. |
| 20 ms | Yeniden boyutlandırma giriş onayını gönderdi. |
| 130 ms | Sayfa tam ekrandan çıkış istedi. |
| 150 ms | Girişin eski zamanlayıcısı, çıkış için yalnızca 20 ms bekledikten sonra onay verdi. |

[Zamanlama modeli](Punta-Inceleme-41/deney.py) ikinci boyutlandırma henüz gelmediğinde bu sırayı gösteriyor. Bu durum normal sayfa çıkışı için geçerli. Yerel Esc farklı bir iptal yolu kullanıyor. YouTube durmasının bu nedenle oluştuğu kanıtlanmadı.

Zamanlayıcıya ait geçiş numarasını doğrulayın ve erken onayda eski çağrıyı iptal edin. Boyut değişmeden önce gelen ters yönlü isteği de sınayın. Her geçişte tek onay ve eski zamanlayıcıdan sıfır onay beklenmeli.

## 3. Orta · Dock Yeni Pencere komutu tüm uygulamalarda aynı sonucu vermiyor

[Dock 592–601 ve 708–711](PuntaDock/main.m) çalışan uygulamaya PuntaNewWindow bildirimi gönderiyor. [Tema 1463–1478](PuntaTheme/PuntaTheme.m) uygun uygulama eylemini çağırıyor.

- [Notes 1108–1116](PuntaNotes/main.m) yalnızca mevcut pencereyi öne getiriyor. Kullanıcıya Yeni Pencere sunulmasına rağmen boş belge oluşmuyor. Tek pencere tasarımı korunacaksa Yeni Sekme eylemini kullanın veya bu komutu gizleyin.
- [Web 4517–4528](PuntaWeb/main.m) PuntaWeb adını arıyor. [Kurulum betiği 102–118](vm/install_punta.sh) Web.app kuruyor ve PuntaWeb.app yolunu kaldırıyor. Yeni pencere açma başarısız olabilir. Çalışan paketin yolunu kullanın ve başlatma sonucunu kontrol edin. Ayrıca bildirim süreç adına gittiğinden birden fazla Web süreci varken tek tıklamayla kaç pencere açıldığını sınayın.

## 4. YouTube tanısı · 40. raporun durumu

| Önceki konu | Güncel sonuç |
|---|---|
| Durma anının kaydı | [Güncel JavaScript](PuntaWeb/main.m) sahte video nesnesiyle çalıştırıldı. pause ve fullscreenchange kaydedildi. 20 adet fs_tick örneği alındı. [Çıktı](Punta-Inceleme-41/deney.txt) |
| Eksik GStreamer aracı | [ISO betiğine](iso/build_punta_iso.sh) gstreamer1.0-tools eklendi. [Tanı betiği](vm/punta-web-diag) araç yoksa uyarıyor. Paket varlığı yeni ISO’da doğrulanmalı. |
| VA-API kapatma | Genel ve ek düğümlere ait VP9, H.264 ve AV1 adları için NONE ayarlanıyor. renderD128 genel ad varsayımıyla atlanıyor. Önceden ayarlı GST_PLUGIN_FEATURE_RANK korunuyor. Gerçek çözücünün adı ölçülmedi. |
| Erken tam ekran onayı | Boyut değişikliği veya 150 ms bekleme eklendi. İkinci bölümdeki geçiş riski sürüyor. |

**Kalan ölçüm eksikliği** — Medya örnekleri standart çıktıya yazılıyor. WPE ve EGL sayaçları yalnızca geçiş isteği ve onayında PuntaWeb.log dosyasına yazılıyor. Tanı betiği standart çıktıyı toplamıyor. Onaydan birkaç saniye sonra yaşanan bir durmada görüntünün hangi aşamada kesildiği hâlâ belirsiz kalabilir. Aynı 20 saniyelik dönemde her saniye alınan kare, sunum ve onay sayılarını medya zamanıyla birlikte kaydedin. Yazılım ve EGL yollarını ayrı etiketleyin.

## 5. Diğer masaüstü değişiklikleri

- MenuServer gecikmeli başlık değişikliklerinde pencere kimliği ve süreç geçerliliğini denetliyor. Dock ve Activity Z durumundaki süreçleri filtreliyor. Filtreleme, sistemdeki zombi süreç sayısının gerçekten azaldığını tek başına kanıtlamıyor.
- puntawm yönetilmeyen pencereye tıklama ve çözünürlük değişiminde işaretçiyi serbest bırakıyor. Ekran panelindeki xrefresh çağrısı kaldırıldı. Fiziksel testte çözünürlük değiştirirken masaüstüne tıklama, hemen ardından pencere sürükleme ve etkin uygulamayı kapatma birlikte sınanmalı.

## Test ve derleme kayıtları

[Normal](Punta-Inceleme-41/normal.txt) ve [strict](Punta-Inceleme-41/strict.txt) çalıştırmalarda 120’şer kontrol geçti. git diff --check temiz. [Web](Punta-Inceleme-41/derle.sh.txt), [Dock](Punta-Inceleme-41/Dock.sh.txt), [MenuServer](Punta-Inceleme-41/MenuServer.sh.txt), [Notes](Punta-Inceleme-41/Notes.txt), [Activity](Punta-Inceleme-41/Activity.txt), [tema](Punta-Inceleme-41/Theme.txt), [ekran paneli](Punta-Inceleme-41/Display.txt) ve [puntawm](Punta-Inceleme-41/wm.txt) bağımsız derleme ve bağlama kontrollerinden geçti. Sözdizimi taramasında Web 20, Dock 6, MenuServer 26 ve Notes 10 uyarı verdi.

Ana sistem derleyicisi ile mevcut ISO hazırlık dizinindeki başlıklar ve kütüphaneler kullanıldı. Tam GNUstep paket kurulumu, canlı X11 oturumu ve fiziksel GPU sınanmadı. Ortamda /dev/dri yok. Yeni ISO oluşturulmadı. Mevcut imaj güncel değişikliklerin kanıtı olarak kullanılmadı.
