# Punta OS · 32. inceleme

20 Aralık 2026 · [31. rapor](Punta-Inceleme-31.md) · HEAD `7cafd51` ve yerel değişiklikler. Git diff SHA-256 değeri `f111e7196745812a4e58c09211d8ab3d3ba1c078dfbfad6c405a14fa4414939b`.

**31. rapordaki iki bulgu kapatılabilir.** [Önceki beş senaryonun](Punta-Inceleme-31/kontrol.sh) tamamı geçici HOME dizinlerinde geçti. [Deney çıktısında](Punta-Inceleme-32/deney.txt) mutlak bağlantı yeni yedekteki other dosyasını gösteriyor ve özgün içerik okunuyor. Boş cache/sub dizinine etkin bağlantıdan erişiliyor. Göreli yedek bağlantısı, cache ve dolu cache/sub örnekleri de çalışıyor.

## Ek bulgu · Bağlantı adı çakışırken hedef ayrı taşınırsa yedek bağlantısı kırılıyor

**Düşük öncelik.** [Çakışma deneyinde](Punta-Inceleme-32/cakisma.sh) eski data/link mutlak yolla cache/file dosyasına bağlıydı. Yeni Preferences/PuntaWebData/link konumunda başka bir dosya vardı. Taşıma bu dosyayı korudu ve özgün hedefi Caches/PuntaWeb/file konumuna aktardı. [Sonuçta](Punta-Inceleme-32/cakisma.txt) iki dosya da okunabildi ancak yedek bağlantısı bulunmayan bir dosyayı gösterdi.

[vm/punta-session](vm/punta-session) 171–185. satırlarda eski mutlak yolun başını yedek diziniyle değiştiriyor. Bu işlem hedef de yedekteyse doğru. Hedef başarıyla taşınmışsa doğrulanmış yeni yolu kullanın. Bağlantıyı güncelledikten sonra içeriği üzerinden doğrulayın.

[Strict testlerde](Punta-Inceleme-32/strict.txt) 114 kontrol geçti. bash -n ve git diff --check başarılı. İnceleme oturum taşıma koduyla sınırlıydı. Tam masaüstü oturumu başlatılmadı.
