# Hüküm mantığının testi. Ağa çıkmaz, hiçbir ayarı değiştirmez.
# Çalıştır: powershell -ExecutionPolicy Bypass -File test.ps1
. (Join-Path $PSScriptRoot 'Barkidpi.ps1')

$hata = 0
function Bekle($ad, $beklenen, $gelen) {
  if ($beklenen -ne $gelen) { $script:hata++; Write-Host "KALDI  $ad  beklenen=$beklenen gelen=$gelen" -ForegroundColor Red }
  else { Write-Host "gecti  $ad" }
}
function Olgu($sunucular, $cevaplar, $refIp, $refTls) {
  [pscustomobject]@{ sunucular = @($sunucular); refIp = $refIp; refTls = $refTls
    cevaplar = @($cevaplar | ForEach-Object { [pscustomobject]@{ sunucu = $_[0]; ip = $_[1]; tls = $_[2] } }) }
}
$engel = '195.175.254.2'; $gercek = '162.159.136.232'

Bekle 'olgu yok'                      'bilinmiyor' (Get-Hukum $null)
Bekle 'modem DNS sahte adres'         'dns'        (Get-Hukum (Olgu '192.168.1.1' @(, @('192.168.1.1', $engel, $false)) $gercek $true))
Bekle 'biri temiz biri sahte'         'dns'        (Get-Hukum (Olgu '8.8.8.8', 'fe80::1' @(@('8.8.8.8', $gercek, $true), @('fe80::1', $engel, $false)) $gercek $true))
Bekle 'temiz DNS, site aciliyor'      'acik'       (Get-Hukum (Olgu '8.8.8.8', '9.9.9.9' @(@('8.8.8.8', $gercek, $true), @('9.9.9.9', $gercek, $true)) $gercek $true))
Bekle 'bir sunucu sustu, digeri temiz' 'acik'      (Get-Hukum (Olgu '8.8.8.8', '9.9.9.9' @(@('8.8.8.8', $gercek, $true), @('9.9.9.9', $null, $false)) $gercek $true))
Bekle 'temiz DNS ayarli, cevap sahte' 'mudahale'   (Get-Hukum (Olgu '8.8.8.8' @(, @('8.8.8.8', $engel, $false)) $gercek $true))
Bekle 'DNS temiz, baglanti yok'       'baglanti'   (Get-Hukum (Olgu '8.8.8.8' @(, @('8.8.8.8', $gercek, $false)) $gercek $false))
Bekle 'hicbir cevap yok'              'bilinmiyor' (Get-Hukum (Olgu '192.168.1.1' @(, @('192.168.1.1', $null, $false)) $null $false))

Bekle 'genel: engel -> Kur'           'Kur'        (Get-GenelDurum 'acik', 'dns' $false).ana
Bekle 'genel: kuruluyken yeni engel'  'Kaldir'     (Get-GenelDurum 'dns' $true).ikincil
Bekle 'genel: kurulu ve acik'         'acik'       (Get-GenelDurum 'acik', 'acik' $true).kod
Bekle 'genel: kurulu degil, acik'     'gereksiz'   (Get-GenelDurum 'acik' $false).kod
Bekle 'genel: cozulemez, dugme yok'   $null        (Get-GenelDurum 'acik', 'baglanti' $false).ana
Bekle 'genel: internet yok'           'yok'        (Get-GenelDurum 'bilinmiyor', 'bilinmiyor' $false).kod
Bekle 'genel: site listesi bos'       'yok'        (Get-GenelDurum @() $false).kod

Bekle 'adres: link'                   'discord.com'  (ConvertTo-AlanAdi ' https://Discord.com/app?x=1 ')
Bekle 'adres: alt alan'               'www.roblox.com' (ConvertTo-AlanAdi 'www.roblox.com.')
Bekle 'adres: gecersiz'               $null          (ConvertTo-AlanAdi 'merhaba dunya')

if ($hata) { Write-Host "$hata test kaldi" -ForegroundColor Red; exit 1 }
Write-Host 'Hepsi gecti' -ForegroundColor Green
