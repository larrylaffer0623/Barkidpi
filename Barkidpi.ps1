<#
  Barkidpi: DNS ile engellenen siteleri (Discord, Roblox ve diğerleri) tek tıkla açar.

  Bazı internet sağlayıcılarının DNS'i engelli sitelere sahte bir adres döndürür.
  Barkidpi bağlı ağ kartlarının DNS'ini Google + Quad9 yapar, eski ayarı yedekler,
  istenince aynen geri yükler. Sürücü, servis, arka planda çalışan program yok.

  Kullanım: Barkidpi.cmd'ye çift tıkla (pencere açılır).
  Komutla:  Barkidpi.ps1 Kur | Kaldir | Durum  [-Sessiz]
            Çıkış kodu: 0 başarılı, 1 başarısız (ayar değişmedi), 2 yönetici izni verilmedi,
            3 başarısız ve önceki ayara tam dönülemedi (Kaldir çalıştır).
#>
param(
  [ValidateSet('', 'Kur', 'Kaldir', 'Durum')][string]$Islem = '',
  [switch]$Sessiz   # sonda "Enter'a bas" diye beklemesin
)

$Surum = '2.3'
$Depo = 'https://github.com/larrylaffer0623/Barkidpi'
$DNS4 = @('8.8.8.8', '9.9.9.9')                      # Google, Quad9
$DNS6 = @('2001:4860:4860::8888', '2620:fe::fe')
$Klasor = Join-Path $env:ProgramData 'Barkidpi'
$YedekDosya = Join-Path $Klasor 'yedek.json'
$BekleyenDosya = Join-Path $Klasor 'bekleyen.json'   # takılı değilken kaldırılan kartların asıl ayarı
$SiteDosya = Join-Path $env:APPDATA 'Barkidpi\siteler.txt'
$VarsayilanSiteler = @('discord.com', 'roblox.com')

# ---------------------------------------------------------------- DNS motoru

