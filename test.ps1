# Barkidpi testleri. Ağa çıkmaz, gerçek ağ ayarına dokunmaz (kartlar sahtedir).
# Çalıştır: powershell -ExecutionPolicy Bypass -File test.ps1
. (Join-Path $PSScriptRoot 'Barkidpi.ps1')

$hata = 0
function Bekle($ad, $beklenen, $gelen) {
  if ($beklenen -ne $gelen) { $script:hata++; "KALDI  $ad  beklenen='$beklenen' gelen='$gelen'" } else { "gecti  $ad" }
}

# ---------------------------------------------------------------- hüküm mantığı

function Olgu($sunucular, $cevaplar, $refIp, $refTls) {
  [pscustomobject]@{ sunucular = @($sunucular); refIp = $refIp; refTls = $refTls
    cevaplar = @($cevaplar | ForEach-Object { [pscustomobject]@{ sunucu = $_[0]; ip = $_[1]; tls = $_[2] } }) }
}
$engel = '195.175.254.2'; $gercek = '162.159.136.232'

Bekle 'olgu yok'                       'bilinmiyor' (Get-Hukum $null)
Bekle 'modem DNS sahte adres'          'dns'        (Get-Hukum (Olgu '192.168.1.1' @(, @('192.168.1.1', $engel, $false)) $gercek $true))
Bekle 'biri temiz biri sahte'          'dns'        (Get-Hukum (Olgu '8.8.8.8', 'fe80::1' @(@('8.8.8.8', $gercek, $true), @('fe80::1', $engel, $false)) $gercek $true))
Bekle 'temiz DNS, site aciliyor'       'acik'       (Get-Hukum (Olgu '8.8.8.8', '9.9.9.9' @(@('8.8.8.8', $gercek, $true), @('9.9.9.9', $gercek, $true)) $gercek $true))
Bekle 'bir sunucu sustu, digeri temiz' 'acik'       (Get-Hukum (Olgu '8.8.8.8', '9.9.9.9' @(@('8.8.8.8', $gercek, $true), @('9.9.9.9', $null, $false)) $gercek $true))
Bekle 'temiz DNS ayarli, cevap sahte'  'mudahale'   (Get-Hukum (Olgu '8.8.8.8' @(, @('8.8.8.8', $engel, $false)) $gercek $true))
Bekle 'DNS temiz, baglanti yok'        'baglanti'   (Get-Hukum (Olgu '8.8.8.8' @(, @('8.8.8.8', $gercek, $false)) $gercek $false))
Bekle 'hicbir cevap yok'               'bilinmiyor' (Get-Hukum (Olgu '192.168.1.1' @(, @('192.168.1.1', $null, $false)) $null $false))

Bekle 'genel: engel -> Kur'            'Kur'        (Get-GenelDurum 'acik', 'dns' $false).ana
Bekle 'genel: kuruluyken yeni engel'   'Kaldir'     (Get-GenelDurum 'dns' $true).ikincil
Bekle 'genel: kurulu ve acik'          'acik'       (Get-GenelDurum 'acik', 'acik' $true).kod
Bekle 'genel: kurulu degil, acik'      'gereksiz'   (Get-GenelDurum 'acik' $false).kod
Bekle 'genel: cozulemez, dugme yok'    $null        (Get-GenelDurum 'acik', 'baglanti' $false).ana
Bekle 'genel: internet yok'            'yok'        (Get-GenelDurum 'bilinmiyor', 'bilinmiyor' $false).kod
Bekle 'genel: site listesi bos'        'yok'        (Get-GenelDurum @() $false).kod

