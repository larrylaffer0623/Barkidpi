<#
  Barkidpi: Discord'u engelleyen operatör DNS'ini temiz DNS ile değiştirir.

  Bazı operatörlerin DNS'i Discord adreslerine sahte (engel) bir IP döndürür;
  Discord da açılırken o adrese bağlanıp dakikalarca bekler. Barkidpi bağlı ağ
  kartlarının DNS'ini Google + Quad9 yapar, eski ayarı yedekler, Kaldır deyince
  aynen geri yükler. Sürücü, servis, arka planda çalışan program yok;
  internetten hiçbir şey indirmez.

  Kullanım: Barkidpi.cmd'ye çift tıkla.
  Komutla:  Barkidpi.ps1 Kur | Kaldir | Durum  [-Sessiz]
#>
param(
  [ValidateSet('', 'Kur', 'Kaldir', 'Durum')][string]$Islem = '',
  [switch]$Sessiz   # sonda "Enter'a bas" diye beklemesin
)

$DNS4 = @('8.8.8.8', '9.9.9.9')                      # Google, Quad9
$DNS6 = @('2001:4860:4860::8888', '2620:fe::fe')
$Klasor = Join-Path $env:ProgramData 'Barkidpi'
$YedekDosya = Join-Path $Klasor 'yedek.json'

# DNS ayarı yönetici izni ister: gerekirse kendini yönetici olarak yeniden açar.
$yonetici = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $yonetici) {
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
  if ($Islem) { $argList += $Islem }
  if ($Sessiz) { $argList += '-Sessiz' }
  try { Start-Process powershell -Verb RunAs -ArgumentList $argList }
  catch { Write-Host 'Yönetici izni verilmedi, hiçbir şey değişmedi.' -ForegroundColor Red; Start-Sleep 3 }
  exit
}