function Test-Yonetici {
  ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-BagliKartlar { @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up') }

function Get-TumKartlar { @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue) }

function Test-Ipv6($kart) { [bool](Get-NetIPInterface -InterfaceIndex $kart.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue) }

# Karta elle yazılmış DNS listesi. Boş metin = otomatik (modemden gelen).
# Okunamazsa hata verir: "okunamadı" ile "otomatik" karışırsa yedek yanlış olur.
function Get-ElleDns($kart, $aile) {
  $kok = if ($aile -eq 'ipv4') { 'Tcpip' } else { 'Tcpip6' }
  $yol = "HKLM:\SYSTEM\CurrentControlSet\Services\$kok\Parameters\Interfaces\$($kart.InterfaceGuid)"
  if (-not (Test-Path $yol)) {
    if ($aile -eq 'ipv4') { throw "$($kart.Name) kartının DNS ayarı okunamadı" }
    return ''   # IPv6 bu kartta hiç kullanılmamış
  }
  [string](Get-ItemProperty $yol -ErrorAction Stop).NameServer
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

function Restore-KartDns($kart, $ayar) {
  Set-KartDns $kart 'ipv4' ($ayar.ipv4 -split '[,\s]+')
  # IPv6 sorgusu yanılabilir: yine de denenir. Hata yalnızca kartta IPv6 yoksa ve elle yazılmış
  # IPv6 DNS de kalmadıysa yok sayılır (yarım yazılmış ya da bizden kalan adres varsa kayıt saklanır).
  try { Set-KartDns $kart 'ipv6' ($ayar.ipv6 -split '[,\s]+') }
  catch { if ((Test-Ipv6 $kart) -or (Get-ElleDns $kart 'ipv6')) { throw } }
}

# Yeni DNS ile ad çözülüyor ve internete çıkılıyor mu? Windows'un kendi bağlantı testi adresi kullanılır.
function Test-Baglanti {
  Clear-DnsClientCache
  try {
    $y = Invoke-WebRequest 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 15
    [string]$y.Content -match 'Microsoft Connect Test'
  } catch { $false }
}

# Yedek tablosu: kart kimliği -> { ad, ipv4, ipv6 } (Barkidpi'den önceki elle DNS ayarı).
function Read-Tablo($dosya) {
  $t = [ordered]@{}
  # Yerine koyma yarıda kaldıysa asıl dosya .eski adında kalmış olabilir: geri alınır.
  # (Bilerek silerken .eski de silinir; yani tek başına duran .eski kesilmiş bir yazmadır.)
  if (-not (Test-Path $dosya) -and (Test-Path "$dosya.eski")) { Move-Item "$dosya.eski" $dosya -ErrorAction Stop }
  if (Test-Path $dosya) {
    (Get-Content $dosya -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop).PSObject.Properties | ForEach-Object {
      # Eksik alan "otomatik DNS" sanılmasın: bozuk kayıtla hiçbir şey yapılmaz.
      $alanlar = @($_.Value.PSObject.Properties | ForEach-Object { $_.Name })
      if ($alanlar -notcontains 'ipv4' -or $alanlar -notcontains 'ipv6' -or $_.Value.ipv4 -isnot [string] -or $_.Value.ipv6 -isnot [string]) {
        throw "$dosya bozuk: $($_.Name) kaydında ipv4/ipv6 yok ya da metin değil"
      }
      $t[$_.Name] = $_.Value
    }
  }
  $t
}

# Önce geçici dosyaya yazıp okur, sonra yerine koyar: yarıda kesilirse eski yedek bozulmaz. Boş tablo dosyayı siler.
function Write-Tablo($dosya, $tablo) {
  if (-not $tablo.Count) {
    foreach ($x in $dosya, "$dosya.eski") { if (Test-Path $x) { Remove-Item $x -Force -ErrorAction Stop } }
    return
  }
  New-Item -ItemType Directory -Force $Klasor -ErrorAction Stop | Out-Null
  $gecici = "$dosya.yeni"
  $tablo | ConvertTo-Json | Set-Content $gecici -Encoding UTF8 -ErrorAction Stop
  $null = Get-Content $gecici -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
  # Var olan yedeğin yerine tek adımda geçer (arada kesilirse eskisi durur); bir önceki hali .eski olarak kalır.
  if (Test-Path $dosya) { [IO.File]::Replace($gecici, $dosya, "$dosya.eski") } else { [IO.File]::Move($gecici, $dosya) }
}

# Dönüş: 0 tamam, 1 olmadı ve bu denemeden önceki ayar duruyor, 3 olmadı ve geri dönüş de tam değil.
function Install-Barkidpi {
  $kartlar = Get-BagliKartlar
  if (-not $kartlar) { Write-Host 'Bağlı ağ kartı bulunamadı.' -ForegroundColor Red; return 1 }

  # Önce yedek. Yazılamazsa DNS'e dokunulmaz.
  # İlk kurulumdaki ayar saklanır: tekrar Kur demek yedeği bozmaz, yalnızca yeni kartları ekler.
  $onceki = @{}; $yeniler = @()
  try {
    $yedek = Read-Tablo $YedekDosya
    $bekleyen = Read-Tablo $BekleyenDosya
    foreach ($k in $kartlar) {
      $g = [string]$k.InterfaceGuid
      $onceki[$g] = [pscustomobject]@{ ad = $k.Name; ipv4 = Get-ElleDns $k 'ipv4'; ipv6 = Get-ElleDns $k 'ipv6' }
      if (-not $yedek.Contains($g)) {
        # Kart takılı değilken kaldırıldıysa asıl ayarı bekleyenlerde durur (şu anki ayarı bizim DNS'imizdir).
        $yedek[$g] = if ($bekleyen.Contains($g)) { $bekleyen[$g] } else { $onceki[$g] }
        $yeniler += $g
      }
    }
    Write-Tablo $YedekDosya $yedek
  } catch {
    Write-Host "Yedek alınamadı, hiçbir şey değiştirilmedi: $($_.Exception.Message)" -ForegroundColor Red
    return 1
  }

  $degisen = @()
  try {
    foreach ($k in $kartlar) {
      $degisen += $k
      Set-KartDns $k 'ipv4' $DNS4
      if (Test-Ipv6 $k) { Set-KartDns $k 'ipv6' $DNS6 }
      Write-Host "  $($k.Name): temiz DNS ayarlandı"
    }
    if (-not (Test-Baglanti)) { throw 'temiz DNS ile internete çıkılamadı' }
  } catch {
    # Yalnızca bu denemenin değiştirdiği kartlar, bu denemeden önceki hallerine döner.
    Write-Host "Sorun: $($_.Exception.Message). Önceki ayara dönülüyor..." -ForegroundColor Red
    $tamam = $true
    foreach ($k in $degisen) {
      try { Restore-KartDns $k $onceki[[string]$k.InterfaceGuid] }
      catch { $tamam = $false; Write-Host "  $($k.Name): $($_.Exception.Message)" -ForegroundColor Red }
    }
    Clear-DnsClientCache
    if ($tamam) {
      try { foreach ($g in $yeniler) { $yedek.Remove($g) }; Write-Tablo $YedekDosya $yedek } catch { $tamam = $false }
    }
    if ($tamam) { return 1 }
    Write-Host "Önceki ayara tam dönülemedi. Yedek duruyor: Kaldır'ı çalıştır." -ForegroundColor Red
    return 3
  }

  try { foreach ($g in $yeniler) { $bekleyen.Remove($g) }; Write-Tablo $BekleyenDosya $bekleyen } catch {}
  Write-Host 'Tamam. Discord ya da tarayıcı açıksa tamamen kapatıp yeniden aç.' -ForegroundColor Green
  return 0
}

# Dönüş: 0 tamam, 1 bazı kartlar geri yüklenemedi (yedekleri duruyor).
function Uninstall-Barkidpi {
  try { $yedek = Read-Tablo $YedekDosya; $bekleyen = Read-Tablo $BekleyenDosya }
  catch { Write-Host "Yedek okunamadı: $($_.Exception.Message)" -ForegroundColor Red; return 1 }
  # Takılı değilken kaldırılan kart geri geldiyse o da şimdi geri yüklenir.
  foreach ($g in @($bekleyen.Keys)) { if (-not $yedek.Contains($g)) { $yedek[$g] = $bekleyen[$g] } }
  if (-not $yedek.Count) { Write-Host 'Barkidpi kurulu değil, geri alınacak bir şey yok.'; return 0 }

  $kartlar = Get-TumKartlar
  $kalan = [ordered]@{}; $bekle = [ordered]@{}
  foreach ($g in @($yedek.Keys)) {
    $ayar = $yedek[$g]
    $k = $kartlar | Where-Object { [string]$_.InterfaceGuid -eq $g } | Select-Object -First 1
    if (-not $k) {
      $bekle[$g] = $ayar
      Write-Host "  $($ayar.ad): kart takılı değil. Ayarı saklandı; takılıyken Kur ya da Kaldır deyince geri yüklenir." -ForegroundColor Yellow
      continue
    }
    try { Restore-KartDns $k $ayar; Write-Host "  $($k.Name): eski DNS geri yüklendi" }
    catch {
      # Kapalı karta yazılamayabilir: hata sayılmaz, ayarı saklanır.
      if ($k.Status -ne 'Up') { $bekle[$g] = $ayar; Write-Host "  $($k.Name): kart kapalı, ayarı saklandı" -ForegroundColor Yellow }
      else { $kalan[$g] = $ayar; Write-Host "  $($k.Name): $($_.Exception.Message)" -ForegroundColor Red }
    }
  }
  Clear-DnsClientCache
  # Sıra önemli: her kayıt her an en az bir dosyada durur (arada kesilse de kaybolmaz).
  try {
    $gecis = [ordered]@{}
    foreach ($g in $bekle.Keys) { $gecis[$g] = $bekle[$g] }
    foreach ($g in $kalan.Keys) { if ($bekleyen.Contains($g)) { $gecis[$g] = $kalan[$g] } }
    Write-Tablo $BekleyenDosya $gecis; Write-Tablo $YedekDosya $kalan; Write-Tablo $BekleyenDosya $bekle
  }
  catch { Write-Host "Yedek güncellenemedi: $($_.Exception.Message)" -ForegroundColor Red; return 1 }
  if ($kalan.Count) { Write-Host "Bazı kartlar geri yüklenemedi. Yedekleri duruyor, Kaldır'ı tekrar dene." -ForegroundColor Red; return 1 }
  Write-Host 'Kaldırıldı: DNS eski ayarına döndü.' -ForegroundColor Green
  return 0
}

# ---------------------------------------------------------------- site teşhisi

# Tek bir site için ham olguları toplar (ağ işi; pencerede arka planda çalışır):
#   - bilgisayarın kullandığı her DNS sunucusu siteye hangi adresi veriyor,
#   - o adreste siteye geçerli sertifikayla güvenli bağlantı kurulabiliyor mu,
#   - şifreli DNS'ten (dns.google) alınan referans adres çalışıyor mu.
$SiteKontrol = {
  param([string]$site)
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $tls = @{}
  function Test-Tls([string]$ip) {
    if (-not $ip) { return $false }
    if ($tls.ContainsKey($ip)) { return $tls[$ip] }
    $ok = $false
    # Geçici bir ağ hatası "engel" sayılmasın: tutmazsa bir kez daha dener.
    foreach ($deneme in 1, 2) {
      $c = New-Object Net.Sockets.TcpClient; $s = $null
      try {
        $a = $c.BeginConnect($ip, 443, $null, $null)
        if (-not $a.AsyncWaitHandle.WaitOne(3000)) { throw 'zaman aşımı' }
        $c.EndConnect($a); $c.ReceiveTimeout = 5000; $c.SendTimeout = 5000
        $s = New-Object Net.Security.SslStream($c.GetStream(), $false)
        $s.AuthenticateAsClient($site, $null, [Security.Authentication.SslProtocols]::Tls12, $false)
        $ok = $true
      } catch {} finally { if ($s) { $s.Dispose() }; $c.Close() }
      if ($ok) { break }
    }
    $tls[$ip] = $ok
    $ok
  }
  function Get-A([string]$sunucu) {
    try {
      @(Resolve-DnsName $site -Server $sunucu -Type A -DnsOnly -QuickTimeout -ErrorAction Stop |
        Where-Object { $_.Type -eq 'A' } | ForEach-Object { $_.IPAddress })
    } catch { @() }
  }
  # CDN'in tek bir arızalı adresi "engel" sayılmasın: ilk üç adresten biri tutarsa yeter.
  function Test-Adresler($ipler) {
    foreach ($ip in @($ipler | Select-Object -First 3)) { if (Test-Tls $ip) { return $true } }
    $false
  }
  $sunucular = @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up' |
    ForEach-Object { (Get-DnsClientServerAddress -InterfaceIndex $_.ifIndex).ServerAddresses } |
    Where-Object { $_ -and $_ -notlike 'fec0:*' } | Select-Object -Unique)
  $cevaplar = foreach ($x in $sunucular) {
    $ipler = @(Get-A $x)
    [pscustomobject]@{ sunucu = $x; ip = $ipler[0]; tls = (Test-Adresler $ipler) }
  }
  $ref = @()
  try {
    $ref = @((Invoke-RestMethod "https://dns.google/resolve?name=$site&type=A" -TimeoutSec 6).Answer |
      Where-Object { $_.type -eq 1 } | ForEach-Object { $_.data })
  } catch {}
  if (-not $ref) { $ref = @(Get-A '8.8.8.8') }
  [pscustomobject]@{ site = $site; sunucular = $sunucular; cevaplar = @($cevaplar); refIp = $ref[0]; refTls = (Test-Adresler $ref) }
}

# Olgulardan hüküm (saf fonksiyon, testi test.ps1'de):
#   acik       site açılıyor
#   dns        DNS sahte adres veriyor, temiz DNS çözer (Kur)
#   mudahale   temiz DNS ayarlı ama cevap yolda değiştiriliyor; Barkidpi çözemez
#   baglanti   DNS temiz, bağlantı kesiliyor (SNI/DPI) ya da site kapalı; Barkidpi çözemez
#   bilinmiyor internet yok ya da böyle bir site yok
function Get-Hukum($o) {
  if (-not $o) { return 'bilinmiyor' }
  $cevapli = @($o.cevaplar | Where-Object { $_.ip })
  if ($cevapli.Count -and -not ($cevapli | Where-Object { -not $_.tls })) { return 'acik' }
  if ($o.refTls) {
    $yabanci = @($o.sunucular | Where-Object { $_ -notin ($DNS4 + $DNS6) })
    if (@($o.sunucular).Count -and -not $yabanci) { return 'mudahale' }
    return 'dns'
  }
  if ($o.refIp -or $cevapli.Count) { return 'baglanti' }
  'bilinmiyor'
}

$HukumMetni = @{
  acik = 'açılıyor'; dns = 'DNS engeli'; mudahale = "DNS'e müdahale"
  baglanti = 'bağlantı engeli'; bilinmiyor = 'kontrol edilemedi'
}

# Site hükümlerinden pencerenin genel durumu (saf fonksiyon).
# ana / ikincil: düğmenin yapacağı işlem ('Kur' ya da 'Kaldir'), yoksa $null.
function Get-GenelDurum([string[]]$kodlar, [bool]$kurulu) {
  $geri = if ($kurulu) { 'Kaldir' } else { $null }
  if ($kodlar -contains 'dns') {
    return @{ kod = 'engel'; baslik = 'ENGEL VAR'; ana = 'Kur'; ikincil = $geri
      aciklama = "İnternet sağlayıcının DNS'i kırmızı sitelere sahte adres veriyor. Tek tıkla temiz DNS'e geç." }
  }
  if ($kodlar -contains 'mudahale') {
    return @{ kod = 'cozulemez'; baslik = 'ÇÖZÜLEMİYOR'; ana = $null; ikincil = $geri
      aciklama = 'Temiz DNS ayarlı ama sağlayıcın DNS sorgularını yolda değiştiriyor. Barkidpi bu hatta işe yaramaz.' }
  }
  if ($kodlar -contains 'baglanti') {
    return @{ kod = 'cozulemez'; baslik = 'ÇÖZÜLEMİYOR'; ana = $null; ikincil = $geri
      aciklama = 'DNS temiz ama sarı sitelerle bağlantı kurulamıyor (SNI/DPI engeli ya da site kapalı). Barkidpi yalnızca DNS engelini aşar.' }
  }
  if ($kodlar -notcontains 'acik') {
    return @{ kod = 'yok'; baslik = 'BAĞLANTI YOK'; ana = $null; ikincil = $geri
      aciklama = 'Siteler kontrol edilemedi. İnternet bağlantına bak, sonra Yenile de.' }
  }
  if ($kurulu) {
    return @{ kod = 'acik'; baslik = 'AÇIK'; ana = $null; ikincil = 'Kaldir'
      aciklama = 'Temiz DNS kullanılıyor, siteler açılıyor.' }
  }
  @{ kod = 'gereksiz'; baslik = 'ENGEL YOK'; ana = $null; ikincil = 'Kur'
    aciklama = 'Bu hatta siteler zaten açılıyor. Bir şey yapmana gerek yok.' }
}

function ConvertTo-AlanAdi([string]$metin) {
  $a = ($metin.Trim().ToLowerInvariant() -replace '^[a-z]+://', '' -replace '[/?#:].*$', '').TrimEnd('.')
  if ($a -match '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$') { $a }
}

function Get-Siteler {
  $s = @()
  if (Test-Path $SiteDosya) { $s = @(Get-Content $SiteDosya | ForEach-Object { ConvertTo-AlanAdi $_ } | Where-Object { $_ } | Select-Object -Unique) }
  if ($s) { $s } else { $VarsayilanSiteler }
}

function Save-Siteler([string[]]$siteler) {
  New-Item -ItemType Directory -Force (Split-Path $SiteDosya) | Out-Null
  Set-Content $SiteDosya $siteler -Encoding UTF8
}

function Show-Durum {
  Write-Host ''
  if (Test-Path $YedekDosya) { Write-Host 'Barkidpi: KURULU' -ForegroundColor Green } else { Write-Host 'Barkidpi: kurulu değil' }
  $renk = @{ acik = 'Green'; dns = 'Red'; mudahale = 'Yellow'; baglanti = 'Yellow'; bilinmiyor = 'DarkGray' }
  $kodlar = foreach ($site in Get-Siteler) {
    $kod = Get-Hukum (& $SiteKontrol $site)
    Write-Host ('  {0,-28} {1}' -f $site, $HukumMetni[$kod]) -ForegroundColor $renk[$kod]
    $kod
  }
  Write-Host ''
  Write-Host (Get-GenelDurum $kodlar (Test-Path $YedekDosya)).aciklama
}

# ---------------------------------------------------------------- pencere

$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Barkidpi" Width="440" Height="640" WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="CanMinimize" Background="#101110" Foreground="#EDEBE3"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="44" ResizeBorderThickness="0" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <Style x:Key="Odak">
      <Setter Property="Control.Template">
        <Setter.Value>
          <ControlTemplate>
            <Rectangle Margin="-3" Stroke="#EDEBE3" StrokeThickness="1" StrokeDashArray="2 2" RadiusX="6" RadiusY="6"/>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Ana" TargetType="Button">
      <Setter Property="Background" Value="#EDEBE3"/>
      <Setter Property="Foreground" Value="#101110"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Height" Value="48"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Odak}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="4">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.88"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.72"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Cizgi" TargetType="Button" BasedOn="{StaticResource Ana}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#EDEBE3"/>
      <Setter Property="BorderBrush" Value="#3A3D37"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Padding" Value="18,0"/>
    </Style>
    <Style x:Key="Yazi" TargetType="Button">
      <Setter Property="Foreground" Value="#A3A59B"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Odak}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="Transparent" Padding="0,6">
              <TextBlock Text="{TemplateBinding Content}" TextDecorations="Underline"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#EDEBE3"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="Simge" TargetType="Button">
      <Setter Property="Foreground" Value="#8C8E85"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Width" Value="46"/>
      <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Odak}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}">
              <Path Data="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Stroke="{TemplateBinding Foreground}"
                    StrokeThickness="1.2" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="Background" Value="#1E201D"/>
          <Setter Property="Foreground" Value="#EDEBE3"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="Kutu" TargetType="TextBox">
      <Setter Property="Background" Value="#171916"/>
      <Setter Property="Foreground" Value="#EDEBE3"/>
      <Setter Property="CaretBrush" Value="#EDEBE3"/>
      <Setter Property="SelectionBrush" Value="#6B6E66"/>
      <Setter Property="BorderBrush" Value="#2E302B"/>
      <Setter Property="FontFamily" Value="Cascadia Mono, Consolas"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="4">
              <ScrollViewer x:Name="PART_ContentHost" Margin="10,0" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#EDEBE3"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="MinWidth" Value="6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb>
                <Thumb>
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb"><Border Background="#3A3D37" CornerRadius="3"/></ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Etiket" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Cascadia Mono, Consolas"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="Foreground" Value="#8C8E85"/>
    </Style>
  </Window.Resources>

  <Border BorderBrush="#2A2C28" BorderThickness="1">
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="44"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="1"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="1"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <TextBlock Grid.Row="0" Text="BARKIDPI" Style="{StaticResource Etiket}" FontSize="12" Margin="28,0,0,0" VerticalAlignment="Center"/>
      <StackPanel Grid.Row="0" Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="btnKucult" Style="{StaticResource Simge}" Tag="M0,0 H10" ToolTip="Küçült" AutomationProperties.Name="Küçült"/>
        <Button x:Name="btnKapat" Style="{StaticResource Simge}" Tag="M0,0 L10,10 M10,0 L0,10" ToolTip="Kapat" AutomationProperties.Name="Kapat"/>
      </StackPanel>

      <StackPanel Grid.Row="1" Margin="28,14,28,22">
        <TextBlock Text="DURUM" Style="{StaticResource Etiket}"/>
        <StackPanel Orientation="Horizontal" Margin="0,4,0,0">
          <Rectangle x:Name="kare" Width="14" Height="14" Fill="#8C8E85" VerticalAlignment="Center" Margin="0,4,14,0"/>
          <TextBlock x:Name="txtDurum" Text="KONTROL EDİLİYOR" FontFamily="Bahnschrift, Segoe UI" FontWeight="SemiBold" FontSize="40"/>
        </StackPanel>
        <TextBlock x:Name="txtAciklama" Text="Siteler deneniyor…" TextWrapping="Wrap" Foreground="#B9B8B0" LineHeight="21" Margin="0,8,0,0" MinHeight="42"/>
        <Button x:Name="btnAna" Content="Engeli kaldır" Style="{StaticResource Ana}" Margin="0,16,0,0" Visibility="Collapsed"/>
        <StackPanel Orientation="Horizontal" Margin="0,8,0,0" MinHeight="30">
          <Button x:Name="btnIkincil" Style="{StaticResource Yazi}" Margin="0,0,22,0" Visibility="Collapsed"/>
          <Button x:Name="btnDiscord" Content="Discord'u yeniden başlat" Style="{StaticResource Yazi}" Visibility="Collapsed"/>
        </StackPanel>
      </StackPanel>

      <Border Grid.Row="2" Background="#262824"/>

      <Grid Grid.Row="3" Margin="28,18,28,6">
        <TextBlock Text="SİTELER" Style="{StaticResource Etiket}" VerticalAlignment="Center"/>
        <Button x:Name="btnYenile" Content="Yenile" Style="{StaticResource Yazi}" HorizontalAlignment="Right"/>
      </Grid>

      <ScrollViewer Grid.Row="4" VerticalScrollBarVisibility="Auto" Margin="28,0,14,0" Focusable="False">
        <StackPanel x:Name="pnlSiteler" Margin="0,0,14,0"/>
      </ScrollViewer>

      <StackPanel Grid.Row="5" Margin="28,12,28,20">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBox x:Name="txtSite" Style="{StaticResource Kutu}" AutomationProperties.Name="Denenecek site adresi"/>
          <TextBlock x:Name="txtSiteIpucu" Text="başka site dene: ornek.com" IsHitTestVisible="False" FontFamily="Cascadia Mono, Consolas"
                     FontSize="13" Foreground="#6E7068" Margin="12,0,0,0" VerticalAlignment="Center"/>
          <Button x:Name="btnEkle" Grid.Column="1" Content="Dene" Style="{StaticResource Cizgi}" Margin="8,0,0,0"/>
        </Grid>
        <TextBlock x:Name="txtSiteHata" Foreground="#F2B84B" FontSize="12" Margin="0,6,0,0" Visibility="Collapsed"/>
      </StackPanel>

      <Border Grid.Row="6" Background="#262824"/>

      <Grid Grid.Row="7" Margin="28,10,28,12">
        <TextBlock x:Name="txtDns" Style="{StaticResource Etiket}" VerticalAlignment="Center"/>
        <Button x:Name="btnDepo" Style="{StaticResource Yazi}" FontSize="12" HorizontalAlignment="Right"/>
      </Grid>
    </Grid>
  </Border>
