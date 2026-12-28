param($Root)
$L='C:\Windows\Temp\oem.log'; $T='C:\Windows\Temp\pkg'; $O='C:\Windows\Temp\pkg-out.txt'
$AD=$T+'\runtime'
$TaskName='OemActivatePostReboot'
$ScriptDst='C:\Windows\Setup\Scripts\oem.ps1'
function W($m){ "$([datetime]::Now) $m" | Out-File $L -Append }
function St {
  for ($k = 0; $k -lt 10; $k++) {
    try {
      $v = (Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' -EA Stop | Select-Object -First 1).LicenseStatus
      if ($null -ne $v) { return $v }
    } catch {}
    Start-Sleep -Seconds 3
  }
  return $null
}
function CleanupOem {
  cmd /c "schtasks /Delete /TN $TaskName /F >nul 2>&1"
  Remove-Item $T -Recurse -Force -EA SilentlyContinue
  Remove-Item $O -Force -EA SilentlyContinue
  Remove-Item 'C:\Windows\Temp\oem_retry_scheduled.flag' -Force -EA SilentlyContinue
  W 'cleanup ok'
}
function RunProv {
  W 'run provisioning tool'
  $exe = Join-Path $T 'oem-provision.exe'
  New-Item -ItemType Directory -Force -Path $AD | Out-Null
  Remove-Item $O -Force -EA SilentlyContinue
  $p = Start-Process -FilePath $exe -ArgumentList "$AD `"$O`"" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(1200000)) { W 'TIMEOUT'; try { $p.Kill() } catch {} }
  W ("rc=" + $p.ExitCode)
  if (Test-Path $O) {
    W ("outlen=" + (Get-Item $O).Length)
    Get-Content $O -Tail 60 -EA 0 | ForEach-Object { W "out: $_" }
  }
}
try {
  if ($env:USERNAME -like '*$' -or $env:USERNAME -eq 'SYSTEM') {
    Start-Sleep -Seconds 15
  }
  $s = St
  W "start status=$s user=$env:USERNAME"
  if ($s -eq 1) {
    W 'already ok'
    CleanupOem
    exit 0
  }
  if (-not (Test-Path (Join-Path $T 'oem-provision.exe'))) {
    $d = (Get-PSDrive -PSProvider FileSystem | Where-Object { (Test-Path -LiteralPath ($_.Root + 'sources\install.swm')) -or (Test-Path -LiteralPath ($_.Root + 'sources\install.esd')) } | Select-Object -First 1).Root
    W "media=$d"
    if ($d) {
      Remove-Item $T -Recurse -Force -EA SilentlyContinue
      Copy-Item "$d\sources\oem\pkg" $T -Recurse -Force -EA Stop
      W ("staged files=" + (Get-ChildItem $T -Recurse -File -EA SilentlyContinue).Count)
    }
  } else {
    W "reusing staged payload=$T"
  }
  try {
    Start-Service sppsvc -EA Stop
    for ($i = 0; $i -lt 10; $i++) { if ((Get-Service sppsvc -EA SilentlyContinue).Status -eq 'Running') { break }; Start-Sleep -Seconds 2 }
    Start-Sleep -Seconds 5
    W 'sppsvc ok'
  } catch { W 'sppsvc ERR' }
  if (-not (Test-Path (Join-Path $T 'oem-provision.exe'))) { W 'ENTRY ASSENTE'; exit 0 }
  RunProv
  $sEnd = St
  W "end status=$sEnd"
  if ($sEnd -eq 1) {
    CleanupOem
  } else {
    $retryFlag = 'C:\Windows\Temp\oem_retry_scheduled.flag'
    if (-not (Test-Path $retryFlag) -and (Test-Path $ScriptDst)) {
      '1' | Out-File $retryFlag -Force
      $tr = "powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File `"$ScriptDst`""
      & schtasks.exe /Create /TN $TaskName /TR $tr /SC ONSTART /RU SYSTEM /RL HIGHEST /F 2>&1 | Out-Null
      W ("scheduled $TaskName (SYSTEM ONSTART) rc=$LASTEXITCODE")
    }
  }
} catch { W "ERR $($_.Exception.Message)" }
exit 0
