# Punta OS · 35. inceleme

21 Aralık 2026 · [34. rapor](Punta-Inceleme-34.md) · Git `7a86360668968bf355f1ca363c30d5dc0b0dddff`

**Önceki üç bulgu için düzeltmeler mevcut.** Son Web sürümünde tam ekrandan çıkış bildirimi iki kez gönderilebiliyor. Ayrıca 60 FPS hedefi için eklenen zamanlama, düzenli 16 ms aralıklarla çalışan bir döngüde kare onaylarını 32 ms aralığa düşürebiliyor. Mevcut ISO bu son Web değişikliklerini içermiyor.

## Değişiklikler ve önceki bulgular

2ecc7ee sonrasındaki üç commit beş dosyada 210 satır ekledi, 24 satır çıkardı. 88bbe0d önceki bulguları, 77c3e4f tam ekran, görüntüleme ve pencere boyutlandırmasını, 7a86360 ise testleri güncelledi. İzlenen dosyalarda yerel değişiklik yok. Git diff --check temiz.

| 34. rapordaki konu | Doğrulama |
|---|---|
| Tam ekrandaki sekmenin değiştirilmesi ve kapatılması | [Web](PuntaWeb/main.m) 3562–3568 ve 3602–3678 tam ekranı başlatan sekmeyi izliyor. Sekme değişiminde ve kapatılmadan önce çıkış çağrılıyor. Başka sekmeden gelen çıkış bildirimi denetleniyor. Kaynakta düzeltildi, çalışan tarayıcıda sınanmadı. |
| Pil boşalırken şarj simgesi | [MenuServer](PuntaMenuServer/main.m) 496–501 boşluk ve satır sonlarını temizledikten sonra tam eşitlik arıyor. Discharging ve Not charging artık eşleşmiyor. Fiziksel pil testi yapılmadı. |
| Göreli bağlantı çakışması | [Göreli](Punta-Inceleme-35/goreli.sh.txt) ve [mutlak](Punta-Inceleme-35/cakisma.sh.txt) hedeflerde eski bağlantı üzerinden özgün içerik okundu. Etkin dosya korundu. [Diğer beş senaryo](Punta-Inceleme-35/kontrol.sh.txt) da geçti. |

## Yeni bulgular

### 1. Orta · WebKit çıkışında WPE’ye iki tamamlanma bildirimi gönderiliyor

[Web](PuntaWeb/main.m) 2048–2068 ve 3633–3678. Tam ekranın sahibi çıkış bildirince notifyFullscreenChanged önce denetleyiciyi çağırıyor. Denetleyici _exitHTML5Fullscreen üzerinden exitDOMFullscreen çağırıyor. Bu yöntem çıkış isteğiyle birlikte did_exit_fullscreen gönderiyor. Denetim notifyFullscreenChanged içine döndüğünde aynı bildirim tekrar gönderiliyor. Bu çağrı zinciri kaynakta görülebiliyor. Oynatıcıda takılma veya çökme gözlemlenmedi.

WebKit tarafından başlatılan çıkışla sekme değişiminden kaynaklanan çıkış isteğini ayırın. Her durum geçişinde tek tamamlanma bildirimi gönderin. Esc, oynatıcı düğmesi, Ctrl+Tab ve sekme kapatma için bildirim sayılarını kaydedin.

### 2. Orta · EGL kare onayları iki zamanlayıcı turuna sarkabilir

[Web](PuntaWeb/main.m) 1545–1565, 1609–1617, 3721 ve 3751. Kare onay eşiği 16,67 ms, GLib zamanlayıcısı ise 16 ms. [Modelde](Punta-Inceleme-35/zaman.py) her turda hazır kare bulunduğu varsayıldı. [Sonuç](Punta-Inceleme-35/zaman.txt) 16 ms’de bekleme, 32 ms’de onay ve sonraki turlarda aynı örüntü oldu. Bu koşulda saniyede 31,25 onay çıkar. Bu sayı fiziksel GPU ölçümü değildir.

Bekleyen onayı bir sonraki sabit tura bırakmak yerine kalan süreye göre planlayın. Önce GPU üzerinde gerçek kare sunum ve onay zamanlarını ayrı ölçün. 60 FPS video, hızlı kaydırma ve pencere boyutlandırmasını karşılaştırın.

### 3. Düşük · Tam ekrandan çıkış yöntemi için eksik bildirim

[Web derleme kaydı](Punta-Inceleme-35/derle.sh.txt) 3566 ve 3612. satırlarda _exitHTML5Fullscreen yönteminin çağrıdan önce tanımlanmadığını bildiriyor. Yöntemi PuntaWebController arayüzünde bildirin. Önceki iki tam ekran uyarısı kalkmış, toplam Web uyarı sayısı 22 kalmış.

## Test ve derleme kapsamı

- [Normal](Punta-Inceleme-35/normal.txt) ve [strict](Punta-Inceleme-35/strict.txt) çalıştırmalarında 119’ar kontrol geçti. Önceki sayı 114 idi. [Yeni beş kontrolün](tests/run_tests.py) dördü kaynakta belirli ifadeleri arıyor. Bağlantı testi geçici dizinde gerçek taşıma yapıyor. Otomatik testler tam ekran davranışını veya kare hızını ölçmüyor.
- [Web](Punta-Inceleme-35/derle.sh.txt), [MenuServer](Punta-Inceleme-35/MenuServer.sh.txt) ve [puntawm](Punta-Inceleme-35/wm.txt) derlenip bağlandı. Ana sistemde Xrandr başlığı eksik olduğundan pencere yöneticisi de ISO hazırlık dizinindeki başlıklar ve kütüphanelerle derlendi. Tam GNUstep paketleri oluşturulmadı.
- puntawm artık hareket olaylarını birleştiriyor ve yeniden boyutlandırmada bekleyen ölçüyü düğme bırakıldığında uyguluyor. Web, EGL karesini doğal boyutuyla çiziyor ve PLAYBIN3 ayarını zorlamıyor. Titreme, gerçek kare hızı ve YouTube ileri sarma davranışı masaüstünde sınanmadı.

## ISO karşılaştırması

Mevcut ISO’nun SHA-256 doğrulaması geçti. Özet `6fb4d042762962ebe32214f1d2b125f11e280b89b0ae3fcd0306f75edd55cff5`. Bu imaj 34. rapordakinden farklı. [Squashfs karşılaştırmasına](Punta-Inceleme-35/iso.txt) göre punta-session güncel kaynakla birebir aynı. ISO’daki Web sekme çıkış yöntemini içeriyor ancak yeni bağımsız derlemede görülen wpe_view_backend_set_fullscreen_handler ve wpe_view_backend_dispatch_did_exit_fullscreen sembollerini kullanmıyor. Yeni ISO üretilmedi. Son Web davranışının doğrulanması için güncel ikili kullanılmalı.
