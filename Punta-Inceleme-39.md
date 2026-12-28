# Punta OS · 39. inceleme

21 Aralık 2026 · [38. rapor](Punta-Inceleme-38.md) · HEAD `edad845` ve [PuntaWeb/main.m](PuntaWeb/main.m) üzerindeki yerel değişiklikler (+34/−9). Git diff SHA-256 değeri `32d3011c0152af9367f13697c9c0df9870bed7a9da776c63cde845bb5cd53364`.

**Skia CPU ayarları ve Intel düğümü tercihi deneyde beklenen değerleri üretti.** Mevcut ISO son hibrit GPU değişikliğini içermiyor. Çökmenin ve nouveau hatalarının kesildiğini gösterecek fiziksel çalışma kaydı henüz yok.

## Çökme adresi

ISO’dan çıkarılan libWPEWebKit-2.0.so.1.5.8 ile yerel hazırlık dizinindeki kütüphanenin [SHA-256 değerleri aynı](Punta-Inceleme-39/iso.txt). Build ID `29c11006e1a10653f5d3abacd02e2bd8beb155fd`. [Objdump çıktısında](Punta-Inceleme-39/adres.txt) 0x520191d adresindeki koşullu dal 0x520192b adresindeki 0f 0b (ud2) komutuna gidiyor.

Bu ikilide GrGpu.h yolu metin olarak var ancak addr2line kaynak dosya ve satır döndürmedi. GrGpu.h eşlemesi ve ilk çöküşün temel nedeni bağımsız doğrulanamadı. Kesinleştirmek için çöken sistemin Build ID’siyle eşleşen hata ayıklama sembolleri ve çağrı yığını gerekli.

## GPU seçimi ve Skia

[Deney betiği](Punta-Inceleme-39/gpu.sh) kaynak kodun aygıt seçimi ve ortam ayarı bölümlerini geçici dizinlerle çalıştırdı. EGL başarısı varsayıldı. Bu ortamda /dev/dri yok. [Deney çıktısı](Punta-Inceleme-39/gpu.txt) şu sonuçları verdi.

| Senaryo | Sonuç |
|---|---|
| D128 nouveau, D129 i915 | D129 seçildi. varenderD129vp9dec ve varenderD129h264dec MAX, genel adlar NONE oldu. |
| D128 i915, D129 nouveau | D128 seçildi. Genel VP9 ve H.264 adları MAX oldu. |
| Varsayılan Skia | CPU raster 1, CPU iş parçacığı 2, GPU boyama iş parçacığı 0. |
| Önceden tanımlı ortam | setenv üzerine yazmadığından CPU raster 0 ve özel GStreamer sıralaması korundu. |

## Yayın öncesi bulgular

### 1. Yüksek · Özel sekme adresi kalıcı çökme kaydına girebilir

[Web](PuntaWeb/main.m) 1427. satırda süreç sonlandığında isPrivate kontrolü olmadan tam adresi [günlüğe](PuntaKit/PuntaKit.h) yazıyor. Çökmede [tanı betiği](vm/punta-web-diag) son 35 satırı masaüstündeki rapora kopyalıyor. Özel sekme adresleri ile sorgu parametreleri böylece diskte kalabilir. Bu bir kaynak bulgusu. Gerçek kullanıcı kaydı incelenmedi.

Özel sekmelerde adresi tamamen çıkarın. Normal sekmelerde de gerekliyse yalnızca site adını kaydedin. Raporu paylaşmadan önce adresleri ve kullanıcı bilgilerini ayıklayın.

### 2. Orta · Düğüm tercihi gerçek çözücüyü garanti etmiyor

[Web](PuntaWeb/main.m) 5116–5155 ve 5212–5228 sürücü adına göre düğümü seçiyor. [Yerel GStreamer eklentisi](Punta-Inceleme-39/gst.txt) hem genel hem aygıt adından türetilen çözücü adlarını kullanabiliyor. Kod, D129'a özel adların gerçekten kayıtlı olduğunu veya genel adın hangi aygıta bağlı olduğunu kontrol etmiyor. Intel yalnızca genel adla kayıtlıysa bu adı NONE yapmak istenen hızlandırmayı kapatabilir. VAAPI=0 dalı da aygıta özgü adları kapsamıyor.

Ayrıca EGL ekranı 232. satırda X11 üzerinden açılıyor. D129 tercihi yalnızca GStreamer sıralamasını etkiliyor. [Tanı betiği](vm/punta-web-diag) vainfo komutunu düğüm belirtmeden çalıştırıyor. Her düğümün VA profillerini, kayıtlı çözücü adlarını, oynatmada gerçekten kullanılan aygıtı ve EGL renderer bilgisini ayrı kaydedin.

### 3. Orta · Bekleyen tam ekran girişinde Esc için bir boşluk kaldı

38. rapordaki doğrudan WebKit sinyalleri kaldırılmış. WPE isteği sıraya alınıyor. Çökme ve sekme değişimi eski istekleri geçersiz kılıyor. Ancak [Web](PuntaWeb/main.m) 2602. satırda yerel Esc yalnızca domFullscreenActive zaten doğruysa çalışıyor. Giriş sırada beklerken Esc gelirse yerel iptal gerçekleşmiyor. WebKit çıkış isteği üretmezse gecikmiş giriş uygulanabilir. Bu sıralama fiziksel olarak gözlemlenmedi. Bekleyen giriş durumunu ayrıca izleyip Esc ile iptal edin.

## Doğrulama

[Normal](Punta-Inceleme-39/normal.txt) ve [strict](Punta-Inceleme-39/strict.txt) testlerde 120’şer kontrol geçti. [Web derlemesi](Punta-Inceleme-39/web.txt) başarılı. Sözdizimi kontrolünde 20 uyarı var. Git diff --check temiz.

ISO sağlama toplamı geçti (`44e7208687606e22812401e84dff37e1adb7dee441c7ab39758d59a7f9bd6461`). ISO’da tanı betiğini çağıran Web sürümü bulunuyor. Düğüme özgü yeni sıralama metni yalnızca güncel derlemede var. Yeni ISO üretilmedi. Fiziksel kabul testi için güncel ikiliyle aynı videoda tam ekran geçişi, ileri sarma ve Esc tekrarlanmalı. Test öncesi ve sonrası yeni GPU hataları ile kullanılan çözücü karşılaştırılmalı.
