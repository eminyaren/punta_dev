# Punta OS · On beşinci kontrol raporu

18 Aralık 2026 · Yerel çalışma kopyası · Git tabanı `e3e760f` · [Önceki rapor](Punta-Inceleme-14.md)

**Önceki fotoğraf kaybı hatası, eksik ve bozuk kaynak senaryolarında giderildi.** Geçerli PNG ile değiştirme de başarılı oldu. İki ek durum aşağıda ayrı değerlendirildi.

## Fotoğraf değiştirme denemeleri

[Kullanıcılar panelindeki iki yardımcı işlevi](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L372) kaynak dosyadan alıp mevcut chroot içindeki GNUstep kitaplıklarıyla çalıştırdım. Geçici dizinde projenin balık ve kedi görsellerini kullandım. Gerçek kullanıcı dosyalarına dokunmadım.

| Girdi | Gözlenen sonuç |
|---|---|
| Bulunamayan dosya | İşlem başarısız oldu. Eski fotoğraf bayt düzeyinde aynı kaldı. |
| PNG uzantılı geçersiz içerik | Görüntü reddedildi. Eski fotoğraf bayt düzeyinde aynı kaldı. |
| Geçerli PNG | Yeni fotoğraf kaynakla birebir eşleşti. İlk üç denemenin ardından geçici avatar dosyası kalmadı. |
| Geçerli PNG'ye sembolik bağlantı | İşlem başarı bildirdi. Hedef bir bağlantı oldu ve kaynak taşınınca okunamaz hale geldi. |

## Ek bulgular

### Düşük öncelik · Sembolik bağlantı kaynağa bağımlı kalıyor

[Satır 389](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L389) bağlantıyı kopyalıyor. Denemede `dest.png -> new.png` oluştu. Dosya seçicisinin bağlantıyı çözmeden bu işleve iletip iletmediği grafik ortamda sınanmadı. Kaynak bağlantıysa görüntü verisini bağımsız bir normal dosyaya yazın veya bağlantıyı reddedin. Başarılı kayıttan sonra kaynak taşındığında da görüntü açılabilmeli.

### Orta öncelik · Sistem fotoğrafı güncellense bile eski fotoğraf görünebilir

Kod incelemesinde [görüntüleme sırası](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L248) ile [sistem dizinine kayıt yolu](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L408) arasında uyumsuzluk görüldü. Başka bir kullanıcı için sistem fotoğrafı güncellendiğinde, o kullanıcının okunabilir bir yerel fotoğrafı varsa panel önce onu gösteriyor. Aynı durum yerel kayıt başarısız olup sistem kaydı başarılı olduğunda da mümkün.

Yerel fotoğraf önceliği bilinçli bir tercihse başarı iletisinde sistem fotoğrafının kaydedildiğini ve yerel fotoğrafın görünmeye devam ettiğini belirtin. Yeni imajda iki ayrı görselle bu akışı doğrulayın. Bu bulgu gerçek hesaplarla sınanmadı.

## Genel kontroller

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 95 kontrolü geçti. Hata veya atlama görülmedi.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada toplam 114 uyarı sürüyor.
- Türkçe ve İngilizce dosyalarında 890'ar kayıt var. Kullanılan 830 anahtar iki dilde de bulundu.
- [Yeni avatar testi](tests/run_tests.py#L719) kaynak metindeki ifadeleri kontrol ediyor. Yukarıdaki dosya denemeleri ayrı çalıştırıldı. Bunların kalıcı testlere eklenmesi önerilir.
- İzlenen 13 dosyada yerel değişiklik var. `git diff --check` temiz. Test öncesi ve sonrası `git diff` SHA-256 özeti aynı kaldı.

`2d9e2a696052ab1aaf4cc3839a77f4b457780aae2652f6cd9a492d2d141ea639`

Git güncellenmedi ve ISO hazırlanmadı. Tam derleme, yetkili sistem dizinine kayıt, grafik arayüz, sanal makine ve fiziksel donanım testleri yapılmadı.