function Get-BagliKartlar { @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up') }

function Test-Ipv6($kart) { [bool](Get-NetIPInterface -InterfaceIndex $kart.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue) }

# Karta elle yazılmış DNS listesi. Boş metin = otomatik (modemden gelen).
function Get-ElleDns($kart, $aile) {
  $kok = if ($aile -eq 'ipv4') { 'Tcpip' } else { 'Tcpip6' }
  $yol = "HKLM:\SYSTEM\CurrentControlSet\Services\$kok\Parameters\Interfaces\$($kart.InterfaceGuid)"
  [string](Get-ItemProperty $yol -ErrorAction SilentlyContinue).NameServer
}

function Invoke-Netsh {
  $cikti = netsh @args
  if ($LASTEXITCODE -ne 0) { throw "netsh hata verdi: $($cikti -join ' ')" }
}

# Liste boşsa karta otomatik DNS'i geri verir, doluysa sunucuları sırayla yazar.
function Set-KartDns($kart, $aile, [string[]]$liste) {
  $liste = @($liste | Where-Object { $_ })
  $i = $kart.ifIndex
  if (-not $liste) { Invoke-Netsh interface $aile set dnsservers name=$i source=dhcp; return }
  Invoke-Netsh interface $aile set dnsservers name=$i source=static address=$($liste[0]) register=primary validate=no
  for ($n = 1; $n -lt $liste.Count; $n++) {
    Invoke-Netsh interface $aile add dnsservers name=$i address=$($liste[$n]) index=$($n + 1) validate=no
  }
}

function Test-Baglanti {
  Clear-DnsClientCache
  try {
    $null = [System.Net.Dns]::GetHostAddresses('discord.com')
    $null = Invoke-WebRequest 'https://www.google.com' -UseBasicParsing -TimeoutSec 15
    $true
  } catch { $false }
}

# discord.com'u doğrudan o sunucuya sorar. Discord Cloudflare'de (162.159.x.x);
# başka bir adres gelirse sunucu sahte cevap veriyordur.
function Get-SunucuDurumu($sunucu) {
  try {
    $ips = @(Resolve-DnsName discord.com -Server $sunucu -Type A -DnsOnly -QuickTimeout -ErrorAction Stop |
      Where-Object Type -eq 'A' | ForEach-Object IPAddress)
    if (-not $ips) { return 'cevap yok' }
    if ($ips | Where-Object { $_ -notlike '162.159.*' }) { return "ENGEL ($($ips -join ', '))" }
    'temiz'
  } catch { 'cevap yok' }
}

function Show-Durum {
  $kurulu = Test-Path $YedekDosya
  Write-Host ''
  if ($kurulu) { Write-Host 'Barkidpi: KURULU' -ForegroundColor Green } else { Write-Host 'Barkidpi: kurulu değil' }
  foreach ($k in Get-BagliKartlar) {
    foreach ($s in Get-DnsClientServerAddress -InterfaceIndex $k.ifIndex) {
      $aile = if ($s.AddressFamily -eq 2) { 'IPv4' } else { 'IPv6' }
      foreach ($srv in ($s.ServerAddresses | Select-Object -Unique)) {
        $d = Get-SunucuDurumu $srv
        $renk = if ($d -eq 'temiz') { 'Green' } elseif ($d -like 'ENGEL*') { 'Red' } else { 'Yellow' }
        Write-Host ("  {0} {1} DNS {2}: {3}" -f $k.Name, $aile, $srv, $d) -ForegroundColor $renk
      }
    }
  }
}

function Install-Barkidpi {
  $kartlar = Get-BagliKartlar
  if (-not $kartlar) { Write-Host 'Bağlı ağ kartı bulunamadı.' -ForegroundColor Red; return }
  New-Item -ItemType Directory -Force $Klasor | Out-Null

  # İlk kurulumdaki ayar saklanır. Tekrar Kur demek yedeği bozmaz, yalnızca yeni kartları ekler.
  $yedek = [ordered]@{}
  if (Test-Path $YedekDosya) {
    (Get-Content $YedekDosya -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $yedek[$_.Name] = $_.Value }
  }
  foreach ($k in $kartlar) {
    $g = [string]$k.InterfaceGuid
    if (-not $yedek.Contains($g)) {
      $yedek[$g] = [pscustomobject]@{ ad = $k.Name; ipv4 = Get-ElleDns $k 'ipv4'; ipv6 = Get-ElleDns $k 'ipv6' }
    }
  }
  $yedek | ConvertTo-Json | Set-Content $YedekDosya -Encoding UTF8

  try {
    foreach ($k in $kartlar) {
      Set-KartDns $k 'ipv4' $DNS4
      if (Test-Ipv6 $k) { Set-KartDns $k 'ipv6' $DNS6 }
      Write-Host "  $($k.Name): temiz DNS ayarlandı"
    }
    if (-not (Test-Baglanti)) { throw 'internet testi geçmedi' }
    Write-Host "Tamam. Discord'u tamamen kapatıp yeniden aç." -ForegroundColor Green
  } catch {
    Write-Host "Sorun: $($_.Exception.Message). Eski ayar geri yükleniyor..." -ForegroundColor Red
    Uninstall-Barkidpi
  }
}

function Uninstall-Barkidpi {
  if (-not (Test-Path $YedekDosya)) { Write-Host 'Barkidpi kurulu değil, geri alınacak bir şey yok.'; return }
  $yedek = Get-Content $YedekDosya -Raw | ConvertFrom-Json
  $hata = $false
  foreach ($p in $yedek.PSObject.Properties) {
    $k = Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { [string]$_.InterfaceGuid -eq $p.Name }
    if (-not $k) { Write-Host "  $($p.Value.ad): kart artık yok, atlandı" -ForegroundColor Yellow; continue }
    try {
      Set-KartDns $k 'ipv4' ($p.Value.ipv4 -split '[,\s]+')
      if (Test-Ipv6 $k) { Set-KartDns $k 'ipv6' ($p.Value.ipv6 -split '[,\s]+') }
      Write-Host "  $($k.Name): eski DNS geri yüklendi"
    } catch { $hata = $true; Write-Host "  $($k.Name): $($_.Exception.Message)" -ForegroundColor Red }
  }
  Clear-DnsClientCache
  if ($hata) { Write-Host "Bazı kartlar geri alınamadı. Yedek silinmedi, Kaldır'ı tekrar dene." -ForegroundColor Red; return }
  Remove-Item $YedekDosya
  Write-Host 'Kaldırıldı: DNS eski haline döndü.' -ForegroundColor Green
}

switch ($Islem) {
  'Kur'    { Install-Barkidpi }
  'Kaldir' { Uninstall-Barkidpi }
  'Durum'  { Show-Durum }
  default {
    Show-Durum
    Write-Host ''
    Write-Host '  [1] Kur     Discord için temiz DNS'
    Write-Host '  [2] Kaldır  eski DNS ayarına dön'
    Write-Host '  [3] Durum'
    switch (Read-Host 'Seçim (çıkmak için Enter)') {
      '1' { Install-Barkidpi }
      '2' { Uninstall-Barkidpi }
      '3' { Show-Durum }
    }
  }
}
if (-not $Sessiz) { $null = Read-Host "`nKapatmak için Enter'a bas" }
