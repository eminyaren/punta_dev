# Punta OS: Flat-Platinum Arayüz Tasarım Sistemi ve Ortak Bileşen Kuralı

Punta OS'taki tüm uygulamalar (`Punta*`), Sistem Ayarları (`PuntaSettings`), 14 Denetim Masası paneli (`PuntaPrefPanes/`) ve yeni geliştirilecek tüm üçüncü parti/SDK uygulamaları tek bir **düz, simgesel, modern (Flat-Platinum)** görsel dili paylaşır.

1. **Ortak Araç Çubuğu (`PuntaKit/PuntaToolbar.h`) Zorunluluğu:**
   - Her uygulamanın araç çubuğu sabit **36 px** yükseklikte (`#ECECF0` düz zemin, `1 px #CECED6` alt çizgi) olur ve `PuntaKit/PuntaToolbar.h` yardımcılarıyla kurulur.
   - Araç çubuğunda kaba 3B kabartmalı metin düğmeleri (`Open...`, `Rot L`, `Fit` vb.) yerine **`26 × 26 px` düz simge düğmeleri** (`puntaToolbarIconButton`), `1 px × 18 px` dikey grup ayırıcıları (`puntaToolbarSeparator`) ve gerektiğinde düz parçalı kontroller (`puntaSegmentedGroup`) kullanılır.
   - Tüm araç çubuğu simgeleri `PuntaKit/PuntaToolbar.h` içindeki tek monokrom vektör ailesinden (`1.75 px` çizgi kalınlığı) üretilir; her simgesel düğmede mutlaka `PUNTAL(...)` ile yerelleştirilmiş `setToolTip:` bulunur.
2. **Canlı Vurgu Rengi (Dynamic Accent Color):**
   - Birincil eylem düğmeleri, aktif/seçili araç çubuğu düğmeleri, aktif sekme/takvim/liste vurguları ve odak halkaları **asla** sabit renk koduyla yazılmaz; daima kullanıcının seçtiği canlı vurgu rengini okuyan `puntaAccentColor(alpha)` ve otomatik kontrast metin rengini veren `puntaContrastTextColor(bg)` kullanılır.
3. **Düz Yüzeyler, Sekmeler, Tablolar ve Durum Çubuğu:**
   - Standart düğmeler, açılır listeler, metin kutuları, sekmeler ve tablo başlıkları `PuntaTheme` tarafından `1 px` yumuşak kenarlıklı (`#C6C6D0`) ve düz yüzeyli olarak çizilir; uygulama içinde özel 3B kabartma çizilmez.
   - Alt durum çubuğu kullanan her uygulama standart **24 px** `PuntaStatusBar` + `PuntaKit/PuntaTextFit.h` (`puntaConfigureStatusLabel`, `puntaSetStatusText`) yapısını kullanır.
4. **Gelecekteki Uygulamalar & SDK Şablonu:**
   - Yeni eklenen her `Punta*` uygulaması, Denetim Masası paneli ve `sdk/templates/HelloPunta` şablonu bu tasarım sistemini ve `PuntaKit/PuntaToolbar.h` API'sini kullanmak zorundadır.
