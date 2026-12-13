<p align="center">
  <img src="screenshots/0.jpeg" alt="Physical Page Sync Pro Kapak Görseli" width="820">
</p>

# KOReader için Physical Page Sync

KOReader'da EPUB okurken yazı tipini biraz büyütünce 380 sayfalık kitabın bir anda 940 "sayfa" olmasından — dolayısıyla okuma istatistiklerinin, bölüm uzunluklarının ve Goodreads/Hardcover takibinin şaşmasından rahatsız oluyorsanız, bu proje tam olarak bunu çözmek için yapıldı.

KOReader'ın sentetik sayfa sistemini elinizdeki basılı kitabın gerçek sayfa sayısıyla eşleştirir; okuma istatistiklerinizi, Kitap Haritası'nı (Book Map), Sayfa Gezgini'ni (Page Browser) ve bölüm tahminlerini bu gerçek sayfa numaralarıyla uyumlu tutar.

Bu repoda artık **iki farklı sürüm** yer alıyor; kullanım alışkanlığınıza göre istediğinizi seçebilirsiniz:

1. **Physical Page Sync Pro (`physicalpagesyncpro.koplugin`) — v4.0** *(Önerilen)*
   Kendi alt menü sekmesine, canlı sayfa önizlemesine, canlı önizlemeli okuma profillerine, internetten sayfa sayısı çekmeye, kütüphaneden uzun basarak kuruluma ve modern bir arayüze sahip tam kapsamlı KOReader eklentisi.
2. **Physical Page Sync Lite (`2-physical-page-sync.lua`) — v3.12**
   Eklentinin temelini oluşturan hafif kullanıcı yaması. Ekstra sekme veya görsel değişiklik eklemez; yalnızca temel senkronizasyon motorunu, istatistik birleştirmeyi, düzen kilidini ve Kitap Haritası uyumunu KOReader'ın kendi menüleri içinde sunar.

> **Lite yamadan (`v3.x`) mı geçiyorsunuz?** Eski yamayı elle silmenize bile gerek yok. Physical Page Sync Pro (`v4.0`) ilk açılışta `koreader/patches/` klasörünüzde aktif bir `2-physical-page-sync*.lua` (ve varsa `1-physical-page-sync-lang*.lua`) dosyası bulursa bunları otomatik olarak `.lua.disabled` uzantısıyla devre dışı bırakır ve temiz bir başlangıç için tek dokunuşla KOReader'ı yeniden başlatmanızı önerir.

---

## Hangi Sürümü Seçmelisiniz?

| Özellik | Lite Yama (`v3.12`) | Pro Eklenti (`v4.0`) |
| :--- | :---: | :---: |
| Fiziksel sayfa eşitleme ve doğru okuma süresi istatistikleri (Ninja Engine v4) | Var | Var |
| Sıfır saniyede açılış önbelleği ve cihazlar arası otomatik oran uyarlama | Var | Var |
| Yazı boyutu kilidi ve Tam düzen kilidi (kenar boşlukları, satır aralığı) | Var | Var |
| Kalibrasyon / sayfa kaydırma ve gömülü yayıncı `page-list` desteği | Var | Var |
| Kitap Haritası ve Sayfa Gezgini fiziksel sayfa uyumu | Var | Var |
| Ortak kitap belleği, günlük hedef ve eski istatistikleri dönüştürme | Var | Var |
| Özel alt menü sekmesi ve modern kart tasarımı (isteğe bağlı) | — | Var |
| İnternetten sayfa sayısı çekme (Open Library & Google Books) | — | Var |
| Kütüphanedeyken uzun basma menüsünden sayfa sayısı ayarlama | — | Var |
| Canlı Sayfa Önizleme Penceresi (Sayfa, Bölümler, Yer İmleri, Notlar) | — | Var |
| Okuma süresi tahminli modern Bölüm Uzunlukları penceresi | — | Var |
| `Aa` sekmesinde Canlı Önizlemeli Okuma Düzeni Profilleri | — | Var |
| İstatistikleri Geçici Durdurma anahtarı (1 dakika sonra hatırlatma ile) | — | Var |
| Oturum Sonu Özet Kartı ve Kitap Bitirme Hedefi | — | Var |
| Donanım uyumlu Yumuşak Renk Vurguları (yalnızca renkli ekranlarda) | — | Var |
| Dil desteği | 8 dil (`.lua`) | 9 dil (`.po`) |