Bekle 'kopru denemesi tuttu'           'dpi'        (Get-Hukum ([pscustomobject]@{ sunucular = @('192.168.1.1'); refIp = $gercek; refTls = $false; cevaplar = @(); kopruYontem = 'kayit' }))
Bekle 'kopru kurulu, aciliyor'         'acik'       (Get-Hukum ([pscustomobject]@{ kopruVar = $true; kopruAcik = $true }))
Bekle 'kopru kurulu, cevap yok'        'kopruyok'   (Get-Hukum ([pscustomobject]@{ kopruVar = $true; kopruAcik = $false }))
Bekle 'genel: dpi -> Kopru'            'Kopru'      (Get-GenelDurum 'dpi', 'baglanti' $false).ana
Bekle 'genel: dpi ve dns -> kopru'     'Kopru'      (Get-GenelDurum 'dpi', 'dns' $false).ana
Bekle 'genel: kopru acti, digeri acilmaz' 'acik'    (Get-GenelDurum 'acik', 'baglanti' $false $true).kod
Bekle 'genel: kopru varken geri alinir' 'Kaldir'    (Get-GenelDurum 'acik', 'acik' $false $true).ikincil
Bekle 'genel: kopru cevap vermiyor'    'Kopru'      (Get-GenelDurum 'kopruyok' $false $true).ana

Bekle 'adres: link'                    'discord.com'    (ConvertTo-AlanAdi ' https://Discord.com/app?x=1 ')
Bekle 'adres: alt alan'                'www.roblox.com' (ConvertTo-AlanAdi 'www.roblox.com.')
Bekle 'adres: gecersiz'                $null            (ConvertTo-AlanAdi 'merhaba dunya')

# ---------------------------------------------------------------- köprü (yalnızca bu bilgisayarın içinde)

Add-Type -TypeDefinition $KopruKod
# Sahte denetleyici: bağlantının ilk baytlarına bakar, kurala uyarsa keser, uymazsa sunucu gibi cevap verir.
Add-Type -TypeDefinition @'
using System; using System.Net; using System.Net.Sockets; using System.Text; using System.Threading;
public class SahteDenetci {
  TcpListener d; public volatile string Kural; public volatile int Kesilen;
  public SahteDenetci(string ip) { d = new TcpListener(IPAddress.Parse(ip), 443); d.Start(); new Thread(Calis) { IsBackground = true }.Start(); }
  void Calis() { while (true) { try { var c = d.AcceptTcpClient(); ThreadPool.QueueUserWorkItem(_ => Bak(c)); } catch { return; } } }
  void Bak(TcpClient c) {
    var b = new byte[65536]; int n = 0; var a = c.GetStream(); a.ReadTimeout = 300;
    try { while (true) { int r = a.Read(b, n, b.Length - n); if (r <= 0) break; n += r; } } catch { }
    int kayit = Math.Min(n, 5 + (b[3] << 8 | b[4]));
    bool ad = Encoding.ASCII.GetString(b, 0, kayit).Contains("discord.com"), bolunmus = kayit < n;
    if (Kural == "hep" || (Kural == "ad" && ad) || (Kural == "bolunmus" && bolunmus)) { Kesilen++; c.Client.LingerState = new LingerOption(true, 0); c.Close(); return; }
    var y = Encoding.ASCII.GetBytes("\x16tamam"); a.Write(y, 0, y.Length); Thread.Sleep(200); c.Close();
  }
  public void Dur() { d.Stop(); }
}
'@
function Merhaba([string]$ad) {   # en küçük geçerli TLS ClientHello
  $a = [Text.Encoding]::ASCII.GetBytes($ad); $n = $a.Length
  $uzanti = [byte[]](@(0, 23, 0, 0, 0, 0, 0, ($n + 5), 0, ($n + 3), 0, 0, $n) + $a + @(0, 43, 0, 3, 2, 3, 4))
  $govde = [byte[]](@(3, 3) + @(1..32) + @(0) + @(0, 2, 19, 1) + @(1, 0) + @(0, $uzanti.Length) + $uzanti)
  [byte[]](@(22, 3, 1, 0, ($govde.Length + 4), 1, 0, 0, $govde.Length) + $govde)
}
function Birlestir($parcalar) { [byte[]]@($parcalar | ForEach-Object { $_.Veri }) }
function KayitlariAc([byte[]]$b) { $i = 0; $c = @(); while ($i -lt $b.Length) { $n = $b[$i + 3] * 256 + $b[$i + 4]; $c += $b[($i + 5)..($i + 4 + $n)]; $i += 5 + $n }; [byte[]]$c }
$merhaba = Merhaba 'updates.discord.com'; $uz = 0
$yer = [BarkidpiKopru]::AdYeri($merhaba, [ref]$uz)
Bekle 'ilk paket: ad bulundu' 'updates.discord.com' ([Text.Encoding]::ASCII.GetString($merhaba, $yer, $uz))
Bekle 'ilk paket: bozuk veri' (-1) ([BarkidpiKopru]::AdYeri([byte[]](22, 3, 1, 0, 200, 1, 0, 0, 9), [ref]$uz))
foreach ($y in [BarkidpiKopru]::Yontemler) {
  $p = [BarkidpiKopru]::Bol($merhaba, $y); $hepsi = Birlestir $p
  Bekle "bolme ${y}: icerik ayni" ((KayitlariAc $merhaba) -join ' ') ((KayitlariAc $hepsi) -join ' ')
  $butun = @($p | Where-Object { [Text.Encoding]::ASCII.GetString($_.Veri) -match 'discord' }).Count
  Bekle "bolme ${y}: ad hicbir parcada butun degil" 0 $butun
}

