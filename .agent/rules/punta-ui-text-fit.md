# Punta OS: Arayüz Metni Sığma ve Taşma Önleme Kuralı

Punta OS'taki sabit boyutlu arayüz alanlarında (durum çubuğu, tek satır etiket, düğme, sekme, açılır liste ve pencere başlıkları) Türkçe veya İngilizce metinlerin sonunun kesilmemesi için her yeni metin veya çeviri eklenmeden önce sığma denetimi yapılmalıdır.

1. **Hedef Alan Genişliği ve Yazı Boyutu Kontrolü:**
   - Durum çubuğu (`statusLabel`), tek satır `NSTextField`, `NSButton`, `NSTabViewItem`, `NSPopUpButton` veya pencere başlığına atanan her yeni metinde hedef bileşenin gerçek piksel genişliği (`NSMakeRect(..., w, h)`) ve yazı tipi boyutu (`systemFontOfSize:`) kontrol edilir.
   - Hem Türkçe hem İngilizce (ve diğer dillerdeki) karşılıkların — varsa `%@` / `%d` gibi yer tutucular yerine gerçekçi örnek değerler (ör. 10–16 karakterlik kullanıcı veya dosya adları) konarak — tek satıra taşmadan sığdığı doğrulanır.
2. **Sığmayan Metinlerde Öncelik Sırası ve `PuntaKit` Yardımcıları:**
   - Önce anlam kaybı olmadan daha kısa ve doğrudan bir ifade seçilir (gereksiz parantez içi açıklamalar veya tekrarlar çıkarılır).
   - Uzun dinamik adlar (kullanıcı adı, dosya adı vb.) içeren tek satır durum alanlarında `PuntaKit/PuntaTextFit.h` içindeki `puntaConfigureStatusLabel(...)` (son kesme / ellipsis), `puntaShortDisplayName(...)` ve `puntaSetStatusText(label, displayText, fullTooltip)` kullanılarak hem görünür taşma önlenir hem de fareyle üzerine gelindiğinde tam metnin okunması sağlanır.
   - Kritik bilgi kısaltılamıyorsa bileşenin genişliği/yüksekliği büyütülür (çok satırlı `NSTextField`) veya `NSRunAlertPanel` kullanılır; kullanıcı için önemli olan uyarı/sonuç bilgisi asla metnin kesilebilecek en sonuna bırakılmaz.
3. **Otomatik Doğrulama:**
   - `PuntaPrefPanes/` ve `Punta*` uygulamalarındaki sabit genişlikli durum metinlerinde uzunluk/genişlik taşması varsa `tests/run_tests.py` (`make test` / `--strict`) ile yakalanır ve ISO öncesi düzeltilir.
