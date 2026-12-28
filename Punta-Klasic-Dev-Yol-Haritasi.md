# Punta OS ve Klasic-Dev yol haritası

18 Aralık 2026 · İlk sürüm · Paralel geliştirme dönemi

**Punta OS’ta yeni özellik geliştirmeye ara veriyoruz. Klasic-Dev kendi planından devam ediyor.** İlk ortak değerlendirmeyi Klasic-Dev’de baştan sona çalışan bir masaüstü oturumu gösterebildiğimizde yapacağız. O zamana kadar depolar ve mimariler bağımsız kalacak. Kod aktarımı ve birleşme ertelendi.

| Proje | İlk somut çıktı | Başarıyı nasıl göstereceğiz? |
|---|---|---|
| Punta OS | Sürümü belirli bir ISO için kararlılık raporu | Aynı imajla tekrarlanabilen kurulum, donanım ve günlük kullanım sonuçları |
| Klasic-Dev | Tek ekranlı çalışan masaüstü prototipi | Aynı oturumda dosya yönetimi, belge düzenleme, uygulama geçişi ve güvenli çıkış gösterimi |

Bu rapor çalışma yönünü kayda geçirir. Aşağıdaki süreler ve kabul ölçütleri ilk değerlendirme için öneridir. Kutular, yeni turda kanıt toplandıkça işaretlenecek.

## 1. Punta OS · Mevcut sürümü kararlı hâle getirme

[19. incelemede](Punta-Inceleme-19.md) `eebbab5` sürümünde normal ve katı testlerin her biri 96 kontrolden geçti. 16 dosyada 114 derleyici uyarısı kaldı. Önceki VirtualBox denemesi olumlu sonuçlandı. [Fiziksel sistem notlarında](Punta_sistem%20_testleri) iki bilgisayarda görüntü ve Bluetooth sorunları kaydedildi. Güncel imajda bu sorunların durumu henüz bilinmiyor.

**Kapsam** — Hata düzeltmeleri, donanım uyumluluğu, veri bütünlüğü, performans ve bunları doğrulayan testler. Yeni uygulamalar, kapsamlı arayüz değişiklikleri ve temel bileşen değişimleri bekleyecek.

### Test sırası

| Sıra | Yapılacak çalışma | Geçiş ölçütü |
|---|---|---|
| P1 | Referans imajı belirle. Git kimliğini, yerel değişiklikleri, ISO SHA-256 değerini ve test çıktılarını kaydet. | Denenen kaynak ve imaj eşleştirilebiliyor. Düzeltme sonrası üretilen imaj ayrı kaydediliyor. |
| P2 | VirtualBox ve QEMU’da UEFI ve klasik BIOS açılışını dene. Boş sanal diske kur, ISO’yu çıkar ve iki kez yeniden başlat. | Kurulu oturum her seferinde açılıyor. Aynı kurulumun machine-id değeri korunuyor, iki bağımsız kurulumun kimlikleri farklı. |
| P3 | Ayrı sanal disk kopyalarında yanına kurulum, seçili bölüme kurulum, yükseltme ve kurtarma akışlarını dene. | Korunacak bölümlerdeki örnek dosyaların özetleri aynı kalıyor. Önceki sistem açılıyor. Belirsiz EFI hedefinde işlem yazmadan duruyor. |
| P4 | Aşağıdaki fiziksel donanım senaryolarını aynı imajla tekrarla. | Her senaryo için cihaz, sürücü, sonuç ve gerekirse hata kaydı mevcut. |
| P5 | En az dört saatlik oturumda Web, Fener ve belge işlemlerini tekrarla. Uyku ve uyanma, disk dolması, kayıt iptali ve oturum kapatmayı dene. | Veri kaybı, donma veya çökme yok. Başlangıç, ara ve son bellek ölçümlerinde sürekli artış varsa nedeni incelenmiş. |

Bölümleme ve hata benzetimlerinde yalnızca gözden çıkarılabilir sanal diskler kullanılacak. Fiziksel testlere canlı ortamda başlanacak.

### Önceki donanım bulgularının yeniden testi

- [ ] **Radeon RX580** — Yüklenen sürücüyü ve ekran modlarını kaydet. Monitörün doğal çözünürlüğünün seçilebildiğini doğrula.
- [ ] **Intel ve GTX 1050** — Masaüstünü iki ekrana genişlet. Dock tek ekranda bütünüyle görünsün. İkinci ekranda simge taşıma ve sağ tık çalışsın. Ekranı çıkarıp yeniden bağla.
- [ ] **Bluetooth** — Cihaz seçme, eşleştirme, bağlantıyı kesme ve yeniden bağlanmayı dene. Başarısız eşleştirmede panelin yanıt vermeye devam ettiğini kontrol et.

**Öncelik sırası** — Veri kaybı, yanlış diske yazma ve açılış sorunları ilk sırada. Ardından donmalar ve günlük kullanımı engelleyen donanım sorunları geliyor. Derleyici uyarıları etkilerine göre ele alınacak. [14 karakterli adlarda bildirim genişliği](Punta-Inceleme-19.md) gerçek arayüzde kontrol edilecek.