$k = New-Object BarkidpiKopru('127.0.0.1', [int[]]@(0), [string[]]@('discord.com'), '')
function Soru([string]$ad, [int]$tur) { [byte[]](@(7, 9, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0) + @($ad -split '\.' | ForEach-Object { $_.Length; [Text.Encoding]::ASCII.GetBytes($_) }) + @(0, 0, $tur, 0, 1)) }
$c = $k.DnsCevabi((Soru 'gateway.Discord.com' 1))
Bekle 'dns: bizim ad kopruye gider' '127.0.0.1' ($c[-4..-1] -join '.')
Bekle 'dns: soru numarasi ayni'     '7 9'       ($c[0..1] -join ' ')
Bekle 'dns: IPv6 sorusu bos'        '0 0'       ((@($k.DnsCevabi((Soru 'discord.com' 28)))[7], (@($k.DnsCevabi((Soru 'discord.com' 28)))[3] -band 15)) -join ' ')
Bekle 'dns: yabanci ad reddedilir'  5           ($k.DnsCevabi((Soru 'google.com' 1))[3] -band 15)
Bekle 'dns: benzer ad bizim degil'  $false      ($k.Bizim('sahtediscord.com'))
Bekle 'dns: baska sinif'            $null       ($k.DnsCevabi([byte[]](@(Soru 'discord.com' 1)[0..27] + 3)))
Bekle 'dns: bozuk paket'            $null       ($k.DnsCevabi([byte[]](1, 2, 3)))