---

## Ekran Görüntüleri (Pro Eklenti)

<table>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/1.png" alt="Alt Menü Sekmesi" width="380"><br>
      <sub><b>Alt Menü Sekmesi</b> — Hızlı kaydırma çubuğu, anahtarlar ve araçlar</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/4.png" alt="Canlı Sayfa Önizleme" width="380"><br>
      <sub><b>Canlı Sayfa Önizleme</b> — Sayfa Görünümü, Bölümler, Yer İmleri ve Notlar</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/5.png" alt="Okuma Düzeni Profilleri" width="380"><br>
      <sub><b>Okuma Düzeni Profilleri</b> — Uygulamadan önce canlı sayfa önizlemesi</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/6.png" alt="Bölüm Uzunlukları" width="380"><br>
      <sub><b>Bölüm Uzunlukları</b> — Her bölüm için fiziksel sayfa ve tahmini süre</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/2.png" alt="Gelişmiş Seçenekler Sayfa 1" width="380"><br>
      <sub><b>Gelişmiş Seçenekler (1/2)</b> — Navigasyon, arayüz stili ve kilit ayarları</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/3.png" alt="Gelişmiş Seçenekler Sayfa 2" width="380"><br>
      <sub><b>Gelişmiş Seçenekler (2/2)</b> — Kalibrasyon, hedefler ve oturum özeti</sub>
    </td>
  </tr>
</table>

---

## Physical Page Sync Pro (`v4.0`)

### Neler Sunuyor?

**Eşitleme ve İstatistik Motoru**
- **Ninja Engine v4:** Birden fazla e-okuyucu ekran çevirmesini tek bir fiziksel sayfa altında toplar ve gerçek okuma sürenizi sayfa sayısını şişirmeden `statistics.sqlite3` veritabanına işler.
- **İnternetten Sayfa Sayısı Çekme:** Bir kitabı kurarken basılı sayfa sayısını Open Library veya Google Books üzerinden otomatik çekebilir ya da elle girebilirsiniz. İnternetten veri bulunamazsa veya çevrimdışıysanız sizi doğrudan bir önceki seçim ekranına döndürür.
- **Kütüphaneden Uzun Basma ile Kurulum:** Ayar yapmak için kitabı açmanıza bile gerek yok. Dosya Gezgini, Geçmiş, Koleksiyonlar veya Arama ekranında herhangi bir kitaba uzun basarak fiziksel sayfa sayısını önceden tanımlayabilirsiniz; kitap ilk açıldığında otomatik olarak senkronize olur.
- **İstatistikleri Durdurma:** Kitapta hızlıca bir yer ararken, alıntı bakarken veya sayfayı birine gösterirken alt menüdeki anahtarla istatistik kaydını geçici olarak durdurabilirsiniz. 1 dakika sonra kaydın devam edip etmeyeceğini soran bir uyarı penceresi çıkar; böylece kapalı unutma derdi olmaz.
- **Akıllı Boşta Ekran Filtresi ve Otomatik Duraklatma:** Cihaz uykuya geçtiğinde ya da üst/alt menü açıkken okuma sayacını otomatik olarak duraklatır.
- **Hedefler ve Oturum Özeti:** Günlük fiziksel sayfa hedefi veya kitabı kaç günde bitirmek istediğinizi belirleyebilirsiniz. Kitaptan çıktığınızda o oturumda kaç gerçek sayfa okuduğunuzu ve ne kadar süre harcadığınızı gösteren modern bir özet kartı açılır (siz **Kapat** düğmesine basana kadar ekranda kalır).
- **Kalibrasyon, Ortak Bellek ve Eski İstatistik Dönüşümü:** Ön sayfaları uzun kitaplar için sayfa ofseti ayarlayabilir, aynı kitabın farklı kopyalarında sayfa sayısını otomatik hatırlatabilir ve önceki ekran bazlı istatistikleri fiziksel sayfalara dönüştürebilirsiniz.

