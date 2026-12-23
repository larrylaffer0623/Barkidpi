<#
  Barkidpi: DNS ile engellenen siteleri (Discord, Roblox ve diğerleri) tek tıkla açar.

  Bazı internet sağlayıcılarının DNS'i engelli sitelere sahte bir adres döndürür.
  Barkidpi bağlı ağ kartlarının DNS'ini Google + Quad9 yapar, eski ayarı yedekler,
  istenince aynen geri yükler. Bu modda arka planda çalışan bir şey yoktur.

  Bazı sağlayıcılar DNS doğru olsa da bağlantıyı keser (DPI). O zaman yalnızca engelli siteler için
  bilgisayarın içinde küçük bir köprü çalışır (aşağıda "köprü"). Sürücü yok, başka trafiğe dokunmaz.

  Kullanım: Barkidpi.cmd'ye çift tıkla (pencere açılır).
  Komutla:  Barkidpi.ps1 Kur | Kopru | Kaldir | Durum  [-Sessiz] [-Siteler a.com,b.com]
            (Kur: DNS, Kopru: köprü. BaslangicAc | BaslangicKapat: köprü bilgisayarla başlasın mı.
             Pencere, Baslat ve KopruCalis'i program kendisi kullanır.)
            Çıkış kodu: 0 başarılı, 1 başarısız (ayar değişmedi), 2 yönetici izni verilmedi,
            3 başarısız ve önceki ayara tam dönülemedi (Kaldir çalıştır).
#>
param(
  [ValidateSet('', 'Kur', 'Kopru', 'Kaldir', 'BaslangicAc', 'BaslangicKapat', 'Durum', 'Pencere', 'Baslat', 'KopruCalis')][string]$Islem = '',
  [switch]$Sessiz,  # sonda "Enter'a bas" diye beklemesin
  [string]$Siteler = 'discord.com'   # köprüden geçecek siteler, virgülle
)

$Surum = '3.1'
$Depo = 'https://github.com/larrylaffer0623/Barkidpi'
$DNS4 = @('8.8.8.8', '9.9.9.9')                      # Google, Quad9
$DNS6 = @('2001:4860:4860::8888', '2620:fe::fe')
$Klasor = Join-Path $env:ProgramData 'Barkidpi'
$YedekDosya = Join-Path $Klasor 'yedek.json'
$BekleyenDosya = Join-Path $Klasor 'bekleyen.json'   # takılı değilken kaldırılan kartların asıl ayarı
$SiteDosya = Join-Path $env:APPDATA 'Barkidpi\siteler.txt'
$VarsayilanSiteler = @('discord.com', 'roblox.com')
$KopruAdres = '127.0.0.53'                                   # yalnızca bu bilgisayardan ulaşılır
$KopruKapilar = @(443, 2053, 2083, 2087, 2096, 8443)         # 443 dışındakiler Discord'un ses sunucusu bağlantıları
$KopruDosya = Join-Path $Klasor 'kopru.json'                 # varsa köprü kurulu; silinince köprü kendini kapatır
$KopruBetik = Join-Path $Klasor 'Barkidpi.ps1'
$KopruBaslangic = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'     # köprü: ad kuralı herkesi etkiler, her oturumda başlar
$PencereBaslangic = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'   # köprü yoksa: isteyen kullanıcıda pencere açılır
$YontemDosya = Join-Path $env:APPDATA 'Barkidpi\yontem.txt'  # bu hatta tutan yöntem
$DiscordAlanlari = @('discord.com', 'discord.gg', 'discord.media', 'discordapp.com', 'discordapp.net', 'discordsays.com')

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

# ---------------------------------------------------------------- köprü

$KopruKod = @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

// Yalnızca listedeki adlar için yerel DNS + TLS köprüsü. Şifreyi açmaz, sertifika kurmaz:
// tarayıcının ya da Discord'un ilk paketini (site adının açık yazıldığı tek paket) bölüp yollar, gerisini aynen aktarır.
public class BarkidpiKopru {
  // Sırayla denenir, tutan hatırlanır. Bölme yeri her zaman site adının ortasıdır.
  //   kayit       iki ayrı TLS kaydı
  //   ters        orta parça ilk seferde yolda düşer (TTL 1), Windows yeniden yollar: denetleyici sırasız görür
  //   kayit-ters  ikisi birden
  //   ufak        site adı ikişer baytlık paketlerle
  public static readonly string[] Yontemler = { "kayit", "ters", "kayit-ters", "ufak" };
  public class Parca { public byte[] Veri; public bool Ters; }
  class Kayit { public IPAddress[] Adresler; public DateTime Bitis; }

  readonly IPAddress yerel; readonly int[] kapilar; readonly string[] alanlar;
  readonly List<TcpListener> dinleyiciler = new List<TcpListener>();
  readonly ConcurrentDictionary<string, Kayit> adresler = new ConcurrentDictionary<string, Kayit>();
  readonly ConcurrentQueue<string> gunluk = new ConcurrentQueue<string>();
  UdpClient dns; volatile bool dur; volatile string yontem;

  public string Yontem { get { return yontem; } }
  public string[] Gunluk { get { return gunluk.ToArray(); } }

  public BarkidpiKopru(string yerelAdres, int[] kapilar, string[] alanlar, string ilkYontem) {
    yerel = IPAddress.Parse(yerelAdres); this.kapilar = kapilar; this.alanlar = alanlar;
    yontem = Array.IndexOf(Yontemler, ilkYontem) >= 0 ? ilkYontem : null;
    ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
    // Discord açılışta onlarca bağlantı açar: varsayılan sınırlar onları sıraya sokardı.
    ServicePointManager.DefaultConnectionLimit = 32; ThreadPool.SetMinThreads(64, 64);
  }

  // dnsKapisi 0 ise DNS açılmaz (yalnızca deneme için).
  public void Basla(int dnsKapisi) {
    try {
      if (dnsKapisi > 0) dns = new UdpClient(new IPEndPoint(yerel, dnsKapisi));
      foreach (int k in kapilar) { var d = new TcpListener(yerel, k); d.Start(200); dinleyiciler.Add(d); }
    } catch { Dur(); throw; }
    if (dns != null) Task.Run(() => DnsDongusu());
    foreach (var d in dinleyiciler) { var x = d; Task.Run(() => KabulDongusu(x)); }
  }
  public int Kapi(int sira) { return ((IPEndPoint)dinleyiciler[sira].LocalEndpoint).Port; }
  public void Dur() {
    dur = true;
    foreach (var d in dinleyiciler) { try { d.Stop(); } catch { } }
    if (dns != null) { try { dns.Close(); } catch { } }
  }
  void Yaz(string s) { gunluk.Enqueue(s); string at; while (gunluk.Count > 200) gunluk.TryDequeue(out at); }

  public bool Bizim(string ad) {
    foreach (var a in alanlar) if (ad == a || ad.EndsWith("." + a, StringComparison.Ordinal)) return true;
    return false;
  }

  // ---- DNS: listedeki adlara köprünün adresini verir, başka hiçbir soruya cevap vermez ----
  async Task DnsDongusu() {
    while (!dur) {
      try {
        var p = await dns.ReceiveAsync();
        byte[] c = DnsCevabi(p.Buffer);
        if (c != null) await dns.SendAsync(c, c.Length, p.RemoteEndPoint);
      } catch (ObjectDisposedException) { return; } catch { Thread.Sleep(20); }
    }
  }
  public byte[] DnsCevabi(byte[] s) {
    if (s == null || s.Length < 17 || (s[2] & 0xF8) != 0 || s[4] != 0 || s[5] != 1) return null;
    var ad = new StringBuilder(); int i = 12;
    while (i < s.Length && s[i] != 0) {
      int n = s[i]; if (n > 63 || i + 1 + n >= s.Length) return null;
      if (ad.Length > 0) ad.Append('.');
      ad.Append(Encoding.ASCII.GetString(s, i + 1, n)); i += n + 1;
    }
    if (i + 5 > s.Length || s[i + 3] != 0 || s[i + 4] != 1) return null;   // yalnızca internet sınıfı
    int tur = s[i + 1] << 8 | s[i + 2], soruSonu = i + 5;
    bool bizim = Bizim(ad.ToString().ToLowerInvariant()), adres = bizim && tur == 1;
    var c = new List<byte>();
    c.Add(s[0]); c.Add(s[1]); c.Add((byte)(0x80 | (s[2] & 1))); c.Add((byte)(bizim ? 0x80 : 0x85));   // 5: reddedildi
    c.AddRange(new byte[] { 0, 1, 0, (byte)(adres ? 1 : 0), 0, 0, 0, 0 });
    for (int k = 12; k < soruSonu; k++) c.Add(s[k]);
    if (adres) { c.AddRange(new byte[] { 0xC0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4 }); c.AddRange(yerel.GetAddressBytes()); }
    return c.ToArray();
  }

  // Gerçek adres, adresi IP olan şifreli DNS'ten sorulur: bilgisayarın DNS'i de yoldaki müdahale de karışamaz.
  IPAddress[] Coz(string ad) {
    Kayit k;
    if (adresler.TryGetValue(ad, out k) && k.Bitis > DateTime.UtcNow) return k.Adresler;
    foreach (var kok in new[] { "https://8.8.8.8/resolve", "https://1.1.1.1/dns-query" }) {
      try {
        var r = (HttpWebRequest)WebRequest.Create(kok + "?type=A&name=" + Uri.EscapeDataString(ad));
        r.Accept = "application/dns-json"; r.Timeout = 4000; r.ReadWriteTimeout = 4000; r.Proxy = null;
        string m; using (var c = r.GetResponse()) using (var o = new StreamReader(c.GetResponseStream())) m = o.ReadToEnd();
        var l = new List<IPAddress>();
        foreach (Match e in Regex.Matches(m, "\"data\"\\s*:\\s*\"(\\d+\\.\\d+\\.\\d+\\.\\d+)\"")) {
          var ip = IPAddress.Parse(e.Groups[1].Value); if (!IPAddress.IsLoopback(ip)) l.Add(ip);
        }
        if (l.Count > 0) { k = new Kayit { Adresler = l.ToArray(), Bitis = DateTime.UtcNow.AddMinutes(5) }; adresler[ad] = k; return k.Adresler; }
      } catch { }
    }
    return k != null ? k.Adresler : new IPAddress[0];   // sorulamadıysa eski cevap hiç yoktan iyidir
  }

  // ---- ilk paket ----
  // TLS ClientHello içinde site adının başladığı yer; bulunamazsa -1.
  public static int AdYeri(byte[] b, out int uzunluk) {
    uzunluk = 0;
    try {
      if (b[0] != 22 || b[5] != 1) return -1;
      int i = 43; i += 1 + b[i]; i += 2 + (b[i] << 8 | b[i + 1]); i += 1 + b[i];
      int son = i + 2 + (b[i] << 8 | b[i + 1]); i += 2;
      while (i + 4 <= son) {
        int tur = b[i] << 8 | b[i + 1], boy = b[i + 2] << 8 | b[i + 3];
        if (tur == 0) { int n = b[i + 7] << 8 | b[i + 8]; if (b[i + 6] != 0 || n == 0 || i + 9 + n > b.Length) return -1; uzunluk = n; return i + 9; }
        i += 4 + boy;
      }
    } catch (IndexOutOfRangeException) { }
    return -1;
  }
  static byte[] Al(byte[] b, int bas, int son) { var c = new byte[son - bas]; Buffer.BlockCopy(b, bas, c, 0, c.Length); return c; }
  static byte[] IkiKayit(byte[] b, int kes) {
    var c = new byte[b.Length + 5]; int y1 = kes - 5, y2 = b.Length - kes;
    Buffer.BlockCopy(b, 0, c, 0, kes); c[3] = (byte)(y1 >> 8); c[4] = (byte)y1;
    c[kes] = b[0]; c[kes + 1] = b[1]; c[kes + 2] = b[2]; c[kes + 3] = (byte)(y2 >> 8); c[kes + 4] = (byte)y2;
    Buffer.BlockCopy(b, kes, c, kes + 5, y2);
    return c;
  }
  public static Parca[] Bol(byte[] b, string yontem) {
    int uz, ad = AdYeri(b, out uz);
    var l = new List<Parca>();
    if (ad < 0) { l.Add(new Parca { Veri = b }); return l.ToArray(); }
    // "updates.discord.com" -> "updates.dis" + "cord.com": iki yarıda da engellenen ad bütün kalmaz.
    string[] e = Encoding.ASCII.GetString(b, ad, uz).Split('.');
    int kuyruk = e.Length > 1 ? e[e.Length - 1].Length + 1 + e[e.Length - 2].Length : uz;
    int kes = ad + uz - kuyruk + Math.Max(1, (e.Length > 1 ? e[e.Length - 2].Length : uz) / 2);
    if (yontem == "kayit") {
      var c = IkiKayit(b, kes);
      l.Add(new Parca { Veri = Al(c, 0, kes) }); l.Add(new Parca { Veri = Al(c, kes, c.Length) });
    } else if (yontem == "ters") {
      l.Add(new Parca { Veri = Al(b, 0, 1) }); l.Add(new Parca { Veri = Al(b, 1, kes), Ters = true }); l.Add(new Parca { Veri = Al(b, kes, b.Length) });
    } else if (yontem == "kayit-ters") {
      var c = IkiKayit(b, kes);
      l.Add(new Parca { Veri = Al(c, 0, 1) }); l.Add(new Parca { Veri = Al(c, 1, kes), Ters = true }); l.Add(new Parca { Veri = Al(c, kes, c.Length) });
    } else {
      l.Add(new Parca { Veri = Al(b, 0, ad) });
      for (int i = ad; i < ad + uz; i += 2) l.Add(new Parca { Veri = Al(b, i, Math.Min(i + 2, ad + uz)) });
      if (ad + uz < b.Length) l.Add(new Parca { Veri = Al(b, ad + uz, b.Length) });
    }
    return l.ToArray();
  }

  // ---- bağlantılar ----
  async Task KabulDongusu(TcpListener d) {
    int kapi = ((IPEndPoint)d.LocalEndpoint).Port;
    if (Array.IndexOf(kapilar, 0) >= 0) kapi = 443;   // deneme kapısı
    while (!dur) {
      try { var c = await d.AcceptTcpClientAsync(); var x = Task.Run(() => Baglanti(c, kapi)); }
      catch (ObjectDisposedException) { return; } catch { Thread.Sleep(20); }
    }
  }
  static async Task<int> Oku(NetworkStream a, byte[] b, int bas, int uz, int ms) {
    var o = a.ReadAsync(b, bas, uz);
    if (await Task.WhenAny(o, Task.Delay(ms)) != o) { var x = o.ContinueWith(t => t.Exception); throw new TimeoutException(); }
    return await o;
  }
  // shortcut: ClientHello tek TLS kaydında beklenir (Chrome, Firefox ve Discord öyle yollar); bölen istemci çıkarsa kayıtlar birleştirilmeli.
  static async Task<byte[]> IlkKayit(NetworkStream a) {
    var b = new byte[5 + 16384 + 256]; int n = 0, gerek = 5;
    while (n < gerek) {
      int r = await Oku(a, b, n, gerek - n, 10000); if (r <= 0) return null;
      n += r;
      if (n == 5) { if (b[0] != 22) return null; gerek = 5 + (b[3] << 8 | b[4]); if (gerek > b.Length) return null; }
    }
    return Al(b, 0, n);
  }

  async Task Baglanti(TcpClient c, int kapi) {
    TcpClient u = null;
    try {
      c.NoDelay = true; var cs = c.GetStream();
      byte[] ilk = await IlkKayit(cs); if (ilk == null) return;
      int uz, yer = AdYeri(ilk, out uz); if (yer < 0) return;
      string ad = Encoding.ASCII.GetString(ilk, yer, uz).ToLowerInvariant();
      if (!Bizim(ad)) return;   // açık vekil sunucu olmasın
      var ipler = Coz(ad); if (ipler.Length == 0) { Yaz(ad + " adresi bulunamadı"); return; }

      var sira = new List<string>(); string bilinen = yontem;
      if (bilinen != null) sira.Add(bilinen);
      foreach (var y in Yontemler) if (y != bilinen) sira.Add(y);
      var tampon = new byte[16384]; int n = 0, ipSira = 0;
      foreach (var y in sira) {
        // Bağlanılamayan adres yöntemin suçu değildir: öbür adrese geçilir.
        for (int d = 0; d < Math.Min(2, ipler.Length) && u == null; d++, ipSira++) {
          var t = new TcpClient(); t.NoDelay = true;
          var b = t.ConnectAsync(ipler[ipSira % ipler.Length], kapi);
          if (await Task.WhenAny(b, Task.Delay(4000)) == b && b.Status == TaskStatus.RanToCompletion) { u = t; break; }
          var x = b.ContinueWith(z => z.Exception); t.Close();
        }
        if (u == null) { Yaz(ad + " bağlanılamadı"); return; }
        try {
          short ttl = u.Client.Ttl; var us = u.GetStream();
          foreach (var p in Bol(ilk, y)) {
            if (p.Ters) u.Client.Ttl = 1;
            u.Client.Send(p.Veri);
            if (p.Ters) u.Client.Ttl = ttl;
          }
          n = await Oku(us, tampon, 0, tampon.Length, 4000);
          if (n > 0 && tampon[0] == 22) { Yaz(ad + " " + y + ": tamam"); yontem = y; break; }
          Yaz(ad + " " + y + ": " + (n > 0 ? "beklenmeyen cevap" : "kapatıldı"));
        } catch (Exception h) { Yaz(ad + " " + y + ": " + (h is TimeoutException ? "cevap yok" : "kesildi")); }
        n = 0; u.Close(); u = null; ipSira++;   // sıradaki yöntem öbür adresle denensin
      }
      if (u == null) return;
      u.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
      var uzak = u.GetStream();
      await cs.WriteAsync(tampon, 0, n);
      var gidis = Aktar(cs, uzak, u.Client); var gelis = Aktar(uzak, cs, c.Client);
      await Task.WhenAny(gidis, gelis);
      await Task.WhenAny(Task.WhenAll(gidis, gelis), Task.Delay(30000));   // bir yön bitti: öbürüne son sözü için süre
    } catch { } finally { if (u != null) u.Close(); c.Close(); }
  }
  static async Task Aktar(NetworkStream a, NetworkStream b, Socket hedef) {
    var t = new byte[32768];
    try { int n; while ((n = await a.ReadAsync(t, 0, t.Length)) > 0) await b.WriteAsync(t, 0, n); } catch { }
    try { hedef.Shutdown(SocketShutdown.Send); } catch { }
  }
}
'@

function Get-KopruAlanlari {
  if (Test-Path $KopruDosya) { try { @((Get-Content $KopruDosya -Raw -ErrorAction Stop | ConvertFrom-Json).alanlar) } catch { @() } } else { @() }
}

function Test-KopruSitesi([string]$site, [string[]]$alanlar) {
  [bool]($alanlar | Where-Object { $site -eq $_ -or $site.EndsWith(".$_") })
}

# Windows'un ad kuralı (NRPT): yalnızca bu adlar köprünün DNS'ine sorulur, bilgisayarın DNS ayarı değişmez.
function Get-AdKurali { @(Get-DnsClientNrptRule -ErrorAction Stop | Where-Object { $_.Comment -eq 'Barkidpi' } | ForEach-Object { $_.Name }) }
function Remove-AdKurali([string[]]$adlar) { foreach ($a in $adlar) { Remove-DnsClientNrptRule -Name $a -Force -ErrorAction Stop } }
function Add-AdKurali([string[]]$alanlar) {
  Add-DnsClientNrptRule -Namespace @($alanlar | ForEach-Object { $_; ".$_" }) -NameServers $KopruAdres -Comment 'Barkidpi' -DisplayName 'Barkidpi' -ErrorAction Stop
}

# Bilgisayarla başlama: Windows'un kendi başlangıç listesi (Görev Yöneticisi > Başlangıç'ta da görünür).
# Oturum açılınca normal kullanıcı olarak başlar (yönetici değil).
function Test-Baslangic([string]$yer = $KopruBaslangic) { [bool](Get-ItemProperty $yer -ErrorAction SilentlyContinue).Barkidpi }
function Set-Baslangic([bool]$acik, [string]$yer = $KopruBaslangic, [string]$betik = $KopruBetik) {
  if ($acik) {
    if (-not (Test-Path $yer)) { $null = New-Item $yer -ErrorAction Stop }
    New-ItemProperty $yer -Name Barkidpi -PropertyType String -Force -ErrorAction Stop -Value (
      'powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" Baslat' -f $betik) | Out-Null
  } elseif (Test-Baslangic $yer) { Remove-ItemProperty $yer -Name Barkidpi -ErrorAction Stop }
}

# Klasördeki betik her oturumda çalışır: yalnızca yönetici yazabilsin, öbür kullanıcılar okusun.
function Protect-Klasor {
  if ((Get-Item $Klasor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$Klasor başka bir yere yönlendirilmiş" }
  $izin = New-Object Security.AccessControl.DirectorySecurity
  $izin.SetSecurityDescriptorSddlForm('O:BAG:BAD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)(A;OICI;RC;;;OW)')   # OW: dosyanın sahibi de izin değiştiremesin
  Set-Acl $Klasor $izin -ErrorAction Stop
}

function Copy-KopruBetik {
  if ($PSCommandPath -eq $KopruBetik) { return }
  if (Test-Path $KopruBetik) { Remove-Item $KopruBetik -Force -ErrorAction Stop }   # üzerine yazılırsa eski sahibi kalır
  Copy-Item $PSCommandPath $KopruBetik -ErrorAction Stop
}

function Initialize-KopruKod { if (-not ('BarkidpiKopru' -as [type])) { Add-Type -TypeDefinition $KopruKod -ErrorAction Stop } }

# Köprü bu bilgisayarda açılabiliyor mu? Açılamıyorsa ad kuralı hiç eklenmez, siteler köprüsüz kalmaz.
function Test-KopruAcilir([string[]]$alanlar) {
  if (Test-KopruCalisiyor) { return }
  Initialize-KopruKod
  $k = New-Object BarkidpiKopru($KopruAdres, [int[]]$KopruKapilar, $alanlar, '')
  try { $k.Basla(53) } catch { throw "başka bir program köprünün kapısını (53/443) kullanıyor: $($_.Exception.GetBaseException().Message)" } finally { $k.Dur() }
}

# Dönüş: 0 tamam, 1 olmadı (önceki hâl duruyor), 3 olmadı ve iz kaldı (Kaldir çalıştır).
function Install-Kopru([string[]]$siteler) {
  $alanlar = @($siteler | ForEach-Object { ConvertTo-AlanAdi $_ } | Where-Object { $_ })
  if (-not $alanlar) { Write-Host 'Köprü için site verilmedi.' -ForegroundColor Red; return 1 }
  $alanlar = @(Get-KopruAlanlari) + $alanlar
  if ($alanlar | Where-Object { Test-KopruSitesi $_ $DiscordAlanlari }) { $alanlar += $DiscordAlanlari }
  $alanlar = @($alanlar | Select-Object -Unique)
  $baslasin = -not (Test-Path $KopruDosya) -or (Test-Baslangic)   # kullanıcı kapattıysa kapalı kalır
  $vardi = [bool](Get-KopruAlanlari); $onceki = $null
  try {
    $onceki = @(Get-AdKurali)
    Test-KopruAcilir $alanlar
    New-Item -ItemType Directory -Force $Klasor -ErrorAction Stop | Out-Null
    Protect-Klasor
    Copy-KopruBetik
    Set-Baslangic $baslasin
    # Yeni kural ve ayar yerine oturmadan eskisi silinmez.
    Add-AdKurali $alanlar
    @{ alanlar = $alanlar; surum = $Surum } | ConvertTo-Json | Set-Content "$KopruDosya.yeni" -Encoding UTF8 -ErrorAction Stop
    Move-Item "$KopruDosya.yeni" $KopruDosya -Force -ErrorAction Stop
    Remove-AdKurali $onceki
    Clear-DnsClientCache
    Write-Host "Köprü kuruldu: $($alanlar -join ', ')" -ForegroundColor Green
    return 0
  } catch {
    Write-Host "Köprü kurulamadı: $($_.Exception.Message)" -ForegroundColor Red
    if ($vardi) { try { Remove-AdKurali @(Get-AdKurali | Where-Object { $_ -notin $onceki }); return 1 } catch { return 3 } }
    if ((Uninstall-Kopru) -eq 0) { return 1 }
    return 3
  }
}

# Dönüş: 0 tamam, 1 bir kısmı kaldı. Önce ad kuralı: o kalırsa siteler köprüsüz açılmaz.
function Uninstall-Kopru {
  $tamam = $true
  try { Remove-AdKurali (Get-AdKurali) } catch { $tamam = $false; Write-Host "Ad kuralı silinemedi: $($_.Exception.Message)" -ForegroundColor Red }
  if ($tamam) {
    try {
      Set-Baslangic $false
      foreach ($x in $KopruDosya, $KopruBetik) { if (Test-Path $x) { Remove-Item $x -Force -ErrorAction Stop } }
    } catch { $tamam = $false; Write-Host "Köprü dosyaları silinemedi: $($_.Exception.Message)" -ForegroundColor Red }
  }
  Clear-DnsClientCache
  if ($tamam) { 0 } else { 1 }
}

function Test-KopruCalisiyor {
  $dinlenen = @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | ForEach-Object { "$_" })
  -not ($KopruKapilar | Where-Object { "${KopruAdres}:$_" -notin $dinlenen })   # hepsi birden ancak köprünündür
}

# PowerShell'i komut penceresi görünmeden açar. powershell.exe'nin kendi "-WindowStyle Hidden" seçeneği yetmez:
# Windows Terminal pencereyi o seçenek okunmadan açar ve açık bırakır.
function Start-Gizli([string]$betik, [string]$is) {
  Start-Process powershell -WindowStyle Hidden -ErrorAction Stop -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" {1}' -f $betik, $is)
}
function Start-Kopru { Start-Gizli $KopruBetik 'KopruCalis' }

# Arka planda çalışan köprü. Ayar dosyası silinince ya da değişince kendini kapatır.
function Invoke-KopruCalis {
  $tek = New-Object Threading.Mutex($false, 'Local\BarkidpiKopru')   # oturum başına bir tane
  try { if (-not $tek.WaitOne(8000)) { return } } catch [Threading.AbandonedMutexException] {}   # eskisi kapanıyorsa bekler
  if (-not (Test-Path $KopruDosya)) { return }
  $damga = (Get-Item $KopruDosya).LastWriteTimeUtc
  $suruyor = { (Test-Path $KopruDosya) -and (Get-Item $KopruDosya -ErrorAction SilentlyContinue).LastWriteTimeUtc -eq $damga }
  $alanlar = @(Get-KopruAlanlari); if (-not $alanlar) { return }
  Initialize-KopruKod
  $bilinen = if (Test-Path $YontemDosya) { [string](Get-Content $YontemDosya -TotalCount 1) } else { '' }
  $kopru = $null
  while (& $suruyor) {   # kapı başka oturumun köprüsündeyse o kapanınca devralır
    $kopru = New-Object BarkidpiKopru($KopruAdres, [int[]]$KopruKapilar, [string[]]$alanlar, $bilinen)
    try { $kopru.Basla(53); break } catch { $kopru = $null; Start-Sleep -Seconds 1 }
  }
  if (-not $kopru) { return }
  while (& $suruyor) {
    Start-Sleep -Seconds 2
    if ($kopru.Yontem -and $kopru.Yontem -ne $bilinen) {
      $bilinen = $kopru.Yontem
      try { New-Item -ItemType Directory -Force (Split-Path $YontemDosya) | Out-Null; Set-Content $YontemDosya $bilinen -Encoding ASCII } catch {}
    }
  }
  $kopru.Dur()
}

# ---------------------------------------------------------------- site teşhisi

# Tek bir site için ham olguları toplar (ağ işi; pencerede arka planda çalışır):
#   - bilgisayarın kullandığı her DNS sunucusu siteye hangi adresi veriyor,
#   - o adreste siteye geçerli sertifikayla güvenli bağlantı kurulabiliyor mu,
#   - şifreli DNS'ten (dns.google) alınan referans adres çalışıyor mu,
#   - o da olmuyorsa köprü işe yarar mı (denemelik köprü, yalnızca bu denemede ve bu programın içinde açılır).
# $kopruAdres doluysa site zaten köprüden geçiyordur: yalnızca köprü denenir.
$SiteKontrol = {
  param([string]$site, [string]$kopruKod, [string]$kopruAdres, [string[]]$bizimDns)
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $tls = @{}
  function Test-Tls([string]$ip, [int]$kapi = 443, [int]$bekle = 4000, [int]$kez = 2) {
    if (-not $ip) { return $false }
    if ($tls.ContainsKey($ip)) { return $tls[$ip] }
    $ok = $false
    # Geçici bir ağ hatası "engel" sayılmasın: tutmazsa bir kez daha dener.
    foreach ($deneme in 1..$kez) {
      $c = New-Object Net.Sockets.TcpClient; $s = $null
      try {
        $a = $c.BeginConnect($ip, $kapi, $null, $null)
        if (-not $a.AsyncWaitHandle.WaitOne(3000)) { throw 'zaman aşımı' }
        $c.EndConnect($a); $c.ReceiveTimeout = $bekle; $c.SendTimeout = 5000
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
    $kez = 2
    foreach ($ip in @($ipler | Select-Object -First 3)) { if (Test-Tls $ip 443 4000 $kez) { return $true }; $kez = 1 }
    $false
  }
  if ($kopruAdres) {
    # Köprü yeni açılıyorsa birkaç saniye tanınır; yöntemleri baştan deniyorsa cevabı uzun sürebilir.
    $tamam = $false; $sure = [Diagnostics.Stopwatch]::StartNew()
    while ($sure.Elapsed.TotalSeconds -lt 20) {
      $gelen = @(); try { $gelen = @([Net.Dns]::GetHostAddresses($site) | ForEach-Object { [string]$_ }) } catch {}
      if ($gelen -contains $kopruAdres) { $tls.Clear(); if (Test-Tls $kopruAdres 443 20000 1) { $tamam = $true; break } }
      Start-Sleep -Milliseconds 1500
    }
    return [pscustomobject]@{ site = $site; sunucular = @(); cevaplar = @(); refIp = $null; refTls = $false; kopruVar = $true; kopruAcik = $tamam }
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
  $refTls = Test-Adresler $ref
  $yontem = $null; $gunluk = @()
  $temizDns = $sunucular.Count -and -not ($sunucular | Where-Object { $_ -notin $bizimDns })
  $acik = @($cevaplar | Where-Object { $_.ip }).Count -and -not ($cevaplar | Where-Object { $_.ip -and -not $_.tls })
  # Temiz DNS'in çözemeyeceği iki durum: bağlantı kesiliyor ya da temiz DNS'in cevabı yolda değişiyor.
  if ($kopruKod -and -not $acik -and (-not $refTls -or $temizDns)) {
    $k = $null
    try {
      if (-not ('BarkidpiKopru' -as [type])) { try { Add-Type -TypeDefinition $kopruKod -ErrorAction Stop } catch { if (-not ('BarkidpiKopru' -as [type])) { throw } } }
      $k = New-Object BarkidpiKopru('127.0.0.1', [int[]]@(0), [string[]]@($site), '')
      $k.Basla(0)
      $tls.Clear()
      if (Test-Tls '127.0.0.1' $k.Kapi(0) 25000 1) { $yontem = $k.Yontem }
      $gunluk = @($k.Gunluk)
    } catch { $gunluk += "köprü denenemedi: $($_.Exception.Message)" } finally { if ($k) { $k.Dur() } }
  }
  [pscustomobject]@{ site = $site; sunucular = $sunucular; cevaplar = @($cevaplar); refIp = $ref[0]; refTls = $refTls; kopruYontem = $yontem; gunluk = $gunluk }
}

# Olgulardan hüküm (saf fonksiyon, testi test.ps1'de):
#   acik       site açılıyor
#   dns        DNS sahte adres veriyor, temiz DNS çözer (Kur)
#   mudahale   temiz DNS ayarlı ama cevap yolda değiştiriliyor; Barkidpi çözemez
#   dpi        bağlantı kesiliyor ama köprü denemesi tuttu (Kopru)
#   baglanti   bağlantı kesiliyor, köprü de tutmadı ya da site kapalı; Barkidpi çözemez
#   kopruyok   köprü kurulu ama site köprüden açılmıyor
#   bilinmiyor internet yok ya da böyle bir site yok
function Get-Hukum($o) {
  if (-not $o) { return 'bilinmiyor' }
  if ($o.kopruVar) { if ($o.kopruAcik) { return 'acik' }; return 'kopruyok' }
  $cevapli = @($o.cevaplar | Where-Object { $_.ip })
  if ($cevapli.Count -and -not ($cevapli | Where-Object { -not $_.tls })) { return 'acik' }
  if ($o.kopruYontem) { return 'dpi' }
  if ($o.refTls) {
    $yabanci = @($o.sunucular | Where-Object { $_ -notin ($DNS4 + $DNS6) })
    if (@($o.sunucular).Count -and -not $yabanci) { return 'mudahale' }
    return 'dns'
  }
  if ($o.refIp -or $cevapli.Count) { return 'baglanti' }
  'bilinmiyor'
}

$HukumMetni = @{
  acik = 'açılıyor'; dns = 'DNS engeli'; mudahale = "DNS'e müdahale"; dpi = 'bağlantı engeli, köprü açar'; kopruyok = 'köprü cevap vermiyor'
  baglanti = 'bağlantı engeli'; bilinmiyor = 'kontrol edilemedi'
}

# Site hükümlerinden pencerenin genel durumu (saf fonksiyon).
# ana / ikincil: düğmenin yapacağı işlem ('Kur', 'Kopru' ya da 'Kaldir'), yoksa $null.
function Get-GenelDurum([string[]]$kodlar, [bool]$kurulu, [bool]$kopru = $false) {
  $geri = if ($kurulu -or $kopru) { 'Kaldir' } else { $null }
  if ($kodlar -contains 'kopruyok') {
    return @{ kod = 'cozulemez'; baslik = 'KÖPRÜ KAPALI'; ana = 'Kopru'; ikincil = $geri
      aciklama = 'Köprü kurulu ama cevap vermiyor. İnternetin varsa yeniden başlat; olmazsa eski ayara dön.' }
  }
  if ($kodlar -contains 'dpi') {
    return @{ kod = 'engel'; baslik = 'ENGEL VAR'; ana = 'Kopru'; ikincil = $geri
      aciklama = 'Sağlayıcın bağlantıyı kesiyor, DNS yetmez. Barkidpi yalnızca kırmızı siteler için küçük bir köprü açar.' }
  }
  if ($kodlar -contains 'dns') {
    return @{ kod = 'engel'; baslik = 'ENGEL VAR'; ana = 'Kur'; ikincil = $geri
      aciklama = "İnternet sağlayıcının DNS'i kırmızı sitelere sahte adres veriyor. Tek tıkla temiz DNS'e geç." }
  }
  # Köprü bir siteyi açtıysa, açılamayan öbür site yüzünden "çözülemiyor" denmez.
  if ($kopru -and $kodlar -contains 'acik') {
    return @{ kod = 'acik'; baslik = 'AÇIK'; ana = $null; ikincil = 'Kaldir'
      aciklama = $(if ($kodlar | Where-Object { $_ -ne 'acik' }) { 'Yeşil siteler açılıyor. Ötekileri Barkidpi bu hatta açamıyor.' } else { 'Köprü çalışıyor, siteler açılıyor.' }) }
  }
  if ($kodlar -contains 'mudahale') {
    return @{ kod = 'cozulemez'; baslik = 'ÇÖZÜLEMİYOR'; ana = $null; ikincil = $geri
      aciklama = 'Temiz DNS ayarlı ama sağlayıcın DNS sorgularını yolda değiştiriyor. Barkidpi bu hatta işe yaramaz.' }
  }
  if ($kodlar -contains 'baglanti') {
    return @{ kod = 'cozulemez'; baslik = 'ÇÖZÜLEMİYOR'; ana = $null; ikincil = $geri
      aciklama = 'Sarı sitelerle bağlantı kurulamıyor, köprü de denendi ama tutmadı (ağır bir engel ya da site kapalı).' }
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
  $alanlar = @(Get-KopruAlanlari)
  Write-Host "Barkidpi v$Surum"
  Write-Host "  Temiz DNS: $(if (Test-Path $YedekDosya) { 'KURULU' } else { 'kurulu değil' })"
  Write-Host "  Köprü:     $(if ($alanlar) { 'KURULU (' + ($alanlar -join ', ') + ')' } else { 'kurulu değil' })"
  if ($alanlar) { Write-Host "             $(if (Test-KopruCalisiyor) { 'çalışıyor' } else { 'ÇALIŞMIYOR' }), bilgisayarla başlama $(if (Test-Baslangic) { 'açık' } else { 'kapalı' })" }
  $renk = @{ acik = 'Green'; dns = 'Red'; dpi = 'Red'; mudahale = 'Yellow'; baglanti = 'Yellow'; kopruyok = 'Yellow'; bilinmiyor = 'DarkGray' }
  $kodlar = foreach ($site in Get-Siteler) {
    $o = & $SiteKontrol $site $KopruKod $(if (Test-KopruSitesi $site $alanlar) { $KopruAdres }) ($DNS4 + $DNS6)
    $kod = Get-Hukum $o
    Write-Host ('  {0,-28} {1}' -f $site, $HukumMetni[$kod]) -ForegroundColor $renk[$kod]
    foreach ($satir in @($o.gunluk)) { if ($satir) { Write-Host "      $satir" -ForegroundColor DarkGray } }
    $kod
  }
  Write-Host ''
  Write-Host (Get-GenelDurum $kodlar (Test-Path $YedekDosya) ([bool]$alanlar)).aciklama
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
    <Style x:Key="Ayar" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#B9B8B0"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Odak}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="k" Width="16" Height="16" BorderBrush="#6E7068" BorderThickness="1" CornerRadius="3" VerticalAlignment="Center">
                <Rectangle x:Name="i" Width="8" Height="8" Fill="#8FE388" Visibility="Hidden"/>
              </Border>
              <ContentPresenter VerticalAlignment="Center" Margin="10,5,0,5"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="i" Property="Visibility" Value="Visible"/></Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="k" Property="BorderBrush" Value="#EDEBE3"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="k" Property="BorderBrush" Value="#3A3D37"/><Setter Property="Foreground" Value="#8C8E85"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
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
        <CheckBox x:Name="chkBaslat" Style="{StaticResource Ayar}" HorizontalAlignment="Left" Margin="0,12,0,-6" Visibility="Collapsed"/>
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
    'pnlSiteler', 'txtSite', 'txtSiteIpucu', 'btnEkle', 'txtSiteHata', 'txtDns', 'btnDepo', 'chkBaslat') { $ad[$n] = $w.FindName($n) }

  $firca = { param($hex) [Windows.Media.BrushConverter]::new().ConvertFromString($hex) }
  $renk = @{ acik = '#8FE388'; dns = '#FF6B5A'; dpi = '#FF6B5A'; kopruyok = '#F2B84B'; mudahale = '#F2B84B'; baglanti = '#F2B84B'; bilinmiyor = '#8C8E85'
    engel = '#FF6B5A'; cozulemez = '#F2B84B'; yok = '#8C8E85'; gereksiz = '#8FE388' }
  $dugmeYazisi = @{ Kur = 'Engeli kaldır'; Kopru = 'Engeli kaldır'; Kaldir = 'Eski DNS ayarına dön' }

  $discordAcici = Join-Path $env:LOCALAPPDATA 'Discord\Update.exe'

  # Pencerenin değişen durumu. İşleyiciler bu tabloyu değiştirir (kapsam sorunu olmasın).
  $G = @{
    siteler = [Collections.ArrayList]@(Get-Siteler); satir = @{}; hukum = @{}; gunluk = @{}; sunucular = @()
    isler = [Collections.ArrayList]@(); sira = @{}; surec = $null; islem = $null; durum = $null; mesaj = $null; yeniKuruldu = $false; tekrar = 0; sonDeneme = Get-Date
  }
  $havuz = [runspacefactory]::CreateRunspacePool(1, 6); $havuz.Open()
  $nabiz = New-Object Windows.Media.Animation.DoubleAnimation(1, 0.25, [TimeSpan]::FromMilliseconds(650))
  $nabiz.AutoReverse = $true; $nabiz.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
  $ad.btnDepo.Content = "v$Surum · GitHub"

  $basligiYaz = {
    param($baslik, $aciklama, $hex, [bool]$bekliyor)
    $ad.txtDurum.Text = $baslik; $ad.txtAciklama.Text = $aciklama; $ad.kare.Fill = & $firca $hex
    $ad.kare.BeginAnimation([Windows.UIElement]::OpacityProperty, $(if ($bekliyor) { $nabiz } else { $null }))
    if ($bekliyor) { $ad.btnAna.IsEnabled = $false; $ad.btnIkincil.IsEnabled = $false; $ad.btnYenile.IsEnabled = $false; $ad.chkBaslat.IsEnabled = $false }
  }

  $basligiGuncelle = {
    $kopru = Test-Path $KopruDosya
    $kodlar = @($G.siteler | ForEach-Object { $G.hukum[$_] })
    $d = Get-GenelDurum $kodlar (Test-Path $YedekDosya) $kopru
    $G.durum = $d
    $aciklama = $d.aciklama
    if ($G.mesaj) { $aciklama = $G.mesaj; $G.mesaj = $null }
    elseif ($G.yeniKuruldu -and $d.kod -eq 'acik') { $aciklama = 'Engel kalktı. Discord ya da tarayıcı açıksa tamamen kapatıp yeniden aç.' }
    # Hiçbir yöntem tutmadıysa ne olduğu ekran görüntüsünde de okunsun.
    $tutmayan = @($G.siteler | Where-Object { $G.hukum[$_] -eq 'baglanti' -and $G.gunluk[$_] })[0]
    if ($d.kod -eq 'cozulemez' -and $tutmayan) { $aciklama += "`n" + (($G.gunluk[$tutmayan] -replace ('^' + [regex]::Escape($tutmayan) + ' ')) -join ' · ') }
    & $basligiYaz $d.baslik $aciklama $renk[$d.kod] $false
    $ad.btnAna.IsEnabled = $true; $ad.btnIkincil.IsEnabled = $true; $ad.btnYenile.IsEnabled = $true
    # Köprü çalışan bir programdır, başlaması gerekir. DNS kalıcıdır: orada kutu yalnızca pencereyi açar, isteyene.
    $pencereBaslar = Test-Baslangic $PencereBaslangic
    $ad.chkBaslat.Visibility = if ($kopru -or $pencereBaslar -or (Test-Path $YedekDosya)) { 'Visible' } else { 'Collapsed' }
    $ad.chkBaslat.IsEnabled = $true
    $ad.chkBaslat.IsChecked = $pencereBaslar -or ($kopru -and (Test-Baslangic))
    $ad.chkBaslat.Content = 'Bilgisayarla başlat' + $(if (-not $kopru) { ' (isteğe bağlı, DNS ayarı zaten kalıcı)' } elseif (-not $ad.chkBaslat.IsChecked) { " (kapalı: önce Barkidpi'yi aç)" })
    $ad.btnAna.Visibility = if ($d.ana) { 'Visible' } else { 'Collapsed' }
    if ($d.ana) { $ad.btnAna.Content = if ($kodlar -contains 'kopruyok') { 'Köprüyü yeniden başlat' } else { $dugmeYazisi[$d.ana] } }
    $ad.btnIkincil.Visibility = if ($d.ikincil) { 'Visible' } else { 'Collapsed' }
    if ($d.ikincil) { $ad.btnIkincil.Content = if ($d.kod -eq 'gereksiz') { "Yine de temiz DNS'e geç" } elseif ($kopru) { 'Köprüyü kaldır, eski ayara dön' } else { $dugmeYazisi[$d.ikincil] } }
    $ad.btnDiscord.Visibility = if ($G.yeniKuruldu -and $d.kod -eq 'acik' -and (Get-Process Discord -ErrorAction SilentlyContinue) -and (Test-Path $discordAcici)) { 'Visible' } else { 'Collapsed' }
    $bizim = $G.sunucular.Count -and -not ($G.sunucular | Where-Object { $_ -notin ($DNS4 + $DNS6) })
    $ad.txtDns.Text = if ($bizim) { 'DNS  Google + Quad9' } elseif ($kopru -and -not $G.sunucular.Count) { 'KÖPRÜ AÇIK' } elseif ($G.sunucular.Count) { 'DNS  ' + (($G.sunucular | Select-Object -First 2) -join '  ') + $(if ($G.sunucular.Count -gt 2) { "  +$($G.sunucular.Count - 2)" }) } else { '' }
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
      $null = $ps.AddScript($SiteKontrol.ToString()).AddArgument($site).AddArgument($KopruKod)
      $null = $ps.AddArgument($(if (Test-KopruSitesi $site @(Get-KopruAlanlari)) { $KopruAdres } else { '' })).AddArgument([string[]]($DNS4 + $DNS6))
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
    if ($islem -eq 'Kopru') {   # köprü adresi kendisi sorduğu için DNS'i bozuk siteleri de açar
      $kopruSiteleri = @($G.siteler | Where-Object { $G.hukum[$_] -in 'dpi', 'dns', 'kopruyok' })
      if ($kopruSiteleri) { $arg += ' -Siteler ' + ($kopruSiteleri -join ',') }
    }
    try { $G.surec = Start-Process powershell -Verb RunAs -WindowStyle Hidden -PassThru -ArgumentList $arg }
    catch { $G.mesaj = 'Yönetici izni verilmedi, hiçbir şey değişmedi.'; & $basligiGuncelle; return }
    $G.islem = $islem
    & $basligiYaz 'AYARLANIYOR' $(switch ($islem) { 'Kur' { 'Temiz DNS ayarlanıyor…' } 'Kaldir' { 'Eski ayar geri yükleniyor…' } { $_ -like 'Baslangic*' } { 'Başlangıç ayarı değişiyor…' } default { 'Köprü kuruluyor…' } }) '#8C8E85' $true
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
        if ($olgu -and -not $olgu.kopruVar) { $G.sunucular = @($olgu.sunucular) }
        $G.hukum[$is.site] = Get-Hukum $olgu; $G.gunluk[$is.site] = @($olgu.gunluk | Where-Object { $_ })
        & $satiriYaz $is.site $G.hukum[$is.site]
      }
      if ($biten -and -not $G.isler.Count -and -not $G.surec) { & $basligiGuncelle; $G.sonDeneme = Get-Date }
      # Bilgisayar yeni açıldıysa ağ geç gelir: bağlantı yoksa birkaç kez kendisi yeniden dener.
      if ($G.durum.kod -eq 'yok' -and -not $G.isler.Count -and -not $G.surec -and $G.tekrar -lt 6 -and $G.sonDeneme.AddSeconds(8) -lt (Get-Date)) { $G.tekrar++; & $kontrolBaslat }
      if ($G.surec -and $G.surec.HasExited) {
        $kod = -1; try { $kod = $G.surec.ExitCode } catch {}
        $G.surec = $null
        if ($G.islem -like 'Baslangic*') {
          if ($kod -ne 0) { $G.mesaj = 'Başlangıç ayarı değiştirilemedi.' }
          & $basligiGuncelle; return
        }
        $G.yeniKuruldu = ($G.islem -ne 'Kaldir' -and $kod -eq 0)
        $G.sunucular = @()
        if ($G.islem -eq 'Kopru' -and $kod -eq 0) { Start-Kopru }   # yönetici olarak değil, bu kullanıcıyla
        if ($kod -ne 0) {
          $G.mesaj = if ($kod -notin 1, 3) { 'Yönetici işlemi çalışmadı. Klasör ağ sürücüsündeyse yerel diske (ör. Masaüstü) taşıyıp tekrar dene.' }
          elseif ($G.islem -eq 'Kaldir') { 'Eski ayara tam dönülemedi. Kayıtlar duruyor, tekrar dene.' }
          elseif ($G.islem -ne 'Kur' -and $kod -eq 1) { 'Köprü kurulamadı, önceki ayarın duruyor. 53 ya da 443 kapısını kullanan başka bir program olabilir.' }
          elseif ($G.islem -ne 'Kur') { "Köprü kurulamadı ve izi kaldı: 'Köprüyü kaldır, eski ayara dön'e bas." }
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
  $ad.btnYenile.Add_Click({ $G.yeniKuruldu = $false; & $kopruyuUyandir; & $kontrolBaslat })
  $ad.chkBaslat.Add_Click({
      $acik = [bool]$ad.chkBaslat.IsChecked; $kopru = Test-Path $KopruDosya
      if (-not $kopru -or -not $acik) {   # kullanıcının kendi listesi: yönetici izni gerekmez
        try { Set-Baslangic $acik $PencereBaslangic $PSCommandPath } catch { $G.mesaj = 'Başlangıç ayarı değiştirilemedi.' }
      }
      if ($kopru -and $acik -ne (Test-Baslangic)) { & $yetkiliBaslat $(if ($acik) { 'BaslangicAc' } else { 'BaslangicKapat' }) } else { & $basligiGuncelle }
    })
  $ad.btnEkle.Add_Click({ & $siteEkle })
  $ad.btnDepo.Add_Click({ Start-Process $Depo })
  $ad.txtSite.Add_KeyDown({ if ($_.Key -eq 'Return') { & $siteEkle } })
  $ad.txtSite.Add_TextChanged({
      $ad.txtSiteIpucu.Visibility = if ($ad.txtSite.Text) { 'Collapsed' } else { 'Visible' }
      if ($ad.txtSite.Text) { $ad.txtSiteHata.Visibility = 'Collapsed' }
    })
  $ad.btnDiscord.Add_Click({
      Get-Process Discord -ErrorAction SilentlyContinue | Stop-Process -Force
      Start-Process $discordAcici -ArgumentList '--processStart', 'Discord.exe'
      $ad.btnDiscord.Visibility = 'Collapsed'
    })
  # Bilgisayarla başlamıyorsa ya da kapanmışsa, pencereyi açmak köprüyü başlatmaya yeter (yönetici izni gerekmez).
  $kopruyuUyandir = { if ((Test-Path $KopruDosya) -and -not (Test-KopruCalisiyor)) { Start-Kopru } }
  # Klasör taşındıysa başlangıç kaydı yeni yeri göstersin.
  if (Test-Baslangic $PencereBaslangic) { try { Set-Baslangic $true $PencereBaslangic $PSCommandPath } catch {} }
  $w.Add_ContentRendered({ & $kopruyuUyandir; & $kontrolBaslat; $zaman.Start() })
  $w.Add_Closed({
      $zaman.Stop()
      # Kurulum sürerken kapatıldıysa köprü yine de başlasın.
      if ($G.surec -and $G.islem -eq 'Kopru' -and $G.surec.WaitForExit(30000) -and $G.surec.ExitCode -eq 0) { Start-Kopru }
      foreach ($is in @($G.isler)) { $null = $is.ps.BeginStop($null, $null) }
      $null = $havuz.BeginClose($null, $null)
    })

  foreach ($site in @($G.siteler)) { & $satirEkle $site }
  $null = $w.ShowDialog()
}

# ---------------------------------------------------------------- giriş

function Start-Barkidpi {
  if ($Islem -eq 'Pencere') {   # Barkidpi.cmd: Windows bu betiğe izin veriyorsa pencereyi açar, vermiyorsa .cmd nedenini yazar
    try { Add-Type -AssemblyName PresentationFramework -ErrorAction Stop; $null = [Windows.Visibility]::Visible; Start-Gizli $PSCommandPath; exit 0 } catch { exit 5 }
  }
  if ($Islem -eq 'Baslat') { if (Test-Path $KopruDosya) { Start-Kopru } else { Start-Gizli $PSCommandPath }; exit 0 }   # oturum açılınca
  if ($Islem -eq 'KopruCalis') { Invoke-KopruCalis; exit 0 }
  if ($Islem -in 'Kur', 'Kopru', 'Kaldir', 'BaslangicAc', 'BaslangicKapat') {
    # DNS ayarı yönetici izni ister: gerekirse kendini yönetici olarak yeniden açar.
    if (-not (Test-Yonetici)) {
      # Yönetici komutuna yalnızca alan adı biçimindeki siteler geçer.
      $temizSiteler = @($Siteler -split ',' | ForEach-Object { ConvertTo-AlanAdi $_ } | Where-Object { $_ })
      if ($Islem -eq 'Kopru' -and -not $temizSiteler) { Write-Host 'Site adresi böyle yazılır: ornek.com' -ForegroundColor Red; exit 1 }
      $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" {1}{2}{3}' -f $PSCommandPath, $Islem, $(if ($Sessiz) { ' -Sessiz' }), $(if ($temizSiteler) { ' -Siteler ' + ($temizSiteler -join ',') })
      try {
        $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList $arg
        if ($p.ExitCode -eq 0 -and $Islem -eq 'Kopru') { Start-Kopru }
        exit $p.ExitCode
      }
      catch { Write-Host 'Yönetici izni verilmedi, hiçbir şey değişmedi.' -ForegroundColor Red; exit 2 }
    }
    # Aynı anda iki Kur/Kaldır yedeği karıştırmasın.
    $kilit = New-Object Threading.Mutex($false, 'Global\Barkidpi')
    $bende = $false
    try { $bende = $kilit.WaitOne(0) } catch [Threading.AbandonedMutexException] { $bende = $true }
    if (-not $bende) { Write-Host 'Başka bir Barkidpi işlemi sürüyor.' -ForegroundColor Red; exit 1 }
    $kod = 0
    if ($Islem -eq 'Kaldir') {
      $kod = [Math]::Max([int](Uninstall-Kopru), [int](Uninstall-Barkidpi))
      try { Set-Baslangic $false $PencereBaslangic } catch { Write-Host $_.Exception.Message -ForegroundColor Red }
    } elseif ($Islem -like 'Baslangic*') {
      if (Test-Path $KopruDosya) { try { Copy-KopruBetik; Set-Baslangic ($Islem -eq 'BaslangicAc') } catch { Write-Host $_.Exception.Message -ForegroundColor Red; $kod = 1 } }
      else { Write-Host 'Köprü kurulu değil. DNS ayarı kalıcıdır, bilgisayarla başlaması gerekmez; pencere açılsın istersen kutuyu pencerede işaretle.' }
    } elseif ($Islem -eq 'Kopru') {
      $kod = Install-Kopru ($Siteler -split ',')
      if ($kod -eq 0) { Write-Host 'Köprüyü başlatmak için Barkidpi penceresini bir kez aç (zaten çalışıyorsa gerekmez).' }
    } else { $kod = Install-Barkidpi }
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
