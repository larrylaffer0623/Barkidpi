# Barkidpi

Discord "Starting" ekranında takılıyor, Roblox ya da başka bir site açılmıyorsa bazı hatlarda
sebep DPI değil, **internet sağlayıcının DNS'i**: modem, engelli siteye gerçek adres yerine
sahte bir adres veriyor. Barkidpi bunu tek tıkla düzeltir ve önce gerçekten sorun bu mu diye bakar.

**[Siteye git](https://larrylaffer0623.github.io/Barkidpi/)**: indirmeden önce kodunu Türkçe açıklamalarla oku.

| Önce | Sonra |
|---|---|
| ![Engel var](gorsel/engel.png) | ![Açık](gorsel/acik.png) |

## Neden Barkidpi

- **Hız kaybı yok.** Arka planda çalışan program, sürücü ya da servis yok. İnternet trafiğine
  dokunmaz; oyunlar ve indirmeler olduğu gibi kalır.
- **Önce teşhis.** Her siteyi dener ve engelin türünü söyler. Çözemeyeceği bir engel varsa
  (aşağıda) bunu açıkça yazar, boşuna uğraştırmaz.
- **Yalnızca Discord değil.** Engeli yalnızca DNS'te olan başka siteler de açılır. Kutuya istediğin adresi yazıp deneyebilirsin.
- **Kurulum yok.** İndir, çıkar, çift tıkla. Geri almak tek tık: yedeklenen eski DNS ayarın geri yüklenir.
- **Açık.** İki küçük metin dosyası, içini okuyabilirsin. İnternetten bir şey indirmez, kullanım verisi toplamaz.
  Site denerken adres, DNS sunucularına ve karşılaştırma için Google'ın şifreli DNS'ine (`dns.google`) sorulur.

## Kullanım

1. [Son sürümü indir](https://github.com/larrylaffer0623/Barkidpi/releases/latest) (`Barkidpi.zip`).
2. ZIP'e sağ tıkla, **Tümünü ayıkla** de. Yerel bir klasöre çıkar (ör. Masaüstü); ZIP'in içinden ya da ağ sürücüsünden çalıştırma.
3. `Barkidpi.cmd` dosyasına çift tıkla. Dosyanın dijital imzası yok, o yüzden Windows
   "Yayımcı doğrulanamadı" diye sorabilir: koda güveniyorsan **Çalıştır**'a bas.
   Başka bir uyarı çıkarsa aynı seçenek **Ek bilgi → Yine de çalıştır** altındadır.
4. Pencerede **ENGEL VAR** yazıyorsa **Engeli kaldır**'a bas, yönetici iznine **Evet** de.
5. Discord ya da tarayıcı açıksa tamamen kapat ve yeniden aç.

Geri almak için aynı pencerede **Eski DNS ayarına dön**.

Windows 11'de denendi. Windows 10'da çalışması beklenir ama denenmedi.

Pencere hiç açılmıyorsa bilgisayarda PowerShell betikleri ilkeyle kapatılmış olabilir (okul ya da iş bilgisayarı).

## Pencere ne diyor

| Yazı | Anlamı |
|---|---|
| **ENGEL VAR** | DNS sahte adres veriyor. *Engeli kaldır* çözer. |
| **AÇIK** | Temiz DNS ayarlı, siteler açılıyor. |
| **ENGEL YOK** | Bu hatta siteler zaten açılıyor. Bir şey yapmana gerek yok. |
| **ÇÖZÜLEMİYOR** | Engel DNS'te değil (SNI/DPI) ya da sağlayıcı DNS sorgularını yolda değiştiriyor. Barkidpi bunu aşamaz. |
| **BAĞLANTI YOK** | İnternet yok ya da siteler denenemedi. |

Site satırındaki renkler: yeşil açılıyor, kırmızı DNS engeli (çözülür), sarı Barkidpi'nin çözemediği engel.

## Ne değiştirir

- Bağlı ağ kartlarının (Ethernet, Wi-Fi) DNS ayarını:
  IPv4 `8.8.8.8`, `9.9.9.9` ve IPv6 `2001:4860:4860::8888`, `2620:fe::fe` (Google ve Quad9).
- Eski ayarı `C:\ProgramData\Barkidpi\yedek.json` dosyasına yazar; geri dönüş bu dosyadan yapılır.
- Yedek yazılamazsa hiçbir şeyi değiştirmez. Ayarı yaptıktan sonra interneti dener; bağlantı yoksa kendiliğinden önceki ayara döner.
- Çıkarılmış bir ağ kartının (ör. USB Ethernet) eski ayarı `bekleyen.json`'da saklanır; kart takılıyken *Engeli kaldır* ya da *Eski DNS ayarına dön* deyince işlenir.
- Site listen `%APPDATA%\Barkidpi\siteler.txt` dosyasında durur.

## Nereye bağlanır

Siteleri her denediğinde (pencere açılınca, *Yenile* deyince, site ekleyince, ayar değişince):

- Listendeki sitelere (443): bağlantı kuruluyor mu diye bakar, sayfayı açmaz.
- Bilgisayarda ayarlı DNS sunucularına ve Google'a (`dns.google`, cevap alamazsa `8.8.8.8`): sitenin adresini sorar.

Kurduktan sonra bir kez `www.msftconnecttest.com` adresine (Windows'un bağlantı testi) bağlanıp internet var mı diye bakar.
GitHub sayfası yalnızca penceredeki GitHub yazısına basınca tarayıcıda açılır.

## Sık sorulanlar

**Discord hâlâ açılmıyor.** Discord'u sistem tepsisinden (saatin yanı) de kapatıp yeniden aç.
Pencerede site yeşilse büyük ihtimalle Discord eski adresi hatırlıyordur.

**Ethernet'ten Wi-Fi'ya geçtim, yine açılmıyor.** Barkidpi'yi aç; **ENGEL VAR** görürsen bir kez daha
*Engeli kaldır*'a bas. Ayar ağ kartı başınadır.

**Otel ya da kafe Wi-Fi'ının giriş sayfası açılmıyor.** *Eski DNS ayarına dön*'e bas, girişi yap, sonra tekrar kur.

**Klasörü sildim, eski ayara nasıl dönerim?** En kolayı Barkidpi'yi yeniden indirip *Eski DNS ayarına dön*'e basmak:
yedek `C:\ProgramData\Barkidpi\yedek.json` dosyasında durur. Elle yapmak istersen o dosyadaki `ipv4` / `ipv6` değerlerine bak.
Boşlarsa Ayarlar → Ağ ve İnternet → bağlantın → DNS sunucu ataması → Düzenle → **Otomatik (DHCP)**; doluysa oradaki adresleri yaz.

**Gizlilik.** Kurduktan sonra bilgisayarın DNS sorguları operatörün yerine Google ve Quad9'a gider.
VPN ve kendi güvenli DNS'ini kullanan tarayıcılar bu ayarı kullanmaz.

**Komut satırı.** `Barkidpi.cmd Kur`, `Barkidpi.cmd Kaldir`, `Barkidpi.cmd Durum`.

## Sınırlar

- Yalnızca **DNS engelini** aşar. Bağlantıyı kesen (SNI/DPI) engelde işe yaramaz; pencere bunu söyler.
- Teşhis, siteye güvenli bağlantı (HTTPS, 443) kurulabiliyor mu diye bakar. Yeşil, sayfanın içeriğinin de açıldığını garanti etmez;
  HTTPS kullanmayan site sarı görünür. Giriş sayfalı Wi-Fi'da (otel, kafe) giriş yapmadan sonuçlar yanıltıcıdır.
- IPv6 sonradan kapatıldıysa o kartın IPv6 DNS'i geri yüklenmez (kapalıyken etkisizdir).
- Bir Türk Telekom hattında denendi. Diğer sağlayıcılarda sonucu pencere gösterir.
- Sesli sohbet ayrıca denenmedi.

Kullanım sorumluluğu kullanıcıya aittir.

## Geliştirme

Testler: `powershell -ExecutionPolicy Bypass -File test.ps1`. Hüküm mantığını ve yedekleme / geri yüklemeyi
sahte ağ kartlarıyla dener (yedek yazılamaması, bozuk yedek, internetin gelmemesi, DNS'in yarım yazılması,
ikinci kartta hata, çıkarılıp takılan kart).
Ağa çıkmaz, gerçek ayara dokunmaz.

## Lisans

MIT
