# Punta OS · 25. inceleme · Fiziksel donanım ve Web kararlılığı

20 Aralık 2026 · Git `5c80010c5e200841acfd58153808cb2a812ae302`

[24. inceleme](Punta-Inceleme-24.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

**Genel değerlendirme** — GTX 1050 ve 24 GB RAM'li dizüstünde ikinci monitörün büyük ölçüde düzelmiş olması önemli bir ilerleme. Web tarayıcısının çalışan WPE altyapısı korunmuş. Güncel kaynaklar bütün otomatik kontrolleri geçiyor. Mevcut kullanıcı verilerini yeni dizin yapısına taşıyan kodda doğrulanan veri kaybı riski, bu aşamanın en yüksek öncelikli bulgusu.

## 1. Fiziksel donanım ve gözlenen kullanım

Aşağıdaki gözlemler kullanıcı tarafından bildirildi.

| Ortam ve işlev | Son durum |
|---|---|
| Intel ve GTX 1050, 24 GB RAM | Günlük masaüstü kullanımı düzgün. |
| İkinci monitör | Önceki sorunlar büyük ölçüde giderilmiş. |
| Web render ve kare düşmesi | İyileştirme çalışmaları yapıldı. Konu kararlılık takibinde. |
| Deneysel tarayıcı altyapısı | Daha kötü sonuç verdiği için geri dönüldü. |
| Önceki sanal makine Web gözlemi | CPU tüketiminde belirgin düşüş ve YouTube arama/ileri sarma davranışında daha iyi tutarlılık bildirildi. |
| Radeon RX580 ve Bluetooth | Bu tur için yeni sonuç bildirilmedi. |

Güncel çalışma fiziksel donanım önceliğine geçti. 24. rapora önceki BIOS ve UEFI kurulumlarının tamamlanan sonuçlarını ekledim. İki kurulum başarılıydı. BIOS iki yeniden başlatmayı, UEFI bir yeniden başlatmayı ve ilk grafik oturumu doğruladı. UEFI'nin ikinci yeniden başlatmasındaki son kullanıcı girişi açık kaldı. Kullanıcının kararıyla yeni sanal makine denemesi yapılmadı.

## 2. Çoklu monitör

Güncel puntawm her ekranın X11 geometrisini çalışma zamanı `monitors` dosyasına yazıyor. PuntaKit üzerinden aktif ekran seçimi SDK pencerelerine, Fener bilgi pencerelerine, Terminal'e ve tema açılır menülerine bağlanmış. Pencere konumlandırması birincil ekranda üst menü için ayrılan alanı hesaba katıyor.

[Monitör yardımcı işlevi](PuntaKit/PuntaScreen.h#L65), geçici geometri dosyalarıyla GNUstep Foundation üzerinde çalıştırıldı.

- Yatay düzende farklı ekran yükseklikleri geçti.
- Üst üste ekran yerleşimi geçti.
- Ekranların dışında kalan boşlukta birincil ekrana dönüş geçti.

[Monitör doğrulama kaydı](Punta-Inceleme-25/monitor-dogrulama.txt)

**Orta öncelik — Aynı toplam çözünürlükle düzen değişikliği.** puntawm ana döngüsü ekran boyutu değiştiğinde yeniden geometri okuyor. Root ConfigureNotify de işleniyor. Ayrı bir RandR topoloji bildirimi aboneliği görünmüyor. Yalnızca birincil ekranı değiştirmek veya aynı boyuttaki ekranların sırasını değiştirmek çalışma zamanı geometrisini güncellemeden bırakabilir. Bu ihtimal fiziksel ortamda henüz doğrulanmadı. Önce ekranı ana ekrana çevirme, sağ-sol yer değiştirme ve HDMI çıkarıp takma sırasında Dock, açılır menü ve pencere konumlarını kontrol edin. [Ana döngü](puntawm/main.c#L214), [ekran olayı](puntawm/events.c#L420).

## 3. Web tarayıcısı

Güncel Web kaynağı, EGL denemesinden önceki `745c5c8` sürümüyle birebir aynı. Son commit deneysel EGL yolunu geri aldı. ISO içindeki Web ikilisi libWPEWebKit, libWPE, WPEBackend-fdo ve Wayland Server kitaplıklarına bağlı. Mevcut kaynak WPE SHM başlatıyor.

| Ayar | Kodun güncel davranışı |
|---|---|
| Render | WPEBackend-fdo, wl_shm, CPU piksel dönüşümü |
| GStreamer | Playbin3 etkin |
| YouTube | MSE'de AV1/VP9/VP8 seçimleri engelleniyor, Ambient Mode gizleniyor |
| HTTP önbelleği | WEBKIT_CACHE_MODEL_WEB_BROWSER |
| Kare zamanlama hedefi | Normal RAM'de yaklaşık 60 FPS, 1 GB ve altında yaklaşık 30 FPS |
| GLib olay işleme | 8 ms zamanlayıcı, en fazla 256 iterasyon ve 10 ms bütçe |

Piksel dönüşümünde her kare için tüm SHM satırları okunuyor ve yazılıyor. 1080p/60 FPS için yalnızca bu kopyalama yaklaşık 0,5 GB/s okuma ve 0,5 GB/s yazma gerektirir. Gerçek CPU ölçümü cihaz, çözünürlük, kodek ve görüntülenen kare sayısına bağlıdır. Bu değer teorik veri işleme miktarıdır. Kullanıcının gözlediği CPU iyileşmesini ölçülmüş bir oran olarak raporlamıyorum.

Mevcut çalışan render yolunu korumak kararlılık dönemine uygun. Kullanıcı deneyimi olumlu ve deneysel altyapı daha kötü sonuç vermiş. Yeni donanım hızlandırma denemesi için öncelikle ölçülebilir bir gerileme veya darboğaz tanımlanmalı.

**Orta öncelik — Bellek ayırma hata yolu.** [SHM kare güncellemesinde](PuntaWeb/main.m#L891) malloc dönüşü kontrol edilmeden piksel arabelleğine yazılıyor. Bellek ayırma başarısız olursa tarayıcı çökebilir. Bu kaynak incelemesi bulgusudur ve fiziksel testte gözlenmedi. Yeni tamponu başarıyla ayırdıktan sonra eski kareyi serbest bırakmak, başarısızlıkta arabelleği WPE'ye iade edip önceki kareyi korumak daha güvenli olur.

Fiziksel Web karşılaştırmasında aynı video ve çözünürlük için YouTube'un görüntülenen/düşen kare sayısını, kodeki, Web ve WPEWebProcess CPU tüketimini ve birkaç ileri-geri sarma sonucunu kaydetmek yeterli. H.264 tercihinin kullanılabilir maksimum çözünürlüğü etkileyebileceği de kontrol edilmeli.

## 4. Yeni ve devam eden bulgular

### Yüksek · Kullanıcı ayarları taşınırken eski veri silinebiliyor

[Oturum betiği](vm/punta-session#L13) eski GNUstep, Library/Defaults ve Library/PuntaWeb dizinlerinden `cp -an ... || true` ile kopyalıyor. Ardından kaynak dizinler koşulsuz siliniyor. Mevcut hedef dosya varsa kopyalama eski içeriği atlıyor. Kopyalama hatasında da kaynak silinebiliyor.

Güncel betikteki taşıma bloğu iki ayrı örnek ayar ve yer imi dosyasıyla geçici dizinde çalıştırıldı. Hedefteki farklı yeni içerik korundu, eski özgün içeriklerin ikisi de kayboldu. Gerçek kullanıcı dosyaları kullanılmadı.

Yalnız başarıyla kopyalandığı ve içeriği doğrulandığı bilinen veriyi taşınmış sayın. Çakışan dosyaları ve başarısız kopyaları koruyun. Mümkünse eski dizini güvenli bir yedek adına taşıyın. Bu düzeltme disk yükseltme ve mevcut kullanıcı oturumu sınamalarından önce ele alınmalı.

[Taşıma doğrulama kaydı](Punta-Inceleme-25/tasima-dogrulama.txt)

### Orta · Duvar kâğıdı aynı adla güncellendiğinde eski önizleme kalıyor

[Duvar kâğıdı önbelleği](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L474) yalnızca dosya yolunu anahtar olarak kullanıyor. [İçe aktarma kodu](PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m#L1178), aynı adlı dosyayı aynı hedefe kopyalayabiliyor. Bu işlemde önbellek ve büyük önizleme geçersizleştirilmiyor.

Gerçek önbellek kodundan alınan yöntemler üzerinde yalıtılmış denemede aynı yolun içerik değeri değiştirilmesine rağmen ikinci küçük resme eski değer verildi. Görselin ekran kartında çizilmesi sınanmadı. Yeni görsel kaydedildiğinde önbelleği temizleyin veya değişiklik zamanı ile dosya boyutunu anahtara ekleyin. Önbellek büyüklüğünü ve eşzamanlı yükleme sayısını da sınırlayın.

[Duvar kâğıdı doğrulama kaydı](Punta-Inceleme-25/duvar-kagidi-dogrulama.txt)

### Düşük/orta · Hızlandırılan saat dilimi listesi daralmış

[Tarih ve Saat paneli](PuntaPrefPanes/PuntaDateTime/PuntaDateTimePane.m#L194) artık zone1970.tab dosyasını okuyor. Yeni ISO'da zone.tab 418, zone1970.tab 312 kayıt içeriyor. İlk listede olup ikincide olmayan 106 ad var. Europe/Amsterdam, Europe/Oslo ve Europe/Stockholm bunların arasında. Mevcut saat dilimi ayrıca menüye eklenebiliyor, fakat kullanıcı diğer eksik adları seçemiyor.

Toplu menü oluşturma hızlandırması korunabilir. İki tablonun birleşimiyle önceki seçenekler sağlanabilir.

[Saat dilimi farkı](Punta-Inceleme-25/saat-dilimi-farki.txt)

### Düşük · Kurucu geçersiz disket aygıtını listeliyor

Önceki grafik sihirbaz denemesinde /dev/fd0 (4 KB) varsayılan hedef olarak görünmüştü. [Güncel disk taraması](PuntaInstaller/main.m#L150) aynı filtreyi kullanıyor. backend bu aygıtı reddediyor. Disket ve desteklenmeyen disk adlarını UI listesinden çıkarmak ve kurulum için yeterli kapasiteyi önceden kontrol etmek uygun olur.

## 5. Genel doğrulama

| Kontrol | Sonuç |
|---|---|
| Normal test | 111/111 |
| Strict test | 111/111 |
| Objective-C sözdizimi | 36/36 |
| Objective-C uyarıları | 117 (önceki 116) |
| ISO SHA-256 | Eşleşti |
| PuntaKit ISO başlıkları ve kurulum motoru | Yerel kaynakla eşleşti |
| Kaynak durumu | İzlenen dosyalar temiz, main ve yereldeki origin/main eşleşiyor |

ISO SHA-256 `e497ca38b5c7dc4e07b59b0288d90dee5956f8ab5a5015af40471932dbb3a6fc`

[Normal test kaydı](Punta-Inceleme-25/normal.txt) · [Strict test kaydı](Punta-Inceleme-25/strict.txt)

Bu incelemeyle kaynak veya ISO değişikliği yapılmadı. Fiziksel test sonuçları kullanıcının bildirimlerine, diğer sonuçlar kaynak, ISO ve yalıtılmış işlev kontrollerine dayanıyor. Bir sonraki fiziksel turda öncelik ayar taşıma riskinin kapatılması, ikinci monitörün değişen düzenlerde denenmesi ve mevcut WPE Web sürümünün aynı video koşullarında kararlılık ölçümüdür.
