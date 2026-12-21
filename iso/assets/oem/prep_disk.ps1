$L='WIN11'; $log='C:\prep.log'
function W($m){ "$([DateTime]::Now.ToString('s')) $m" | Out-File $log -Append }
try {
  $t = Get-Partition -EA SilentlyContinue | Where-Object { (Get-Volume -Partition $_ -EA SilentlyContinue).FileSystemLabel -eq $L }
  if (-not $t) {
    $d = Get-Disk | Where-Object { $_.PartitionStyle -eq 'RAW' -or $_.NumberOfPartitions -eq 0 } | Sort-Object Size -Descending | Select-Object -First 1
    if ($d) {
      W "blank disk $($d.Number): creating"
      if ($d.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $d.Number -PartitionStyle GPT }
      else { Clear-Disk -Number $d.Number -RemoveData -RemoveOEM -Confirm:$false }
      $e = New-Partition -DiskNumber $d.Number -Size 100MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
      Format-Volume -Partition $e -FileSystem FAT32 -NewFileSystemLabel System -Confirm:$false | Out-Null
      New-Partition -DiskNumber $d.Number -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' | Out-Null
      $t = New-Partition -DiskNumber $d.Number -UseMaximumSize
      W "created $($t.PartitionNumber)"
    }
  } else {
    W "found $($t.PartitionNumber) on disk $($t.DiskNumber)"
  }
  if ($t) {
    if ($t.PartitionNumber -ne 3) { W "WARN: got $($t.PartitionNumber), atteso 3" }
    Format-Volume -Partition $t -FileSystem NTFS -NewFileSystemLabel $L -Confirm:$false -Force | Out-Null
    W 'formatted'
  } else {
    W 'NESSUN TARGET'
  }
} catch {
  W "ERR: $($_.Exception.Message)"
}
exit 0