**Navigasyon ve Arayüz**
- **Alt Menü Sekmesi:** Tüm kontroller KOReader'ın alt menüsündeki özel sekmede toplanır — canlı sayfa kaydırma çubuğu, Aktif, Düzen Kilidi ve İstatistikleri Durdur anahtarları ile Kitap Haritası, Sayfa Gezgini, Bölüm Uzunlukları, Sayfa Sayısı, Durum Özeti ve Sıfırlama butonları.
- **Canlı Sayfa Önizleme Penceresi:** Alt menüdeki kaydırma çubuğuna tek dokunuşla bulunduğunuz sayfanın canlı önizlemesini açabilir, sürükleyerek istediğiniz sayfaya gidebilirsiniz. Pencere içinden **Sayfa Görünümü**, **Bölümler**, **Yer İmleri** ve **Notlar** arasında geçiş yapıp tek dokunuşla ilgili sayfaya atlayabilirsiniz.
- **Bölüm Uzunlukları:** Her bölümün kaç fiziksel sayfa sürdüğünü, sayfa aralığını ve kendi okuma hızınıza göre tahmini bitirme süresini gösteren sade, sayfalandırmalı bölüm dizini.
- **Modern Alt Menü ve Renkli Ekran Desteği:** KOReader'ın standart alt menü sekmelerini de isteğe bağlı olarak modern kart görünümüne geçirir. Renkli e-mürekkep ekranlı cihazlarda (ör. Kobo Libra Colour) 6 pastel tema seçeneğiyle **Yumuşak Renk Vurguları** ve renkli karşılama görseli otomatik olarak aktif olur; siyah-beyaz cihazlarda ise renk ayarları gizlenir ve yüksek kontrastlı siyah-beyaz karşılama görseli gösterilir.

**Okuma Düzeni Profilleri ve Düzen Kilidi**
- **Canlı Önizlemeli Profiller:** KOReader'ın `Aa` (Yazı Tipi) sekmesinden doğrudan ulaşılır. Her profil 6 ayarı tek seferde kaydeder: yazı tipi, yazı boyutu, satır aralığı, kelime aralığı, sağ-sol ve üst-alt kenar boşlukları.
- **Uygulamadan Önce Canlı Görün:** Profil kartlarına bastığınızda üstteki kitap sayfası önizlemesi anında güncellenir; siz **Uygula** düğmesine basana kadar kalıcı değişiklik yapılmaz.
- **Düzen Kilidi ile Tam Uyum:** Yazı Boyutu Kilidi veya Tam Düzen Kilidi açık olsa bile (yanlışlıkla parmakla büyütmeyi önlemek için), kayıtlı bir profil seçtiğinizde kilit geçici olarak esnetilir, profilin tüm ayarları uygulanır ve kilit otomatik olarak geri devreye girer.

**Dil Desteği**
- `locale/` klasöründe standart `.po` çeviri dosyaları kullanır: Türkçe (`tr`), İngilizce (`en`), Almanca (`de`), İspanyolca (`es`), Fransızca (`fr`), İtalyanca (`it`), Felemenkçe (`nl`), Lehçe (`pl`) ve Portekizce (`pt`).

### Pro Eklenti Kurulumu

1. Son sürümden `physicalpagesyncpro.koplugin` klasörünü indirin (veya repoyu klonlayın).
2. `physicalpagesyncpro.koplugin` klasörünü olduğu gibi cihazınızdaki `koreader/plugins/` dizinine kopyalayın.
   - Örnek dosya yolu: `koreader/plugins/physicalpagesyncpro.koplugin/main.lua`
