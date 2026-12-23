# Barkidpi

Discord "Starting" ekranında takılıyor, Roblox ya da başka bir site açılmıyorsa sebep hatta göre değişir:

- **DNS engeli:** modem, engelli siteye gerçek adres yerine sahte bir adres veriyor.
- **Bağlantı engeli (DPI):** adres doğru, ama sağlayıcı bağlantıyı site adını görünce kesiyor.

Barkidpi önce hangisi olduğuna bakar. İlkinde temiz DNS ayarlar, ikincisinde yalnızca o siteler için bilgisayarın içinde küçük bir **köprü** çalıştırır.

**[Siteye git](https://larrylaffer0623.github.io/Barkidpi/)**: indirmeden önce kodunu Türkçe açıklamalarla oku.

| Önce | Sonra |
|---|---|
| ![Engel var](gorsel/engel.png) | ![Açık](gorsel/acik.png) |

## Neden Barkidpi

- **Bütün internetine dokunmaz.** Sürücü ve servis yok. Köprüden yalnızca seçilen siteler geçer;
  oyunlar, indirmeler ve öbür siteler köprüyü hiç görmez. DNS ayarı yettiyse arka planda çalışan bir şey de olmaz.
- **Önce teşhis.** Her siteyi dener ve engelin türünü söyler. Çözemediği bir engel varsa bunu açıkça yazar, boşuna uğraştırmaz.
- **Yalnızca Discord değil.** Kutuya istediğin adresi yazıp deneyebilirsin.
- **Kurulum sihirbazı yok.** İndir, çıkar, çift tıkla. Geri almak tek tık.
- **Açık.** Çalışan iki metin dosyası, içini okuyabilirsin. İnternetten bir şey indirmez, kullanım verisi toplamaz.

## Kullanım

1. [Son sürümü indir](https://github.com/larrylaffer0623/Barkidpi/releases/latest) (`Barkidpi.zip`).
2. ZIP'e sağ tıkla, **Tümünü ayıkla** de. Yerel bir klasöre çıkar (ör. Masaüstü); ZIP'in içinden ya da ağ sürücüsünden çalıştırma.
3. `Barkidpi.cmd` dosyasına çift tıkla. Dosyanın dijital imzası yok, o yüzden Windows
   "Yayımcı doğrulanamadı" diye sorabilir: koda güveniyorsan **Çalıştır**'a bas.
   Başka bir uyarı çıkarsa aynı seçenek **Ek bilgi → Yine de çalıştır** altındadır.
4. Pencerede **ENGEL VAR** yazıyorsa **Engeli kaldır**'a bas, yönetici iznine **Evet** de.
5. Discord ya da tarayıcı açıksa tamamen kapat ve yeniden aç.

Geri almak için aynı pencerede **Eski DNS ayarına dön** (köprü kuruluysa **Köprüyü kaldır, eski ayara dön**).

**Bilgisayarla başlat** kutusunu istediğin an açıp kapatırsın.
- Köprü kuruluysa açık gelir; köprü arka planda, penceresiz başlar. Kapatırsan bilgisayarı açtığında Discord, Barkidpi'yi bir kez açana kadar açılmaz.
- Yalnızca DNS ayarlıysa kapalı gelir, çünkü ayar kalıcıdır. Açarsan bilgisayar açılınca Barkidpi penceresi de açılır.

Windows 11'de denendi. Windows 10'da çalışması beklenir ama denenmedi.

Pencere hiç açılmıyorsa bilgisayarda PowerShell betikleri ilkeyle kapatılmış olabilir (okul ya da iş bilgisayarı).

## Pencere ne diyor

| Yazı | Anlamı |
|---|---|
| **ENGEL VAR** | DNS sahte adres veriyor ya da sağlayıcı bağlantıyı kesiyor. *Engeli kaldır* duruma göre temiz DNS'i ya da köprüyü kurar. |
| **AÇIK** | Temiz DNS ayarlı ya da köprü çalışıyor, siteler açılıyor. |
| **KÖPRÜ KAPALI** | Köprü kurulu ama cevap vermiyor. *Köprüyü yeniden başlat*'a bas; olmazsa kaldır. |
| **ENGEL YOK** | Bu hatta siteler zaten açılıyor. Bir şey yapmana gerek yok. |
| **ÇÖZÜLEMİYOR** | Bağlantı kesiliyor, köprünün dört yöntemi de tutmadı (ne olduğu altında yazar) ya da site kapalı. |
| **BAĞLANTI YOK** | İnternet yok ya da siteler denenemedi. |

Site satırındaki renkler: yeşil açılıyor, kırmızı çözülebilen engel, sarı Barkidpi'nin çözemediği engel.

## Köprü nasıl çalışır

Bir siteye bağlanırken bilgisayarın yolladığı ilk pakette site adı açık yazar. Bağlantı engeli o adı arar.
Köprü bu ilk paketi, ad tek parçada görünmeyecek biçimde bölüp yollar; sırayla dört yöntem dener, tutanı hatırlar.

- Şifreyi açmaz, sertifika kurmaz. Mesajların ve şifren tarayıcı ya da Discord ile site arasında şifreli kalır.
- Yalnızca bu bilgisayardan ulaşılan `127.0.0.53` adresinde, senin kullanıcınla çalışır (yönetici olarak değil). Boşta yaklaşık 95 MB bellek kullanır.
- VPN değildir: IP adresin aynı kalır.

## Ne değiştirir

**Temiz DNS:**

- Bağlı ağ kartlarının (Ethernet, Wi-Fi) DNS ayarını:
  IPv4 `8.8.8.8`, `9.9.9.9` ve IPv6 `2001:4860:4860::8888`, `2620:fe::fe` (Google ve Quad9).
- Eski ayarı `C:\ProgramData\Barkidpi\yedek.json` dosyasına yazar; geri dönüş bu dosyadan yapılır.
- Yedek yazılamazsa hiçbir şeyi değiştirmez. Ayarı yaptıktan sonra interneti dener; bağlantı yoksa kendiliğinden önceki ayara döner.
- Çıkarılmış bir ağ kartının (ör. USB Ethernet) eski ayarı `bekleyen.json`'da saklanır; kart takılıyken *Engeli kaldır* ya da *Eski DNS ayarına dön* deyince işlenir.
- Site listen `%APPDATA%\Barkidpi\siteler.txt` dosyasında durur.

**Köprü:**

- Windows'un ad kurallarına (NRPT) tek kural ekler: yalnızca Discord'un alan adları ve seçtiğin siteler köprüye sorulur.
- Programın bir kopyasını ve ayarını `C:\ProgramData\Barkidpi` klasörüne koyar; bu klasöre yalnızca yönetici yazabilir.
- Windows'un başlangıç listesine `Barkidpi` kaydını ekler (kutuyu kapatırsan siler). Köprü yokken kutuyu açarsan kayıt yalnızca senin kullanıcına yazılır.
- Kaldırınca üçü de silinir. Tutan yöntemin adı `%APPDATA%\Barkidpi\yontem.txt` dosyasında kalır.

## Nereye bağlanır

Siteleri her denediğinde (pencere açılınca, *Yenile* deyince, site ekleyince, ayar değişince):

- Listendeki sitelere (443): bağlantı kuruluyor mu diye bakar, sayfayı açmaz.
- Bilgisayarda ayarlı DNS sunucularına ve Google'a (`dns.google`, cevap alamazsa `8.8.8.8`): sitenin adresini sorar.

Köprü çalışırken köprüden geçen sitelerin adresi Google'dan (`8.8.8.8`), cevap gelmezse Cloudflare'dan (`1.1.1.1`) şifreli sorulur; bağlantı doğrudan sitenin kendisine yapılır.

Temiz DNS'i kurduktan sonra bir kez `www.msftconnecttest.com` adresine (Windows'un bağlantı testi) bağlanıp internet var mı diye bakar.
GitHub sayfası yalnızca penceredeki GitHub yazısına basınca tarayıcıda açılır.

## Sık sorulanlar

**Discord hâlâ açılmıyor.** Discord'u sistem tepsisinden (saatin yanı) de kapatıp yeniden aç.
Pencerede site yeşilse büyük ihtimalle Discord eski adresi hatırlıyordur.

**Ethernet'ten Wi-Fi'ya geçtim, yine açılmıyor.** Barkidpi'yi aç; **ENGEL VAR** görürsen bir kez daha
*Engeli kaldır*'a bas. DNS ayarı ağ kartı başınadır (köprü bütün kartlarda çalışır).

**Köprüden sonra Discord hiç açılmıyor.** Köprü çalışmıyor olabilir. Barkidpi'yi aç: köprü kapalıysa kendisi başlatır.
Olmazsa *Köprüyü kaldır, eski ayara dön*.

**Otel ya da kafe Wi-Fi'ının giriş sayfası açılmıyor.** *Eski DNS ayarına dön*'e bas, girişi yap, sonra tekrar kur.

**İndirdiğim klasörü silebilir miyim?** Evet, köprü kendi kopyasından çalışır. Kaldırmak için programı yeniden indirmen gerekir.

**Klasörü sildim, eski ayara nasıl dönerim?** En kolayı Barkidpi'yi yeniden indirip *Eski DNS ayarına dön*'e basmak:
yedek `C:\ProgramData\Barkidpi\yedek.json` dosyasında durur. Elle yapmak istersen o dosyadaki `ipv4` / `ipv6` değerlerine bak.
Boşlarsa Ayarlar → Ağ ve İnternet → bağlantın → DNS sunucu ataması → Düzenle → **Otomatik (DHCP)**; doluysa oradaki adresleri yaz.

**Gizlilik.** Kurduktan sonra bilgisayarın DNS sorguları operatörün yerine Google ve Quad9'a gider.
VPN ve elle seçilmiş güvenli DNS kullanan tarayıcılar ne bu ayarı ne de köprüyü kullanır.

**Komut satırı.** `Barkidpi.cmd Kur`, `Barkidpi.cmd Kopru`, `Barkidpi.cmd Kaldir`, `Barkidpi.cmd Durum`.
Bir site açılmıyorsa `Durum` çıktısında hangi yöntemin nasıl kesildiği yazar.

## Sınırlar

- **Köprü, bağlantıyı gerçekten kesen bir hatta henüz denenmedi.** Gerçek Discord sunucularıyla, Chrome ve Discord uygulamasıyla
  engelsiz bir hatta denendi; engelin kendisi yalnızca bilgisayarda kurulan sahte bir denetleyiciyle sınandı. Her hatta tutacağının garantisi yok.
- Köprü yalnızca HTTPS'i (443) ve Discord'un ses sunucusu kapılarını taşır. Yalnızca `http://` ya da yalnızca IPv6 ile çalışan siteler köprüden geçmez.
- 53 ya da 443 kapısını kullanan bir program (yerel DNS sunucusu, web sunucusu) varsa köprü kurulmaz, pencere bunu söyler.
- Teşhis, siteye güvenli bağlantı (HTTPS, 443) kurulabiliyor mu diye bakar. Yeşil, sayfanın içeriğinin de açıldığını garanti etmez;
  HTTPS kullanmayan site sarı görünür. Giriş sayfalı Wi-Fi'da (otel, kafe) giriş yapmadan sonuçlar yanıltıcıdır.
- IPv6 sonradan kapatıldıysa o kartın IPv6 DNS'i geri yüklenmez (kapalıyken etkisizdir).
- Bir Türk Telekom hattında denendi. Diğer sağlayıcılarda sonucu pencere gösterir.
- Sesli sohbet temiz DNS ile denendi, çalıştı. Köprüyle denenmedi: sesin kendisi (UDP) köprüden geçmez, doğrudan gider.

Kullanım sorumluluğu kullanıcıya aittir.

## Geliştirme

Testler: `powershell -ExecutionPolicy Bypass -File test.ps1`. Hüküm mantığını, köprüyü (sahte bir denetleyiciye karşı)
ve yedekleme / geri yüklemeyi sahte ağ kartlarıyla dener (yedek yazılamaması, bozuk yedek, internetin gelmemesi, DNS'in yarım yazılması,
ikinci kartta hata, çıkarılıp takılan kart).
Ağa çıkmaz, gerçek ayara dokunmaz.

## Lisans

MIT
