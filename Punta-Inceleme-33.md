# Punta OS · 33. inceleme

20 Aralık 2026 · HEAD `5752196d2202d2a3667651606ff8b8d459d6bc9c` · [32. rapor](Punta-Inceleme-32.md)

**Öncelik tam ekranda otomatik kilidin çalışmasını doğrulamak.** Yeni Dock kodunda çöp kutusu durumu da yanlış kalabiliyor. Web, Dock ve MenuServer bağımsız derleme ve bağlama denetiminden geçti. Performans kazanımları için çalışan masaüstünde ölçüm gerekiyor.

## Git ve ISO kapsamı

- 7cafd51 ile 6a9f9db arasındaki farkın SHA-256 değeri, 32. raporda incelenen yerel değişikliklerle birebir eşleşiyor. Sonraki 5752196 değişikliği Web, Dock, MenuServer ve PuntaDirWatcher üzerinde. İzlenen dosyalarda yerel değişiklik yok. git diff --check temiz.
- Mevcut ISO, 29. raporda ölçülen imajdan farklı. SHA-256 kontrolü geçti (`238fbe36b5524059341d73c855af33c95fdaa89db30e5b0c158e5e46a4feea32`). [ISO içeriği karşılaştırması](Punta-Inceleme-33/iso.txt) için squashfs içinden dosyalar çıkarıldı. Oturum betiği kaynakla aynı. ISO’daki Dock eski pgrep ve ps komutlarını içeriyor. Web’de yeni _requestWpeSizeW:H: yöntemi yok. Son değişikliğin performansını bu ISO ile değerlendirmek mümkün değil. Yeni ISO üretilmedi.

## Bulgular

### 1. Yüksek · Tam ekranda MenuServer otomatik kilit sayacını durduruyor

**Önceden mevcut, kaynak incelemesi.** [Pencere yöneticisi](puntawm/client.c) 869–876 tam ekran bayrağını yazıyor. [MenuServer](PuntaMenuServer/main.m) 3953–3966 bu bayrak varken zamanlayıcıdan erken çıkıyor. Böylece 3975–4006 arasındaki boşta kalma ölçümü ve kilit çağrısı atlanıyor. Tam ekran açık kaldığı sürece bu mekanizma kullanıcının seçtiği süreyi uygulamıyor. Ayrı bir kilitleme hizmetinin devreye girip girmediği çalışma ortamında sınanmadı.

Boşta kalma kontrolünü menünün görünürlüğünden ayırın. Tam ekranda hareketsizken, tam ekrandan çıktıktan sonra ve normal pencerede aynı süreyle sınayın. Kilit penceresinin tam ekran içeriğinin üstünde kaldığını doğrulayın.

### 2. Orta · Çöp kutusu tekrar dolduğunda boş görünebiliyor

**Yeni, koddan ayrıştırılan deneyle doğrulandı.** [Dock](PuntaDock/main.m) 582. satırda boşaltma sonrası görünümü doğrudan güncelliyor. 1276–1283 arasındaki lastTrashFull ise önceki taramanın değerini tutuyor. Üç saniyelik sonraki taramadan önce yeni bir dosya atılırsa tarama yine dolu görüyor ve görünümü düzeltmiyor. 629–632 nedeniyle boşaltma komutu da devre dışı kalıyor. [Deney](Punta-Inceleme-33/cop.sh) iki tarama sonrasında bile [dolu kutunun boş gösterildiğini](Punta-Inceleme-33/cop.txt) doğruladı. Deneyde arayüz çağrısı basit bir değişken atamasıyla temsil edildi.

Tek durum kaynağı kullanın. Boşaltmadan sonra gerçek dizin içeriğini yeniden okuyun ve her taramada sonucu görünümün mevcut değeriyle karşılaştırın.

### 3. Orta · Süreç taraması başarısızsa Dock çalışan uygulamaları kapalı sayıyor

**Yeni, kaynak incelemesi.** [Dock](PuntaDock/main.m) 1197–1261 tek ps çıktısını kullanıyor. popen başarısızsa küme boş kalıyor. pclose dönüş değeri de denetlenmiyor. Boş veya eksik sonuçta çalışan göstergeleri sönebiliyor ve sabitlenmemiş simgeler kaldırılabiliyor. Uygulamalar çalışmaya devam ediyor. Başarılı ve eksiksiz tarama sonrasında listeyi uygulayın. Hata halinde son geçerli listeyi koruyun.

### 4. Düşük · Pil ve klavye göstergeleri geç güncellenebilir

**Yeni, kaynak incelemesi.** [MenuServer](PuntaMenuServer/main.m) 675–680 yalnızca saat metni değiştiğinde yeniden çizim istiyor. Klavye düzeni ve pil bilgisi 807–824 arasında çizim sırasında okunuyor. Ayar bildirimi de 3723–3727 arasında yalnızca saati güncelliyor. Saniyeler kapalıysa başka çizim tetiklenmediğinde yeni durum bir sonraki dakikaya kadar görünmeyebilir. Bu göstergeler değiştiğinde bağımsız çizim isteyin.

### 5. Düşük · 32. rapordaki yedek bağlantısı hâlâ kırılıyor

[Beş standart taşıma senaryosu](Punta-Inceleme-33/tasima.txt) geçti. [Ad çakışması deneyi](Punta-Inceleme-33/cakisma.txt) tekrar başarısız oldu. İki dosya da okunuyor. Yedek bağlantısı taşınmış dosyanın eski konumunu yedek altında arıyor. [Oturum betiği](vm/punta-session) 171–185 arasında hedefin gerçekten yedekte mi yoksa etkin konumda mı olduğunu denetlemeli.

## Test ve performans kapsamı

| Kontrol | Sonuç |
|---|---|
| [Normal](Punta-Inceleme-33/normal.txt) ve [strict](Punta-Inceleme-33/strict.txt) | 114’er başarılı kontrol |
| [Web](Punta-Inceleme-33/derleme.txt), [Dock](Punta-Inceleme-33/Dock.txt), [MenuServer](Punta-Inceleme-33/MenuServer.txt) | Üçü de x86-64 ELF olarak bağlandı. Sözdizimi taramasında sırasıyla 20, 6 ve 26 uyarı var. |

Derlemelerde ana sistem GCC’si ve ISO hazırlık dizinindeki başlıklar ile kütüphaneler kullanıldı. Tam GNUstep uygulama paketleri oluşturulmadı. Yeni Web kodu boyut bildirimlerini yaklaşık 50–60 ms aralıklarla birleştiriyor ve WebKit bellek baskısı eşiklerini düşürüyor. Bunlar ölçülmüş RAM veya gecikme değerleri değil. Dizin izleme aralığı 120 ms’den 500 ms’ye çıktı. Sonraki fiziksel testte aynı donanımda boşta CPU, sekme başına bellek, yeniden boyutlandırma sonrası son kare ve dosya değişikliğinin görünme süresi karşılaştırılmalı.
