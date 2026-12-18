# Punta OS: Merkezi Yerelleştirme (`PUNTAL`) ve Sıfır Sabit Metin Kuralı

Punta OS çok dilli (`tr`, `en` ve gelecekte `de`, `fr`, `ru`) bir işletim sistemidir. Gelecek dillerin sorunsuz eklenebilmesi için tüm arayüz metinleri **yalnızca** merkezi yerelleştirme altyapısı (`PuntaKit/PuntaLocalize.h` → `PUNTAL(...)`) üzerinden yönetilir.

1. **Sıfır Sabit Arayüz Metni (No Hardcoded UI Strings):**
   - Tüm `Punta*` uygulamaları, 14 Denetim Masası eklentisi (`PuntaPrefPanes/`), `PuntaTheme/` ve `PuntaKit/` içindeki kullanıcıya görünen **her metin** (pencere başlıkları, sekmeler, düğmeler, etiketler, tablo sütun başlıkları, menü öğeleri, açılır listeler, yer tutucular, durum satırları, uyarı ve onay pencereleri) mutlaka `PUNTAL(@"Anahtar", @"İngilizce Varsayılan")` makrosuyla yazılır.
   - Kaynak kodun içinde çıplak `@"..."` İngilizce veya Türkçe arayüz metni bırakılamaz.
2. **Dil Tablolarında Birebir Anahtar Eşitliği (1:1 Parity):**
   - Kodda kullanılan her `PUNTAL(...)` anahtarı `PuntaLocalization/tr.strings` ve `PuntaLocalization/en.strings` (ve ileride eklenecek tüm dil dosyaları) içinde eksiksiz ve tekil (tekrarsız) olarak yer almak zorundadır.
   - `en.strings` anahtarları her zaman temiz İngilizce kaynak metin (veya anlamlı anahtar) olur; Türkçe karşılıklar yalnızca `tr.strings` içinde tutulur (kod içinde doğrudan Türkçe sabit metin yazılmaz).
3. **Otomatik Denetim Zorunluluğu:**
   - Bu kural [tests/run_tests.py](file:///home/eminyaren/OS7GEMINI/tests/run_tests.py) (`make test` / `--strict`) tarafından otomatik olarak denetlenir. Eksik anahtar, tekrarlı anahtar veya yerelleştirilmemiş arayüz çağrısı testten geçemez.
