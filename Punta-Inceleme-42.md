# Punta OS · 42. inceleme · Yeni ISO ve 41. raporun doğrulanması

[41. rapor](Punta-Inceleme-41.md) sonrası Git sürümü `6d369c464b65b9bb4bcc9be9206861ac10bb4cf8`. Beş dosyada 234 ekleme ve 30 silme var. İzlenen kaynaklarda yerel değişiklik yok.

## 41. rapordaki bulgular

| Konu | Sonuç |
|---|---|
| Notes yanlış dosyayı açabiliyordu | **Önceki deney geçti.** İki süreç farklı dizinlerde aynı adlı ve boşluk içeren dosyalar kullandı. Alıcı ikinci dizindeki doğru dosyayı okudu. |
| Notes başlarken ikinci istek kaybolabiliyordu | **Gecikmeli alıcı deneyi geçti.** İkinci süreç kapandıktan sonra ilk süreç kuyruktan bir istek aldı. İkinci okumada kuyruk boştu. |
| Web’de eski 150 ms zamanlayıcısı | **Önceki deney geçti.** Eski çağrı yeni geçişi tamamlamadı. Çıkış kendi zamanlayıcısıyla yalnızca bir kez onaylandı. |
| Dock Yeni Pencere | **Kaynak ve süreç seçimi doğrulandı.** Web çalışan paketin yolunu kullanıyor. Notes görünür pencerede yeni sekme oluşturuyor. Dock tek bir canlı süreç seçiyor. Grafik arayüzden uçtan uca test edilmedi. |
| Web tanı kayıtları | **Kısmen giderildi.** 20 saniyelik ölçüm eklendi. Yazılım yolundaki sayaçlar ve iki ayrı kayıt kanalı nedeniyle tanı hâlâ eksik kalabilir. |

### Deneylerin kapsamı

- [Notes deneyi](Punta-Inceleme-42/notes.sh) gerçek PuntaSDK yardımcılarını GNUstep ile derleyip iki ayrı süreçte çalıştırdı. Bildirim gönderimi devre dışı bırakılarak kilit ve kuyruk yolu tek başına sınandı. [Sonuç](Punta-Inceleme-42/notes-test.txt)
- [Dock deneyi](Punta-Inceleme-42/dock.sh) geçici süreç kayıtlarında iki canlı ve bir zombi arasından tek canlı PID seçti. Tümü zombi olduğunda sıfır döndü. [Sonuç](Punta-Inceleme-42/dock.txt) [Dock 646–652](PuntaDock/main.m) PID bulunamazsa süreç adına geri dönüyor. Bu durumda tek alıcı garantisi yok.
- [Web deneyi](Punta-Inceleme-42/onay.sh) kaynak koddaki geçiş numarası ve onay koşullarını ayrıştırarak çalıştırdı. [Medya deneyi](Punta-Inceleme-42/medya.py) uygulamanın JavaScript kodundan pause, fullscreenchange ve 20 periyodik örnek aldı. [Medya çıktısı](Punta-Inceleme-42/medya.txt)

## Kalan bulgular

### Orta · Yazılım yolunda sayaçlar donma izlenimi verebilir

[Web 1676, 1700, 1748 ve 1820–1829](PuntaWeb/main.m). Alınan kare sayacı yalnızca EGL görüntüsünde artıyor. SHM yolunda doğrudan gönderilen kare onayı da diagFramesAcked sayacını artırmıyor. Ertelenmiş onaylar ise ortak yöntemden geçip sayılıyor. Bu yüzden SHM ile çalışan bir videoda recv sabit kalabilir ve ack eksik görünebilir. Bu ölçümlerle GPU ve yazılım performansını karşılaştırmak güvenilir olmaz.

Her iki yolda alınan kareleri sayın. Tüm onayları ortak yöntemden geçirin. [Tanı betiği](vm/punta-web-diag) yalnızca PuntaWeb.log dosyasının son 35 satırını alıyor. JavaScript medya ölçümleri standart çıktıda kalıyor. Medya ve kare sayaçlarını aynı geçiş kimliğiyle ilişkilendirin.

