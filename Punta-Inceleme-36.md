# Punta OS · 36. inceleme

21 Aralık 2026 · [35. rapor](Punta-Inceleme-35.md) · HEAD `7a86360` ve [PuntaWeb/main.m](PuntaWeb/main.m) üzerindeki henüz commitlenmemiş 51 ekleme, 10 silme. Git diff SHA-256 değeri `8eb77818ac8724cb1add8a409f4e83cd78512ef38184e0ac49949732fafcd0a0`.

**35. rapordaki üç bulgunun özgün nedenleri giderilmiş.** Yeni zamanlayıcıda sekme geçişi sırasında kare onayı kaybolabiliyor. Öncelikle bu geçişin düzeltilmesini öneriyorum.

## Önceki bulgular

| Bulgu | Sonuç |
|---|---|
| Çift tam ekran çıkış bildirimi | 2084–2109 ve 3672–3718. WebKit kaynaklı çıkışta denetleyici DOM'a yeniden çıkış isteği göndermiyor. Ayrıştırılmış deneyde yinelenen bildirimler tek giriş ve tek çıkış üretti. Sekme kaynaklı çıkış ve ardından gelen WebKit bildirimi için de tek çıkış sayıldı. |
| 16 ms döngüde 32 ms bekleme | 1393–1404 ve 1643–1652. Kalan süreye göre tek seferlik zamanlayıcı kuruluyor. Önceki modelde 16 ms'de gelen kare için en az 1 ms ekleniyor. Böylece hedef 17 ms oluyor. Bu hesap gerçek FPS ölçümü değildir. |
| Eksik tam ekran yöntemi bildirimi | 3312. satırda yeni yöntem bildirildi. Önceki iki çağrı uyarısı derleme kaydında artık yok. |

## Yeni bulgular

### Orta · Sekme arka plandayken bekleyen kare onayı siliniyor

1. Etkin sekmede EGL karesi erken geliyor. 1395. satır bekleyen onayı işaretliyor.
2. Zamanlayıcı çalışmadan kullanıcı başka sekmeye geçiyor. 1462–1465 etkinliği kaldırıyor ancak zamanlayıcı çalışmaya devam ediyor.
3. Zamanlayıcı 1388–1389 üzerinden _dispatchFrameComplete çağırıyor. 1409. satır bayrağı temizliyor. 1410. satır sekme etkin olmadığı için onayı göndermiyor.
4. Geri dönüldüğünde 1459. satır artık bekleyen onay görmüyor.

[Deney çıktısında](Punta-Inceleme-36/deney.txt) etkin sekmede bir onay, sekme değişimi sonrasında sıfır onay ve sıfır bekleyen iş görüldü. WPE yeni kare için bu onayı bekliyorsa görünüm takılabilir. Gerçek tarayıcıda donma gözlemlenmedi.

**Öneri** — Sekme pasifleşirken zamanlayıcıyı iptal edip bekleyen onayı koruyun. Bayrağı yalnızca onay gönderilirken veya motor kapatılırken temizleyin. Geri dönüşte tam bir onay gönderildiğini ve ikinci bir onay üretilmediğini test edin.

### Düşük · Yeni zamanlayıcı çağrısında derleyici uyarısı

[Derleme kaydı](Punta-Inceleme-36/web.txt) 1389. satırda _dispatchFrameComplete imzasının çağrı öncesinde görünmediğini bildiriyor. PuntaWebView arayüzüne `- (void) _dispatchFrameComplete;` bildirimi ekleyin. Web sözdizimi uyarı sayısı 22’den 21’e indi.

## Doğrulama kapsamı

- [Normal](Punta-Inceleme-36/normal.txt) ve [strict](Punta-Inceleme-36/strict.txt) testlerde 119’ar kontrol geçti. git diff --check temiz. Web bağımsız derlendi ve x86-64 ELF olarak bağlandı.
- [Kontrol betiği](Punta-Inceleme-36/kontrol.sh) incelenen satırlardaki koşulları kullanıyor. WPE çağrılarını sayaçlarla temsil ediyor ve zamanlayıcı sırasını elle yürütüyor. Gerçek GNUstep olay döngüsü, GPU ve YouTube oynatımı sınanmadı.
- Yeni ISO üretilmedi. İnceleme çalışma dizinindeki Web değişikliklerini kapsıyor.
