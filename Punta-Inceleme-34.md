# Punta OS · 34. inceleme

20 Aralık 2026 · [33. rapor](Punta-Inceleme-33.md) · Git `2ecc7ee064fc91250fca4c845fc9cd09bd2a1b1c`

**Önceki beş bulgunun özgün senaryoları için düzeltmeler mevcut.** Yeni HTML5 tam ekran desteğinde sekme değişikliği ve kapanışı öncelikle sınanmalı. İncelenen dört dosyada 171 satır eklenmiş, 29 satır kaldırılmış. İzlenen dosyalarda yerel değişiklik yok.

## Önceki raporun kontrolü

| Bulgu | Sonuç ve doğrulama düzeyi |
|---|---|
| Tam ekranda otomatik kilit | [MenuServer](PuntaMenuServer/main.m) 3979–4020 artık yalnızca odak ve saat güncellemesini atlıyor. Kilit sayacına ulaşılıyor. Kilit ekranının tam ekran video üzerinde görünmesi çalışırken sınanmadı. |
| Çöp kutusunun yeniden dolması | [Dock](PuntaDock/main.m) 584–593 ve 1290–1293 gerçek görünüm durumunu kullanıyor. [Ayrıştırılmış deney](Punta-Inceleme-34/cop.sh) dolu → boş → dolu dizisini [doğru verdi](Punta-Inceleme-34/cop.txt). |
| Başarısız süreç taraması | Dock 1257–1276 sıfır çıkış kodu ve dolu sonuç olmadan mevcut öğeleri kaldırmıyor. Kaynak incelemesi. Kısmi çıktıda yeni öğeler hâlâ pclose öncesi eklenebiliyor. |
| Pil ve klavye yenilemesi | MenuServer 677–691 ve 3738–3739 saat değişmese de yeniden çizim istiyor. Pil durumunu yorumlayan ayrı hata aşağıda. |
| Mutlak bağlantı çakışması | [Önceki çakışma deneyi](Punta-Inceleme-34/mutlak.txt) geçti. Yedekteki bağlantıdan özgün içerik okundu. [Beş taşıma senaryosu](Punta-Inceleme-34/tasima.txt) da geçti. |

## Açık bulgular

### 1. Orta · Tam ekran sekmesinin kapanması veya değiştirilmesi araç çubuklarını gizli bırakabilir

[PuntaWeb/main.m](PuntaWeb/main.m) 3517–3536, 3554–3601. Tam ekran durumu pencere düzeyinde tutuluyor. Sekme seçimi bu durumu sıfırlamıyor. Kapatma sırasında temsilci bağlantısı motor kapanmadan önce kesiliyor. Çıkış bildirimi alınmazsa yeni sekme gizli araç çubuklarıyla kalabilir. Ayrıca arka plandaki bir sekmeden gelen gecikmiş çıkış bildirimi etkin sekmenin tam ekranını sonlandırabilir.

Bu bir kaynak incelemesi bulgusudur. Tam ekranı başlatan sekmeyi izleyin. O sekme kapanmadan veya değişmeden önce çıkışı tamamlayın ve diğer sekmelerden gelen bildirimleri ayırın. İki sekmeyle Ctrl+Tab, sekme kapatma, Esc ve yeniden tam ekrana girişi hem EGL hem yazılım modunda sınayın.

### 2. Orta · Pil boşalırken şarj simgesi gösterilebilir

[MenuServer](PuntaMenuServer/main.m) 496. satırda büyük/küçük harf ayrımı olmadan Charging alt metnini arıyor. [Eşdeğer metin deneyi](Punta-Inceleme-34/pil.txt) Discharging ve Not charging değerlerinin de eşleştiğini gösteriyor. Bu durum 839–843 ve 2080. satırlardaki simge, renk ve açıklamayı etkiliyor. Hata önceki sürümde de vardı. Satır sonlarını temizleyip değerin tamamını Charging ile karşılaştırın.

### 3. Düşük · Ad çakışmasında göreli yedek bağlantısı kırılıyor

[Oturum betiği](vm/punta-session) 171–209 yalnızca eski kökle başlayan mutlak hedefleri güncelliyor. [Çakışma deneyinde](Punta-Inceleme-34/goreli.sh) tek değişiklik bağlantı hedefinin ../cache/file olmasıydı. [Sonuçta](Punta-Inceleme-34/goreli.txt) iki dosya da korundu ancak yedekteki bağlantı okunamadı. Göreli hedefi eski bağlantı dizinine göre çözümleyip mutlak hedeflerle aynı konum denetiminden geçirin.

## Test ve derleme

- [Normal](Punta-Inceleme-34/normal.txt) ve [strict](Punta-Inceleme-34/strict.txt) testlerde 114’er kontrol geçti. git diff --check temiz.
- [Web](Punta-Inceleme-34/derle.sh.txt), [Dock](Punta-Inceleme-34/Dock.sh.txt) ve [MenuServer](Punta-Inceleme-34/MenuServer.sh.txt) ana sistem GCC’si ve ISO hazırlık dizinindeki kütüphanelerle bağımsız derlendi ve bağlandı. Sözdizimi taramasında sırasıyla 22, 6 ve 26 uyarı var. Web’de önceki 20 uyarıya webView:didChangeFullscreen: ve _layoutWebContainer bildirimleri eklendi. Yöntem imzalarını ilgili protokol ve sınıf arayüzünde tanımlayın.
- Mevcut ISO sağlama toplamı geçti ve 33. raporla aynı (`238fbe36b5524059341d73c855af33c95fdaa89db30e5b0c158e5e46a4feea32`). Yeni ISO üretilmedi. Tam GNUstep paketleri, çalışan masaüstü, fiziksel GPU ve YouTube oynatımı doğrulanmadı.
