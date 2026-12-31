# CachyWin v42 - app predefinite per tipo di file, per tutti gli utenti (docs/SHORTCUTS.md, docs/APPS.md)
# Lo chiamano V30-AutoSetup (primo accesso, dopo i programmi inclusi) e CachyWin-Maintenance (ogni settimana).
# Esito: C:\ProgramData\CachyWin\fileassoc-last.json (lo legge Orbit).
#   testo: Blocco note di WinRust    codice: Zed    immagini: Oculante    audio e video: Screenbox
#   pdf: PDFgear    archivi: NanaZip    web: Helium, avviato da cachywin-helium.exe (v48)
# Il criterio DefaultAssociationsConfiguration vale solo sui PC in dominio, e senza Explorer nessuno lo legge: per l'utente che
# lancia lo script la scelta si scrive anche in UserChoice, come fa Impostazioni, e si controlla chiedendola a Windows.
# Come SYSTEM (manutenzione) quella parte si salta: le scelte fatte dall'utente restano sue.
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$res = [ordered]@{ version = '48.0'; at = (Get-Date).ToString('o'); text = ''; code = ''; image = ''; media = ''; pdf = ''; archive = ''; web = ''; policy = ''; associations = 0; userDefaults = ''; notes = @() }
$wtExe = 'C:\Program Files\wintools\wintools.exe'
$ocExe = 'C:\Program Files\Oculante\oculante.exe'
$zedExp = '%LOCALAPPDATA%\Programs\Zed\Zed.exe'
$zedAny = @(Get-ChildItem 'C:\Users\*\AppData\Local\Programs\Zed\Zed.exe' -EA SilentlyContinue).Count -gt 0

function Set-ProgId([string]$id, [string]$cmd, [string]$icon, [string]$friendly) {
  $k = "HKLM:\SOFTWARE\Classes\$id"
  New-Item -Path "$k\shell\open\command" -Force | Out-Null
  Set-ItemProperty -Path $k -Name '(default)' -Value $friendly
  New-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value $cmd -PropertyType ExpandString -Force | Out-Null
  New-Item -Path "$k\DefaultIcon" -Force | Out-Null
  New-ItemProperty -Path "$k\DefaultIcon" -Name '(default)' -Value $icon -PropertyType ExpandString -Force | Out-Null
}

