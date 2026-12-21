param(
  [ValidateSet('Enable','Disable','Status')]
  [string]$Mode = 'Status'
)

switch ($Mode) {
  'Enable' {
    & sc.exe config Spooler start= auto | Out-Null
    & net.exe start Spooler 2>&1 | Out-Null
    Write-Output 'Print Spooler ABILITATO e avviato: ora puoi collegare e usare la stampante da Impostazioni.'
  }
  'Disable' {
    & net.exe stop Spooler 2>&1 | Out-Null
    & sc.exe config Spooler start= disabled | Out-Null
    Write-Output 'Print Spooler DISABILITATO (0 MB RAM in idle).'
  }
  'Status' {
    Get-Service Spooler | Select-Object Name,Status,StartType | Format-Table -AutoSize
  }
}
