# Punta OS · On altıncı kontrol raporu

18 Aralık 2026 · Yerel çalışma kopyası · Git tabanı `e3e760f` · [Önceki rapor](Punta-Inceleme-15.md)

**Önceki iki bulgu sınanan kod yollarında giderildi.** Sembolik bağlantıdan seçilen fotoğraf bağımsız olarak kaydediliyor. Sistem fotoğrafı değiştirildiğinde panel yerel fotoğrafı göstermeyi sürdürecekse artık buna özel bir ileti seçiyor. İletinin tamamının ekranda okunabildiği henüz doğrulanmadı.

## Yeniden sınanan davranışlar

| Deneme | Sonuç |
|---|---|
| [Yerel kayıt](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L382) ve [sistem kaydı](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L429) için sembolik bağlantı seçimi | İki hedef de normal dosya oldu. Kaynak taşındıktan sonra ikisi de özgün PNG ile bayt düzeyinde aynıydı ve GNUstep ile yeniden okunabildi. |
| Yerel fotoğraf yokken sistem kaydı | Panelin seçim kodu sistem fotoğrafını ve PictureUpdatedSystemFmt iletisini seçti. |
| Geçerli yerel fotoğraf varken sistem kaydı | [Yerel fotoğraf](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L248) önceliğini korudu. [Bildirim kodu](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L437) PictureUpdatedSystemLocalOverrideFmt anahtarını seçti. İki dilde de karşılığı var. |
| Eksik ve bozuk kaynakla yerel kayıt | İki işlem de reddedildi. Eski fotoğrafın içeriği değişmedi. |

Denemelerde panelden alınan Objective-C kodu, mevcut chroot GNUstep kitaplıkları ve projenin kedi ve balık görselleri kullanıldı. Hesap bilgisi taklit edildi. Ev ve sistem dizinleri geçici klasörlere yönlendirildi. Sistem kopyalama komutu bu klasörlerde yetki yükseltmeden çalıştırıldı.

## Düşük öncelik · Yeni bildirimin sonu kesilebilir

[Durum alanı](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L211) 480 × 20 birim ve yazı boyutu 10,5 punto. Örnek kullanıcı adı olarak `sample` ile Noto Sans üzerinden yapılan yaklaşık tek satır ölçümünde Türkçe metin 674, İngilizce metin 514 birim tuttu. Yerel fotoğrafın önceliğini açıklayan bölüm sonda yer alıyor. Gerçek arayüzün yazı tipi ve ölçeği sonucu değiştirebilir.

Türkçe ileti için “Sistem fotoğrafı kaydedildi. Yerel fotoğraf gösteriliyor.” önerilir. Yeni ISO'da iki dilde de iletinin tamamının göründüğünü kontrol edin.

## Genel kontroller

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 95 kontrolü geçti. Hata veya atlama görülmedi.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada toplam 114 uyarı sürüyor.
- Türkçe ve İngilizce dosyalarında 891'er kayıt var. Kullanılan 831 anahtar iki dilde de bulundu.
- [Kalıcı avatar testi](tests/run_tests.py#L719) kaynak metni tarıyor. Yukarıdaki dosya ve ileti seçim denemeleri bu inceleme için ayrıca çalıştırıldı.
- İzlenen 13 dosyada değişiklik var. `git diff --check` temiz. Test öncesi ve sonrası `git diff` SHA-256 özeti aynı kaldı.

`e88bd459e9f02a604670fddda523402e6075cfde1a16a6869ee77caebad17fcb`

Git güncellenmedi ve ISO oluşturulmadı. Tam derleme, gerçek yetkilendirme, grafik arayüz, sanal makine ve fiziksel donanım bu turda sınanmadı.