$map = [ordered]@{}
# 2) Text editor
$tcmd = if (Test-Path $wtExe) { $res.text = 'Blocco note WinRust'; "`"$wtExe`" notepad `"%1`"" } elseif ($zedAny) { $res.text = 'Zed'; "`"$zedExp`" `"%1`"" }
if ($tcmd) {
  Set-ProgId 'CachyWin.Text' $tcmd '%SystemRoot%\System32\imageres.dll,-102' 'Documento di testo'
  foreach ($e in '.txt', '.log', '.ini', '.cfg', '.conf', '.csv', '.nfo', '.reg', '.inf', '.bat', '.cmd') { $map[$e] = 'CachyWin.Text' }
  # anche i gestori classici, cosi' funzionano "Modifica" di .bat/.reg/.inf e "Apri con"
  foreach ($cls in 'txtfile\shell\open\command', 'batfile\shell\edit\command', 'cmdfile\shell\edit\command', 'regfile\shell\edit\command', 'inffile\shell\open\command') {
    $k = "HKLM:\SOFTWARE\Classes\$cls"
    New-Item -Path $k -Force | Out-Null
    New-ItemProperty -Path $k -Name '(default)' -Value $tcmd -PropertyType ExpandString -Force | Out-Null
  }
}
# 3) Code -> Zed
if ($zedAny) {
  Set-ProgId 'CachyWin.Code' "`"$zedExp`" `"%1`"" "`"$zedExp`",0" 'Source File'
  foreach ($e in '.md', '.json', '.toml', '.yml', '.yaml', '.ps1', '.psm1', '.rs', '.py', '.js', '.ts', '.sh', '.lua', '.xml', '.c', '.h', '.cpp', '.go') { $map[$e] = 'CachyWin.Code' }
  $res.code = 'Zed'
}
# 4) Images -> Oculante
if (Test-Path $ocExe) {
  Set-ProgId 'CachyWin.Image' "`"$ocExe`" `"%1`"" "`"$ocExe`",0" 'Image'
  foreach ($e in '.png', '.jpg', '.jpeg', '.bmp', '.gif', '.avif', '.ico', '.tif', '.tiff', '.heic', '.jxl', '.tga', '.qoi') { $map[$e] = 'CachyWin.Image' }
  $res.image = 'Oculante'
}
# 5) App in pacchetto MSIX: il ProgID dei pacchetti dipende solo da pacchetto ed estensione, quindi e' uguale su ogni PC. Qui serve la
# tabella perche' al primo accesso il pacchetto non e' ancora registrato per l'utente (lo e' dall'accesso successivo).
$prov = @(Get-AppxProvisionedPackage -Online -EA SilentlyContinue | ForEach-Object DisplayName)
if ($prov -contains '18496Starpine.Screenbox') {
  $screenbox = @{
    AppXdc9x65s5wqq4spwds188r836w7we0bhr = '.3g2 .3gp2'
    AppX7ftqttz4nwrqkpbmp4nat4qhpxj4mcpa = '.3gp .3gpp'
    AppX31zww5je1mbtjgtzdf90yngkq3v5vzh5 = '.aac .adts'
    AppXq0sb2ges13vab8tep9n28vycc7q4fesn = '.ac3'
    AppXaj6gyveg01d8vdh53a7w2n4cwhg50cn9 = '.aif .aiff'
    AppXp18b3drzw43xe11hp8bvtv3972p6wtdn = '.aifc'
    AppX17bwf8hj52fydfyqper0bjar89121099 = '.ape'
    AppXa6kwxfsnrm7z80sw2r93zkepm3rqe91w = '.asf'
    AppXv27nbhteg730r4jsg9naj21w8bmv7k77 = '.avi'
    AppXs1bnbhq491hpxmjvbrpe04j9htqxy9t4 = '.dts'
    AppXc13f7zk6vv3eak8hezpnvzdbtnbbecqp = '.f4v'
    AppXq93y49pp9c60w68m61pn6t2nqxf7xwep = '.flac'
    AppXravaxz0tpcnt65g6253619p14fvmd53f = '.flv'
    AppX8611rzndcs2806sxjtrfy96yg78p1da3 = '.m2t'
    AppXkv2p9x4qvbpg28p50af39cd3krgr3xt8 = '.m2ts .mts'
    AppXnkffamw4nqq4hmdb51zekpp30bfkq7bc = '.m3u .m3u8'
    AppXfa42apr6xck0hx6f4xp2aredj2p9pq7f = '.m4a'
    AppXnkczrm0pm55htnpjh6dg8tcv71vrf78q = '.m4b'
    AppX6qz2dwva8zs8eqzyckhd8z2thhvppj1r = '.m4v'
    AppXj09pgvzhpyy4tvb8dx3ep9afm1hzr85m = '.mid .midi'
    AppXzn1tqtvkrr2evhgr55q2tzydn6cr4mdp = '.mka'
    AppXbhy8pbfbbpf7sg7g81qzhy3zsntewrr6 = '.mkv'
    AppXq30g28qzhxj1gvcsqgy1xhc9mzgpnmqy = '.mov .qt'
    AppXm7q9zfya6qweyymctfg2gvca390ar6kq = '.mp3'
    AppX71y36gaa5n2r7mepf9vcke8wexgppp8s = '.mp4 .mpg4'
    AppXar4065d6key3bzspene5p3bs3vfhhzvx = '.mpeg .mpg'
    AppXc3dvm6srfq80hran0z0pw22tsmrbn91a = '.mxf'
    AppXk1fcga9g6wvbajd0c3wa5nn4zk91bska = '.oga .ogg'
    AppX0majf3zkgj7hm4xd584zs632c8nrrgx1 = '.ogm'
    AppXj68g2bm825vdphqbz4ar7fd429j56bry = '.ogv'
    AppXn4aj10fzvkn5ytendctq6215y7735e6f = '.opus'
    AppXqawe062q2q805cgk602t5pjdd3771gjk = '.ra'
    AppXcjv538jrss4a00ns168nwattvd0xvts7 = '.rm'
    AppXq57rehepttza40t706wfmr8641gxpd2b = '.rmvb'
    AppX2w2taxbdp3war0ex3gq1ab8ev4sz9y6q = '.spx'
    AppXy66ya7ypym636607zdaws140aenefdc0 = '.vob'
    AppXr4agd59zpk28rxt499qccxsx8xsf50pm = '.wav'
    AppXw78ce77fe242q78krfwfxm7atp36s5aq = '.weba'
    AppXbp881rn3wpyz6h9gjgep9a4prw3af41g = '.webm'
    AppXr3zvp49m4hd3saq5pm8d96zr44z750r2 = '.wm'
    AppXdxb16pe2tm362qp7rdssjphyt1d4sdpq = '.wma'
    AppXzp8zwetfbne831jj4f4jw2j9g848wf3d = '.wmv'
    AppXh8ysjhyrk8cjy7p0yw4tmaez7qfkvead = '.wtv'
    AppXdwsgtvcp38bvz30ask6cyrpne5mqc9vj = '.wv'
    AppXqw5rtmbh4d07dtyktt5a4mgqcfv3pq32 = '.wvc'
  }
  foreach ($k in $screenbox.Keys) { foreach ($e in $screenbox[$k] -split ' ') { $map[$e] = $k } }
  $res.media = 'Screenbox'
} else { $res.notes += 'Screenbox non installato: audio e video restano come sono' }
if ($prov -contains '40174MouriNaruto.NanaZip') {
  foreach ($e in '.7z', '.zip', '.zipx', '.rar', '.tar', '.gz', '.tgz', '.bz2', '.tbz', '.tbz2', '.xz', '.txz', '.zst', '.tzst', '.lz4', '.lzma', '.lzh', '.lha', '.arj', '.cab', '.z', '.br') { $map[$e] = 'AppX6a16cakne8sw1am354gskv4cqb6cygff' }
  $res.archive = 'NanaZip'
} else { $res.notes += 'NanaZip non installato: archivi come sono' }
if (Test-Path 'HKLM:\SOFTWARE\Classes\PdfGear.App.1\shell\open\command') { $map['.pdf'] = 'PdfGear.App.1'; $res.pdf = 'PDFgear' }
else { $res.notes += 'PDFgear non installato: i pdf restano al browser' }
Remove-Item 'HKLM:\SOFTWARE\Classes\CachyWin.Media' -Recurse -Force -EA SilentlyContinue   # MPC-HC, fino alla v41

# 6) Merge with the Helium entries and point the policy at the merged XML
$polKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$cur = (Get-ItemProperty $polKey -EA SilentlyContinue).DefaultAssociationsConfiguration
$xmlOut = Join-Path $root 'DefaultAssoc.xml'
$entries = [ordered]@{}
foreach ($src in @($cur, 'C:\Windows\System32\HeliumDefaultAssoc.xml') | Select-Object -Unique) {
  if ($src -and (Test-Path $src) -and $src -ne $xmlOut) {
    try { foreach ($a in ([xml](Get-Content $src -Raw)).DefaultAssociations.Association) { $entries[$a.Identifier] = @($a.ProgId, $a.ApplicationName) } } catch { $res.notes += "xml $src : $($_.Exception.Message)" }
  }
}
if ((Test-Path $xmlOut) -and $cur -eq $xmlOut) {
  # keep foreign entries (e.g. Helium) that are already in our merged file
  try { foreach ($a in ([xml](Get-Content $xmlOut -Raw)).DefaultAssociations.Association) { if ($a.ProgId -notlike 'CachyWin.*' -and $a.ProgId -notlike 'AppX*' -and -not $entries.Contains($a.Identifier)) { $entries[$a.Identifier] = @($a.ProgId, $a.ApplicationName) } } } catch {}
}
# v48: i link aprono Helium da cachywin-helium.exe, che aggiunge i flag per la memoria (docs/BROWSER.md). Il ProgID e' nostro perche' quello di
# Helium viene riscritto a ogni suo aggiornamento. Se qualcosa manca restano le voci di Helium.
$hs = Join-Path $PSScriptRoot 'CachyWin-Helium.ps1'
if (Test-Path $hs) {
  $res.web = "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hs -Setup | Select-Object -Last 1)"
  if ($res.web -like 'Helium:*') { foreach ($k in @($entries.Keys)) { if ($entries[$k][0] -like 'Helium*') { $entries[$k] = @('CachyWin.Helium', 'Helium') } } }
  else { $res.notes += $res.web }
}
foreach ($k in $map.Keys) { $entries[$k] = @($map[$k], 'CachyWin') }
# v39: machine-wide fallback (HKCR) for extensions with no handler at all (ReviOS stripped .txt & co.): used before
# the policy is applied at first logon and by 'assoc'/cmd start. Existing third-party handlers are left alone.
foreach ($k in $map.Keys) {
  if ($map[$k] -like 'AppX*') { continue }   # esistono solo nel profilo dell'utente
  $ek = "HKLM:\SOFTWARE\Classes\$k"
  $cur0 = (Get-ItemProperty $ek -EA SilentlyContinue).'(default)'
  if (-not $cur0 -or $cur0 -like 'CachyWin.*' -or -not (Test-Path "HKLM:\SOFTWARE\Classes\$cur0")) { New-Item -Path $ek -Force | Out-Null; Set-ItemProperty -Path $ek -Name '(default)' -Value $map[$k] }
}
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$sb.AppendLine('<DefaultAssociations>')
foreach ($k in $entries.Keys) {
  $v = $entries[$k]
  [void]$sb.AppendLine(('  <Association Identifier="{0}" ProgId="{1}" ApplicationName="{2}" />' -f [Security.SecurityElement]::Escape($k), [Security.SecurityElement]::Escape($v[0]), [Security.SecurityElement]::Escape($v[1])))
}
[void]$sb.AppendLine('</DefaultAssociations>')
Set-Content -Path $xmlOut -Value $sb.ToString() -Encoding UTF8 -Force
New-Item -Path $polKey -Force | Out-Null
Set-ItemProperty -Path $polKey -Name DefaultAssociationsConfiguration -Value $xmlOut -Type String -Force
# senza, dopo ogni app installata Windows ignora la scelta e chiede "Come vuoi aprire questo file?"
$pe = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
if (-not (Test-Path $pe)) { New-Item -Path $pe -Force | Out-Null }
Set-ItemProperty -Path $pe -Name NoNewAppAlert -Value 1 -Type DWord -Force
$res.policy = $xmlOut; $res.associations = $entries.Count

# 7) Scelta dell'utente
$me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
if ($me -ne 'S-1-5-18') {
  Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Security.Cryptography; using System.Text;
[ComImport, Guid("4e530b0a-e611-4c77-a3ac-9031d022281b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IAar {
  [PreserveSig] int QueryCurrentDefault([MarshalAs(UnmanagedType.LPWStr)] string q, int type, int level, [MarshalAs(UnmanagedType.LPWStr)] out string id); }
[ComImport, Guid("591209c7-767b-42b2-9fba-44ee4615f2c7")] class Aar { }
public static class CwChoice {
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] public static extern int RegDeleteKeyW(IntPtr k, string s);
  [DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, int f, IntPtr a, IntPtr b);
  public static string Current(string q) { string id; return ((IAar)new Aar()).QueryCurrentDefault(q, q[0] == '.' ? 0 : 1, 1, out id) == 0 ? id : ""; }
  static uint U(byte[] b, int i) { return BitConverter.ToUInt32(b, i); }
  // La firma che Windows controlla: tipo, utente, ProgID e minuto di scrittura
  public static string Hash(string q, string sid, string id, long minute) { unchecked {
    var b = Encoding.Unicode.GetBytes((q + sid + id + minute.ToString("x16") + "User Choice set via Windows User Experience {D18B6DD5-6124-4341-9318-804003BAFA0B}").ToLowerInvariant() + "\0");
    byte[] m; using (var md5 = MD5.Create()) m = md5.ComputeHash(b);
    int n = b.Length / 8; uint h = 0, c = 0, a = (U(m, 0) | 1) + 0x69FB0000u, z = (U(m, 4) | 1) + 0x13DB0000u;
    for (int i = 0; i < n; i++) {
      uint r = U(b, i * 8) + h; r = r * a - 0x10FA9605u * (r >> 16); r = 0x79F8A395u * r + 0x689B6B9Fu * (r >> 16); uint t = 0xEA970001u * r - 0x3C101569u * (r >> 16);
      r = t + U(b, i * 8 + 4); r = r * z - 0x3CE8EC25u * (r >> 16); r = 0x59C3AF2Du * r - 0x2232E0F1u * (r >> 16); h = 0x1EC90001u * r + 0x35BD1EC9u * (r >> 16); c += t + h;
    }
    uint h1 = h, c1 = c; h = 0; c = 0; a = U(m, 0) | 1; z = U(m, 4) | 1;
    for (int i = 0; i < n; i++) {
      uint r = (U(b, i * 8) + h) * a; r = 0xB1110000u * r - 0x30674EEFu * (r >> 16); r = 0x5B9F0000u * r - 0x78F7A461u * (r >> 16); r = 0x12CEB96Du * (r >> 16) - 0x46930000u * r; uint t = 0x1D830000u * r + 0x257E1D83u * (r >> 16);
      r = z * (t + U(b, i * 8 + 4)); r = 0x16F50000u * r - 0x5D8BE90Bu * (r >> 16); r = 0x96FF0000u * r - 0x2C7C6901u * (r >> 16); r = 0x2B890000u * r + 0x7C932B89u * (r >> 16); h = 0x9F690000u * r - 0x405B6097u * (r >> 16); c += t + h;
    }
    var o = new byte[8]; BitConverter.GetBytes(h1 ^ h).CopyTo(o, 0); BitConverter.GetBytes(c1 ^ c).CopyTo(o, 4); return Convert.ToBase64String(o);
  } }
}
'@
  $cu = [Microsoft.Win32.Registry]::CurrentUser; $bad = @()
  foreach ($q in $entries.Keys) {
    $id = $entries[$q][0]
    if ([CwChoice]::Current($q) -eq $id) { continue }
    $k = if ($q[0] -eq '.') { "Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$q" } else { "Software\Microsoft\Windows\Shell\Associations\UrlAssociations\$q" }
    try {
      # UserChoice vieta di scriverci sopra ma non di toglierla
      foreach ($n in 'UserChoiceLatest\ProgId', 'UserChoiceLatest', 'UserChoice') { $null = [CwChoice]::RegDeleteKeyW([IntPtr]::new(-2147483647), "$k\$n") }
      $now = [DateTime]::UtcNow; if ($now.Second -ge 58) { Start-Sleep -Milliseconds 2100; $now = [DateTime]::UtcNow }   # firma e chiave nello stesso minuto
      $ft = $now.ToFileTimeUtc(); $ft -= $ft % 600000000
      $w = $cu.CreateSubKey("$k\UserChoice"); $w.SetValue('Hash', [CwChoice]::Hash($q, $me, $id, $ft)); $w.SetValue('ProgId', $id); $w.Close()
    } catch { $res.notes += "$q : $($_.Exception.Message)" }
    if ([CwChoice]::Current($q) -ne $id) { $bad += $q }
  }
  [CwChoice]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
  $res.userDefaults = "$($entries.Count - $bad.Count)/$($entries.Count)"
  if ($bad) { $res.notes += "scelta utente non accettata: $($bad -join ' ')" }
}

try { $res | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $root 'fileassoc-last.json') -Encoding UTF8 -Force } catch {}
$res