</Window>
'@

function Show-Pencere {
  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
  $w = [Windows.Markup.XamlReader]::Parse($Xaml)
  $ad = @{}
  foreach ($n in 'btnKucult', 'btnKapat', 'kare', 'txtDurum', 'txtAciklama', 'btnAna', 'btnIkincil', 'btnDiscord', 'btnYenile',
    'pnlSiteler', 'txtSite', 'txtSiteIpucu', 'btnEkle', 'txtSiteHata', 'txtDns', 'btnDepo') { $ad[$n] = $w.FindName($n) }

  $firca = { param($hex) [Windows.Media.BrushConverter]::new().ConvertFromString($hex) }
  $renk = @{ acik = '#8FE388'; dns = '#FF6B5A'; mudahale = '#F2B84B'; baglanti = '#F2B84B'; bilinmiyor = '#8C8E85'
    engel = '#FF6B5A'; cozulemez = '#F2B84B'; yok = '#8C8E85'; gereksiz = '#8FE388' }
  $dugmeYazisi = @{ Kur = 'Engeli kaldır'; Kaldir = 'Eski DNS ayarına dön' }

  # Pencerenin değişen durumu. İşleyiciler bu tabloyu değiştirir (kapsam sorunu olmasın).
  $G = @{
    siteler = [Collections.ArrayList]@(Get-Siteler); satir = @{}; hukum = @{}; sunucular = @()
    isler = [Collections.ArrayList]@(); sira = @{}; surec = $null; islem = $null; durum = $null; mesaj = $null; yeniKuruldu = $false
  }
  $havuz = [runspacefactory]::CreateRunspacePool(1, 6); $havuz.Open()
  $nabiz = New-Object Windows.Media.Animation.DoubleAnimation(1, 0.25, [TimeSpan]::FromMilliseconds(650))
  $nabiz.AutoReverse = $true; $nabiz.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
  $ad.btnDepo.Content = "v$Surum · GitHub"

  $basligiYaz = {
    param($baslik, $aciklama, $hex, [bool]$bekliyor)
    $ad.txtDurum.Text = $baslik; $ad.txtAciklama.Text = $aciklama; $ad.kare.Fill = & $firca $hex
    $ad.kare.BeginAnimation([Windows.UIElement]::OpacityProperty, $(if ($bekliyor) { $nabiz } else { $null }))
    if ($bekliyor) { $ad.btnAna.IsEnabled = $false; $ad.btnIkincil.IsEnabled = $false; $ad.btnYenile.IsEnabled = $false }
  }

  $basligiGuncelle = {
    $kurulu = Test-Path $YedekDosya
    $d = Get-GenelDurum @($G.siteler | ForEach-Object { $G.hukum[$_] }) $kurulu
    $G.durum = $d
    $aciklama = $d.aciklama
    if ($G.mesaj) { $aciklama = $G.mesaj; $G.mesaj = $null }
    elseif ($G.yeniKuruldu -and $d.kod -eq 'acik') { $aciklama = 'Temiz DNS ayarlandı. Discord ya da tarayıcı açıksa tamamen kapatıp yeniden aç.' }
    & $basligiYaz $d.baslik $aciklama $renk[$d.kod] $false
    $ad.btnAna.IsEnabled = $true; $ad.btnIkincil.IsEnabled = $true; $ad.btnYenile.IsEnabled = $true
    $ad.btnAna.Visibility = if ($d.ana) { 'Visible' } else { 'Collapsed' }
    $ad.btnIkincil.Visibility = if ($d.ikincil) { 'Visible' } else { 'Collapsed' }
    if ($d.ikincil) { $ad.btnIkincil.Content = if ($d.kod -eq 'gereksiz') { "Yine de temiz DNS'e geç" } else { $dugmeYazisi[$d.ikincil] } }
    $ad.btnDiscord.Visibility = if ($G.yeniKuruldu -and $d.kod -eq 'acik' -and (Get-Process Discord -ErrorAction SilentlyContinue)) { 'Visible' } else { 'Collapsed' }
    $bizim = $G.sunucular.Count -and -not ($G.sunucular | Where-Object { $_ -notin ($DNS4 + $DNS6) })
    $ad.txtDns.Text = if ($bizim) { 'DNS  Google + Quad9' } elseif ($G.sunucular.Count) { 'DNS  ' + (($G.sunucular | Select-Object -First 2) -join '  ') + $(if ($G.sunucular.Count -gt 2) { "  +$($G.sunucular.Count - 2)" }) } else { '' }
  }

  $satiriYaz = {
    param($site, $kod)
    $s = $G.satir[$site]; if (-not $s) { return }
    $s.metin.Text = if ($kod) { $HukumMetni[$kod] } else { 'deneniyor…' }
    $s.metin.Foreground = & $firca $(if ($kod -and $kod -ne 'bilinmiyor') { '#EDEBE3' } else { '#8C8E85' })
    $s.kare.Fill = & $firca $(if ($kod) { $renk[$kod] } else { '#3A3D37' })
  }

  $kontrolBaslat = {
    param([string[]]$hangileri)
    if (-not $hangileri) { $hangileri = @($G.siteler) }
    if (-not $hangileri) { & $basligiGuncelle; return }
    & $basligiYaz 'KONTROL EDİLİYOR' 'Siteler deneniyor…' '#8C8E85' $true
    foreach ($site in $hangileri) {
      & $satiriYaz $site $null
      $ps = [powershell]::Create(); $ps.RunspacePool = $havuz
      $null = $ps.AddScript($SiteKontrol.ToString()).AddArgument($site)
      $G.sira[$site] = 1 + [int]$G.sira[$site]
      $null = $G.isler.Add(@{ ps = $ps; h = $ps.BeginInvoke(); site = $site; no = $G.sira[$site] })
    }
  }

  $satirEkle = {
    param($site)
    $izgara = New-Object Windows.Controls.Grid; $izgara.Height = 42
    foreach ($gen in '*', 'Auto', 'Auto', 'Auto') {
      $c = New-Object Windows.Controls.ColumnDefinition
      $c.Width = if ($gen -eq '*') { New-Object Windows.GridLength(1, 'Star') } else { [Windows.GridLength]::Auto }
      $izgara.ColumnDefinitions.Add($c)
    }
    $adT = New-Object Windows.Controls.TextBlock
    $adT.Text = $site; $adT.FontFamily = 'Cascadia Mono, Consolas'; $adT.VerticalAlignment = 'Center'; $adT.TextTrimming = 'CharacterEllipsis'
    $metin = New-Object Windows.Controls.TextBlock
    $metin.FontSize = 13; $metin.VerticalAlignment = 'Center'; $metin.Margin = '12,0,10,0'
    $kare = New-Object Windows.Shapes.Rectangle
    $kare.Width = 8; $kare.Height = 8; $kare.VerticalAlignment = 'Center'
    $sil = New-Object Windows.Controls.Button
    $sil.Style = $w.FindResource('Simge'); $sil.Width = 30; $sil.Height = 30; $sil.Margin = '6,0,-8,0'
    $sil.Tag = [Windows.Media.Geometry]::Parse('M0,0 L8,8 M8,0 L0,8'); $sil.ToolTip = 'Listeden çıkar'
    [Windows.Automation.AutomationProperties]::SetName($sil, "$site listeden çıkar")
    $sil.DataContext = $site
    $sil.Add_Click({
        $site = $this.DataContext
        $ad.pnlSiteler.Children.Remove($G.satir[$site].kok)
        $G.satir.Remove($site); $G.hukum.Remove($site); $G.siteler.Remove($site)
        Save-Siteler @($G.siteler)
        if (-not $G.isler.Count -and -not $G.surec) { & $basligiGuncelle }
      })
    $cizgi = New-Object Windows.Controls.Border
    $cizgi.Height = 1; $cizgi.Background = & $firca '#1C1E1B'; $cizgi.VerticalAlignment = 'Bottom'
    [Windows.Controls.Grid]::SetColumnSpan($cizgi, 4)
    $i = 0; foreach ($e in $adT, $metin, $kare, $sil) { [Windows.Controls.Grid]::SetColumn($e, $i++); $null = $izgara.Children.Add($e) }
    $null = $izgara.Children.Add($cizgi)
    $null = $ad.pnlSiteler.Children.Add($izgara)
    $G.satir[$site] = @{ kok = $izgara; metin = $metin; kare = $kare }
  }

  $yetkiliBaslat = {
    param($islem)
    $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" {1} -Sessiz' -f $PSCommandPath, $islem
    try { $G.surec = Start-Process powershell -Verb RunAs -WindowStyle Hidden -PassThru -ArgumentList $arg }
    catch { $G.mesaj = 'Yönetici izni verilmedi, hiçbir şey değişmedi.'; & $basligiGuncelle; return }
    $G.islem = $islem
    & $basligiYaz 'AYARLANIYOR' $(if ($islem -eq 'Kur') { 'Temiz DNS ayarlanıyor…' } else { 'Eski DNS ayarı geri yükleniyor…' }) '#8C8E85' $true
  }

  $siteEkle = {
    $ad.txtSiteHata.Visibility = 'Collapsed'
    if (-not $ad.txtSite.Text.Trim()) { return }
    $site = ConvertTo-AlanAdi $ad.txtSite.Text
    if (-not $site) { $ad.txtSiteHata.Text = 'Adres böyle yazılır: ornek.com'; $ad.txtSiteHata.Visibility = 'Visible'; return }
    $ad.txtSite.Text = ''
    if ($G.siteler -notcontains $site) { $null = $G.siteler.Add($site); Save-Siteler @($G.siteler); & $satirEkle $site }
    & $kontrolBaslat $site
  }

  $zaman = New-Object Windows.Threading.DispatcherTimer
  $zaman.Interval = [TimeSpan]::FromMilliseconds(150)
  $zaman.Add_Tick({
      $biten = $false
      foreach ($is in @($G.isler)) {
        if (-not $is.h.IsCompleted) { continue }
        $olgu = $null
        try { $olgu = @($is.ps.EndInvoke($is.h))[0] } catch {}
        $is.ps.Dispose(); $G.isler.Remove($is)
        $biten = $true
        # Site listeden çıkmışsa ya da aynı site için daha yeni bir deneme varsa bu sonuç atılır.
        if (-not $G.satir[$is.site] -or $is.no -ne $G.sira[$is.site]) { continue }
        if ($olgu) { $G.sunucular = @($olgu.sunucular) }
        $G.hukum[$is.site] = Get-Hukum $olgu
        & $satiriYaz $is.site $G.hukum[$is.site]
      }
      if ($biten -and -not $G.isler.Count -and -not $G.surec) { & $basligiGuncelle }
      if ($G.surec -and $G.surec.HasExited) {
        $kod = -1; try { $kod = $G.surec.ExitCode } catch {}
        $G.surec = $null
        $G.yeniKuruldu = ($G.islem -eq 'Kur' -and $kod -eq 0)
        if ($kod -ne 0) {
          $G.mesaj = if ($kod -notin 1, 3) { 'Yönetici işlemi çalışmadı. Klasör ağ sürücüsündeyse yerel diske (ör. Masaüstü) taşıyıp tekrar dene.' }
          elseif ($G.islem -eq 'Kaldir') { 'Bazı kartlar eski ayarına döndürülemedi. Yedekleri duruyor, tekrar dene.' }
          elseif ($kod -eq 1) { 'Kurulamadı: yedek alınamadı ya da temiz DNS ile internete çıkılamadı. Ayarın değişmedi.' }
          else { "Kurulamadı ve önceki ayara tam dönülemedi. Yedek duruyor: 'Eski DNS ayarına dön'e bas." }
        }
        & $kontrolBaslat
      }
    })

  $ad.btnKucult.Add_Click({ $w.WindowState = 'Minimized' })
  $ad.btnKapat.Add_Click({ $w.Close() })
  $ad.btnAna.Add_Click({ & $yetkiliBaslat $G.durum.ana })
  $ad.btnIkincil.Add_Click({ & $yetkiliBaslat $G.durum.ikincil })
  $ad.btnYenile.Add_Click({ $G.yeniKuruldu = $false; & $kontrolBaslat })
  $ad.btnEkle.Add_Click({ & $siteEkle })
  $ad.btnDepo.Add_Click({ Start-Process $Depo })
  $ad.txtSite.Add_KeyDown({ if ($_.Key -eq 'Return') { & $siteEkle } })
  $ad.txtSite.Add_TextChanged({
      $ad.txtSiteIpucu.Visibility = if ($ad.txtSite.Text) { 'Collapsed' } else { 'Visible' }
      if ($ad.txtSite.Text) { $ad.txtSiteHata.Visibility = 'Collapsed' }
    })
  $ad.btnDiscord.Add_Click({
      Get-Process Discord -ErrorAction SilentlyContinue | Stop-Process -Force
      $guncelleyici = Join-Path $env:LOCALAPPDATA 'Discord\Update.exe'
      if (Test-Path $guncelleyici) { Start-Process $guncelleyici -ArgumentList '--processStart', 'Discord.exe' }
      $ad.btnDiscord.Visibility = 'Collapsed'
    })
  $w.Add_ContentRendered({ & $kontrolBaslat; $zaman.Start() })
  $w.Add_Closed({
      $zaman.Stop()
      foreach ($is in @($G.isler)) { $null = $is.ps.BeginStop($null, $null) }
      $null = $havuz.BeginClose($null, $null)
    })

  foreach ($site in @($G.siteler)) { & $satirEkle $site }
  $null = $w.ShowDialog()
}

