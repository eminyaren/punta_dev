# Punta OS · On ikinci kontrol raporu

18 Aralık 2026 · Git `e3e760f` · ISO 20.42 · [Önceki rapor](Punta-Inceleme-11.md)

**Dağıtım öncesinde Kullanıcılar paneline öncelik verin.** Parola komut metnine ekleniyor ve hesap silme işlemi ev dizinini de kaldırdığı halde uygulama ayrıca onay istemiyor. Bunlar kaynak incelemesinde belirlendi. Gerçek bir hesapta parola değiştirilmedi, kullanıcı veya dosya silinmedi.

## 1. Sürüm ve test sonuçları

İnceleme başında çalışma ağacı temizdi. Yerel main ile origin/main izleme kaydı aynı commit'i gösterdi. Uzak sunucudan veri çekilmedi. Önceki rapordaki üç yerel dosya Git'e alınmış. İki yeni commit toplam 35 dosyayı değiştirmiş. `git diff --check d1b00c2 HEAD` sorun bildirmedi.

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Katı testte başarılı kayıt | 89 | 90 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Dil başına anahtar | 633 | 844 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 90 başarılı kayıt ve sıfır çıkış koduyla tamamlandı. 16 hedefte uyarı sürüyor. Fener 27, Menü Sunucusu 24, Web 20 uyarı üretti. [README](README.md#L66) hâlâ 89 kontrol ve 633 anahtar bildiriyor.

## 2. ISO doğrulaması

| Kontrol | Sonuç |
|---|---|
| İmaj | iso/out/punta-os-live-amd64.iso · 18 Aralık 20.42 |
| ISO SHA-256 | `8be412ec61adbf6d245cee60bf5a94f66164b5141947076e9189b4d6a86bbe01` |
| Kurucu SHA-256 | `4694835fa5b2c08bc9fc04658fefad83bb8c1e78a7f1e948f9848be5dd27fe43` |
| Uygulama ve servisler | 17/17 pakette NSExecutable, .desktop, paket adı ve çalıştırılabilir dosya uyumlu |
| Ayar modülleri | 14/14 modülde bildirilen çalıştırılabilir dosya mevcut |
| İkonlar ve dil tabloları | 1.177 PNG ve iki dil dosyası çalışma kopyasıyla birebir aynı |
| Makine kimliği | /etc/machine-id boş. D-Bus bağlantısı bu dosyaya yöneliyor. |
| Önyükleme kataloğu | BIOS ve UEFI girdileri mevcut |

ISO sağlama dosyasıyla `sha256sum -c` geçti. xorriso ve unsquashfs ile imajdan çıkarılan kurucu kaynakla ve önceki sürümle aynı. Bu, eski imajlardan aynı kimlikle kurulmuş makinelerin yükseltme sonrası ayrı kimlikler edinmediği yönündeki önceki sınırlamanın sürdüğünü gösteriyor. Bu turda makine kimliği üretimi ve EFI benzetimleri yeniden çalıştırılmadı.

## 3. Önceki bulgular

- **Etkinlik menüsü düzeltildi.** [Etkinlik](PuntaActivity/main.m#L268) Bilgi Paneli metnini artık merkezi dil tablosundan alıyor.
- **Web imlecindeki gecikmiş yanıtlar için koruma eklendi.** [İstek iptali](PuntaWeb/main.m#L786) görünüm kapanırken, fare çıkarken ve yeni sorguda çalışıyor. [Geri çağrı](PuntaWeb/main.m#L1498) iptali, fare konumunu ve sıra numarasını denetliyor. İlgili simgeler imajdaki Web dosyasında da görüldü. Hızlı sekme geçişleri canlı olarak denenmedi. İstek yapısı görünüm referansını doğrudan sakladığı için sekme kapanışıyla aynı anda tamamlanan sorgu ayrıca sınanmalı. Bir çökme gözlenmedi.
- **Sürüm kaydı düzeltildi.** Önceki raporda çalışma dizininde kalan Web, Etkinlik ve README düzenlemeleri artık sürüm geçmişinde.

## 4. Açık bulgular

### Yüksek · Kullanıcı parolası komut metninde taşınıyor

[Kullanıcılar paneli](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L36) 36–49, 489–492 ve 535–539. Parola değiştirme ve yeni kullanıcı ekleme işlemlerinde parola kabuk komutunun içine yazılıyor. Bu metin system ve sudo aracılığıyla süreç argümanlarına girebilir. Tek tırnakların kaçırılması bu gizlilik sorununu çözmüyor. Kurulum betiğindeki standart girdi düzeltmesi bu panele uygulanmamış.

**Kabul ölçütü** — Yetkili yardımcı işlem parolayı yalnız standart girdi veya özel bir boru üzerinden almalı. Test hesabında boşluk ve kesme işareti içeren örnek parola ile işlem tamamlanmalı. Parola argümanlarda ve günlüklerde görünmemeli.

### Yüksek · Hesap silme, ev dizinini de onaysız kaldırabiliyor

[Kullanıcılar paneli](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L514) 99–100 ve 514–523. Sil düğmesi doğrudan seçili kullanıcıyı ve ev dizinini kaldıran işlemi çağırıyor. Root ve oturumdaki kullanıcı korunuyor. Kullanıcıya hangi hesabın ve hangi verilerin silineceği ayrıca gösterilmiyor. Yetkilendirme önceden geçerliyse parola istemi de çıkmayabilir.

**Kabul ölçütü** — Hesap ve ev dizini açıkça gösterilmeli. Varsayılan seçenek iptal olmalı. Ev dizinini koruma seçeneği sunulmalı. İptal edildiğinde hesap veya dosyalarda değişiklik olmamalı.

### Orta · Etkinlik bellek sıralaması tüm süreçleri kapsamıyor

[Etkinlik](PuntaActivity/main.m#L219) önce CPU kullanımına göre en yüksek 120 satırı alıyor. Kullanıcı bellek, ad veya PID başlığına tıkladığında yalnız bu alt küme sıralanıyor. Ayrıca ps ve head adlı tüm süreçler adlarına göre çıkarılıyor.

**Tekrarlama** — 103–132. satırlardaki gerçek Objective-C karşılaştırma işlevi 121 yapay kayıtla ayrı bir programda çalıştırıldı. CPU sıralamasında sonuncu olan kayıt en yüksek belleğe sahipti. 120 satır sınırı uygulandığında bellek sıralamasında 121 yerine 120 numaralı kayıt ilk sıraya geldi. Gerçek süreçlere sinyal gönderilmedi.

**Kabul ölçütü** — Sınır gerekiyorsa seçilen sütunda sıralamadan sonra uygulanmalı. Sütun değiştiğinde seçim PID ile korunmalı. Seçilen süreç kaybolursa seçim temizlenmeli. 189–204 ve 361–369 arasında tablo satırı yeniden sıralandığı halde zorla kapatma işlemi satır numarasını kullandığından yanlış süreci hedefleme riski ayrıca canlı arayüzde sınanmalı.

### Orta · Dil tabloları eşleşiyor ancak kullanıcı arayüzünde sabit metinler kaldı

Her iki tabloda 844 benzersiz anahtar var. Kaynakta algılanan 783 PUNTAL anahtarının tamamı mevcut. Biçim parametresi içeren 104 girdinin parametre türleri ve sırası da iki dilde eşleşti.

[Otomatik kontrol](tests/run_tests.py#L108) ayar modülleri ve Ayarlar içindeki belirli çağrılara doğrudan verilen metinleri tarıyor. Dizilerden, koşullardan ve çizim kodundan gelen metinleri kaçırıyor. Aşağıdaki örnekler [yerelleştirme kuralı](.agent/rules/punta-localization.md) açısından açık kalıyor.

| Bileşen | Kanıt |
|---|---|
| [Web](PuntaWeb/main.m#L2133) | 295, 342, 2133, 2160–2163 ve 2243–2244. İndirme durumu, boş liste ve klasör komutları doğrudan Türkçe. |
| [Masaüstü](PuntaPrefPanes/PuntaDesktopUI/PuntaDesktopUIPane.m#L127) | 127–137. Saat ve tarih seçenekleri İngilizce diziden alınıyor. |
| [Sistem](PuntaPrefPanes/PuntaSystem/PuntaSystemPane.m#L189) | 189–198 ve 327–329. Disk tablosu başlıkları ve biçimlendirme sonuçları İngilizce. |
| [Kullanıcılar](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L269) | 179, 269–275, 494–496 ve 509–523. Oturum, parola, yetki ve silme durum mesajları İngilizce. |

**Kabul ölçütü** — Bu metinler PUNTAL üzerinden alınmalı. Otomatik kapsama dizi, koşullu ifade, biçimlendirme ve doğrudan çizim örnekleri eklenmeli. Türkçe ve İngilizce oturumda aynı işlemlerin görünen sonuçları karşılaştırılmalı.

## 5. Kapsam ve karar

**Öncelik sırası** — Önce parola aktarımı ve hesap silme onayı, ardından Etkinlik'te seçim güvenliği ve sıralama, sonrasında kalan çeviriler. Önceki VirtualBox sonucu bu imaja aktarılmadı. Bu turda ISO yeniden üretilmedi, sanal makine başlatılmadı, diske kurulum veya fiziksel donanım testi yapılmadı. Kaynak kod değiştirilmedi.
