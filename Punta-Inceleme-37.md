# Punta OS · 37. inceleme

21 Aralık 2026 · [36. rapor](Punta-Inceleme-36.md) · HEAD `7a86360` ve [PuntaWeb/main.m](PuntaWeb/main.m) üzerindeki yerel değişiklikler. Git diff SHA-256 değeri `e06495e7d8deeb00a7b7b21e12a70b415cefc08d46ec55d5c6423099b8ff11bb`.

**36. rapordaki iki bulgu da kapatılabilir.** İncelenen değişikliklerde yeni bir hata saptamadım.

## Sekmeye dönüşte kare onayı

[PuntaWeb/main.m](PuntaWeb/main.m) 1466–1472 arasında arka plana alınan sekmenin zamanlayıcısı iptal ediliyor. 1407–1421 arasında geç gelen çağrı, sekme etkin değilse bekleyen onayı koruyor. Sekme yeniden etkinleştiğinde onay gönderiliyor ve bekleme durumu temizleniyor.

| Ayrıştırılmış deney | Sonuç |
|---|---|
| Zamanlayıcı iptalinden sonra sekmeye dönüş | Önceki deneyde 0 olan onay sayısı 1 oldu. |
| Arka planda gecikmiş zamanlayıcı çağrısı | Arka planda 0, dönüşte 1 onay. Bekleyen iş kalmadı. |
| Tekrar etkinleştirme ve sonraki zamanlayıcı çağrısı | İkinci onay üretilmedi. |
| Motor kapandıktan sonra çağrı | Onay gönderilmedi. |
| Tam ekrandan WebKit veya sekme yoluyla çıkış | Her geçişte bir çıkış bildirimi üretildi. |

[Kontrol betiği](Punta-Inceleme-37/kontrol.sh) kaynak koddan seçilen koşulları çalıştırıyor. WPE çağrılarını sayaçlarla, zamanlayıcıyı elle belirlenen çağrı sırasıyla temsil ediyor. [Deney çıktısı](Punta-Inceleme-37/deney.txt) beş kontrol grubunun geçtiğini gösteriyor. Betik bu sürümün satır numaralarına bağlı.

## Derleme ve proje testleri

- 678. satırdaki yöntem bildirimiyle _dispatchFrameComplete uyarısı kalktı. Web sözdizimi kontrolündeki uyarı sayısı 21’den 20’ye indi. [Bağımsız Web derlemesi ve bağlaması](Punta-Inceleme-37/web.txt) başarılı.
- [Normal](Punta-Inceleme-37/normal.txt) ve [strict](Punta-Inceleme-37/strict.txt) testlerde 119’ar kontrol geçti. git diff --check temiz.
- Yeni ISO üretilmedi. Gerçek GNUstep olay döngüsü, fiziksel GPU ve video oynatımı sınanmadı. Güncel ikiliyle oynatma sırasında hızlı sekme geçişleri ve tam ekrandan dönüş, kalan çalışma zamanı kontrolleridir.
