<#
  Siteyi üretir: sablon.html ve kod-sablon.html içindeki {{...}} yerlerini gerçek koddan doldurur, docs/ klasörüne yazar.
  Sayfadaki kod, boyut, dosya sayısı ve özet yayınlanan zip'ten gelir; zip ile depo farklıysa durur.
  Kullanım: powershell -ExecutionPolicy Bypass -File site\uret.ps1 -Zip <GitHub'dan inen Barkidpi.zip>
  Yeni sürümde $Surum'u, sablon.html'deki satır aralıklarını ve virüs taraması tarihini güncelle.
#>
param([Parameter(Mandatory)][string]$Zip)
$ErrorActionPreference = 'Stop'
$Surum = 'v3.0'

$Kok = Split-Path $PSScriptRoot
$Depo = 'https://github.com/larrylaffer0623/Barkidpi'
git -C $Kok diff --quiet $Surum -- Barkidpi.ps1 Barkidpi.cmd
if ($LASTEXITCODE -ne 0) { throw "Barkidpi.ps1 / .cmd $Surum etiketinden farklı: site yanlış kodu gösterirdi." }

$ZipBayt = (Get-Item $Zip).Length
$Sha = (Get-FileHash $Zip -Algorithm SHA256).Hash.ToLower()
Add-Type -AssemblyName System.IO.Compression.FileSystem
$arsiv = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Zip))
try {
  $icerik = @($arsiv.Entries | Where-Object Name)
  if (Compare-Object @($icerik.Name) 'Barkidpi.cmd', 'Barkidpi.ps1', 'LICENSE', 'README.md') { throw "Zip'in içindekiler değişmiş: $($icerik.Name -join ', ')" }
  foreach ($g in $icerik | Where-Object Name -like 'Barkidpi.*') {
    $o = $g.Open(); $h = (Get-FileHash -InputStream $o).Hash; $o.Dispose()
    if ($h -ne (Get-FileHash (Join-Path $Kok $g.Name)).Hash) { throw "$($g.Name) zip'tekinden farklı" }
  }
} finally { $arsiv.Dispose() }

function Read-Satirlar($ad) { ,([IO.File]::ReadAllText((Join-Path $Kok $ad)).TrimEnd() -split "`r?`n") }
$Dosya = @{ ps1 = Read-Satirlar 'Barkidpi.ps1'; cmd = Read-Satirlar 'Barkidpi.cmd' }

# Yorumların yerini PowerShell'in kendi ayrıştırıcısı bulur (#101110 gibi renkler yorum sanılmaz).
$jeton = $null; $hata = $null
$null = [Management.Automation.Language.Parser]::ParseInput(($Dosya.ps1 -join "`n"), [ref]$jeton, [ref]$hata)
if ($hata) { throw $hata[0].Message }
$Yorum = @{}   # satır no -> yorumun başladığı ve bittiği sütun
foreach ($t in $jeton | Where-Object Kind -eq 'Comment') {
  foreach ($n in $t.Extent.StartLineNumber..$t.Extent.EndLineNumber) {
    $bas = if ($n -eq $t.Extent.StartLineNumber) { $t.Extent.StartColumnNumber - 1 } else { 0 }
    $son = if ($n -eq $t.Extent.EndLineNumber) { $t.Extent.EndColumnNumber - 1 } else { $Dosya.ps1[$n - 1].Length }
    $Yorum[$n] = @($bas, $son)
  }
}
function Format-Metin($m) { [Net.WebUtility]::HtmlEncode($m) }
function Format-Satir($tur, $n, $kimlik) {
  $m = $Dosya[$tur][$n - 1]
  $ic = if ($tur -eq 'ps1' -and $Yorum[$n]) {
    $b, $s = $Yorum[$n]
    (Format-Metin $m.Substring(0, $b)) + '<b>' + (Format-Metin $m.Substring($b, $s - $b)) + '</b>' + (Format-Metin $m.Substring($s))
  } else { Format-Metin $m }
  # Uzun satır sarılınca girintisinin altından devam etsin.
  $gir = $m.Length - $m.TrimStart().Length
  '<span class="s g{0}"{1} data-n="{2}">{3}</span>' -f [Math]::Min($gir, 16), $(if ($kimlik) { " id=`"$kimlik$n`"" }), $n, $ic
}
# "ps1 20-21,59-67" -> kod parçası; aralıklar arasına boşluk girer.
function Format-Parca($tur, $aralik) {
  $html = foreach ($a in $aralik -split ',') {
    $b, $s = $a -split '-'; if (-not $s) { $s = $b }
    if ([int]$b -lt 1 -or [int]$s -lt [int]$b -or [int]$s -gt $Dosya[$tur].Count) { throw "Satır aralığı yanlış: $tur $a" }
    '<code>' + (-join ([int]$b..[int]$s | ForEach-Object { Format-Satir $tur $_ '' })) + '</code>'
  }
  '<pre class="kod">' + (-join $html) + '</pre>'
}

$Deger = @{
  SURUM = $Surum; SHA = $Sha; KB = [Math]::Round($ZipBayt / 1024); SATIR = $Dosya.ps1.Count; CMDSATIR = $Dosya.cmd.Count
  ZIP = "$Depo/releases/download/$Surum/Barkidpi.zip"; DEPO = $Depo; BLOB = "$Depo/blob/$Surum"
  DOSYA = $icerik.Count; TAMPS1 = -join (1..$Dosya.ps1.Count | ForEach-Object { Format-Satir 'ps1' $_ 'L' })
  TAMCMD = -join (1..$Dosya.cmd.Count | ForEach-Object { Format-Satir 'cmd' $_ 'C' })
}
$cikti = foreach ($c in @(@('sablon.html', 'index.html'), @('kod-sablon.html', 'kod.html'))) {
  $h = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $c[0]))
  $h = [regex]::Replace($h, '\{\{KOD (ps1|cmd) ([\d,-]+)\}\}', { param($e) Format-Parca $e.Groups[1].Value $e.Groups[2].Value })
  $h = [regex]::Replace($h, '\{\{([A-Z0-9]+)\}\}', { param($e) $v = $Deger[$e.Groups[1].Value]; if ($null -eq $v) { throw "Bilinmeyen yer: $($e.Value)" }; [string]$v })
  if ($h.Contains('{{')) { throw "$($c[0]) içinde doldurulmamış yer kaldı" }
  @{ yol = "docs\$($c[1])"; html = $h }
}
foreach ($c in $cikti) {
  [IO.File]::WriteAllText((Join-Path $Kok $c.yol), $c.html, (New-Object Text.UTF8Encoding($false)))
  "$($c.yol)  $($c.html.Length) karakter"
}
