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

Bekle 'adres: link'                    'discord.com'    (ConvertTo-AlanAdi ' https://Discord.com/app?x=1 ')
Bekle 'adres: alt alan'                'www.roblox.com' (ConvertTo-AlanAdi 'www.roblox.com.')
Bekle 'adres: gecersiz'                $null            (ConvertTo-AlanAdi 'merhaba dunya')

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

Sifirla
if ($hata) { "$hata test kaldi"; exit 1 }
'Hepsi gecti'