# Gerçek adres yerine sahte denetleyici: hangi yöntem tutuyor, tutan hatırlanıyor mu?
$denetci = New-Object SahteDenetci '127.0.0.77'
$ic = [Reflection.BindingFlags]'NonPublic,Instance'
$kayitTuru = [BarkidpiKopru].GetNestedType('Kayit', 'NonPublic'); $kayit = [Activator]::CreateInstance($kayitTuru)
$kayitTuru.GetField('Adresler').SetValue($kayit, [Net.IPAddress[]]@([Net.IPAddress]'127.0.0.77')); $kayitTuru.GetField('Bitis').SetValue($kayit, [datetime]::MaxValue)
$sozluk = [BarkidpiKopru].GetField('adresler', $ic).GetValue($k)
$null = $sozluk.GetType().GetMethod('TryAdd').Invoke($sozluk, @('discord.com', $kayit))
$k.Basla(0)
function Gecir([string]$ad) {
  $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $k.Kapi(0)); $c.ReceiveTimeout = 20000; $a = $c.GetStream()
  $m = Merhaba $ad; $a.Write($m, 0, $m.Length); $b = New-Object byte[] 64
  try { $n = $a.Read($b, 0, 64) } catch { $n = 0 }; $c.Close()
  [Text.Encoding]::ASCII.GetString($b, 0, $n).Trim([char]22)
}
$denetci.Kural = 'ad';       Bekle 'kopru: ada bakan denetci asildi' 'tamam' (Gecir 'discord.com'); Bekle 'kopru: ilk yontem yetti' 'kayit 0' "$($k.Yontem) $($denetci.Kesilen)"
$denetci.Kural = 'bolunmus'; Bekle 'kopru: ilk yontem kesilince ikincisi' 'tamam' (Gecir 'discord.com'); Bekle 'kopru: tutan hatirlandi' 'ters 1' "$($k.Yontem) $($denetci.Kesilen)"
$null = Gecir 'discord.com'; Bekle 'kopru: sonraki baglanti bosa denemedi' 1 $denetci.Kesilen
Bekle 'kopru: yabanci siteye aracilik yok' '' (Gecir 'example.com')
$denetci.Kural = 'hep';      Bekle 'kopru: hicbiri tutmazsa kapanir' '' (Gecir 'discord.com'); Bekle 'kopru: dort yontem de denendi' 5 $denetci.Kesilen
$k.Dur(); $denetci.Dur()

# ---------------------------------------------------------------- yedekleme ve geri yükleme (sahte kartlarla)

$Klasor = Join-Path $env:TEMP ('barkidpi-test-' + [guid]::NewGuid())
$YedekDosya = Join-Path $Klasor 'yedek.json'
$BekleyenDosya = Join-Path $Klasor 'bekleyen.json'
$temiz4 = $DNS4 -join ','; $temiz6 = $DNS6 -join ','

$sahte = [ordered]@{}; $bozukKart = $null; $bozukAdres = $DNS4[0]; $internet = $true
function Kart($g, $v4, $v6) { $sahte[$g] = [pscustomobject]@{ InterfaceGuid = $g; Name = "Kart $g"; ifIndex = $g; Status = 'Up'; ipv4 = $v4; ipv6 = $v6 } }
function Sifirla { $script:sahte = [ordered]@{}; $script:bozukKart = $null; $script:bozukAdres = $DNS4[0]; $script:internet = $true; Remove-Item $Klasor -Recurse -Force -ErrorAction SilentlyContinue }
function Yedek($dosya, $g) { if (Test-Path $dosya) { (Get-Content $dosya -Raw | ConvertFrom-Json).$g } }

function Get-BagliKartlar { @($sahte.Values | Where-Object Status -eq 'Up') }
function Get-TumKartlar { @($sahte.Values) }
function Test-Ipv6($kart) { $true }
function Get-ElleDns($kart, $aile) { $kart.$aile }
# netsh taklidi: "set" listeyi tek adrese indirir (ya da otomatik yapar), "add" sona ekler.
# Bozuk kart, $bozukAdres yazılırken hata verir: ilk adres = hiç yazılamadı, ikinci adres = yarım yazıldı.
function Invoke-Netsh {
  $aile = $args[1]; $fiil = $args[2]; $p = @{}
  foreach ($a in $args[4..($args.Count - 1)]) { $ad, $deger = $a -split '=', 2; $p[$ad] = $deger }
  $kart = $sahte[$p.name]
  if (-not $kart) { throw 'kart yok' }
  if ($kart.InterfaceGuid -eq $bozukKart -and $p.address -eq $bozukAdres) { throw 'sahte hata' }
  if ($fiil -eq 'set') { $kart.$aile = if ($p.source -eq 'dhcp') { '' } else { $p.address } }
  else { $kart.$aile = "$($kart.$aile),$($p.address)" }
}
function Test-Baglanti { $internet }
function Clear-DnsClientCache {}
function Write-Host {}