**Dönem sonu** — Kritik sorunlar kapanmış, düzeltmeler aynı senaryoyla yeniden doğrulanmış ve kalan donanım kısıtları belgelenmişse kontrollü beta kararı değerlendirilecek. Denenmeyen senaryolar açık kalacak.

## 2. Klasic-Dev · İlk bütünleşik prototip

Çalışma kökü `Klasic-Dev/system`. Yerel Git tabanı `ea3210c`. 15 Aralık tarihli çalışma belgeleri commit sonrasındaki yerel ilerlemeyi de içeriyor. OS7WM, ortak menü, Workspace ve TextEdit ile tek ekranlı denemeler yapılmış. Bu sonuçlar korunacak ve mevcut iş sırasından devam edilecek.

### İlk gösterimin senaryosu

1. [ ] **Oturumu başlat.** Belgelenmiş tek bir başlatma yoluyla OS7WM, ortak menü, masaüstü ve Dock birlikte çalışsın. Deneme sırasında bileşenleri elle yeniden başlatmak gerekmesin.
2. [ ] **Dosyalar ile çalış.** Bir klasör oluştur, belgeyi masaüstüne kopyala. Dışarıdan yapılan değişiklik görünürken seçimin korunduğunu göster.
3. [ ] **TextEdit ile düzenle.** Belgeyi aç, Türkçe metin ekle, kaydet ve yeniden aç. İçerik aynı kalsın.
4. [ ] **Uygulamalar arasında geç.** Alt+Tab ve Dock ile pencereye dön. Klavye odağı, etkin uygulama menüsü ve kısayollar aynı uygulamayı izlesin.
5. [ ] **Hata ve iptal davranışını göster.** Kaydedilmemiş belgeyle çıkışı iptal et. Ayrı bir denemede menü hizmetini durdurup geri getir. Belge korunsun, bekleyen komut iki kez çalışmasın.
6. [ ] **Oturumu tamamla.** Dosyayı Çöp’e taşı, geri yükle ve içeriğini doğrula. Oturumu normal biçimde kapatıp yeniden aç.

**Prototip kabul önerisi** — Senaryoyu iki temiz başlangıçtan tekrarla. Kullanılan kaynak sürümünü, yerel değişiklikleri, başlatma tarifini ve her adımın sonucunu kaydet. İlk gösterim için tam ISO, bağımsız grafik giriş ekranı veya Punta’daki tüm uygulamalar gerekmiyor.

Klasic-Dev’in yerel başvuru belgeleri aynı çalışma alanındaki [sistem özeti](../GPT_Projeleri/FEDORA_WORKING_2026-10-30/Klasic-Dev/system/README.md), [iş sırası](../GPT_Projeleri/FEDORA_WORKING_2026-10-30/Klasic-Dev/system/docs/NEXT-WORK.md) ve [masaüstü doğrulama kaydı](../GPT_Projeleri/FEDORA_WORKING_2026-10-30/Klasic-Dev/system/docs/verification/WORKSPACE-DESKTOP-2026-12-15.md).

## 3. Ortak değerlendirme ve karar

İlk ilerleme kontrolü için önerilen aralık **15–29 Ocak 2027**. Prototip o tarihte hazır değilse eksik adımlar kaydedilecek ve bağımsız geliştirme sürecek. Prototip hazır olduğunda aynı dosya işlemi, kayıt iptali, odak geçişi ve menü hizmeti kesintisi iki sistemde karşılaştırılacak.

| Karar sorusu | İncelenecek kanıt |
|---|---|
| Hangi bileşen daha güvenilir? | Tekrarlanabilir hata, veri bütünlüğü ve kurtarma sonuçları |
| Kullanıcı hangi işlemleri kesintisiz tamamlıyor? | Aynı senaryoda tamamlanan adımlar, elle müdahale ve erişilebilirlik sonuçları |
| Bir bileşeni taşımak ne gerektiriyor? | Bağımlılıklar, API uyumu, test kapsamı, bakım yükü ve geri dönüş yöntemi |

Değerlendirme sonunda bağımsız devam, sınırlı bir bileşen denemesi veya daha kapsamlı birleşme incelemesi seçeneklerinden biri gerekçesiyle kaydedilecek. Prototipin tamamlanması tek başına birleşme kararı oluşturmayacak.

### Her iki proje için test kayıt şablonu

| Tarih ve sürüm | Ortam | Senaryo | Beklenen ve gözlenen sonuç | Durum | Kanıt ve yeniden test |
|---|---|---|---|---|---|
| — | — | — | — | Denenmedi | — |

Durumlar **geçti**, **kaldı**, **engellendi** veya **denenmedi** olarak kaydedilecek. Her hata için yeniden üretme adımları ve düzeltmenin doğrulandığı sürüm saklanacak.
