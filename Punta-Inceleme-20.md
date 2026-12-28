# Punta OS · 20. inceleme · Tema değişikliğinin etkisi

19 Aralık 2026 · [Önceki inceleme](Punta-Inceleme-19.md) · [Kararlılık yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

**Karar önerisi — Mevcut çalışmayı koruyun, görsel değişiklikleri şimdilik durdurun.** Kaynak incelemesi toplu geri dönüşü gerektiren bir hata göstermedi. En somut risk, yerel değişikliklerin eksik aktarılması. Grafik oturumda kullanıcı etkileşimi henüz doğrulanmadı.

## Değişikliğin kapsamı

Son incelemedeki `eebbab5` sonrasında `bf07663` ortak araç çubuğunu ve denetim çizimini, `6fd87cb` Lucide yazı tipini, sekme ve tablo başlıklarını değiştirdi. Bunun üzerinde 12 izlenen dosyada yerel değişiklik ve 3 yeni tema dosyası var. Ortak çizim kodu, pencere yöneticisi, Dock ve uygulamalar etkilendi. Başlangıçta istenen küçük değişikliğin tam tarifi bilinmediğinden hangi düzenlemenin istenmeden yapıldığı belirlenemedi.

## Bulgular

### 1. Yüksek · Eksik aktarım derlemeyi durduruyor

[PuntaThemeConfig.h](PuntaKit/PuntaThemeConfig.h), [PuntaThemeTokens.h](PuntaKit/PuntaThemeTokens.h) ve [theme.conf](PuntaTheme/theme.conf) Git takibinde değil. [render.c](puntawm/render.c#L2) ve [PuntaToolbar.h](PuntaKit/PuntaToolbar.h#L5) bu başlıklara doğrudan bağlı. Son commit'in dosyalarına güncel render.c eklenerek yapılan yalıtılmış ön işlem denemesi eksik PuntaThemeConfig.h hatasıyla durdu. Bu sonuç yalnızca yeni değişikliklerin eksik aktarıldığı senaryo için geçerli.

Üç dosya da 19 Aralık ISO’sunda var. Bu dosyaların ve PuntaToolbar.h başlığının imajdaki içerikleri yerel kopyalarıyla birebir eşleşti. [ISO betiği](iso/build_punta_iso.sh#L139) çalışma dizinini kopyalıyor. Bir sonraki Git kaydında üç yeni dosyayı bağımlı kodla birlikte alın ve temiz kopyadan derleme yapın.

### 2. Orta · Tema dosyasının etkisi sınırlı

[Yükleyici](PuntaKit/PuntaThemeConfig.h#L183) ilk okumayı önbelleğe alıyor. Geçici kullanıcı dizininde gerçek C yardımcısını çalıştırdım. Pencere rengini siyahtan kırmızıya değiştirince aynı süreçte kırmızı bileşeni 0 kaldı. Yeni süreçte 1 oldu. Açık uygulamalar renk değişikliğini kendiliğinden almıyor.

[Ana düğme çiziminde](PuntaTheme/PuntaTheme.m#L1943) sabit yarıçap ve renkler de bulunuyor. Tema dosyasının bütün kontrolleri değiştirdiği varsayılmamalı. Kararlılık döneminde önce yeniden oturum açma gereksinimini belgeleyin ve hangi bileşenlerin ayarlara uyduğunu doğrulayın.

### 3. Orta · Sekme çizimi ile tıklama alanı ayrışabilir

[Varsayılan çizim](PuntaTheme/PuntaTheme.m#L2041) sekme alanlarını hesaplıyor. [Özel çizim](PuntaTheme/PuntaTheme.m#L2080) görünür alanı en az 14 birim genişletiyor ve sonraki sekmeleri sağa kaydırabiliyor. Bu yöntemde tıklama alanına eşdeğer bir güncelleme görünmüyor. Bu bir kod incelemesi bulgusudur. Gerçek tıklama hatası doğrulanmadı.

Dar pencerede üç veya daha çok sekmenin soluna, ortasına ve sağına tıklayın. Türkçe ve İngilizcede görünen başlıkla açılan paneli karşılaştırın. Ayrıca [ortak NSCell çizim değişikliği](PuntaTheme/PuntaTheme.m#L1178) nedeniyle açılır listeleri, onay kutularını ve radyo düğmelerini fare ve klavyeyle sınayın.

## Test kanıtları

| Kontrol | Sonuç |
|---|---|
| Mevcut çalışma dizininde katı test | 71 kontrol geçti. Yerel chroot içinde AppKit başlıkları bulunamadığından Objective-C aşaması çalışmadı ve komut başarısız oldu. |
| Aynı kaynakların geçici kopyası ve ISO’dan çıkarılan geliştirme başlıkları | Katı testte 107 kontrol geçti. 36 Objective-C hedefinde toplam 114 uyarı var. |
| ISO bütünlüğü | punta-os-live-amd64.iso, yanındaki SHA-256 dosyasıyla eşleşti. |
| Lucide eşlemesi | Açıklamalarından ayrıştırılan 33 simge kodu, fontun HarfBuzz ile okunan glif adlarıyla eşleşti. Görsel yön ve hizalama sınanmadı. |
| Git | git diff --check temiz. Mevcut ISO’nun bütün yürütülebilirlerinin kaynaklarla aynı sürümde olduğu doğrulanmadı. |

## Sonraki karar

1. Tema değişikliğini ayrı bir çalışma olarak koruyun. Temiz kaynak kopyasında derlemeyi yeniden üretin.
2. Aynı sanal makine ayarlarında mevcut ISO’yu ve mümkünse eebbab5 tabanlı referans imajı karşılaştırın. Aynı pencere boyutu, dil ve ölçeği kullanın.
3. Önce sekmeleri ve ortak kontrolleri, ardından Web, Notlar, Terminal, Disk İzlencesi ve Dock’u sınayın. Disk İzlencesinde yalnızca arayüzü kontrol edin.
4. Tekrarlanabilir bozulma varsa yalnızca ilgili çizim değişikliğini yalıtın. Kararlılık yol haritasındaki donanım ve kurulum testlerini açık tutun.

Kaynak kod, kullanıcı ayarları ve ISO değiştirilmedi. Commit veya geri alma yapılmadı. Bu turda tam derleme, ISO açılışı, sanal makine ve fiziksel donanım denemesi yapılmadı.