Sifirla; Kart 'A' '' ''
Bekle 'kur: kod'                       0        (Install-Barkidpi)
Bekle 'kur: IPv4 temiz DNS'            $temiz4  $sahte.A.ipv4
Bekle 'kur: IPv6 temiz DNS'            $temiz6  $sahte.A.ipv6
Bekle 'kur: yedekte otomatik'          ''       (Yedek $YedekDosya 'A').ipv4
Bekle 'kur tekrar: kod'                0        (Install-Barkidpi)
Bekle 'kur tekrar: yedek bozulmadi'    ''       (Yedek $YedekDosya 'A').ipv4
Bekle 'kaldir: kod'                    0        (Uninstall-Barkidpi)
Bekle 'kaldir: IPv4 otomatik'          ''       $sahte.A.ipv4
Bekle 'kaldir: yedek silindi'          $false   (Test-Path $YedekDosya)

Sifirla; Kart 'A' '1.1.1.1,1.0.0.1' ''
$null = Install-Barkidpi; $null = Uninstall-Barkidpi
Bekle 'elle DNS geri geldi'            '1.1.1.1,1.0.0.1' $sahte.A.ipv4

Sifirla; Kart 'A' '1.1.1.1' ''
Set-Content $Klasor 'klasor yerine dosya'   # yedek klasörü açılamaz
Bekle 'yedek yazilamadi: kod'          1         (Install-Barkidpi)
Bekle 'yedek yazilamadi: DNS ayni'     '1.1.1.1' $sahte.A.ipv4

Sifirla; Kart 'A' '1.1.1.1' ''; $internet = $false
Bekle 'internet yok: kod'              1         (Install-Barkidpi)
Bekle 'internet yok: DNS geri'         '1.1.1.1' $sahte.A.ipv4
Bekle 'internet yok: yedek kalmadi'    $false    (Test-Path $YedekDosya)

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
Kart 'B' '2.2.2.2' ''; $bozukKart = 'B'
Bekle 'ikinci kart bozuk: kod'         1         (Install-Barkidpi)
Bekle 'ikinci kart bozuk: A temiz kaldi' $temiz4 $sahte.A.ipv4
Bekle 'ikinci kart bozuk: A yedegi duruyor' '1.1.1.1' (Yedek $YedekDosya 'A').ipv4
Bekle 'ikinci kart bozuk: B ayni'      '2.2.2.2' $sahte.B.ipv4
Bekle 'ikinci kart bozuk: B yedekte yok' $null   (Yedek $YedekDosya 'B')

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
$cikan = $sahte.A; $sahte.Remove('A')   # USB ağ kartı çıkarıldı
Bekle 'kart cikti, kaldir: kod'        0         (Uninstall-Barkidpi)
Bekle 'kart cikti: ayari saklandi'     '1.1.1.1' (Yedek $BekleyenDosya 'A').ipv4
$sahte['A'] = $cikan                       # geri takıldı, üstünde hâlâ temiz DNS var
Bekle 'kart dondu, kur: kod'           0         (Install-Barkidpi)
Bekle 'kart dondu: yedek asil ayar'    '1.1.1.1' (Yedek $YedekDosya 'A').ipv4
$null = Uninstall-Barkidpi
Bekle 'kart dondu, kaldir: asil ayar'  '1.1.1.1' $sahte.A.ipv4
Bekle 'kart dondu: bekleyen silindi'   $false    (Test-Path $BekleyenDosya)

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
Kart 'B' '2.2.2.2,3.3.3.3' ''; $bozukKart = 'B'; $bozukAdres = $DNS4[1]   # ikinci adres yazılırken ölür
Bekle 'yarim yazildi: kod'             1                 (Install-Barkidpi)
Bekle 'yarim yazildi: B eski ayarinda' '2.2.2.2,3.3.3.3' $sahte.B.ipv4
Bekle 'yarim yazildi: A temiz kaldi'   $temiz4           $sahte.A.ipv4

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
$cikan = $sahte.A; $sahte.Remove('A'); $null = Uninstall-Barkidpi; $sahte['A'] = $cikan
$bozukKart = 'A'; $bozukAdres = '1.1.1.1'    # geri takıldı ama eski ayarı yazılamıyor
Bekle 'bekleyen donemedi: kod'         1         (Uninstall-Barkidpi)
Bekle 'bekleyen donemedi: kayit duruyor' '1.1.1.1' (Yedek $YedekDosya 'A').ipv4
$bozukKart = $null
Bekle 'bekleyen sonra dondu: kod'      0         (Uninstall-Barkidpi)
Bekle 'bekleyen sonra dondu: asil ayar' '1.1.1.1' $sahte.A.ipv4
Bekle 'bekleyen sonra dondu: yedek yok' $false   ((Test-Path $YedekDosya) -or (Test-Path $BekleyenDosya))

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
Set-Content $YedekDosya '{ "A": { "ad": "Kart A" } }'   # elle bozulmuş: ipv4/ipv6 yok
Bekle 'bozuk yedek, kaldir: kod'       1         (Uninstall-Barkidpi)
Bekle 'bozuk yedek: DNS otomatige cevrilmedi' $temiz4 $sahte.A.ipv4
Bekle 'bozuk yedek, kur: kod'          1         (Install-Barkidpi)

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
Set-Content $YedekDosya '{ "A": { "ad": "Kart A", "ipv4": null, "ipv6": "" } }'   # alan var ama boş değer
Bekle 'null alanli yedek, kaldir: kod' 1         (Uninstall-Barkidpi)
Bekle 'null alanli yedek: DNS ayni'    $temiz4   $sahte.A.ipv4

