# Punta OS · 30. inceleme

20 Aralık 2026 · [29. rapor](Punta-Inceleme-29.md) · HEAD `7cafd51` ve üç yerel dosya (+228/−39). Git diff SHA-256 değeri `c27388663690574c035550e7d51a56801121f0fc612bb8768c27f3f9c63b9c5a`.

**29. rapordaki üç hata önceki deneylerde giderildi.** Ek testlerde iki tür sembolik bağlantının taşımadan sonra çalışmadığı görüldü. Özgün dosyaların silindiğine dair bulgu yok.

## Düzeltmelerin doğrulanması

| Önceki sorun | Yeni sonuç |
|---|---|
| GPU ayarlarının yeniden başlatmada kalması | [Web](PuntaWeb/main.m) 3776–3778 ve 4883–4918. Kaynaktan alınan ortam ayarları gerçek exec ile sınandı. Varsayılan kurtarmada Skia CPU değeri 1, H.264 ve VP9 donanım çözücü öncelikleri NONE oldu. Ayrı deneylerde açık VA-API tercihi ve özel GStreamer sıralaması korundu. EGL başlangıcı deneyde taklit edildi. |
| Çakışmada bağlantının farklı içerik açması | Yeni hedef farklıysa etkin dizine yanlış bağlantı konmadı. Yedekteki bağlantı üzerinden eski içerik okundu. |
| Sonradan taşınan cache/file hedefi | Önce dosyalar, sonra bağlantılar işlendi. Etkin bağlantı eski içeriği açtı. İlk yer imi örneği de geçti. |

## Yeni bulgular

### Orta · Dizin bağlantısı yedekte bozuluyor

[vm/punta-session](vm/punta-session) 71–78, 118–129 ve 170–176. data/link → ../cache örneğinde cache/file başarıyla taşındı. Başarı kaydı yalnızca tekil dosya ve bağlantılar için tutulduğundan cache dizini doğrulanamadı. Etkin konumda bağlantı oluşmadı. Yedekteki bağlantının hedefi de boş dizin temizliği sırasında kaldırıldı.

Dizin taşımasının tamamlandığını ayrıca izleyin. Altında çakışma bulunmayan dizinleri yeni konuma eşleyin. Deneyde link/file üzerinden aynı içeriğin okunmasını şart koşun.

### Orta · Yedekleme etkin bağlantının hedefini değiştiriyor

[vm/punta-session](vm/punta-session) 79–96 ve 142–150. data/link → ../other örneğinde other dosyası eşleme listesinde yok. Betik eski mutlak yolu kullanıyor ve o anda dosya var olduğu için bağlantıyı yayımlıyor. Son adımda eski PuntaWeb dizini yedeğe taşınınca etkin bağlantı bozuluyor.

Yedeğe gidecek ağaç içindeki eşlenmemiş hedefleri ayırt edin. Bu bağlantıları hedefleriyle birlikte yedekte bırakın veya son konuma yönlendirin. Doğrulamayı yedekleme tamamlandıktan sonra tekrarlayın.

## Derleme ve testler

- [Normal](Punta-Inceleme-30/normal.txt) ve [strict](Punta-Inceleme-30/strict.txt) testlerde 114’er kontrol geçti. Web sözdizimi kontrolü 20 uyarı bildirdi. Git diff --check temiz.
- [Bağımsız derleme](Punta-Inceleme-30/derle.sh) ana ortamın GCC derleyicisi ve ISO hazırlık kökünün başlık ve kütüphaneleriyle başarılı. [Derleme kaydı](Punta-Inceleme-30/derleme.txt) x86-64 ELF çıktısını ve EGL/GLESv2 bağımlılıklarını gösteriyor. [Proje testinde](tests/run_tests.py) 945. satır hâlâ MAKE=echo kullanıyor. Tüm uygulamaların GNUstep paket derlemesi doğrulanmadı.
- [Ek deney betiği](Punta-Inceleme-30/kontrol.sh) ve [çıktıları](Punta-Inceleme-30/deney.txt) incelenen sürüme özgü. Betik satır numaralarına bağlı. Kalıcı testlere iki yeni bağlantı örneğini ve kurtarma ortamı denetimini ekleyin.
- ISO sağlama toplamı geçti ve 29. raporla aynı. Güncel ISO üretilmedi. Fiziksel GPU ile çalıştırma, sekme kurtarma ve gerçek yükseltme sınanmadı.
