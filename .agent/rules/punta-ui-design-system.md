# Punta OS: Flat-Platinum Arayüz Tasarım Sistemi ve Ortak Bileşen Kuralı

Punta OS'taki tüm uygulamalar (`Punta*`), Sistem Ayarları (`PuntaSettings`), 14 Denetim Masası paneli (`PuntaPrefPanes/`) ve yeni geliştirilecek tüm üçüncü parti/SDK uygulamaları tek bir **düz, simgesel, modern (Flat-Platinum)** görsel dili paylaşır.

1. **Ortak Araç Çubuğu (`PuntaKit/PuntaToolbar.h`) Zorunluluğu:**
   - Her uygulamanın araç çubuğu sabit **36 px** yükseklikte (`#ECECF0` düz zemin, `1 px #CECED6` alt çizgi) olur ve `PuntaKit/PuntaToolbar.h` yardımcılarıyla kurulur.
   - Araç çubuğunda kaba 3B kabartmalı metin düğmeleri (`Open...`, `Rot L`, `Fit` vb.) yerine **`26 × 26 px` düz simge düğmeleri** (`puntaToolbarIconButton`), `1 px × 18 px` dikey grup ayırıcıları (`puntaToolbarSeparator`) ve gerektiğinde düz parçalı kontroller (`puntaSegmentedGroup`) kullanılır.
   - Tüm araç çubuğu simgeleri `PuntaKit/PuntaToolbar.h` içindeki tek monokrom vektör ailesinden (`1.75 px` çizgi kalınlığı) üretilir; her simgesel düğmede mutlaka `PUNTAL(...)` ile yerelleştirilmiş `setToolTip:` bulunur.
2. **Merkezi Tema Tokenları (`PuntaKit/PuntaThemeTokens.h`) ve Canlı Vurgu Rengi:**
   - Uygulama kodlarında sabit arka plan, kenarlık, metin veya vurgu rengi yazılmaz; tüm renkler ve ölçüler **`PuntaKit/PuntaThemeTokens.h`** üzerinden alınır (`puntaColorWindowBg()`, `puntaColorToolbarBg()`, `puntaColorSurfaceBg()`, `puntaColorTabInactiveBg()`, `puntaColorBorder()`, `puntaColorHairline()`, `puntaColorTextPrimary()`, `puntaColorTextSecondary()`, `puntaAccentColor(alpha)`, `puntaContrastTextColor(bg)`).
   - Bu sayede ileride yeni bir sistem teması eklendiğinde **hiçbir uygulamayı veya `puntawm`'i yeniden derlemeye gerek kalmadan** yalnızca `/Library/Punta/theme.conf` (`PuntaTheme/theme.conf`) dosyasını güncellemek yeterlidir; istisnasız tüm uygulamalar, pencere başlıkları (`puntawm`), Rıhtım (`PuntaDock`), yükleyici ve Denetim Masası panelleri otomatik olarak yeni temaya geçer.
3. **Düz Yüzeyler, Tek Sekme/Açılır Liste/Tablo Dili ve Durum Çubuğu:**
   - Standart düğmeler, açılır listeler (modern aşağı ok `⌄`), sekmeler (aktif sekmede üstte `2 px` canlı vurgu çizgisi), kaydırıcılar (canlı vurgu dolgusu) ve tablo başlıkları `PuntaTheme` tarafından tek merkezden çizilir; uygulama içinde özel 3B kabartma veya sabit mavi sekme/seçim rengi kullanılmaz.
   - Araç çubuğu simgeleri `PuntaFonts/lucide.ttf` (Lucide vektör simge fontu) üzerinden çizilir.
   - Alt durum çubuğu kullanan her uygulama standart **24 px** `PuntaStatusBarView` + `PuntaKit/PuntaTextFit.h` (`puntaConfigureStatusLabel`, `puntaSetStatusText`) yapısını kullanır.
4. **Gelecekteki Uygulamalar & SDK Şablonu:**
   - Yeni eklenen her `Punta*` uygulaması, Denetim Masası paneli ve `sdk/templates/HelloPunta` şablonu bu tasarım sistemini ve `PuntaKit/PuntaToolbar.h` API'sini kullanmak zorundadır.