3. KOReader'ı yeniden başlatın.
4. Herhangi bir EPUB kitabını açtığınızda karşılama kurulum sihirbazı sizi karşılar; isterseniz alt menüdeki kitap simgeli sekmeden de istediğiniz zaman kurulum yapabilirsiniz. (Kurulumu daha önce atladıysanız, kitap yapılandırılana kadar Gelişmiş Seçenekler'in en üstünde **Kurulum Sihirbazını Başlat** butonu hazır bekler.)

---

## Physical Page Sync Lite (`v3.12`)

Ekstra sekme veya arayüz değişikliği olmadan KOReader'ın kendi klasik görünümünde kalmak isterseniz, Lite kullanıcı yaması da bu repoda yer almaya devam ediyor.

### Lite Yama Özellikleri
- **Ninja Engine v4:** Reflowable (EPUB vb.) kitaplarda fiziksel sayfa eşitleme ve `statistics.sqlite3` içinde doğru çoklu ekran süre birleştirme.
- **Sıfır Saniyede Açılış Önbelleği:** Hesaplanan sayfa başına karakter (CPP) değerini saklar; kitaplar bekleme olmadan anında açılır.
- **Otomatik Sayaç Duraklatma:** Uyku modunda ve üst/alt menü açıkken okuma süresini otomatik olarak duraklatır.
- **Yazı Boyutu Kilidi ve Tam Düzen Kilidi:** Kalibre ettiğiniz düzeni yanlışlıkla yapılan font veya kenar boşluğu değişikliklerine karşı korur.
- **Kalibrasyon / Sayfa Kaydırma:** Ön sayfaları farklı olan kitaplarda sayfa numarasını basılı kopyanızla birebir hizalar.
- **Yayıncı `page-list` Koruması:** Kitabın içinde zaten gömülü EPUB3 gerçek sayfa haritası varsa onu bozmadan korur.
- **Cihazlar Arası Oran Uyarlama:** Aynı kitabı farklı ekran boyutundaki cihazlarda açtığınızda ekran/sayfa oranını otomatik günceller.
- **Kitap Haritası ve Sayfa Gezgini Uyumu:** Fiziksel sayfa işaretçilerini ve dokunarak sayfa atlamayı doğru şekilde hizalar.
- **Ortak Kitap Belleği, Günlük Hedef, Kurulum Sihirbazı ve Eski İstatistik Dönüşümü:** Arayüzü değiştirmeden tüm temel iş akışını sunar.
- **Pro ile Sorunsuz Geçiş:** Pro (`v4.0`) sürümüne geçtiğinizde, eklenti eski Lite yamayı otomatik olarak algılayıp `.lua.disabled` olarak devre dışı bırakır; çakışma derdi olmadan geçiş yaparsınız.

### Lite Yama Kurulumu

1. `2-physical-page-sync.lua` dosyasını cihazınızdaki `koreader/patches/` klasörüne kopyalayın (`patches` klasörü yoksa oluşturun).
2. *(İsteğe bağlı)* Türkçe veya diğer desteklenen diller için `1-physical-page-sync-lang.lua` dosyasını da `koreader/patches/` klasörüne ekleyin.
3. KOReader'ı yeniden başlatın.

---

## Teşekkür ve İlham Kaynakları

Bu eklentinin tasarımında ve bazı özelliklerinin ortaya çıkmasında KOReader topluluğunun paylaştığı harika çalışmalardan ilham aldık:

- **[Wolfazzo](https://github.com/Wolfazzo/Koreader-2-fonts-menu)** (`2-fonts-menu-profile.lua`) — Alt menüye yerleştirilen yazı tipi şeridi ve okuma profilleri fikriyle Pro sürümündeki canlı önizlemeli Profiller özelliğine ilham verdiği için teşekkürler.
- **[lautaroelkin](https://github.com/lautaroelkin/page_scrubber.koplugin)** (`page_scrubber.koplugin`) — Canlı sayfa önizleme penceresi, ince kaydırma çubuğu ve sade bölüm dizini tasarımındaki minimalist yaklaşımıyla ilham verdiği için teşekkürler.

---

## Açık Kaynak ve Lisans

Bu proje tamamen **açık kaynak kodludur** ve KOReader ile uyumlu olarak **GNU AGPLv3** lisansı altında paylaşılmaktadır.

İsteyen herkes kodu özgürce kullanabilir, değiştirebilir, kendi yama veya eklentilerine uyarlayabilir ya da yeni dil çevirileri ekleyebilir. Hata bildirimi, çeviri katkısı veya geliştirme önerileriniz için issue ve pull request'lere her zaman açığız.
