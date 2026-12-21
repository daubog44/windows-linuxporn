# Sync local repo C:\Users\daubog44\CachyWin -> Proxmox bare /root/cachywin.git
# and fast-forward the live working clone /root/cachywin-repo (real git repo, origin = /root/cachywin.git)
$ErrorActionPreference='Continue'
$repo = Split-Path -Parent $PSScriptRoot
$git = (Get-Command git -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $git) { $git = 'C:\Users\daubog44\.tools\MinGit\cmd\git.exe' }
$env:GIT_SSH_COMMAND = 'ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no'
$remote = 'root@192.168.0.200:/root/cachywin.git'
$branch = (& $git -C $repo symbolic-ref --short HEAD).Trim()
$pushOut = & $git -C $repo push $remote "refs/heads/${branch}:refs/heads/${branch}" 2>&1
$pushOut | ForEach-Object { Write-Host ("$_") }
if ($LASTEXITCODE -ne 0) { Write-Host "SYNC_WARN branch push rc=$LASTEXITCODE (git pull/rebase locally first?)" }
& $git -C $repo push $remote '+refs/tags/*:refs/tags/*' 2>&1 | Out-Null
ssh.exe -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no root@192.168.0.200 "git -C /root/cachywin-repo fetch origin --force --tags >/dev/null 2>&1 && (git -C /root/cachywin-repo merge --ff-only origin/$branch >/dev/null 2>&1 || git -C /root/cachywin-repo reset --hard origin/$branch >/dev/null 2>&1); git -C /root/cachywin-repo log --oneline -1; echo SYNC_OK"
exit $LASTEXITCODE
