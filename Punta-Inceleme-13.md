# Punta OS · On üçüncü kontrol raporu

18 Aralık 2026 · Git tabanı `e3e760f` · Yerel çalışma kopyası · [Önceki rapor](Punta-Inceleme-12.md)

**Önceki iki yüksek öncelikli bulgu, sınanan kod yollarında giderildi.** Kullanıcılar paneli parolayı standart girdiden aktarıyor. Hesap silme onayında varsayılan seçim İptal ve ev dizinini koruma seçeneği var. Etkinlik'in sıralama ve seçim testleri de geçti. En önemli açık sorun, hesap oluşturulduktan sonra parola atanamazsa arayüzün hesabın hiç oluşturulmadığını bildirmesi.

## 1. İncelenen sürüm

Dokuz izlenen dosyadaki yerel değişiklikler incelendi. Testlerden önce ve sonra `git diff` çıktısının SHA-256 özeti aynıydı. `git diff --check` sorun bildirmedi.

`2756edf892bfa3cf257c647e6cb5568ef3296ab389c6461ef8d56eba077f51af`

Bu değer commit kimliği değildir. Git güncellenmedi, ISO oluşturulmadı ve önceki imaj yerel düzeltmelerin kanıtı olarak kullanılmadı. Mevcut kaynaklar ve önceki rapor korundu.

## 2. Test sonuçları

| Ölçüm | Önceki | Güncel |
|---|---:|---:|
| Başarılı kontrol | 90 | 93 |
| Hata / atlama | 0 / 0 | 0 / 0 |
| Objective-C sözdizimi hedefi | 36 | 36 |
| Derleyici uyarısı | 114 | 114 |
| Dil başına anahtar | 844 | 873 |
| Kaynakta algılanan PUNTAL anahtarı | 783 | 813 |

`make test` ve `python3 tests/run_tests.py --strict` ayrı ayrı 93 başarılı kayıtla ve sıfır çıkış koduyla tamamlandı. 16 hedefte derleyici uyarısı sürüyor. Türkçe ve İngilizce tabloların anahtar kümeleri eşleşti. Ek karşılaştırmada 117 biçimlendirilmiş girdinin parametre türleri ve sırası uyumluydu. README'deki alt sınırlar güncel sayılarla uyumlu.

## 3. Önceki bulguların yeniden sınanması

Projedeki yeni kontrollerin bir kısmı kaynak metninde belirli ifadeleri arıyor. Bu nedenle gerçek Objective-C işlevleri geçici test programlarına alınarak ayrıca çalıştırıldı. Hesap değiştiren komutlar, yetkilendirme ve grafik tablo davranışı taklit edildi. Gerçek kullanıcı, parola, ev dizini veya süreç değiştirilmedi.

| Alan | Sonuç |
|---|---|
| [Parola aktarımı](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L52) | Dört yetkilendirme dalında boşluk, kesme işareti, Unicode ve yüzde işareti içeren deneme parolası komut metninde görülmedi. Standart girdiye beklenen değer yazıldı. |
| [Hesap silme](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L543) | İptal ve beklenmeyen dönüş kodu hiçbir silme komutu üretmedi. Hesabı silme ile ev klasörünü de silme seçenekleri doğru ayrıldı. Kaynakta hesap ve ev yolu onay metnine ekleniyor. |
| [Etkinlik sıralaması](PuntaActivity/main.m#L182) | Önceki 121 kayıtlı örnekte CPU sıralamasında sonuncu olan en yüksek bellek kullanıcısı artık bellek sıralamasında ilk sıraya geldi. 120 satır sınırı kaldırılmış. |
| [Seçili sürecin korunması](PuntaActivity/main.m#L190) | Seçili PID ilk satırdan son satıra geçtiğinde seçim aynı PID'ye taşındı. Süreç çıkarılınca seçim temizlendi. |
| Yerelleştirme | Önceki raporda belirtilen Web indirme metinleri, masaüstü saat seçenekleri, disk sütunları, biçimlendirme sonuçları ve hesap durum mesajları PUNTAL kullanıyor. |

## 4. Açık bulgular

### Öncelikli · Hesap oluşturma kısmen başarılı olduğunda yanlış sonuç gösteriliyor

[Kullanıcılar paneli, 581–596](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L581). Önce kullanıcı ve grup üyelikleri oluşturuluyor. Ardından parola atamasının sonucu aynı değişkene yazılıyor. Parola işlemi başarısız olursa kullanıcı listesi yenilenmiyor ve hesap oluşturulamadı mesajı gösteriliyor. Yönetici seçilmişse grup üyeliği de oluşturulmuş olabilir.

**Doğrulama** — İlgili kod bloğunda kullanıcı ekleme başarılı, parola atama başarısız olacak şekilde denendi. Çıktı `account_created=1 status=Failed to create user.` oldu. Liste yenileme çağrısı yapılmadı.

**Öneri** — İki işlemin sonucunu ayrı tutun. Hesap oluşturulduysa listeyi yenileyin. Parola atanamadıysa bunu açıkça bildirip aynı hesap için yeniden parola belirleme olanağı verin. Tekrar deneme ikinci bir hesap oluşturma girişimine dönüşmemeli.

### Orta · Parola bazı karakterlerde sessizce değişiyor

[Parola yardımcısı, 55–58](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L55) satır sonu karakterlerini kaldırıyor. Yapıştırılan çok satırlı değer bu işleve ulaşırsa girilenle kaydedilen parola farklı olabilir. Desteklenmeyen karakterleri açık bir uyarıyla reddedin. Yeni hesap için bu kontrolü kullanıcı oluşturulmadan önce yapın. Bu bulgu kod incelemesine dayanıyor.

### Düşük · Profil fotoğrafı akışında İngilizce metinler kalmış

[Kullanıcılar paneli, 376–389](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L376) ve [436](PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m#L436) fotoğraf güncelleme sonuçlarını ve pencere başlığını doğrudan İngilizce oluşturuyor. [Testler](tests/run_tests.py#L108) yalnız belirli çağrı biçimlerini taradığı için bu metinler denetimden geçiyor. İç içe stringWithFormat ve koşullu ifadeler kapsama eklenmeli.

### Düşük · Etkinlik tüm ps adlı süreçleri gizliyor

[Etkinlik, 244–260](PuntaActivity/main.m#L244) liste sınırını kaldırmış ve head adlı süreçleri artık göstermeye izin veriyor. Yine de yalnız kendi ölçüm sürecini ayırmak yerine adı ps olan bütün süreçleri atlıyor.

## 5. Sonraki doğrulama

Yeni ISO öncesinde kısmi hesap oluşturma hatasını otomatik teste ekleyin. Yeni imajda geçici bir kullanıcıyla parola değişikliği, silme onayının varsayılan düğmesi, ev klasörünü koruma ve Türkçe profil fotoğrafı akışını sınayın. Etkinlik'te gerçek tablo seçimini sıralama ve zamanlayıcı yenilemesi sırasında kontrol edin.

Bu çalışma kaynak kod, sözdizimi ve yalıtılmış işlev kontrollerini kapsıyor. Yetkili sistem araçlarıyla hesap işlemi, tam paket derlemesi, sanal makine açılışı ve fiziksel donanım denemesi yapılmadı.