Sifirla; Kart 'A' '1.1.1.1' ''
$null = Install-Barkidpi
Move-Item $YedekDosya "$YedekDosya.eski"   # yerine koyma yarıda kaldı: asıl dosya .eski adında
Bekle 'yarim kalan yazma, kaldir: kod' 0         (Uninstall-Barkidpi)
Bekle 'yarim kalan yazma: asil ayar'   '1.1.1.1' $sahte.A.ipv4
Bekle 'yarim kalan yazma: .eski kalmadi' $false  (Test-Path "$YedekDosya.eski")

# ---------------------------------------------------------------- köprüyü kurma ve kaldırma (kayıt defteri ve ad kuralı sahte)

Sifirla
$KopruDosya = Join-Path $Klasor 'kopru.json'; $KopruBetik = Join-Path $Klasor 'Barkidpi.ps1'
$KopruBaslangic = 'HKCU:\Software\BarkidpiTest'; $null = New-Item $KopruBaslangic -Force
function Protect-Klasor { }   # yönetici ister; gerçek kurulumda denenir
$tablo = @{}; $kurallar = @(); $kuralBozuk = $false; $silmeBozuk = $false
function Get-AdKurali { @($tablo.Keys) }
function Add-AdKurali($alanlar) { if ($kuralBozuk) { throw 'kural yazılamadı' }; $tablo[[string][guid]::NewGuid()] = @($alanlar); $script:kurallar = @($tablo.Values | ForEach-Object { $_ }) }
function Remove-AdKurali($adlar) { if ($silmeBozuk) { throw 'kural silinemedi' }; foreach ($a in $adlar) { $tablo.Remove($a) }; $script:kurallar = @($tablo.Values | ForEach-Object { $_ }) }

