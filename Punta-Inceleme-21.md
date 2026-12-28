# Punta OS · 21. inceleme · Yeni ISO ve kararlılık

19 Aralık 2026 · [20. inceleme](Punta-Inceleme-20.md) · [Yol haritası](Punta-Klasic-Dev-Yol-Haritasi.md)

**Öncelik açılış sıralamasındaki döngüyü gidermek.** Her iki QEMU denemesinde systemd bir başlangıç işini atladı. Bu sorunun kaynağı olan ZRAM servis satırları tema çalışmasından önce de vardı. Tema değişikliğini geri almak için bir gerekçe görmedim.

## 1. Yüksek öncelik · Açılışta systemd sıralama döngüsü

Yeni ISO, QEMU 10.2.2 yazılımsal emülasyonunda iki sanal işlemci, 2 GiB bellek, standart VGA, ağsız ve sabit disksiz çalıştırıldı. Varsayılan grafik canlı ortam seçildi. Açılış iletileri Esc ile görüntülendi.

| Deneme | systemd tarafından atlanan iş | Kanıt |
|---|---|---|
| BIOS | `tmp.mount/start` | [BIOS ekran kaydı](Punta-Inceleme-21/bios-dongu.png) |
| UEFI, OVMF | `swap.target/start` | [UEFI ekran kaydı](Punta-Inceleme-21/uefi-dongu.png) |

ISO’dan çıkarılan birimlere göre önce gelmesi gereken işler şu döngüyü oluşturuyor.

`local-fs.target → punta-zram.service → swap.target → tmp.mount → local-fs.target`

[Kurulum betiği](vm/install_punta.sh#L351) ZRAM hizmetini yerel dosya sistemlerinden sonraya ve takas hedefinden önceye yerleştiriyor. ISO’daki `tmp.mount` ise takas hedefinden sonra ve yerel dosya sistemlerinden önce çalışmak istiyor. Git geçmişinde iki ZRAM sıralama satırı 11 Aralık tarihli `f3e19e2` kaydına kadar uzanıyor.

İki deneme, atlanan işin firmware türüne bağlı olduğunu kanıtlamaz. ZRAM hizmeti iki ekranda da tamamlandı. Takasın fiilen etkin olup olmadığı ve /tmp bağlama biçimi ayrıca kontrol edilmeli.

**Öneri** — ZRAM betiğinin erken açılıştaki gereksinimlerini doğrulayıp `After=local-fs.target` bağımlılığını kaldırmayı deneyin. Yeni imajda iki açılışı tekrarlayın. Günlükte döngü kalmadığını, `findmnt /tmp`, `swapon --show` ve `systemctl --failed` çıktılarını kaydedin. Test paketine bu dört birimin sıralama kontrolünü ekleyin.

## 2. Merkezi tema ve bakım

- [Önceki raporun](Punta-Inceleme-20.md) eksik Git dosyaları bulgusu kapandı. İki başlık ve tema dosyası takipte. ISO’daki 14 PuntaKit başlığı, tema dosyası ve Lucide fontu çalışma kopyasıyla birebir eşleşti.
- ISO’daki [C yükleyicisi](PuntaKit/PuntaThemeConfig.h#L183) ile geçici bir test programı derlendi. Önce ISO değerleri, ardından geçici kullanıcı dizininde değiştirilmiş tema değerleri aynı programla ayrı süreçlerde okundu. 37 görsel ayarın tamamı iki denemede de beklenen değeri verdi. Bu ölçüm dosyadan okumayı doğruluyor. Her kontrolün ekranda aynı ayarı kullandığı sonucunu vermiyor.
- **Orta öncelik** — [Sistem renk paleti](PuntaTheme/PuntaTheme.m#L1865) pencere, kontrol ve metin renklerini sabit değerlerle oluşturuyor. Örneğin [sekme zemini](PuntaTheme/PuntaTheme.m#L2055) window_bg kullanırken windowBackgroundColor sabit kalıyor. Öncelikle bu eşlemeleri ve [standart düğme çizimini](PuntaTheme/PuntaTheme.m#L1943) merkezi değerlere bağlayın. Canlı yenileme veya tema seçme arayüzü gerekmiyor.
- **Düşük öncelik** — [puntawm Makefile](puntawm/Makefile#L15) render.o için PuntaThemeConfig.h bağımlılığını izlemiyor. Temiz derleme geçti. Ardından `make -n -W ../PuntaKit/PuntaThemeConfig.h` yeniden derleme planlamadı. Başlık kodu değiştiğinde eski nesne kalabilir. [ISO kurulumu](vm/install_punta.sh#L74) temiz derleme yapıyor. Yalnızca theme.conf değiştiğinde yeniden derleme zaten gerekmiyor.

## 3. Referans kayıt

- Git tabanı `bd876d1929f74b6eb2104b572f4d3829f70bce21`. Yerel main ve yereldeki origin/main aynı. İzlenen dosyalar temiz.
- `iso/out/punta-os-live-amd64.iso` için SHA-256 yan dosyası doğrulandı. Seçili dosyalar karşılaştırıldı. ISO’nun tüm ikili dosyaları için commit eşleşmesi doğrulanmadı.
- `make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 107 kontrolü geçti. 36 Objective-C sözdizimi kontrolünde toplam 114 uyarı var. Türkçe ve İngilizcede 938’er kayıt var. Kullanılan 875 anahtar iki dilde bulundu.

`8d609b4a3f3dc7f949555658ec406ab0fd3d5d5eb7f96ba1872eee2659c99588`

## 4. Açılış sonucu ve sınırlar

**Her iki sanal makine de grafik giriş ekranına ulaştı.** [BIOS giriş ekranı](Punta-Inceleme-21/bios-giris.png) ve [UEFI giriş ekranı](Punta-Inceleme-21/uefi-giris.png) kaydedildi. İkisinde de punta kullanıcısı seçiliydi. Parola girilmeden makineler kapatıldı.

Yol haritasının P1 referans kaydı oluşturuldu. P2’nin canlı açılış kısmı tamamlandı. Kurulum, kurulu diskten yeniden başlatma, masaüstünde sekme tıklamaları, gerçek oturumda tema karşılaştırması ve fiziksel donanım testleri açık. Kaynak kod, Git kayıtları ve ISO değiştirilmedi.
