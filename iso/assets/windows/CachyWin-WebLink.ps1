# CachyWin v41 - crea sul desktop un collegamento a una pagina web (Proxmox, NAS, router...). Si apre nel browser predefinito.
#   senza parametri: finestra con nome e indirizzo      -Name "NAS" -Url https://192.168.1.10:5001: senza domande
param([string]$Name, [string]$Url, [string]$Folder = [Environment]::GetFolderPath('Desktop'))
$ErrorActionPreference = 'Stop'

function New-WebLink([string]$name, [string]$url) {
  $url = $url.Trim()
  if ($url -and $url -notmatch '^[A-Za-z][A-Za-z0-9+.-]*://') { $url = "http://$url" }
  $u = $null
  if (-not [Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -notin 'http', 'https' -or -not $u.Host) { throw 'Indirizzo non valido: scrivere per esempio https://192.168.1.10:8006' }
  $name = ($name -replace '[\\/:*?"<>|\x00-\x1f]', ' ').Trim(' .')
  if (-not $name) { $name = $u.Host }
  $file = Join-Path $Folder "$name.url"
  if (Test-Path -LiteralPath $file) { throw "Sul desktop c'e' gia' un collegamento `"$name`": scegliere un altro nome" }
  # AbsoluteUri e' ASCII, senza a capo. L'icona e' il mappamondo di Windows.
  [IO.File]::WriteAllText($file, "[InternetShortcut]`r`nURL=$($u.AbsoluteUri)`r`nIconFile=$env:SystemRoot\System32\shell32.dll`r`nIconIndex=14`r`n", [Text.Encoding]::ASCII)
  $file
}

if ($Url) { try { New-WebLink $Name $Url; exit 0 } catch { "ERRORE: $($_.Exception.Message)"; exit 1 } }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$f = New-Object Windows.Forms.Form -Property @{ Text = 'Crea collegamento Web'; ClientSize = '400,150'; FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false
  StartPosition = 'CenterScreen'; TopMost = $true; Font = (New-Object Drawing.Font 'Segoe UI', 9) }
$y = 18
$box = foreach ($t in 'Nome', 'Indirizzo') {
  $f.Controls.Add((New-Object Windows.Forms.Label -Property @{ Text = $t; Location = "14,$($y + 3)"; Size = '70,20' }))
  $b = New-Object Windows.Forms.TextBox -Property @{ Location = "90,$y"; Size = '294,24'; AccessibleName = $t }
  $f.Controls.Add($b); $b; $y += 36
}
$ok = New-Object Windows.Forms.Button -Property @{ Text = 'Crea'; Location = '204,106'; Size = '86,28' }
$no = New-Object Windows.Forms.Button -Property @{ Text = 'Annulla'; Location = '298,106'; Size = '86,28'; DialogResult = 'Cancel' }
$ok.Add_Click({ try { $null = New-WebLink $box[0].Text $box[1].Text; $f.Close() } catch { [void][Windows.Forms.MessageBox]::Show($f, $_.Exception.Message, $f.Text, 'OK', 'Warning') } })
$f.Controls.AddRange(@($ok, $no)); $f.AcceptButton = $ok; $f.CancelButton = $no
$f.Add_Shown({ $f.Activate() })
[void]$f.ShowDialog()
