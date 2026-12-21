# Barkidpi

Discord açılmıyor ya da "Starting" ekranında dakikalarca bekliyorsa bazı hatlarda sebep
DPI değil, **operatörün DNS'i**: modem, Discord adreslerine gerçek adres yerine bir
engel adresi veriyor. Discord önce o adrese bağlanmaya çalışıyor, takılıyor,
ancak bir dakika sonra gerçek sunucuya geçiyor.

Barkidpi bilgisayarın DNS'ini Google ve Quad9'a çevirir. Hepsi bu.

- Sürücü, servis ya da arka planda çalışan program yok. Oyunlar ve indirmeler yavaşlamaz.
- İnternetten hiçbir şey indirmez. Tek dosya PowerShell, açıp okuyabilirsin.
- Kaldır dediğinde eski ayarın aynen geri gelir.

## Kullanım

1. Yukarıdan **Code → Download ZIP** ile indir, bir klasöre çıkar.
2. `Barkidpi.cmd` dosyasına çift tıkla. Windows yönetici izni sorar, **Evet** de.
   (Dosya imzasız olduğu için Windows bir uyarı daha gösterebilir.)
3. `1` (Kur) yaz, Enter'a bas.
4. Discord'u tamamen kapat (sistem tepsisinden de) ve yeniden aç.

Geri almak için aynı yerden `2` (Kaldır). Ne durumda olduğunu `3` (Durum) gösterir:
her DNS sunucusuna discord.com'u sorar, sahte cevap verenleri kırmızı yazar.

Komut satırından: `Barkidpi.ps1 Kur`, `Barkidpi.ps1 Kaldir`, `Barkidpi.ps1 Durum`.

## Ne değiştirir

- O an bağlı olan ağ kartlarının (Ethernet, Wi-Fi) DNS ayarını:
  - IPv4: `8.8.8.8`, `9.9.9.9`
  - IPv6: `2001:4860:4860::8888`, `2620:fe::fe`
- Eski ayarı `C:\ProgramData\Barkidpi\yedek.json` dosyasına yazar. Kaldır bu dosyadan geri yükler.
- Kurduktan sonra interneti dener. Bağlantı yoksa ayarı kendiliğinden geri alır.

## Sınırlar

- Yalnızca **DNS engelini** aşar. Operatör bağlantıyı başka yolla kesiyorsa (SNI/DPI) işe yaramaz.
- Bir Türk Telekom hattında denendi. Diğer operatörlerde sonuç farklı olabilir.
- Discord'a özel değildir: bilgisayarın tüm DNS sorguları Google ve Quad9'a gider.
- Kurarken bağlı olmayan kart değişmez. Sonradan Wi-Fi'ya geçersen Kur'u bir kez daha çalıştır.
- Otel, kafe gibi giriş sayfası olan Wi-Fi'larda sayfa açılmazsa Kaldır'ı kullan.
- Sesli sohbet ayrıca denenmedi.

Kullanım sorumluluğu kullanıcıya aittir.

## Lisans

MIT