### Orta · Gecikmiş bir boyutlandırma olayı yeni geçişi erken onaylayabilir

[Web 2194–2207, 2251–2264 ve 4199–4205](PuntaWeb/main.m). Zamanlayıcı geçiş numarasını denetliyor. windowDidResize ise yalnızca pencereyi kontrol ediyor ve etkin sekmenin bekleyen geçişini tamamlıyor. [Koşul deneyinde](Punta-Inceleme-42/onay.txt) giriş ve çıkış peş peşe istendiğinde ilk boyutlandırma bildirimi çıkışı onayladı. Gerçek X11 olay sırası ölçülmedi. Bu bulgu YouTube durmasının nedenini kanıtlamıyor.

Boyutlandırma üzerinden onay vermeden önce beklenen pencere durumuyla gerçekleşen durumu karşılaştırın. Hızlı giriş ve Esc sırasında istek, pencere durumu ve onay zamanlarını kaydedin.

### Düşük · Notes okunamayan isteği kuyruktan siliyor

[PuntaSDK 120–129](PuntaKit/PuntaSDK.h) metin okuması başarısız olsa da istek dosyasını kaldırıp boş metin döndürüyor. Geçersiz UTF-8 deneyinde boş istek alındı ve kuyruk dosyası silindi. Kullanıcı belgesi silinmedi. 160–162. satırlarda rename sonucu da denetlenmiyor. Başarısız istekleri ayrı tutup hatayı kaydedin ve kuyruk yazımı başarısızsa gönderene bildirin.

## Derleme ve ISO

[Normal](Punta-Inceleme-42/normal.txt) ve [strict](Punta-Inceleme-42/strict.txt) çalıştırmalarda 120’şer kontrol geçti. Git diff --check temiz. [Web](Punta-Inceleme-42/derle.sh.txt), [Notes](Punta-Inceleme-42/Notes.sh.txt), [Dock](Punta-Inceleme-42/Dock.sh.txt) ve [tema](Punta-Inceleme-42/Theme.sh.txt) bağımsız derleme ve bağlama kontrollerinden geçti. Sözdizimi taramasında sırasıyla 20, 10, 6 ve 0 uyarı var.

[ISO](iso/out/punta-os-live-amd64.iso) SHA-256 doğrulaması geçti. Özet `a76519c6878a63d43a9ced48e46ef014b75712bc203e705fe070898978d9348d`. [Squashfs karşılaştırmasında](Punta-Inceleme-42/iso.txt) dört yeni ikili ile gst-inspect-1.0, vainfo, libgstva.so ve punta-web-diag hazırlık dizinindeki karşılıklarıyla birebir eşleşti. [Önyükleme kataloğunda](Punta-Inceleme-42/boot.txt) BIOS ve UEFI girdileri var.

## Canlı açılış

**BIOS açılışı başarılı.** ISO, QEMU 10.2.2 üzerinde TCG, 2 işlemci, 2 GiB RAM ve standart VGA ile ağ ve sabit disk bağlanmadan çalıştırıldı. Varsayılan grafik seçeneği GRUB ve Plymouth aşamalarını geçti. [Punta grafik giriş ekranı](Punta-Inceleme-42/giris.png) kullanıcı seçimi ve parola alanıyla yüklendi. Giriş yapılmadı. UEFI için katalog kontrolü yapıldı, UEFI açılışı sınanmadı.

Bu oturumda fiziksel GPU erişimi yok. YouTube tam ekran durması için sonraki fiziksel denemede sabit kalite ve otomatik kalite ayrı sınanmalı. Sesin devam edip etmediği, Esc sonrası toparlanma, seçilen çözücü, medya zamanı ve WPE/EGL sayaçları aynı geçişte kaydedilmeli. Mevcut testler durmanın giderildiğini göstermiyor.
