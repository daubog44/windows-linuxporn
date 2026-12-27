# CachyWin v44 - Windows PowerShell 5.1 profile (Documents\WindowsPowerShell\profile.ps1, all hosts)
# Kept tiny so WezTerm/Zed terminals open instantly; uses the Rust CLI pack in C:\Program Files\CachyWin\bin.

# --- PSReadLine (2.0 ships with Windows): history search on Up/Down, menu completion on Tab, no beep ---
if (Get-Module PSReadLine) {   # loaded by the interactive console; skipped (no module scan) in -Command runs
  Set-PSReadLineOption -EditMode Windows -BellStyle None -HistoryNoDuplicates -HistorySearchCursorMovesToEnd
  Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
  Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
  Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
  Set-PSReadLineKeyHandler -Key Ctrl+d -Function DeleteCharOrExit
}

# --- UTF-8 everywhere (git, rg, bat and WSL output render correctly) ---
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

# --- Short helpers (native PowerShell aliases like ls/cat stay untouched, scripts keep working) ---
if (Test-Path 'C:\Program Files\CachyWin\bin\eza.exe') {
  function ll { eza -la --group-directories-first --git @args }
  function lt { eza --tree --level=2 --group-directories-first @args }
}
function .. { Set-Location .. }
function ... { Set-Location ..\.. }
function which($name) { Get-Command $name -All -EA SilentlyContinue | Select-Object -ExpandProperty Source -EA SilentlyContinue }
function e { param([string]$Path = '') if ($Path) { Start-Process notepad -ArgumentList ('"{0}"' -f $Path) } else { Start-Process notepad } }   # quick edit (WinRust Notepad)
if (Test-Path "$env:LOCALAPPDATA\Programs\Zed\bin\zed.exe") {
  Set-Alias zed "$env:LOCALAPPDATA\Programs\Zed\bin\zed.exe"        # `zed .` opens the folder in Zed
}

# --- Prompt: Starship (~\.config\starship.toml). Its init script is kept in a file, renewed when starship.exe changes: starting
#     starship.exe twice at every shell start is what makes the documented one-liner slow. Even so the first prompt costs ~0.4 s more
#     (docs/SHELL.md), but it is on in every interactive console. User variable CACHYWIN_STARSHIP=0 turns it off. ---
$starship = 'C:\Program Files\Starship\starship.exe'
# PSReadLine is loaded only by an interactive console: -Command and -File runs skip the prompt altogether
if ($env:CACHYWIN_STARSHIP -ne '0' -and $Host.Name -eq 'ConsoleHost' -and (Get-Module PSReadLine) -and [IO.File]::Exists($starship)) {
  $init = "$env:LOCALAPPDATA\CachyWin\starship-init.ps1"
  if ([IO.File]::GetLastWriteTimeUtc($init) -lt [IO.File]::GetLastWriteTimeUtc($starship)) {
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($init))
    [IO.File]::WriteAllText($init, ((& $starship init powershell --print-full-init) -join "`n"), [Text.UTF8Encoding]::new($true))
    [IO.File]::SetLastWriteTimeUtc($init, [DateTime]::UtcNow)
  }
  . $init
  return
}

# --- Plain prompt: path + git branch (read from .git/HEAD, no git.exe call -> no delay) ---
function prompt {
  $branch = $null; $d = Get-Item -LiteralPath (Get-Location).ProviderPath -EA SilentlyContinue
  while ($d) {
    $head = Join-Path $d.FullName '.git\HEAD'
    if (Test-Path -LiteralPath $head) { $h = Get-Content -LiteralPath $head -TotalCount 1; $branch = if ($h -match 'ref: refs/heads/(.+)') { $Matches[1] } elseif ($h.Length -ge 7) { $h.Substring(0, 7) } else { $h }; break }
    $d = $d.Parent
  }
  $loc = $executionContext.SessionState.Path.CurrentLocation.Path.Replace($HOME, '~')
  Write-Host $loc -NoNewline -ForegroundColor Cyan
  if ($branch) { Write-Host " ($branch)" -NoNewline -ForegroundColor Magenta }
  "`n> "
}
