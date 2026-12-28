# Punta OS · On yedinci kontrol raporu

18 Aralık 2026 · Yerel çalışma kopyası · Git tabanı `e3e760f` · [Önceki rapor](Punta-Inceleme-16.md)

**Fotoğraf bildirimi kısaltılmış. Önceki örnekte taşma riski giderilmiş, uzun kullanıcı adlarında sürüyor.** Yeni otomatik denetim bir fotoğraf iletisini de atlıyor. Ayrı bir grafik arayüz testi yapılmadığı için aşağıdaki genişlikler tahmindir.

## 1. Türkçe bildirimlerde uzun kullanıcı adı riski

[Kullanıcılar paneli](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L211) 480 × 20 birimlik alan ve 10,5 punto yazı kullanıyor. Önceki rapordaki yöntemle Noto Sans ve `sample` kullanıldığında yerel fotoğraf önceliği iletisi Türkçede 674'ten 305'e, İngilizcede 514'ten 260 birime düştü.

Yeni [proje testi](tests/run_tests.py#L188) 96 DPI varsayımıyla 14 piksel kullanıyor. Aynı yöntemle [metin sığma kuralındaki](.agent/rules/punta-ui-text-fit.md) 10–16 karakter aralığının iki ucunu ölçtüm.

| İleti | Türkçe, sampleuser | Türkçe, mehmetyilmaz2026 | İngilizce, mehmetyilmaz2026 |
|---|---:|---:|---:|
| Yerel fotoğraf önceliği | 436 | **489** | 428 |
| Sistem fotoğrafı güncellendi | 438 | **490** | 416 |
| Hesap oluşturuldu ancak parola atanamadı | 463 | **516** | 409 |

480 piksel sınırını aşan en önemli ileti [parola atama uyarısı](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L673). Kullanıcı adı panelde zaten seçili olduğundan kısa bir metin yeterli olur. Örneğin “Hesap açıldı. Parola atanamadı. Yukarıdan ayarlayın.” Fotoğraf iletilerinde de kullanıcı adını veya dizin yolunu kaldırmak yer kazandırır. Gerçek GNUstep yazı tipi ve ölçeğiyle son kontrol yapılmalı.

## 2. Otomatik test ikinci iletiyi atlıyor

[Testin 209. satırındaki](tests/run_tests.py#L209) ifade ilk noktalı virgülde duruyor. [Koşullu bildirimin](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L447) ilk İngilizce metnindeki noktalı virgül taramayı erken bitiriyor. Testin çıkardığı anahtarları tam ifadeyle karşılaştırdım. İkinci dalın `PictureUpdatedSystemFmt` anahtarı eksikti.

Tırnak içindeki noktalı virgülleri dikkate almadan ifade sonunu bulun. İki dalın da tarandığını ayrı bir testle doğrulayın. Tek örnek olan `sampleuser` yanına 16 karakterlik bir ad ekleyin. Mevcut tarama yalnızca tercih panellerindeki belirli statusLabel kalıplarını kapsıyor.

## Genel sonuçlar

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 96 kontrolü geçti. Hata veya atlama bildirimi yok.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada 114 uyarı sürüyor.
- Her iki dilde 891 kayıt var. Kullanılan 831 anahtar iki dilde de bulundu.
- İzlenen 13 dosyada değişiklik var. Yeni metin sığma kuralı henüz Git takibinde değil. `git diff --check` temiz. Testlerden önce ve sonra izlenen değişikliklerin `git diff` SHA-256 özeti aynı kaldı.

`2e162f0e2fda45b1c3159a7513e392e7957c1e259f4a95ab3c0d25fe7c65ce0d`

Git güncellenmedi ve ISO hazırlanmadı. Tam derleme, grafik arayüz, sanal makine ve fiziksel donanım bu turda sınanmadı.
