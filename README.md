# Barkidpi

Discord "Starting" ekranında takılıyor, Roblox ya da başka bir site açılmıyorsa bazı hatlarda
sebep DPI değil, **internet sağlayıcının DNS'i**: modem, engelli siteye gerçek adres yerine
sahte bir adres veriyor. Barkidpi bunu tek tıkla düzeltir ve önce gerçekten sorun bu mu diye bakar.

| Önce | Sonra |
|---|---|
| ![Engel var](gorsel/engel.png) | ![Açık](gorsel/acik.png) |

## Neden Barkidpi

- **Hız kaybı yok.** Arka planda çalışan program, sürücü ya da servis yok. İnternet trafiğine
  dokunmaz; oyunlar ve indirmeler olduğu gibi kalır. Pencereyi kapatınca geriye çalışan hiçbir şey kalmaz.
- **Önce teşhis.** Her siteyi dener ve engelin türünü söyler. Çözemeyeceği bir engel varsa
  (aşağıda) bunu açıkça yazar, boşuna uğraştırmaz.
- **Yalnızca Discord değil.** DNS ile engellenen her site açılır. Kutuya istediğin adresi yazıp deneyebilirsin.
- **Kurulum yok.** İndir, çıkar, çift tıkla. Geri almak tek tık: eski ayarın aynen döner.
- **Açık.** İki küçük metin dosyası. İnternetten bir şey indirmez, kimseye veri göndermez, içini okuyabilirsin.

## Kullanım

1. Yukarıdan **Code → Download ZIP** ile indir.
2. ZIP'e sağ tıkla, **Tümünü ayıkla** de. (ZIP'in içinden çalıştırma.)
3. `Barkidpi.cmd` dosyasına çift tıkla. Windows "bilinmeyen yayımcı" diye sorarsa
   **Ek bilgi → Yine de çalıştır** de.
4. Pencerede **ENGEL VAR** yazıyorsa **Engeli kaldır**'a bas, yönetici iznine **Evet** de.
5. Discord ya da tarayıcı açıksa tamamen kapat ve yeniden aç.

Geri almak için aynı pencerede **Eski DNS ayarına dön**.

Windows 10 ve 11'de çalışır.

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
- Ayarı yaptıktan sonra interneti dener. Bağlantı yoksa kendiliğinden eski ayara döner.
- Site listen `%APPDATA%\Barkidpi\siteler.txt` dosyasında durur.

## Sık sorulanlar

**Discord hâlâ açılmıyor.** Discord'u sistem tepsisinden (saatin yanı) de kapatıp yeniden aç.
Pencerede site yeşilse sorun Discord'un eski adresi hatırlamasıdır.

**Ethernet'ten Wi-Fi'ya geçtim, yine açılmıyor.** Barkidpi'yi aç; **ENGEL VAR** görürsen bir kez daha
*Engeli kaldır*'a bas. Ayar ağ kartı başınadır.

**Otel ya da kafe Wi-Fi'ının giriş sayfası açılmıyor.** *Eski DNS ayarına dön*'e bas, girişi yap, sonra tekrar kur.

**Klasörü sildim, eski ayara nasıl dönerim?** Ayarlar → Ağ ve İnternet → bağlantın → DNS sunucu ataması →
Düzenle → **Otomatik (DHCP)**.

**Gizlilik.** Program hiçbir yere kullanım verisi göndermez. Site denerken adresi senin DNS sunucularına ve
karşılaştırma için Google'ın şifreli DNS'ine (`dns.google`) sorar. Kurduktan sonra bilgisayarın bütün
DNS sorguları Google ve Quad9'a gider (operatörünün yerine).

**Komut satırı.** `Barkidpi.cmd Kur`, `Barkidpi.cmd Kaldir`, `Barkidpi.cmd Durum`.

## Sınırlar

- Yalnızca **DNS engelini** aşar. Bağlantıyı kesen (SNI/DPI) engelde işe yaramaz; pencere bunu söyler.
- Bir Türk Telekom hattında denendi. Diğer sağlayıcılarda sonucu pencere gösterir.
- Sesli sohbet ayrıca denenmedi.

Kullanım sorumluluğu kullanıcıya aittir.

## Geliştirme

Mantık testleri: `powershell -ExecutionPolicy Bypass -File test.ps1` (ağa çıkmaz, ayar değiştirmez).

## Lisans

MIT
