# CachyWin v35 - disables kernel-protected ETW AutoLoggers (owned by TrustedInstaller).
# Enables SeTakeOwnership/SeRestore, takes ownership, writes Start=0/Enabled=0,
# then leaves Administrators=FullControl and SYSTEM=Read (reversible from an admin shell).
param([string[]]$Names = @('NetCore','ReadyBoot','SpoolerLogger'))

if (-not ('CachyWin.TokenPriv' -as [type])) {
  Add-Type -Namespace CachyWin -Name TokenPriv -MemberDefinition @'
[DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr h, int acc, out IntPtr tok);
[DllImport("advapi32.dll", SetLastError=true)] static extern bool LookupPrivilegeValue(string sys, string name, out long luid);
[DllImport("advapi32.dll", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr tok, bool dis, ref TP np, int len, IntPtr prev, IntPtr rlen);
[DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
[StructLayout(LayoutKind.Sequential, Pack=1)] struct TP { public int Count; public long Luid; public int Attr; }
public static bool Enable(string priv) {
  IntPtr tok; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out tok)) return false;
  TP tp = new TP(); tp.Count = 1; tp.Attr = 2;
  if (!LookupPrivilegeValue(null, priv, out tp.Luid)) return false;
  return AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
}
'@
}
[void][CachyWin.TokenPriv]::Enable('SeTakeOwnershipPrivilege')
[void][CachyWin.TokenPriv]::Enable('SeRestorePrivilege')
[void][CachyWin.TokenPriv]::Enable('SeBackupPrivilege')

$admins = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
$system = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-18')
$base = 'SYSTEM\CurrentControlSet\Control\WMI\Autologger'

foreach ($n in $Names) {
  $sub = "$base\$n"
  try {
    $hklm = [Microsoft.Win32.Registry]::LocalMachine
    $k = $hklm.OpenSubKey($sub, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::TakeOwnership)
    if (-not $k) { Write-Output "AUTOLOGGER $n MISSING"; continue }
    $acl = $k.GetAccessControl([System.Security.AccessControl.AccessControlSections]::None)
    $acl.SetOwner($admins); $k.SetAccessControl($acl); $k.Close()

    $k = $hklm.OpenSubKey($sub, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::ChangePermissions -bor [System.Security.AccessControl.RegistryRights]::ReadKey)
    $acl = New-Object System.Security.AccessControl.RegistrySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule((New-Object System.Security.AccessControl.RegistryAccessRule($admins,'FullControl','ContainerInherit,ObjectInherit','None','Allow')))
    $acl.AddAccessRule((New-Object System.Security.AccessControl.RegistryAccessRule($system,'ReadKey','ContainerInherit,ObjectInherit','None','Allow')))
    $k.SetAccessControl($acl); $k.Close()

    $k = $hklm.OpenSubKey($sub, $true)
    $k.SetValue('Start', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    $k.SetValue('Enabled', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    $k.Close()
    & logman.exe stop "$n" -ets 2>&1 | Out-Null
    $now = (Get-ItemProperty "HKLM:\$sub" -EA 0).Start
    Write-Output "AUTOLOGGER $n Start=$now"
  } catch {
    Write-Output "AUTOLOGGER $n ERR $($_.Exception.Message)"
  }
}
