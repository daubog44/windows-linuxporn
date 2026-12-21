param($Root)
$L='C:\Windows\Temp\oem_act.log'
function W($m){ "$([datetime]::Now) $m" | Out-File $L -Append }
try{
 $s=(Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL'|Select -First 1).LicenseStatus
 W "start status=$s root=$Root"
 if($s -eq 1){ W 'gia attivo'; exit 0 }
 $e='C:\Windows\Setup\Scripts\oem.ps1'
 if(Test-Path $e){
   & powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $e
   W "rc=$LASTEXITCODE"
 }
 W ("end status=" + (Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL'|Select -First 1).LicenseStatus)
}catch{ W "ERR $($_.Exception.Message)" }
exit 0