$PSCommandPathAsil = Join-Path $PSScriptRoot 'Barkidpi.ps1'
Bekle 'kopru kur: kod'                 0         (Install-Kopru 'discord.com')
Bekle 'kopru kur: discord ailesi'      $true     (($kurallar -contains 'discord.gg') -and ($kurallar -contains 'discord.media'))
Bekle 'kopru kur: baslangicta acilir'  $true     (Test-Baslangic)
Set-Baslangic $false
Bekle 'baslangic kapatildi'            $false    (Test-Baslangic)
Set-Baslangic $false
$null = Install-Kopru 'discord.com'
Bekle 'baslangic: yeniden kurunca kapali kalir' $false (Test-Baslangic)
Set-Baslangic $true
Bekle 'baslangic: komut dogru betik'   $true     (Get-ItemProperty $KopruBaslangic).Barkidpi.EndsWith("-File `"$KopruBetik`" Baslat")
$PencereBaslangic = 'HKCU:\Software\BarkidpiTest\Pencere'   # anahtar yokken de acilabilmeli
Bekle 'pencere baslangici: kapali gelir' $false  (Test-Baslangic $PencereBaslangic)
Set-Baslangic $true $PencereBaslangic 'C:\bir yer\Barkidpi.ps1'
Bekle 'pencere baslangici: komut'     $true     (Get-ItemProperty $PencereBaslangic).Barkidpi.EndsWith('-File "C:\bir yer\Barkidpi.ps1" Baslat')
Set-Baslangic $false
Bekle 'pencere baslangici: kopruden ayri' $true  (Test-Baslangic $PencereBaslangic)
Set-Baslangic $true; Set-Baslangic $false $PencereBaslangic
Bekle 'pencere baslangici: kapanir'   'False True' "$(Test-Baslangic $PencereBaslangic) $(Test-Baslangic)"
Bekle 'kopru kur: betik kopyasi ayni'  (Get-FileHash $PSCommandPathAsil).Hash (Get-FileHash $KopruBetik).Hash
Bekle 'kopru: ikinci site eklenir'     0         (Install-Kopru 'https://roblox.com/x')
Bekle 'kopru: eskiler durur'           $true     (($kurallar -contains 'roblox.com') -and ($kurallar -contains 'discord.com'))
Bekle 'kopru: tek kural kalir'         1         $tablo.Count
$kuralBozuk = $true
Bekle 'guncelleme basarisiz: kod'      1         (Install-Kopru 'ornek.com')
Bekle 'guncelleme basarisiz: eski kopru duruyor' $true ((Test-Path $KopruDosya) -and $tablo.Count -eq 1 -and ($kurallar -contains 'roblox.com') -and -not ((Get-KopruAlanlari) -contains 'ornek.com'))
$kuralBozuk = $false
Bekle 'kopru: alt alan adi bizim'      $true     (Test-KopruSitesi 'www.roblox.com' (Get-KopruAlanlari))
Bekle 'kopru: gecersiz site'           1         (Install-Kopru '"; calc')
$silmeBozuk = $true
Bekle 'kopru kaldir: kural silinemedi' 1         (Uninstall-Kopru)
Bekle 'kural kaldiysa kopru durur'     $true     ((Test-Path $KopruDosya) -and (Test-Baslangic))
$silmeBozuk = $false
Bekle 'kopru kaldir: kod'              0         (Uninstall-Kopru)
Bekle 'kopru kaldir: iz yok'           $false    ((Test-Path $KopruDosya) -or (Test-Path $KopruBetik) -or (Test-Baslangic) -or $kurallar.Count)
if (-not (Test-KopruCalisiyor)) {
  $dolu = New-Object Net.Sockets.TcpListener([Net.IPAddress]$KopruAdres, 443); $dolu.ExclusiveAddressUse = $true; $dolu.Start()
  Bekle 'baska program 443te: kopru sanilmaz' $false (Test-KopruCalisiyor)
  Bekle 'kapi dolu: kod'               1         (Install-Kopru 'discord.com')
  Bekle 'kapi dolu: ad kurali yok'     0         $kurallar.Count
  $dolu.Stop()
}
$kuralBozuk = $true
Bekle 'kopru kurulamadi: kod'          1         (Install-Kopru 'discord.com')
Bekle 'kopru kurulamadi: iz yok'       $false    ((Test-Path $KopruDosya) -or (Test-Baslangic))
Remove-Item $KopruBaslangic -Recurse

Sifirla
if ($hata) { "$hata test kaldi"; exit 1 }
'Hepsi gecti'
