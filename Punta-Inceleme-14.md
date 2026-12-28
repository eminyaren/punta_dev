# Punta OS · On dördüncü kontrol raporu

18 Aralık 2026 · Yerel çalışma kopyası · Git tabanı `e3e760f` · [Önceki rapor](Punta-Inceleme-13.md)

**Önceki dört bulgu incelenen kod yollarında giderildi.** Yeni kontrolde profil fotoğrafı değiştirilirken eski dosyanın kaybolabildiği doğrulandı. ISO öncesinde bu hatanın düzeltilmesini öneriyorum.

## Orta öncelik · Başarısız fotoğraf değişikliği eski dosyayı siliyor

[Kullanıcılar paneli, 374–394](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L374) oturum açmış kullanıcının mevcut `.punta_avatar.png` dosyasını yeni fotoğrafı kopyalamadan önce siliyor. Seçilen dosya bu sırada taşınırsa kopyalama başarısız oluyor. Sistem dizinine yapılan ikinci deneme eski dosyayı geri getirmiyor.

Geçici bir dizinde örnek bir eski fotoğraf dosyası ve bulunamayan bir kaynakla yöntemin yerel dosya işlemlerini çalıştırdım. Sonuç `avatar_exists=0` oldu. Gerçek kullanıcı dizinine dokunulmadı.

Yeni fotoğrafı önce aynı dizinde geçici bir dosyaya kopyalayın. Görüntü okunabiliyorsa atomik olarak eski dosyanın yerine taşıyın. Hata durumunda eski dosyanın içeriğinin değişmediğini test edin.

## Önceki bulguların yeniden kontrolü

| Bulgu | Sonuç ve kanıt |
|---|---|
| [Hesap açıldıktan sonra parola atama hatası](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L595) | Yetkili komutları taklit eden denemede liste bir kez yenilendi, yeni kullanıcı seçildi ve parola atanamadığı bildirildi. Hesap açma başarısız olduğunda parola işlemine geçilmedi. Tam başarı yolu da geçti. |
| [Çok satırlı parola](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L52) | Hesap ekleme ve parola değiştirme yöntemlerinde CR ve LF ayrı ayrı denendi. Dört durumda da uyarı verildi ve hiçbir yetkili komut çağrılmadı. |
| [Profil fotoğrafı çevirileri](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L379) | Sonuç iletileri ve pencere başlığı PUNTAL kullanıyor. Türkçe ve İngilizce karşılıklar mevcut. |
| [Etkinlik süreç filtresi](PuntaActivity/main.m#L244) | Örnek süreç listesinde uygulamanın kendi ps alt süreci elendi. Başka bir üst sürece bağlı ps ve head satırları korundu. |

## Testler ve kapsam

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 94 kontrolü geçti. Hata veya atlama görülmedi.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada toplam 114 uyarı sürüyor. Sayı önceki raporla aynı.
- Her iki dilde 889 anahtar var. Kullanılan 829 anahtarda eksik yok. Biçim parametresi içeren 129 kayıtta parametre türleri ve sırası eşleşiyor.
- [Otomatik denetimler](tests/run_tests.py#L706) hesap ve süreç işlemlerinde kaynak metindeki belirli ifadeleri arıyor. Bu rapordaki yalıtılmış Objective-C senaryoları geçici olarak çalıştırıldı. Kalıcı testlere eklenmeleri önerilir. [Çeviri taraması](tests/run_tests.py#L153) da çok satırlı koşullu ifadeleri kaçırabilir.
- İzlenen 13 dosyada değişiklik var. `git diff --check` temiz. Testler öncesinde ve sonrasında `git diff` SHA-256 özeti aynı kaldı.

`d2583c4105420d5cb4b7e987ce9d6be2d1648bdf29149522e61b7f0af8a99d07`

Git güncellenmedi ve ISO hazırlanmadı. Tam derleme, gerçek hesap işlemleri, grafik arayüz, VirtualBox, QEMU ve fiziksel donanım bu turda sınanmadı. Yeni imajda özellikle uzun Türkçe parola uyarısının görünürlüğü, profil fotoğrafı hata yolu ve Etkinlik seçiminin yenileme sırasında korunması doğrulanmalı.
