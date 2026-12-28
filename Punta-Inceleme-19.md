# Punta OS · On dokuzuncu kontrol raporu

18 Aralık 2026 · `eebbab5` · [Önceki rapor](Punta-Inceleme-18.md)

**18. rapordaki iki örnekte de parola uyarısı artık 480 piksele sığıyor.** Uzun adın tamamı araç ipucuna aktarılıyor. Tam 14 geniş harften oluşan adlarda iletinin son birkaç pikseli kesilebilir. Bu düşük öncelikli bir görüntüleme riski.

## Yeniden doğrulama

[Yeni yardımcıları](PuntaKit/PuntaTextFit.h#L8) ve [parola uyarısı çağrısını](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L688) GNUstep ile derleyip geçici bir etiket taklidi üzerinde çalıştırdım. Kısa ad değişmedi. 16, 27 ve 32 karakterlik adlarda görünür değer ilk 11 karakter ve üç nokta oldu. Araç ipucu tam adı içerdi. Deneme, etiketin sonundan kısaltma ayarını da doğruladı.

Türkçe parola uyarısının Noto Sans 14 piksel ile tahmini genişliği aşağıdadır. Panelin genişliği 480 pikseldir.

| Kullanıcı adı | Önceki ölçüm | Güncel ölçüm |
|---|---:|---:|
| 16 adet m | 511 | 457 |
| mehmetyilmazmuhendislik2026 | 512 | 404 |
| 32 adet m | — | 457 |
| 14 adet m | — | 485 |

## Düşük öncelik · Kısaltma sınırı

[Ad kısaltma işlevi](PuntaKit/PuntaTextFit.h#L12) 14 karakteri aynen bırakıyor. 14 adet m ile İngilizce yerel fotoğraf önceliği bildirimi de yaklaşık 482 piksel tutuyor. Etiketin sonundan kısaltma ayarı ve tam metin ipucu bu riski azaltıyor. Gerçek grafik arayüzde kesilme doğrulanmadı.

[Test](tests/run_tests.py#L219) iki örnek adı doğrudan çeviriye yerleştiriyor. Kısaltma işlevinin çıktısını ve araç ipucunu sınamıyor. Kalıcı teste 13, 14, 15 ve 32 geniş harfli örnekler eklenebilir. Tam metnin tek satırda görünmesi isteniyorsa yalnız adı kalan genişliğe göre kısaltmak uygun olur.

## Genel kontroller

- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 96 kontrolü geçti. Hata veya atlama bildirilmedi.
- 36 Objective-C sözdizimi kontrolü geçti. 16 dosyada 114 uyarı sürüyor.
- Her dilde 891 kayıt var. Kullanılan 831 anahtar Türkçe ve İngilizce dosyalarında bulundu.
- Yerel main ve yerelde kayıtlı origin/main aynı commit'i gösteriyor. Uzak sunucuya bağlanılmadı. İzlenen dosyalar temiz. `git diff df7daa0 HEAD --check` sorun bildirmedi.

Kaynak kod değiştirilmedi. Tam derleme, ISO üretimi, grafik arayüz, sanal makine ve donanım testi yapılmadı.
