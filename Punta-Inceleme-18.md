# Punta OS · On sekizinci kontrol raporu

18 Aralık 2026 · `df7daa0` · [Önceki rapor](Punta-Inceleme-17.md)

**17. rapordaki iki bulgu önceki deneme koşullarında giderildi.** Türkçe iletiler 16 karakterli örnek adla 480 piksele sığıyor. Test artık koşullu bildirimin iki dalını da okuyor.

## Bağımsız doğrulama

[Paneldeki](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L211) üç bildirimi proje testiyle aynı Noto Sans 14 piksel ölçüsünde, `mehmetyilmaz2026` kullanıcı adıyla yeniden ölçtüm. Değerler piksel cinsinden yaklaşık metin genişlikleridir.

| Bildirim | Önceki Türkçe | Güncel Türkçe | Güncel İngilizce |
|---|---:|---:|---:|
| Yerel fotoğraf önceliği | 489 | 411 | 428 |
| Sistem fotoğrafı güncellendi | 490 | 326 | 416 |
| Hesap açıldı ancak parola atanamadı | 516 | 431 | 409 |

[Testteki tarama ifadesini](tests/run_tests.py#L195) doğrudan [panel kaynağına](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L447) uyguladım. İngilizce metindeki noktalı virgüle rağmen aynı ifadeden hem `PictureUpdatedSystemLocalOverrideFmt` hem de `PictureUpdatedSystemFmt` çıktı. Test ayrıca iki anahtarın bulunduğunu kontrol ediyor.

## Kalan sınır · Geniş harfler ve uzun hesap adları

[Test](tests/run_tests.py#L219) tek metin parametresinde iki örnek ad kullanıyor. 16 adet m harfiyle Türkçe parola uyarısı yaklaşık 511 piksel tuttu. [Panelin kabul ettiği](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L23) 27 karakterlik `mehmetyilmazmuhendislik2026` ile aynı uyarı 512 piksele ulaştı. Bu uç durumlarda kesilme riski var. Gerçek arayüzde doğrulanmadı. Kritik uyarıda kullanıcı adını kaldırmak veya yalnızca adı kısaltmak bu riski azaltır.

## Test ve Git durumu

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 96 kontrolü geçti. Hata veya atlama bildirilmedi.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada 114 uyarı sürüyor.
- Türkçe ve İngilizce dosyalarında 891'er kayıt var. Kullanılan 831 anahtar her iki dilde de bulundu.
- Yerel main ve yerelde kayıtlı origin/main aynı commit'i gösteriyor. Uzak sunucuya bağlanılmadı. İzlenen dosyalar temiz. `git diff HEAD^ HEAD --check` sorun bildirmedi.

Bu turda kaynak kod değiştirilmedi, ISO hazırlanmadı ve grafik arayüz, sanal makine veya fiziksel donanım testi yapılmadı.