# ---------------------------------------------------------------- giriş

function Start-Barkidpi {
  if ($Islem -in 'Kur', 'Kaldir') {
    # DNS ayarı yönetici izni ister: gerekirse kendini yönetici olarak yeniden açar.
    if (-not (Test-Yonetici)) {
      $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" {1}{2}' -f $PSCommandPath, $Islem, $(if ($Sessiz) { ' -Sessiz' })
      try { $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList $arg; exit $p.ExitCode }
      catch { Write-Host 'Yönetici izni verilmedi, hiçbir şey değişmedi.' -ForegroundColor Red; exit 2 }
    }
    # Aynı anda iki Kur/Kaldır yedeği karıştırmasın.
    $kilit = New-Object Threading.Mutex($false, 'Global\Barkidpi')
    $bende = $false
    try { $bende = $kilit.WaitOne(0) } catch [Threading.AbandonedMutexException] { $bende = $true }
    if (-not $bende) { Write-Host 'Başka bir Barkidpi işlemi sürüyor.' -ForegroundColor Red; exit 1 }
    $kod = if ($Islem -eq 'Kur') { Install-Barkidpi } else { Uninstall-Barkidpi }
    $kilit.ReleaseMutex()
    if (-not $Sessiz) { $null = Read-Host "`nKapatmak için Enter'a bas" }
    exit $kod
  }
  if ($Islem -eq 'Durum') {
    Show-Durum
    if (-not $Sessiz) { $null = Read-Host "`nKapatmak için Enter'a bas" }
    return
  }
  try { Show-Pencere }
  catch {
    Add-Type -AssemblyName PresentationFramework
    $null = [Windows.MessageBox]::Show("Barkidpi açılamadı:`n$($_.Exception.Message)", 'Barkidpi')
  }
}

# Nokta ile yüklenince (. .\Barkidpi.ps1) yalnızca fonksiyonlar gelir; test.ps1 böyle kullanır.
if ($MyInvocation.InvocationName -ne '.') { Start-Barkidpi }
