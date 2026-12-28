# Punta OS · 38. inceleme

21 Aralık 2026 · [37. rapor](Punta-Inceleme-37.md) · Git `8fae7d04763cdcc9e1e5d523daab30389d30e6e7`

**Öncelik, geçerliliğini yitiren tam ekran isteklerinin uygulanmasını önlemek.** Son düzeltme etkin tam ekrandan çıkışı iyileştiriyor. Ancak bekleyen giriş isteği web süreci sonlandıktan sonra çalışabiliyor. Mevcut ISO bu düzeltmeleri içermiyor. Bildirilen hatanın ayrıntıları ve çökme kaydı olmadığı için kullanıcının karşılaştığı hatanın nedeni kesinleşmedi.

## Değişiklikler

37. rapordaki çalışma dizini farkı d926c42 ile birebir eşleşti. Sonraki 8fae7d0 yalnızca [PuntaWeb/main.m](PuntaWeb/main.m) dosyasını değiştirdi. WPE tam ekran işlemi olay döngüsüne ertelendi. Esc için yerel çıkış eklendi. Web süreci sonlandığında etkin tam ekran kapatılıyor. Kalıcı EGL hatasında yazılım moduna geçilmeden önce pencere normal görünüme döndürülüyor. İzlenen dosyalarda yerel değişiklik yok.

## 1. Orta · Bekleyen giriş isteği çıkıştan sonra çalışabiliyor

[PuntaWeb/main.m](PuntaWeb/main.m) 1168–1178, 1441–1450 ve 2101–2122. WPE giriş isteği yalnızca bir evet/hayır değeriyle sıraya alınıyor. Web süreci sonlandığında kod yalnızca zaten etkin olan tam ekranı kapatıyor. Bekleyen işlem çalıştığında görünüm hâlâ açık ve sekme etkinse eski istek kabul ediliyor.

| Kontrollü olay sırası | Son durum |
|---|---|
| Tam ekrana gir → web süreci sonlansın | Tam ekran kapandı. |
| Giriş isteğini sıraya al → web süreci sonlansın → sırayı işle | Tam ekran etkinleşti. |
| Bekleyen ikinci giriş isteği varken yerel Esc ile çık → sırayı işle | Tam ekran yeniden etkinleşti. |

[Deney betiği](Punta-Inceleme-38/kontrol.sh) ve [çıktı](Punta-Inceleme-38/deney.txt) kaynak kodun seçili koşullarını kullanıyor. Geri çağrı sırası elle oluşturuldu. Son iki durumun gerçek WPE oturumunda hangi sıklıkla oluştuğu bilinmiyor.

**Öneri** — Web süreci sonlandığında, yerel çıkışta ve sekme pasifleştirildiğinde bekleyen giriş isteklerini geçersiz kılın. Ertelenmiş işlemi uygulamadan önce hâlâ en güncel istek olduğunu doğrulayın. Bu iki olay sırasını kalıcı testlere ekleyin.

## 2. Orta · WebKit sinyalleri hâlâ doğrudan tam ekran değiştiriyor

[PuntaWeb/main.m](PuntaWeb/main.m) 1181–1195 ve 1343–1344. WPE işleyicisi ertelenmiş olsa da WebKit enter-fullscreen ve leave-fullscreen sinyalleri doğrudan notifyFullscreenChanged çağırıyor. Bu yoldan pencere düzeni ve WPE bildirimi, geri çağrı sonlanmadan çalışabiliyor. Bu, kaynakta görülen bir tutarsızlık. Çökme veya donma bu incelemede yeniden üretilmedi.

İki kaynaktan gelen istekleri aynı sırada işleyin ve aynı geçişin iki defa uygulanmasını engelleyin. Gerçek tarayıcı testinde olay kaynağını, sekmeyi ve geçiş sırasını kaydedin.

## Test ve ISO durumu

- [Normal](Punta-Inceleme-38/normal.txt) ve [strict](Punta-Inceleme-38/strict.txt) testlerde 119’ar kontrol geçti. Git diff --check temiz.
- [Web](Punta-Inceleme-38/web.txt) bağımsız olarak derlendi ve bağlandı. Sözdizimi kontrolü 20 uyarı bildirdi. Önceki kare onayı ve tek çıkış deneyleri geçti.
- Mevcut ISO'nun SHA-256 doğrulaması geçti. Özet `881f372b480afb5e975d6de2df14032dc88a3dae82b2e7c2877e3d38d6f57bc0`. [Squashfs içindeki Web ile güncel derlemenin karşılaştırmasında](Punta-Inceleme-38/iso.txt) yalnızca yeni ikilide _applyDeferredFullscreen: ve exitFullscreen bulundu. Yeni ISO oluşturulmadı.
- Fiziksel GPU, çalışan GNUstep oturumu, YouTube ve gerçek EGL yeniden başlatması sınanmadı. Güncel ikilide hızlı giriş–Esc, sekme değiştirme ve web süreci sonlanması birlikte sınanmalı.
