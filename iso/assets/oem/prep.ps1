$ram = 'X:\Windows\Temp\unattend.xml'
$log = 'X:\Windows\Temp\prep.log'
$tpl = 'X:\sources\oem\autounattend.tpl'
$x = [IO.File]::ReadAllText($tpl, (New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText($ram, ($x -replace '__DISK__','0' -replace '__PART__','3'), (New-Object Text.UTF8Encoding($false)))

function W($m) { "$([DateTime]::Now.ToString('s')) $m" | Out-File $log -Append -Encoding utf8 }
W 'prep.ps1 start (default 0/3 written)'

try {
  $L = 'WIN11'
  $t = Get-Partition -EA SilentlyContinue | Where-Object { (Get-Volume -Partition $_ -EA SilentlyContinue).FileSystemLabel -eq $L } | Select-Object -First 1
  if ($t) {
    $targetDiskNum = $t.DiskNumber
    W "found WIN11 on disk $targetDiskNum part $($t.PartitionNumber)"
  } else {
    $d = Get-Disk | Where-Object { ($_.BusType -ne 'USB') -and ($_.PartitionStyle -eq 'RAW' -or $_.NumberOfPartitions -eq 0) } | Sort-Object Size -Descending | Select-Object -First 1
    if (-not $d) {
      $d = Get-Disk | Where-Object { $_.PartitionStyle -eq 'RAW' -or $_.NumberOfPartitions -eq 0 } | Sort-Object Size -Descending | Select-Object -First 1
    }
    if (-not $d) { W 'NESSUN TARGET'; exit 0 }
    $targetDiskNum = $d.Number
    W "target disk $targetDiskNum (size=$($d.Size))"
  }

  # Offline all other non-target fixed disks
  $others = Get-Disk | Where-Object { $_.Number -ne $targetDiskNum -and -not $_.IsReadOnly }
  if ($others) {
    $dp = @()
    foreach ($od in $others) {
      $dp += "select disk $($od.Number)"
      $dp += "offline disk"
    }
    $dpFile = 'X:\Windows\Temp\dp_off.txt'
    $dp | Set-Content $dpFile -Encoding ASCII
    diskpart /s $dpFile | Out-Null
    W ("altri dischi offline: " + (($others | Select-Object -ExpandProperty Number) -join ','))
  } else {
    W 'altri dischi offline: nessuno'
  }

  if (-not $t) {
    $d = Get-Disk -Number $targetDiskNum
    if ($d.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $targetDiskNum -PartitionStyle GPT }
    else { Clear-Disk -Number $targetDiskNum -RemoveData -RemoveOEM -Confirm:$false }
    $e = New-Partition -DiskNumber $targetDiskNum -Size 100MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
    Format-Volume -Partition $e -FileSystem FAT32 -NewFileSystemLabel System -Confirm:$false | Out-Null
    New-Partition -DiskNumber $targetDiskNum -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' | Out-Null
    $t = New-Partition -DiskNumber $targetDiskNum -UseMaximumSize -AssignDriveLetter
    W "created part $($t.PartitionNumber)"
  }

  Format-Volume -Partition $t -FileSystem NTFS -NewFileSystemLabel $L -Confirm:$false -Force | Out-Null
  W 'formatted ok'

  $partNum = $t.PartitionNumber
  [IO.File]::WriteAllText($ram, ($x -replace '__DISK__',"$targetDiskNum" -replace '__PART__',"$partNum"), (New-Object Text.UTF8Encoding($false)))
  W "unattend scritto (DiskID=$targetDiskNum PartitionID=$partNum)"

  $t = Get-Partition -DiskNumber $targetDiskNum -PartitionNumber $partNum
  if ($t.DriveLetter) {
    Copy-Item $log "$($t.DriveLetter):\prep.log" -Force -EA SilentlyContinue
  }
} catch {
  W "ERR: $($_.Exception.Message)"
}
exit 0