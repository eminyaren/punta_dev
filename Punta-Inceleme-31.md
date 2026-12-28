# Punta OS · 31. inceleme

20 Aralık 2026 · [30. rapor](Punta-Inceleme-30.md) · [vm/punta-session](vm/punta-session) · HEAD `7cafd51` ve yerel değişiklikler. Git diff SHA-256 değeri `abda3a53c0010c5265df633262ea9cb191c0e106a6bdc986f36394b32d9f99f6`.

**30. rapordaki iki örnek de geçti.** Beş ayrı geçici HOME dizininde gerçek taşıma kodu çalıştırıldı. Sonuçlar yedek dizini yeniden adlandırıldıktan sonra kontrol edildi.

| Senaryo | Sonuç |
|---|---|
| data/link → ../cache | Etkin bağlantı Caches/PuntaWeb dizinine yöneldi. link/file özgün içeriği verdi. |
| data/link → ../other | Bağlantı ve dosya birlikte yedeklendi. Yedek bağlantısı özgün içeriği verdi. |
| data/link → ../cache/sub, içinde file var | Etkin bağlantıdan link/file okundu. |
| data/link → eski PuntaWeb/other dosyasının mutlak yolu | Dosya yedekte okunuyor, bağlantı kırık. |
| data/link → boş ../cache/sub | Etkin bağlantı yok, yedekteki bağlantı kırık. |

## Kalan iki sınır durumu

**Orta öncelik · Mutlak bağlantı eski dizini gösteriyor.** 80–88. satırlar eşlenmemiş hedefi ve bağlantıyı yerinde bırakıyor. 166–167. satırlardaki yeniden adlandırma mutlak bağlantı metnini değiştirmiyor. Aynı ağaçta yedeklenecek mutlak hedefler için bağlantıyı göreli hale getirin ve yedekleme sonunda içeriği doğrulayın. Deneyde dosya kaybı olmadı.

**Düşük öncelik · Boş alt dizin oluşturulmuyor.** 140–145. satırlar alt dizini başarılı olarak işaretliyor. İçinde dosya yoksa yeni dizin oluşturulmadığı için 97–99. satırlarda bağlantı reddediliyor. 163. satır boş kaynak dizini kaldırıyor. Hedef dizini oluşturup doğruladıktan sonra başarı kaydını ekleyin. Son kontrolde bağlantının dizin olarak açıldığını sınayın.

[Strict testlerde](Punta-Inceleme-31/strict.txt) 114 kontrol geçti. bash -n ve git diff --check başarılı. [Deney betiği](Punta-Inceleme-31/kontrol.sh) ve [çıktı](Punta-Inceleme-31/deney.txt) beş örneği kapsıyor. Bu tur oturum taşımasına odaklandı. Tam masaüstü oturumu başlatılmadı.
