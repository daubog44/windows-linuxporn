<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
    <!--https://schneegans.de/windows/unattend-generator/?LanguageMode=Interactive&ProcessorArchitecture=amd64&BypassRequirementsCheck=true&ComputerNameMode=Random&CompactOsMode=Default&TimeZoneMode=Implicit&PartitionMode=Interactive&DiskAssertionMode=Skip&WindowsEditionMode=Interactive&InstallFromMode=Automatic&PEMode=Default&UserAccountMode=InteractiveLocal&PasswordExpirationMode=Unlimited&LockoutMode=Default&HideFiles=Hidden&ClassicContextMenu=true&LaunchToThisPC=true&ShowEndTask=true&TaskbarSearch=Hide&TaskbarIconsMode=Empty&DisableWidgets=true&LeftTaskbar=true&HideTaskViewButton=true&StartTilesMode=Default&StartPinsMode=Empty&EnableLongPaths=true&HideEdgeFre=true&DisableEdgeStartupBoost=true&DeleteWindowsOld=true&EffectsMode=Default&DeleteEdgeDesktopIcon=true&DesktopIconsMode=Default&StartFoldersMode=Default&WifiMode=Skip&ExpressSettings=DisableAll&LockKeysMode=Configure&CapsLockInitial=Off&CapsLockBehavior=Toggle&NumLockInitial=On&NumLockBehavior=Toggle&ScrollLockInitial=Off&ScrollLockBehavior=Toggle&StickyKeysMode=Disabled&ColorMode=Custom&SystemColorTheme=Dark&AppsColorTheme=Dark&AccentColor=%230078d4&WallpaperMode=Default&LockScreenMode=Default&WdacMode=Skip&AppLockerMode=Skip-->
    <settings pass="offlineServicing"></settings>
    <settings pass="windowsPE"><component xmlns="urn:schemas-microsoft-com:unattend" name="Microsoft-Windows-International-Core-WinPE" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"><SetupUILanguage><UILanguage>en-US</UILanguage></SetupUILanguage><InputLocale>0410:00000410</InputLocale><SystemLocale>it-IT</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>it-IT</UserLocale></component>
        <component name="Microsoft-Windows-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
            <UserData>
                <AcceptEula>true</AcceptEula>
                <ProductKey><Key>KBN8V-HFGQ4-MGXVD-347P6-PDQGT</Key><WillShowUI>Never</WillShowUI></ProductKey>
            </UserData>
            <UseConfigurationSet>true</UseConfigurationSet>
            <RunSynchronous>
                <RunSynchronousCommand wcm:action="add">
                    <Order>1</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\Setup\LabConfig" /v BypassTPMCheck /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>2</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\Setup\LabConfig" /v BypassSecureBootCheck /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>3</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\Setup\LabConfig" /v BypassRAMCheck /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>4</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\Setup\LabConfig" /v BypassCPUCheck /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>5</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\Setup\LabConfig" /v BypassStorageCheck /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
            </RunSynchronous>
        <ImageInstall><OSImage><InstallFrom><MetaData wcm:action="add"><Key>/IMAGE/INDEX</Key><Value>1</Value></MetaData></InstallFrom><InstallTo><DiskID>__DISK__</DiskID><PartitionID>__PART__</PartitionID></InstallTo><WillShowUI>Never</WillShowUI></OSImage></ImageInstall></component>
    </settings>
    <settings pass="generalize"></settings>
    <settings pass="specialize">
        <component name="Microsoft-Windows-Deployment" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
            <RunSynchronous>
                <RunSynchronousCommand wcm:action="add">
                    <Order>1</Order>
                    <Path>powershell.exe -WindowStyle "Normal" -NoProfile -Command "$xml = [xml]::new(); $xml.Load('C:\Windows\Panther\unattend.xml'); $sb = [scriptblock]::Create( $xml.unattend.Extensions.ExtractScript ); Invoke-Command -ScriptBlock $sb -ArgumentList $xml;"</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>2</Order>
                    <Path>powershell.exe -WindowStyle "Normal" -ExecutionPolicy "Unrestricted" -NoProfile -File "C:\Windows\Setup\Scripts\Specialize.ps1"</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>3</Order>
                    <Path>reg.exe load "HKU\DefaultUser" "C:\Users\Default\NTUSER.DAT"</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>4</Order>
                    <Path>powershell.exe -WindowStyle "Normal" -ExecutionPolicy "Unrestricted" -NoProfile -File "C:\Windows\Setup\Scripts\DefaultUser.ps1"</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>5</Order>
                    <Path>reg.exe unload "HKU\DefaultUser"</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>6</Order>
                    <Path>reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE" /v BypassNRO /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>7</Order>
                    <Path>reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\BitLocker" /v PreventDeviceEncryption /t REG_DWORD /d 1 /f</Path>
                </RunSynchronousCommand>
                <RunSynchronousCommand wcm:action="add">
                    <Order>8</Order>
                    <Path>reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager" /v ShippedWithReserves /t REG_DWORD /d 0 /f</Path>
                </RunSynchronousCommand>
            </RunSynchronous>
        </component>
    </settings>
    <settings pass="auditSystem"></settings>
    <settings pass="auditUser"></settings>
    <settings pass="oobeSystem"><component xmlns="urn:schemas-microsoft-com:unattend" name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"><InputLocale>0410:00000410</InputLocale><SystemLocale>it-IT</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>it-IT</UserLocale></component>
        <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
            <OOBE>
                <ProtectYourPC>3</ProtectYourPC>
                <HideEULAPage>true</HideEULAPage>
                <HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>
                <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
            <HideOEMRegistrationScreen>true</HideOEMRegistrationScreen></OOBE>
            <FirstLogonCommands>
                <SynchronousCommand wcm:action="add">
                    <Order>1</Order>
                    <CommandLine>powershell.exe -WindowStyle "Normal" -ExecutionPolicy "Unrestricted" -NoProfile -File "C:\Windows\Setup\Scripts\FirstLogon.ps1"</CommandLine>
                </SynchronousCommand>
            </FirstLogonCommands>
        <TimeZone xmlns="urn:schemas-microsoft-com:unattend">W. Europe Standard Time</TimeZone><UserAccounts xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State"><LocalAccounts><LocalAccount wcm:action="add"><Name>DevUser</Name><DisplayName>DevUser</DisplayName><Group>Administrators</Group><Password><Value>DevWin11!2026</Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts></UserAccounts><AutoLogon xmlns="urn:schemas-microsoft-com:unattend"><Username>DevUser</Username><Enabled>true</Enabled><LogonCount>2</LogonCount><Password><Value>DevWin11!2026</Value><PlainText>true</PlainText></Password></AutoLogon></component>
    </settings>
    <Extensions xmlns="https://schneegans.de/windows/unattend-generator/">
        <ExtractScript>
param(
    [xml]$Document
);

foreach( $file in $Document.unattend.Extensions.File ) {
    $path = [System.Environment]::ExpandEnvironmentVariables( $file.GetAttribute( 'path' ) );
    mkdir -Path( $path | Split-Path -Parent ) -ErrorAction 'SilentlyContinue';
    $encoding = switch( [System.IO.Path]::GetExtension( $path ) ) {
        { $_ -in '.ps1', '.xml' } { [System.Text.Encoding]::UTF8; }
        { $_ -in '.reg', '.vbs', '.js' } { [System.Text.UnicodeEncoding]::new( $false, $true ); }
        default { [System.Text.Encoding]::Default; }
    };
    $bytes = $encoding.GetPreamble() + $encoding.GetBytes( $file.InnerText.Trim() );
    [System.IO.File]::WriteAllBytes( $path, $bytes );
}
        </ExtractScript>
        <File path="C:\Windows\Setup\Scripts\TaskbarLayoutModification.xml">
&lt;LayoutModificationTemplate xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification" xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout" xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout" xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout" Version="1"&gt;
    &lt;CustomTaskbarLayoutCollection PinListPlacement="Replace"&gt;
        &lt;defaultlayout:TaskbarLayout&gt;
            &lt;taskbar:TaskbarPinList&gt;
                &lt;taskbar:DesktopApp DesktopApplicationLinkPath="#leaveempty" /&gt;
            &lt;/taskbar:TaskbarPinList&gt;
        &lt;/defaultlayout:TaskbarLayout&gt;
    &lt;/CustomTaskbarLayoutCollection&gt;
&lt;/LayoutModificationTemplate&gt;
        </File>
        <File path="C:\Windows\Setup\Scripts\UnlockStartLayout.vbs">
HKU = &amp;H80000003
Set reg = GetObject("winmgmts://./root/default:StdRegProv")
Set fso = CreateObject("Scripting.FileSystemObject")

If reg.EnumKey(HKU, "", sids) = 0 Then
    If Not IsNull(sids) Then
        For Each sid In sids
            key = sid + "\Software\Policies\Microsoft\Windows\Explorer"
            name = "LockedStartLayout"
            If reg.GetDWORDValue(HKU, key, name, existing) = 0 Then
                reg.SetDWORDValue HKU, key, name, 0
            End If
        Next
    End If
End If
        </File>
        <File path="C:\Windows\Setup\Scripts\UnlockStartLayout.xml">
&lt;Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task"&gt;
    &lt;Triggers&gt;
        &lt;EventTrigger&gt;
            &lt;Enabled&gt;true&lt;/Enabled&gt;
            &lt;Subscription&gt;&amp;lt;QueryList&amp;gt;&amp;lt;Query Id="0" Path="Application"&amp;gt;&amp;lt;Select Path="Application"&amp;gt;*[System[Provider[@Name='UnattendGenerator'] and EventID=1]]&amp;lt;/Select&amp;gt;&amp;lt;/Query&amp;gt;&amp;lt;/QueryList&amp;gt;&lt;/Subscription&gt;
        &lt;/EventTrigger&gt;
    &lt;/Triggers&gt;
    &lt;Principals&gt;
        &lt;Principal id="Author"&gt;
            &lt;UserId&gt;S-1-5-18&lt;/UserId&gt;
            &lt;RunLevel&gt;LeastPrivilege&lt;/RunLevel&gt;
        &lt;/Principal&gt;
    &lt;/Principals&gt;
    &lt;Settings&gt;
        &lt;MultipleInstancesPolicy&gt;IgnoreNew&lt;/MultipleInstancesPolicy&gt;
        &lt;DisallowStartIfOnBatteries&gt;false&lt;/DisallowStartIfOnBatteries&gt;
        &lt;StopIfGoingOnBatteries&gt;false&lt;/StopIfGoingOnBatteries&gt;
        &lt;AllowHardTerminate&gt;true&lt;/AllowHardTerminate&gt;
        &lt;StartWhenAvailable&gt;false&lt;/StartWhenAvailable&gt;
        &lt;RunOnlyIfNetworkAvailable&gt;false&lt;/RunOnlyIfNetworkAvailable&gt;
        &lt;IdleSettings&gt;
            &lt;StopOnIdleEnd&gt;true&lt;/StopOnIdleEnd&gt;
            &lt;RestartOnIdle&gt;false&lt;/RestartOnIdle&gt;
        &lt;/IdleSettings&gt;
        &lt;AllowStartOnDemand&gt;true&lt;/AllowStartOnDemand&gt;
        &lt;Enabled&gt;true&lt;/Enabled&gt;
        &lt;Hidden&gt;false&lt;/Hidden&gt;
        &lt;RunOnlyIfIdle&gt;false&lt;/RunOnlyIfIdle&gt;
        &lt;WakeToRun&gt;false&lt;/WakeToRun&gt;
        &lt;ExecutionTimeLimit&gt;PT72H&lt;/ExecutionTimeLimit&gt;
        &lt;Priority&gt;7&lt;/Priority&gt;
    &lt;/Settings&gt;
    &lt;Actions Context="Author"&gt;
        &lt;Exec&gt;
            &lt;Command&gt;C:\Windows\System32\wscript.exe&lt;/Command&gt;
            &lt;Arguments&gt;C:\Windows\Setup\Scripts\UnlockStartLayout.vbs&lt;/Arguments&gt;
        &lt;/Exec&gt;
    &lt;/Actions&gt;
&lt;/Task&gt;
        </File>
        <File path="C:\Windows\Setup\Scripts\SetStartPins.ps1">
$json = '{"pinnedList":[]}';
if( [System.Environment]::OSVersion.Version.Build -lt 20000 ) {
    return;
}
$key = 'Registry::HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start';
New-Item -Path $key -ItemType 'Directory' -ErrorAction 'SilentlyContinue';
Set-ItemProperty -LiteralPath $key -Name 'ConfigureStartPins' -Value $json -Type 'String';
        </File>
        <File path="C:\Windows\Setup\Scripts\SetColorTheme.ps1">
$lightThemeSystem = 0;
$lightThemeApps = 0;
$accentColorOnStart = 0;
$enableTransparency = 0;
$htmlAccentColor = '#0078D4';
&amp; {
    $params = @{
        LiteralPath = 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize';
        Force = $true;
        Type = 'DWord';
    };
    Set-ItemProperty @params -Name 'SystemUsesLightTheme' -Value $lightThemeSystem;
    Set-ItemProperty @params -Name 'AppsUseLightTheme' -Value $lightThemeApps;
    Set-ItemProperty @params -Name 'ColorPrevalence' -Value $accentColorOnStart;
    Set-ItemProperty @params -Name 'EnableTransparency' -Value $enableTransparency;
};
&amp; {
    Add-Type -AssemblyName 'System.Drawing';
    $accentColor = [System.Drawing.ColorTranslator]::FromHtml( $htmlAccentColor );

    function ConvertTo-DWord {
        param(
            [System.Drawing.Color]
            $Color
        );

        [byte[]]$bytes = @(
            $Color.R;
            $Color.G;
            $Color.B;
            $Color.A;
        );
        return [System.BitConverter]::ToUInt32( $bytes, 0);
    }

    $startColor = [System.Drawing.Color]::FromArgb( 0xD2, $accentColor );
    Set-ItemProperty -LiteralPath 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name 'StartColorMenu' -Value( ConvertTo-DWord -Color $accentColor ) -Type 'DWord' -Force;
    Set-ItemProperty -LiteralPath 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name 'AccentColorMenu' -Value( ConvertTo-DWord -Color $accentColor ) -Type 'DWord' -Force;
    Set-ItemProperty -LiteralPath 'Registry::HKCU\Software\Microsoft\Windows\DWM' -Name 'AccentColor' -Value( ConvertTo-DWord -Color $accentColor ) -Type 'DWord' -Force;
    $params = @{
        LiteralPath = 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent';
        Name = 'AccentPalette';
    };
    $palette = Get-ItemPropertyValue @params;
    $index = 20;
    $palette[ $index++ ] = $accentColor.R;
    $palette[ $index++ ] = $accentColor.G;
    $palette[ $index++ ] = $accentColor.B;
    $palette[ $index++ ] = $accentColor.A;
    Set-ItemProperty @params -Value $palette -Type 'Binary' -Force;
};
        </File>
        <File path="C:\Windows\Setup\Scripts\Specialize.ps1">
$scripts = @(
    {
        reg.exe add "HKLM\SYSTEM\Setup\MoSetup" /v AllowUpgradesWithUnsupportedTPMOrCPU /t REG_DWORD /d 1 /f;
    };
    {
        net.exe accounts /maxpwage:UNLIMITED;
    };
    {
        reg.exe add "HKLM\Software\Policies\Microsoft\Windows\CloudContent" /v "DisableCloudOptimizedContent" /t REG_DWORD /d 1 /f;
        [System.Diagnostics.EventLog]::CreateEventSource( 'UnattendGenerator', 'Application' );
    };
    {
        Register-ScheduledTask -TaskName 'UnlockStartLayout' -Xml $( Get-Content -LiteralPath 'C:\Windows\Setup\Scripts\UnlockStartLayout.xml' -Raw );
    };
    {
        reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\FileSystem" /v LongPathsEnabled /t REG_DWORD /d 1 /f
    };
    {
        Remove-Item -LiteralPath 'C:\Users\Public\Desktop\Microsoft Edge.lnk' -ErrorAction 'SilentlyContinue' -Verbose;
    };
    {
        reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests /t REG_DWORD /d 0 /f;
    };
    {
        reg.exe add "HKLM\Software\Policies\Microsoft\Edge" /v HideFirstRunExperience /t REG_DWORD /d 1 /f;
    };
    {
        reg.exe add "HKLM\Software\Policies\Microsoft\Edge\Recommended" /v BackgroundModeEnabled /t REG_DWORD /d 0 /f;
        reg.exe add "HKLM\Software\Policies\Microsoft\Edge\Recommended" /v StartupBoostEnabled /t REG_DWORD /d 0 /f;
    };
    {
        &amp; 'C:\Windows\Setup\Scripts\SetStartPins.ps1';
    };
    {
        reg.exe add "HKU\.DEFAULT\Control Panel\Accessibility\StickyKeys" /v Flags /t REG_SZ /d 10 /f;
    };
    {
        reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /t REG_DWORD /d 1 /f;
        reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v DisableWindowsUpdateAccess /t REG_DWORD /d 1 /f;
    };
);

&amp; {
  [float]$complete = 0;
  [float]$increment = 100 / $scripts.Count;
  foreach( $script in $scripts ) {
    Write-Progress -Id 0 -Activity 'Running scripts to customize your Windows installation. Do not close this window.' -PercentComplete $complete;
    '*** Will now execute command «{0}».' -f $(
      $str = $script.ToString().Trim() -replace '\s+', ' ';
      $max = 100;
      if( $str.Length -le $max ) {
        $str;
      } else {
        $str.Substring( 0, $max - 1 ) + '…';
      }
    );
    $start = [datetime]::Now;
    &amp; $script;
    '*** Finished executing command after {0:0} ms.' -f [datetime]::Now.Subtract( $start ).TotalMilliseconds;
    "`r`n" * 3;
    $complete += $increment;
  }
} *&gt;&amp;1 | Out-String -Width 1KB -Stream &gt;&gt; "C:\Windows\Setup\Scripts\Specialize.log";

# --- Auto-install extra Wi-Fi/LAN drivers staged in C:\Drivers_Extra &amp; add Defender exclusions ---
try {
    if (Test-Path 'C:\Drivers_Extra') {
        &amp; pnputil.exe /add-driver "C:\Drivers_Extra\*.inf" /subdirs /install | Out-File -FilePath 'C:\Windows\Setup\Scripts\DriversExtra.log' -Append -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path 'C:\ReviOS' -Force -ErrorAction SilentlyContinue | Out-Null
    Add-MpPreference -ExclusionPath 'C:\ReviOS', 'C:\Installers', 'C:\Windows\Setup\Scripts' -ErrorAction SilentlyContinue
} catch {}

# --- Ultra-Optimized Dev System Tweaks (Developer Mode, NTFS I/O, C:\Dev) ---
try {
    New-Item -ItemType Directory -Path 'C:\Dev' -Force -ErrorAction SilentlyContinue | Out-Null
    reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /v AllowDevelopmentWithoutDevLicense /t REG_DWORD /d 1 /f | Out-Null
    fsutil.exe behavior set disablelastaccess 1 | Out-Null
    fsutil.exe behavior set disable8dot3 1 | Out-Null
    Add-MpPreference -ExclusionPath 'C:\Dev', 'C:\ReviOS', 'C:\Installers', 'C:\Windows\Setup\Scripts' -ErrorAction SilentlyContinue
    Add-MpPreference -ExclusionProcess 'wsl.exe', 'vmmem', 'vmmemWSL', 'dockerd.exe', 'com.docker.backend.exe' -ErrorAction SilentlyContinue
} catch {}
</File>
        <File path="C:\Windows\Setup\Scripts\UserOnce.ps1">
$scripts = @(
    {
        [System.Diagnostics.EventLog]::WriteEntry( 'UnattendGenerator', "User '$env:USERNAME' has requested to unlock the Start menu layout.", [System.Diagnostics.EventLogEntryType]::Information, 1 );
    };
    {
        Remove-Item -Path "${env:USERPROFILE}\Desktop\*.lnk" -Force -ErrorAction 'SilentlyContinue';
        Remove-Item -Path "$env:HOMEDRIVE\Users\Default\Desktop\*.lnk" -Force -ErrorAction 'SilentlyContinue';
    };
    {
        $taskbarPath = "$env:AppData\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar";
        if( Test-Path $taskbarPath ) {
            Get-ChildItem -Path $taskbarPath -File | Remove-Item -Force;
        }
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband' -Name 'FavoritesRemovedChanges' -Force -ErrorAction 'SilentlyContinue';
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband' -Name 'FavoritesChanges' -Force -ErrorAction 'SilentlyContinue';
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband' -Name 'Favorites' -Force -ErrorAction 'SilentlyContinue';
    };
    {
        reg.exe add "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32" /ve /f;
    };
    {
        Set-ItemProperty -LiteralPath 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'LaunchTo' -Type 'DWord' -Value 1;
    };
    {
        Set-ItemProperty -LiteralPath 'Registry::HKCU\Software\Microsoft\Windows\CurrentVersion\Search' -Name 'SearchboxTaskbarMode' -Type 'DWord' -Value 0;
    };
    {
        &amp; 'C:\Windows\Setup\Scripts\SetColorTheme.ps1';
    };
    {
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested" /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested" /v Enabled /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.StartupApp" /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.StartupApp" /v Enabled /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Microsoft.SkyDrive.Desktop" /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Microsoft.SkyDrive.Desktop" /v Enabled /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.AccountHealth" /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.AccountHealth" /v Enabled /t REG_DWORD /d 0 /f;
    };
    {
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Start" /v AllAppsViewMode /t REG_DWORD /d 2 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_IrisRecommendations /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_AccountNotifications /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Start" /v ShowAllPinsList /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Start" /v ShowFrequentList /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Start" /v ShowRecentList /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_TrackDocs /t REG_DWORD /d 0 /f;
    };
);

&amp; {
  [float]$complete = 0;
  [float]$increment = 100 / $scripts.Count;
  foreach( $script in $scripts ) {
    Write-Progress -Id 0 -Activity 'Running scripts to configure this user account. Do not close this window.' -PercentComplete $complete;
    '*** Will now execute command «{0}».' -f $(
      $str = $script.ToString().Trim() -replace '\s+', ' ';
      $max = 100;
      if( $str.Length -le $max ) {
        $str;
      } else {
        $str.Substring( 0, $max - 1 ) + '…';
      }
    );
    $start = [datetime]::Now;
    &amp; $script;
    '*** Finished executing command after {0:0} ms.' -f [datetime]::Now.Subtract( $start ).TotalMilliseconds;
    "`r`n" * 3;
    $complete += $increment;
  }
} *&gt;&amp;1 | Out-String -Width 1KB -Stream &gt;&gt; "$env:TEMP\UserOnce.log";

# RunOnce and FirstLogonCommands can overlap. Publish completion after the log is flushed.
$completionDir = Join-Path $env:LOCALAPPDATA 'WinUtil';
[System.IO.Directory]::CreateDirectory($completionDir) | Out-Null;
[System.IO.File]::WriteAllText((Join-Path $completionDir 'UserOnce.complete'), '');
        </File>
        <File path="C:\Windows\Setup\Scripts\DefaultUser.ps1">
$scripts = @(
    {
        reg.exe add "HKU\DefaultUser\Software\Policies\Microsoft\Windows\Explorer" /v "StartLayoutFile" /t REG_SZ /d "C:\Windows\Setup\Scripts\TaskbarLayoutModification.xml" /f;
        reg.exe add "HKU\DefaultUser\Software\Policies\Microsoft\Windows\Explorer" /v "LockedStartLayout" /t REG_DWORD /d 1 /f;
    };
    {
        reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v ShowTaskViewButton /t REG_DWORD /d 0 /f;
    };
    {
        reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarAl /t REG_DWORD /d 0 /f;
    };
    {
        foreach( $root in 'Registry::HKU\.DEFAULT', 'Registry::HKU\DefaultUser' ) {
          Set-ItemProperty -LiteralPath "$root\Control Panel\Keyboard" -Name 'InitialKeyboardIndicators' -Type 'String' -Value 2 -Force;
        }
    };
    {
        reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" /v TaskbarEndTask /t REG_DWORD /d 1 /f;
    };
    {
        reg.exe add "HKU\DefaultUser\Control Panel\Accessibility\StickyKeys" /v Flags /t REG_SZ /d 10 /f;
    };
    {
        reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\DWM" /v ColorPrevalence /t REG_DWORD /d 0 /f;
    };
    {
        reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "UnattendedSetup" /t REG_SZ /d "powershell.exe -WindowStyle \""Normal\"" -ExecutionPolicy \""Unrestricted\"" -NoProfile -File \""C:\Windows\Setup\Scripts\UserOnce.ps1\""" /f;
    };
);

&amp; {
  [float]$complete = 0;
  [float]$increment = 100 / $scripts.Count;
  foreach( $script in $scripts ) {
    Write-Progress -Id 0 -Activity 'Running scripts to modify the default user’’s registry hive. Do not close this window.' -PercentComplete $complete;
    '*** Will now execute command «{0}».' -f $(
      $str = $script.ToString().Trim() -replace '\s+', ' ';
      $max = 100;
      if( $str.Length -le $max ) {
        $str;
      } else {
        $str.Substring( 0, $max - 1 ) + '…';
      }
    );
    $start = [datetime]::Now;
    &amp; $script;
    '*** Finished executing command after {0:0} ms.' -f [datetime]::Now.Subtract( $start ).TotalMilliseconds;
    "`r`n" * 3;
    $complete += $increment;
  }
} *&gt;&amp;1 | Out-String -Width 1KB -Stream &gt;&gt; "C:\Windows\Setup\Scripts\DefaultUser.log";

# --- Dev Explorer ergonomics: show file extensions &amp; hidden files (.env, .gitignore, .wslconfig) ---
reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f | Out-Null
reg.exe add "HKU\DefaultUser\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Hidden /t REG_DWORD /d 1 /f | Out-Null
</File>
        <File path="C:\Windows\Setup\Scripts\FirstLogon.ps1">
# Disable Console QuickEdit so clicking inside this window never pauses unattended scripts
try {
    $c = '[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int n); [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m); [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);'
    $k = Add-Type -MemberDefinition $c -Name 'K32QE' -Namespace 'Win32' -PassThru -ErrorAction SilentlyContinue
    $h = $k::GetStdHandle(-10); [uint32]$m = 0
    if ($k::GetConsoleMode($h, [ref]$m)) { [void]$k::SetConsoleMode($h, ($m -band (-bnot 0x0040)) -bor 0x0080) }
} catch {}

# --- CachyWin: guardia immagine GOLDEN (handoff OOBE-&gt;FirstLogon-&gt;DevUser) ------
# Sul deploy di un'immagine GOLDEN (sysprep /generalize /mode:vm) questo FirstLogon viene
# eseguito come defaultuser0 DENTRO l'OOBE, PRIMA dell'autologon DevUser. In quel contesto
# rimuovere C:\Windows\Panther\unattend.xml o riavviare lascia l'OOBE non finalizzato: al reboot
# windeploy rimarca IMAGE_STATE_UNDEPLOYABLE e ricompare "Why did my PC restart?" (autologon non
# armato -&gt; oem.ps1 non parte -&gt; LicenseStatus=5, golden-state.json assente, E2E golden FAIL).
# Sul golden quindi NON tocchiamo unattend.xml e NON riavviamo: lasciamo completare l'OOBE -&gt;
# autologon DevUser -&gt; V30-AutoSetup/PostBootFinalize/OEM (GS=True, LIC=1). Il marcatore sta in
# ProgramData (sopravvive a /generalize). Sull'installazione universale NORMALE il marcatore e'
# ASSENTE -&gt; $CachyGolden=$false -&gt; comportamento IDENTICO a prima (nessuna regressione).
$CachyGolden = Test-Path -LiteralPath 'C:\ProgramData\CachyWin\golden-image.json';
# hold difensivo SOLO se defaultuser0 dentro l'OOBE (vedi tpl_3.part, percorso attivo). Con i
# bypass Skip*OOBE FirstLogon gira post-OOBE come DevUser -&gt; restart sicuro e necessario (converge).
$CachyOobeActive = $false;
try { $CachyOobeActive = ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\Setup' -Name 'OOBEInProgress' -ErrorAction SilentlyContinue).OOBEInProgress -eq 1) } catch {}
$CachyGoldenHold = ($CachyGolden -and $CachyOobeActive -and ($env:USERNAME -eq 'defaultuser0'));
if ($CachyGolden) {
    ('CachyWin: golden-image.json rilevato (OOBEInProgress={0} user={1} hold={2}).' -f $CachyOobeActive, $env:USERNAME, $CachyGoldenHold) | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue;
}

&amp; 'C:\Windows\Setup\Scripts\WinUtil-PostInstall.ps1';

$scripts = @(
    {
        # Sul NORMALE rimuove l'unattend (fine provisioning). Sul GOLDEN lo lascia: serve a
        # windeploy per finalizzare l'OOBE e armare l'autologon DevUser (vedi guardia sopra).
        $removePaths = @(
          'C:\Windows\Setup\Scripts\Wifi.xml';
          'C:\Windows.old';
        );
        if (-not $CachyGoldenHold) {
            $removePaths += 'C:\Windows\Panther\unattend.xml';
            $removePaths += 'C:\Windows\Panther\unattend-original.xml';
        }
        Remove-Item -LiteralPath $removePaths -Recurse -Force -ErrorAction 'SilentlyContinue';
    };
    {
        reg.exe delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v OneDriveSetup /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoUpdate /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v AUOptions /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v UseWUServer /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v DisableWindowsUpdateAccess /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v WUServer /f;
        reg.exe delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v WUStatusServer /f;
        reg.exe delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" /v DODownloadMode /f;
        reg.exe add "HKLM\Software\Policies\Microsoft\Windows\OneDrive" /v DisableFileSyncNGSC /t REG_DWORD /d 0 /f;
        reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f;
        $services = @{ BITS = 'Manual'; wuauserv = 'Manual'; UsoSvc = 'Automatic' };
        foreach ($name in $services.Keys) {
            Set-Service -Name $name -StartupType $services[$name] -ErrorAction Continue;
        }
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WaaSMedicSvc' -Name 'Start' -Value 3 -Type DWord -ErrorAction Continue;
    };
    {
        reg.exe add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Education" /f;
        reg.exe add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /f;
        reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /f;
        reg.exe add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Education" /v IsEducationEnvironment /t REG_DWORD /d 1 /f;
        reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v HideRecommendedSection /t REG_DWORD /d 1 /f;
        reg.exe add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /v HideRecommendedSection /t REG_DWORD /d 1 /f;
    };
    {
        $recallFeature = Get-WindowsOptionalFeature -Online -ErrorAction SilentlyContinue | Where-Object { $_.State -eq 'Enabled' -and $_.FeatureName -like 'Recall' };
        if( $recallFeature ) {
            Disable-WindowsOptionalFeature -Online -FeatureName 'Recall' -Remove -NoRestart -ErrorAction SilentlyContinue;
        }
    };
    {
        $viveDir = Join-Path $env:TEMP 'ViVeTool';
        $viveZip = Join-Path $env:TEMP 'ViVeTool.zip';
        Invoke-WebRequest 'https://github.com/thebookisclosed/ViVe/releases/download/v0.3.4/ViVeTool-v0.3.4-IntelAmd.zip' -OutFile $viveZip;
        Expand-Archive -Path $viveZip -DestinationPath $viveDir -Force;
        Remove-Item -Path $viveZip -Force;
        Start-Process -FilePath (Join-Path $viveDir 'ViVeTool.exe') -ArgumentList '/disable /id:47205210' -Wait -NoNewWindow;
        Remove-Item -Path $viveDir -Recurse -Force;
    };
    {
        if (Test-Path 'C:\Windows\System32\OneDriveSetup.exe') { Start-Process C:\Windows\System32\OneDriveSetup.exe -ArgumentList '/uninstall' -Wait -ErrorAction SilentlyContinue }
    };
    {
        if( (Get-BitLockerVolume -MountPoint $Env:SystemDrive).ProtectionStatus -eq 'On' ) {
            Disable-BitLocker -MountPoint $Env:SystemDrive;
        }
    };
    {
        if( (bcdedit | Select-String 'path').Count -eq 2 ) {
            bcdedit /set `{bootmgr`} timeout 0;
        }
    };
);

&amp; {
  [float]$complete = 0;
  [float]$increment = 100 / $scripts.Count;
  foreach( $script in $scripts ) {
    Write-Progress -Id 0 -Activity 'Running scripts to finalize your Windows installation. Do not close this window.' -PercentComplete $complete;
    '*** Will now execute command «{0}».' -f $(
      $str = $script.ToString().Trim() -replace '\s+', ' ';
      $max = 100;
      if( $str.Length -le $max ) {
        $str;
      } else {
        $str.Substring( 0, $max - 1 ) + '…';
      }
    );
    $start = [datetime]::Now;
    &amp; $script;
    '*** Finished executing command after {0:0} ms.' -f [datetime]::Now.Subtract( $start ).TotalMilliseconds;
    "`r`n" * 3;
    $complete += $increment;
  }
} *&gt;&amp;1 | Out-String -Width 1KB -Stream &gt;&gt; "C:\Windows\Setup\Scripts\FirstLogon.log";

# --- Defender exclusions &amp; Helium Browser silent install ---
try {
    New-Item -ItemType Directory -Path 'C:\ReviOS' -Force -ErrorAction SilentlyContinue | Out-Null
    Add-MpPreference -ExclusionPath 'C:\ReviOS', 'C:\Installers', 'C:\Windows\Setup\Scripts' -ErrorAction SilentlyContinue
    if ((Test-Path 'C:\Installers\helium-installer.exe') -and -not (Test-Path (Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'))) {
        'Helium: Installing Helium Browser silently...' | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue
        $hp = Start-Process -FilePath 'C:\Installers\helium-installer.exe' -ArgumentList '--do-not-launch-chrome' -PassThru -ErrorAction SilentlyContinue
        if ($hp) { $null = $hp.WaitForExit(60000) }
        $heliumExe = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
        if (Test-Path $heliumExe) {
            Start-Process -FilePath $heliumExe -ArgumentList '--make-default-browser' -WindowStyle Hidden -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 3
        }
    }
} catch {
    "Helium/Defender setup warning: $_" | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue
}

# --- Pre-configure WSL 2 (.wslconfig with sparseVhd progressive disk reclaim + gradual RAM reclaim) &amp; Dev Defender exclusions ---
try {
    New-Item -ItemType Directory -Path 'C:\Dev' -Force -ErrorAction SilentlyContinue | Out-Null
    $wslCfg = @"
[wsl2]
memory=4GB
autoMemoryReclaim=gradual
networkingMode=mirrored
dnsTunneling=true
autoProxy=true

[experimental]
sparseVhd=true
autoMemoryReclaim=gradual
"@
    if (-not (Test-Path (Join-Path $env:USERPROFILE '.wslconfig'))) { Set-Content -Path (Join-Path $env:USERPROFILE '.wslconfig') -Value $wslCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue }
    $gitCfg = @"
[core]
    longpaths = true
    autocrlf = input
[init]
    defaultBranch = main
"@
    if (-not (Test-Path (Join-Path $env:USERPROFILE '.gitconfig'))) { Set-Content -Path (Join-Path $env:USERPROFILE '.gitconfig') -Value $gitCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue }
    # Dev Explorer ergonomics for active user
    reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f | Out-Null
    reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Hidden /t REG_DWORD /d 1 /f | Out-Null

    # Auto-install VirtIO Guest Tools silently ONLY when running inside a QEMU/KVM/Proxmox VM
    $csSys = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    if (($csSys.Manufacturer -match 'QEMU|Red Hat|KVM' -or $csSys.Model -match 'QEMU|Standard PC') -and (Test-Path 'C:\Installers\virtio-win-guest-tools.exe') -and -not (Get-Service -Name 'QEMU-GA' -ErrorAction SilentlyContinue)) {
        $vp = Start-Process -FilePath 'C:\Installers\virtio-win-guest-tools.exe' -ArgumentList '/install /quiet /norestart' -PassThru -ErrorAction SilentlyContinue
        if ($vp) { $null = $vp.WaitForExit(90000) }
    }
    Add-MpPreference -ExclusionPath 'C:\Dev', "$env:USERPROFILE\.cargo", "$env:USERPROFILE\.npm", "$env:LOCALAPPDATA\pnpm", "$env:USERPROFILE\.gradle", "$env:USERPROFILE\.cache" -ErrorAction SilentlyContinue
    Add-MpPreference -ExclusionProcess 'wsl.exe', 'vmmem', 'vmmemWSL', 'dockerd.exe', 'com.docker.backend.exe' -ErrorAction SilentlyContinue
} catch {}

# --- ReviOS Post-Setup Pop-Up Registration (runs after MicroWin post-install reboot) ---
try {
    New-Item -ItemType Directory -Path 'C:\ReviOS' -Force -ErrorAction SilentlyContinue | Out-Null
    $reviRunOnceCmd = 'powershell.exe -WindowStyle Hidden -ExecutionPolicy Bypass -NoProfile -File "C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1" -WaitForDesktop'
    reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "ReviOSPostSetup" /t REG_SZ /d $reviRunOnceCmd /f | Out-Null

    $wsh = New-Object -ComObject WScript.Shell
    $lnk = $wsh.CreateShortcut('C:\Users\Public\Desktop\Setup ReviOS.lnk')
    $lnk.TargetPath = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
    $lnk.Arguments = '-STA -WindowStyle Hidden -ExecutionPolicy Bypass -NoProfile -File "C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1"'
    $lnk.WorkingDirectory = 'C:\ReviOS'
    $lnk.IconLocation = 'C:\Windows\System32\shell32.dll,238'
    $lnk.Description = 'Assistente Post-Installazione ReviOS (AME Wizard + Playbook)'
    $lnk.Save()

    # Create Startup shortcut so the Pop-Up reliably opens right after Desktop loads post-reboot
    $startupDir = [Environment]::GetFolderPath('Startup')
    if ($startupDir -and (Test-Path $startupDir)) {
        $slnk = $wsh.CreateShortcut((Join-Path $startupDir 'ReviOS-PopUp.lnk'))
        $slnk.TargetPath = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
        $slnk.Arguments = '-STA -WindowStyle Hidden -ExecutionPolicy Bypass -NoProfile -File "C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1" -WaitForDesktop'
        $slnk.WorkingDirectory = 'C:\ReviOS'
        $slnk.Save()
    }

    # Ensure Helium Desktop shortcut exists if mini-installer did not create one
    $heliumExe = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
    $heliumDesk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Helium.lnk'
    if ((Test-Path $heliumExe) -and -not (Test-Path $heliumDesk)) {
        $hlnk = $wsh.CreateShortcut($heliumDesk)
        $hlnk.TargetPath = $heliumExe
        $hlnk.IconLocation = "$heliumExe,0"
        $hlnk.Save()
    }
    'ReviOS: Registered RunOnce pop-up and Public Desktop shortcut.' | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue
} catch {
    "ReviOS hook warning: $_" | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue
}

# Sul GOLDEN non attendiamo UserOnce e NON riavviamo: un restart qui (defaultuser0, dentro l'OOBE)
# lascerebbe l'OOBE non finalizzato. Lasciamo che l'OOBE completi e armi l'autologon DevUser: al
# logon DevUser partono RunOnce (oem.ps1), V30-AutoSetup e PostBootFinalize (licenza + convergenza).
if ($CachyGoldenHold) {
    'WinUtil: golden + defaultuser0 dentro OOBE -&gt; restart SALTATO (difensivo).' | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction SilentlyContinue;
    return;
}

# UserOnce may finish first, so keep any completion flag it has already written.
$completionPath = Join-Path $env:LOCALAPPDATA 'WinUtil\UserOnce.complete';
$deadline = (Get-Date).AddMinutes(5);
'WinUtil: Waiting for user configuration to finish before restarting (up to 5 minutes).' | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction Stop;
while( -not (Test-Path -LiteralPath $completionPath -PathType Leaf) ) {
    if( (Get-Date) -ge $deadline ) {
        $message = 'WinUtil: Timed out waiting for user configuration. Automatic restart skipped. Check %TEMP%\UserOnce.log.';
        $message | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction Stop;
        return;
    }
    Start-Sleep -Seconds 1;
}

$message = 'WinUtil: First-logon customization complete. Restarting the computer.';
$message | Out-File -LiteralPath 'C:\Windows\Setup\Scripts\FirstLogon.log' -Append -ErrorAction Stop;
Restart-Computer -Force;
</File>
    <File path="C:\Windows\Setup\Scripts\WinUtil-PostInstall.ps1">
$ErrorActionPreference = 'Continue'
$logPath = 'C:\Windows\Setup\Scripts\WinUtil-PostInstall.log'
Start-Transcript -Path $logPath -Append -ErrorAction SilentlyContinue

try {
    Write-Host 'WinUtil: Removing provisioned AppX packages...'
    $packages = @(
    'Clipchamp.Clipchamp'
    'Microsoft.BingNews'
    'Microsoft.BingSearch'
    'Microsoft.BingWeather'
    'Microsoft.GetHelp'
    'Microsoft.MicrosoftOfficeHub'
    'Microsoft.MicrosoftSolitaireCollection'
    'Microsoft.MicrosoftStickyNotes'
    'Microsoft.OutlookForWindows'
    'Microsoft.Paint'
    'Microsoft.PowerAutomateDesktop'
    'Microsoft.StartExperiencesApp'
    'Microsoft.Todos'
    'Microsoft.Windows.DevHome'
    'Microsoft.WindowsFeedbackHub'
    'Microsoft.WindowsSoundRecorder'
    'Microsoft.ZuneMusic'
    'MicrosoftCorporationII.QuickAssist'
    'MSTeams'
    )
    foreach ($package in $packages) {
        Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like "*$package*" } |
            ForEach-Object { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction SilentlyContinue | Out-Null }
        Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like "*$package*" } |
            ForEach-Object { Remove-AppxPackage -AllUsers -Package $_.PackageFullName -ErrorAction SilentlyContinue | Out-Null }
    }

    function Set-WinUtilRegistryValue([string]$Path, [string]$Name, [string]$Type, [string]$Value) {
        reg.exe add $Path /v $Name /t $Type /d $Value /f 2&gt;&amp;1 | Out-Null
    }

    function Set-WinUtilContentDeliveryManagerValues([string]$HiveRoot) {
        $contentDeliveryManager = "$HiveRoot\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
        Set-WinUtilRegistryValue $contentDeliveryManager 'OemPreInstalledAppsEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'PreInstalledAppsEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SilentInstalledAppsEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'ContentDeliveryAllowed' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'FeatureManagementEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'PreInstalledAppsEverEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SoftLandingEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContentEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-310093Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-338388Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-338389Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-338393Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-353694Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SubscribedContent-353696Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue $contentDeliveryManager 'SystemPaneSuggestionsEnabled' 'REG_DWORD' '0'
        reg.exe delete "$contentDeliveryManager\Subscriptions" /f 2&gt;&amp;1 | Out-Null
        reg.exe delete "$contentDeliveryManager\SuggestedApps" /f 2&gt;&amp;1 | Out-Null
    }

    Write-Host 'WinUtil: Applying registry tweaks...'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager' 'ShippedWithReserves' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Control\BitLocker' 'PreventDeviceEncryption' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Chat' 'ChatIcon' 'REG_DWORD' '3'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Services\dmwappushservice' 'Start' 'REG_DWORD' '4'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'HubsSidebarEnabled' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Teams' 'DisableInstallation' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Mail' 'PreventRun' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableConsumerAccountStateContent' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableCloudOptimizedContent' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start' 'ConfigureStartPins' 'REG_SZ' '{"pinnedList": [{}]}'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\LabConfig' 'BypassCPUCheck' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\LabConfig' 'BypassRAMCheck' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\LabConfig' 'BypassSecureBootCheck' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\LabConfig' 'BypassStorageCheck' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\LabConfig' 'BypassTPMCheck' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\Setup\MoSetup' 'AllowUpgradesWithUnsupportedTPMOrCPU' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\PushToInstall' 'DisablePushToInstall' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\MRT' 'DontOfferThroughWUAU' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Orchestrator\UScheduler_Oobe\OutlookUpdate' 'workCompleted' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Orchestrator\UScheduler\OutlookUpdate' 'workCompleted' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Orchestrator\UScheduler\DevHomeUpdate' 'workCompleted' 'REG_DWORD' '1'
    reg.exe delete 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\OutlookUpdate' /f 2&gt;&amp;1 | Out-Null
    reg.exe delete 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\DevHomeUpdate' /f 2&gt;&amp;1 | Out-Null
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoUpdate' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'AUOptions' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'UseWUServer' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'DisableWindowsUpdateAccess' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'WUServer' 'REG_SZ' 'http://localhost:8080'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'WUStatusServer' 'REG_SZ' 'http://localhost:8080'
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Orchestrator\UScheduler_Oobe\WindowsUpdate' 'workCompleted' 'REG_DWORD' '1'
    reg.exe delete 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\WindowsUpdate' /f 2&gt;&amp;1 | Out-Null
    Set-WinUtilRegistryValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config' 'DODownloadMode' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Services\BITS' 'Start' 'REG_DWORD' '4'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Services\wuauserv' 'Start' 'REG_DWORD' '4'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Services\UsoSvc' 'Start' 'REG_DWORD' '4'
    Set-WinUtilRegistryValue 'HKLM\SYSTEM\CurrentControlSet\Services\WaaSMedicSvc' 'Start' 'REG_DWORD' '4'

    $defaultHive = 'HKU\WinUtilDefault'
    reg.exe load $defaultHive 'C:\Users\Default\NTUSER.DAT' 2&gt;&amp;1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Set-WinUtilRegistryValue "$defaultHive\Control Panel\UnsupportedHardwareNotificationCache" 'SV1' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Control Panel\UnsupportedHardwareNotificationCache" 'SV2' 'REG_DWORD' '0'
        Set-WinUtilContentDeliveryManagerValues $defaultHive
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" 'Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\Windows\CurrentVersion\Privacy" 'TailoredExperiencesWithDiagnosticDataEnabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" 'HasAccepted' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\Input\TIPC" 'Enabled' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\InputPersonalization" 'RestrictImplicitInkCollection' 'REG_DWORD' '1'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\InputPersonalization" 'RestrictImplicitTextCollection' 'REG_DWORD' '1'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\InputPersonalization\TrainedDataStore" 'HarvestContacts' 'REG_DWORD' '0'
        Set-WinUtilRegistryValue "$defaultHive\Software\Microsoft\Personalization\Settings" 'AcceptedPrivacyPolicy' 'REG_DWORD' '0'
        reg.exe unload $defaultHive 2&gt;&amp;1 | Out-Null
    }

    Set-WinUtilContentDeliveryManagerValues 'HKCU'
    Set-WinUtilRegistryValue 'HKCU\Control Panel\UnsupportedHardwareNotificationCache' 'SV1' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Control Panel\UnsupportedHardwareNotificationCache' 'SV2' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarMn' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\Input\TIPC' 'Enabled' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\InputPersonalization' 'RestrictImplicitInkCollection' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\InputPersonalization' 'RestrictImplicitTextCollection' 'REG_DWORD' '1'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\InputPersonalization\TrainedDataStore' 'HarvestContacts' 'REG_DWORD' '0'
    Set-WinUtilRegistryValue 'HKCU\Software\Microsoft\Personalization\Settings' 'AcceptedPrivacyPolicy' 'REG_DWORD' '0'

    Write-Host 'WinUtil: Removing scheduled task definitions...'
    $taskPaths = @(
        'C:\Windows\System32\Tasks\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
        'C:\Windows\System32\Tasks\Microsoft\Windows\Customer Experience Improvement Program',
        'C:\Windows\System32\Tasks\Microsoft\Windows\Application Experience\ProgramDataUpdater',
        'C:\Windows\System32\Tasks\Microsoft\Windows\Chkdsk\Proxy',
        'C:\Windows\System32\Tasks\Microsoft\Windows\Windows Error Reporting\QueueReporting',
        'C:\Windows\System32\Tasks\Microsoft\Windows\InstallService',
        'C:\Windows\System32\Tasks\Microsoft\Windows\UpdateOrchestrator',
        'C:\Windows\System32\Tasks\Microsoft\Windows\UpdateAssistant',
        'C:\Windows\System32\Tasks\Microsoft\Windows\WaaSMedic',
        'C:\Windows\System32\Tasks\Microsoft\Windows\WindowsUpdate',
        'C:\Windows\System32\Tasks\Microsoft\WindowsUpdate'
    )
    foreach ($taskPath in $taskPaths) { Remove-Item -LiteralPath $taskPath -Recurse -Force -ErrorAction SilentlyContinue }

    if (Test-Path 'C:\Windows\System32\OneDriveSetup.exe') { Start-Process -FilePath 'C:\Windows\System32\OneDriveSetup.exe' -ArgumentList '/uninstall' -Wait -ErrorAction SilentlyContinue }
    Write-Host 'WinUtil: Post-install customization complete.'
} finally {
    Stop-Transcript -ErrorAction SilentlyContinue
}
</File><File path="C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1">
param(
    [switch]$WaitForDesktop
)

$ErrorActionPreference = 'SilentlyContinue'

if ($WaitForDesktop) {
    $maxWait = 60
    $waited  = 0
    while (-not (Get-Process -Name 'explorer' -ErrorAction SilentlyContinue) -and ($waited -lt $maxWait)) {
        Start-Sleep -Seconds 1
        $waited++
    }
    Start-Sleep -Seconds 3
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

$ReviDir             = 'C:\ReviOS'
if (-not (Test-Path $ReviDir)) { New-Item -ItemType Directory -Path $ReviDir -Force | Out-Null }

$ExpectedRevi2610Sha = '7698B591B0B2D46BC99B3FFE9DBD7EC560A3FBEE3EC8DEE2731CAEAD5546C74A'
$AmeDownloadUrl      = 'https://download.ameliorated.io/AME%20Wizard%20Beta.zip'
$RunOncePath         = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
$RunOnceName         = 'ReviOSPostSetup'
$StartupLnkPath      = Join-Path ([Environment]::GetFolderPath('Startup')) 'ReviOS-PopUp.lnk'
$SelfScriptPath      = 'C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1'
if (-not (Test-Path $SelfScriptPath)) { $SelfScriptPath = $MyInvocation.MyCommand.Path }

function Enable-AutoStart {
    try {
        $wsh = New-Object -ComObject WScript.Shell
        $lnk = $wsh.CreateShortcut($StartupLnkPath)
        $lnk.TargetPath = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
        $lnk.Arguments  = "-STA -WindowStyle Hidden -ExecutionPolicy Bypass -NoProfile -File `"$SelfScriptPath`" -WaitForDesktop"
        $lnk.WorkingDirectory = $ReviDir
        $lnk.Save()
    } catch {}
}

function Disable-AutoStart {
    if (Test-Path $StartupLnkPath) { Remove-Item -Path $StartupLnkPath -Force -ErrorAction SilentlyContinue }
    if (Test-Path $RunOncePath) { Remove-ItemProperty -Path $RunOncePath -Name $RunOnceName -ErrorAction SilentlyContinue }
}

function Get-SearchRoots {
    $roots = @($ReviDir, "$HOME\Downloads", "$HOME\Desktop")
    $usbRoots = Get-Volume -ErrorAction SilentlyContinue |
        Where-Object { $_.DriveLetter -and $_.DriveLetter -ne 'C' -and $_.Size -gt 0 } |
        ForEach-Object { "$($_.DriveLetter):\" }
    foreach ($r in $usbRoots) {
        $roots += $r
        if (Test-Path (Join-Path $r 'ReviOS')) { $roots += (Join-Path $r 'ReviOS') }
    }
    return $roots
}

function Find-AmeWizardExe {
    $candidates = @(
        (Get-ChildItem -Path $ReviDir -Filter 'AME Wizard*.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName),
        (Get-ChildItem -Path "$HOME\Downloads" -Filter 'AME Wizard*.exe' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    ) | Where-Object { $_ -and (Test-Path $_) }
    $first = $candidates | Select-Object -First 1
    if ($first) { return $first }

    foreach ($root in (Get-SearchRoots)) {
        if (Test-Path $root) {
            $zip = Get-ChildItem -Path $root -Filter 'AME*Wizard*.zip' -Depth 1 -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($zip) {
                Expand-Archive -Path $zip.FullName -DestinationPath $ReviDir -Force -ErrorAction SilentlyContinue
                $unpacked = Get-ChildItem -Path $ReviDir -Filter 'AME Wizard*.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($unpacked) { return $unpacked.FullName }
            }
        }
    }
    return $null
}

function Find-PlaybookApbx {
    foreach ($root in (Get-SearchRoots)) {
        if (Test-Path $root) {
            $found = Get-ChildItem -Path $root -Filter '*.apbx' -Depth 1 -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
            if ($found) {
                $dest = Join-Path $ReviDir $found.Name
                if ($found.FullName -ne $dest) {
                    Copy-Item -Path $found.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
                    if (Test-Path $dest) { return $dest }
                }
                return $found.FullName
            }
        }
    }
    return $null
}

function Test-InternetConnection {
    try {
        $profiles = Get-NetConnectionProfile -ErrorAction SilentlyContinue
        if ($profiles | Where-Object { $_.IPv4Connectivity -eq 'Internet' -or $_.IPv6Connectivity -eq 'Internet' }) { return $true }
        $req = [System.Net.WebRequest]::Create('http://www.msftconnecttest.com/connecttest.txt')
        $req.Timeout = 2000
        $resp = $req.GetResponse(); $resp.Close()
        return $true
    } catch { return $false }
}

function Get-WindowsProvisioningState {
    try {
        $lic = Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f'" -ErrorAction Stop |
            Select-Object -First 1
        if ($lic -and $lic.LicenseStatus -eq 1) { return $true }
        return $false
    } catch { return $false }
}

function Get-DefenderReadyState {
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        return (-not $mp.RealTimeProtectionEnabled)
    } catch { return $true }
}

[xml]$xaml = @"
&lt;Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ReviOS &amp;amp; Dev Workstation Setup"
        Width="700" Height="640"
        WindowStartupLocation="CenterScreen"
        ResizeMode="CanMinimize"
        Background="#11111B"
        Foreground="#CDD6F4"
        FontFamily="Segoe UI"&gt;

    &lt;Window.Resources&gt;
        &lt;Style x:Key="PillBtn" TargetType="Button"&gt;
            &lt;Setter Property="Background" Value="#252538"/&gt;
            &lt;Setter Property="Foreground" Value="#CDD6F4"/&gt;
            &lt;Setter Property="FontSize" Value="12.5"/&gt;
            &lt;Setter Property="FontWeight" Value="SemiBold"/&gt;
            &lt;Setter Property="Padding" Value="12,8"/&gt;
            &lt;Setter Property="Cursor" Value="Hand"/&gt;
            &lt;Setter Property="BorderThickness" Value="1"/&gt;
            &lt;Setter Property="BorderBrush" Value="#36384E"/&gt;
            &lt;Setter Property="Template"&gt;
                &lt;Setter.Value&gt;
                    &lt;ControlTemplate TargetType="Button"&gt;
                        &lt;Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8" Padding="{TemplateBinding Padding}"&gt;
                            &lt;ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;ControlTemplate.Triggers&gt;
                            &lt;Trigger Property="IsMouseOver" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#31324A"/&gt;
                                &lt;Setter TargetName="bd" Property="BorderBrush" Value="#585B70"/&gt;
                            &lt;/Trigger&gt;
                            &lt;Trigger Property="IsPressed" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#45475A"/&gt;
                            &lt;/Trigger&gt;
                        &lt;/ControlTemplate.Triggers&gt;
                    &lt;/ControlTemplate&gt;
                &lt;/Setter.Value&gt;
            &lt;/Setter&gt;
        &lt;/Style&gt;

        &lt;Style x:Key="PrimaryBtn" TargetType="Button" BasedOn="{StaticResource PillBtn}"&gt;
            &lt;Setter Property="Background" Value="#89B4FA"/&gt;
            &lt;Setter Property="Foreground" Value="#11111B"/&gt;
            &lt;Setter Property="BorderBrush" Value="#89B4FA"/&gt;
            &lt;Setter Property="FontSize" Value="13.5"/&gt;
            &lt;Setter Property="FontWeight" Value="Bold"/&gt;
            &lt;Setter Property="Template"&gt;
                &lt;Setter.Value&gt;
                    &lt;ControlTemplate TargetType="Button"&gt;
                        &lt;Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="0" CornerRadius="8" Padding="{TemplateBinding Padding}"&gt;
                            &lt;ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;ControlTemplate.Triggers&gt;
                            &lt;Trigger Property="IsMouseOver" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#B4BEFE"/&gt;
                            &lt;/Trigger&gt;
                            &lt;Trigger Property="IsPressed" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#74C7EC"/&gt;
                            &lt;/Trigger&gt;
                        &lt;/ControlTemplate.Triggers&gt;
                    &lt;/ControlTemplate&gt;
                &lt;/Setter.Value&gt;
            &lt;/Setter&gt;
        &lt;/Style&gt;

        &lt;Style x:Key="DevBtn" TargetType="Button" BasedOn="{StaticResource PillBtn}"&gt;
            &lt;Setter Property="Background" Value="#1B2E28"/&gt;
            &lt;Setter Property="Foreground" Value="#A6E3A1"/&gt;
            &lt;Setter Property="BorderBrush" Value="#40A02B"/&gt;
            &lt;Setter Property="FontSize" Value="13"/&gt;
            &lt;Setter Property="FontWeight" Value="SemiBold"/&gt;
            &lt;Setter Property="Template"&gt;
                &lt;Setter.Value&gt;
                    &lt;ControlTemplate TargetType="Button"&gt;
                        &lt;Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="1" CornerRadius="8" Padding="{TemplateBinding Padding}"&gt;
                            &lt;ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;ControlTemplate.Triggers&gt;
                            &lt;Trigger Property="IsMouseOver" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#243E35"/&gt;
                                &lt;Setter TargetName="bd" Property="BorderBrush" Value="#A6E3A1"/&gt;
                            &lt;/Trigger&gt;
                            &lt;Trigger Property="IsPressed" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#2E4E42"/&gt;
                            &lt;/Trigger&gt;
                        &lt;/ControlTemplate.Triggers&gt;
                    &lt;/ControlTemplate&gt;
                &lt;/Setter.Value&gt;
            &lt;/Setter&gt;
        &lt;/Style&gt;

        &lt;Style x:Key="WarnBtn" TargetType="Button" BasedOn="{StaticResource PillBtn}"&gt;
            &lt;Setter Property="Background" Value="#302A22"/&gt;
            &lt;Setter Property="Foreground" Value="#F9E2AF"/&gt;
            &lt;Setter Property="BorderBrush" Value="#FAB387"/&gt;
            &lt;Setter Property="Template"&gt;
                &lt;Setter.Value&gt;
                    &lt;ControlTemplate TargetType="Button"&gt;
                        &lt;Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="1" CornerRadius="8" Padding="{TemplateBinding Padding}"&gt;
                            &lt;ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;ControlTemplate.Triggers&gt;
                            &lt;Trigger Property="IsMouseOver" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#3E3528"/&gt;
                                &lt;Setter TargetName="bd" Property="BorderBrush" Value="#F9E2AF"/&gt;
                            &lt;/Trigger&gt;
                        &lt;/ControlTemplate.Triggers&gt;
                    &lt;/ControlTemplate&gt;
                &lt;/Setter.Value&gt;
            &lt;/Setter&gt;
        &lt;/Style&gt;

        &lt;Style x:Key="DoneBtn" TargetType="Button" BasedOn="{StaticResource PillBtn}"&gt;
            &lt;Setter Property="Background" Value="#A6E3A1"/&gt;
            &lt;Setter Property="Foreground" Value="#11111B"/&gt;
            &lt;Setter Property="BorderThickness" Value="0"/&gt;
            &lt;Setter Property="FontWeight" Value="Bold"/&gt;
            &lt;Setter Property="Template"&gt;
                &lt;Setter.Value&gt;
                    &lt;ControlTemplate TargetType="Button"&gt;
                        &lt;Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}"&gt;
                            &lt;ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;ControlTemplate.Triggers&gt;
                            &lt;Trigger Property="IsMouseOver" Value="True"&gt;
                                &lt;Setter TargetName="bd" Property="Background" Value="#94E2D5"/&gt;
                            &lt;/Trigger&gt;
                        &lt;/ControlTemplate.Triggers&gt;
                    &lt;/ControlTemplate&gt;
                &lt;/Setter.Value&gt;
            &lt;/Setter&gt;
        &lt;/Style&gt;
    &lt;/Window.Resources&gt;

    &lt;Grid Margin="22"&gt;
        &lt;Grid.RowDefinitions&gt;
            &lt;RowDefinition Height="Auto"/&gt;
            &lt;RowDefinition Height="Auto"/&gt;
            &lt;RowDefinition Height="*"/&gt;
            &lt;RowDefinition Height="Auto"/&gt;
            &lt;RowDefinition Height="Auto"/&gt;
        &lt;/Grid.RowDefinitions&gt;

        &lt;!-- Header --&gt;
        &lt;Grid Grid.Row="0" Margin="0,0,0,14"&gt;
            &lt;Grid.ColumnDefinitions&gt;
                &lt;ColumnDefinition Width="*"/&gt;
                &lt;ColumnDefinition Width="Auto"/&gt;
            &lt;/Grid.ColumnDefinitions&gt;
            &lt;StackPanel Grid.Column="0"&gt;
                &lt;TextBlock Text="&amp;#x26A1; ReviOS &amp;amp; Dev Workstation Setup" FontSize="22" FontWeight="Bold" Foreground="#CDD6F4"/&gt;
                &lt;TextBlock Text="Windows 11 IoT Enterprise LTSC 2024  &amp;#xB7;  MicroWin  &amp;#xB7;  Helium  &amp;#xB7;  Playbook ReviOS 26.10 integrato"
                           FontSize="12" Foreground="#9399B2" Margin="0,4,0,0"/&gt;
            &lt;/StackPanel&gt;
            &lt;Button x:Name="BtnRefresh" Grid.Column="1" Style="{StaticResource PillBtn}" VerticalAlignment="Center"
                    Content="&amp;#x1F504; Aggiorna" Padding="12,6"/&gt;
        &lt;/Grid&gt;

        &lt;!-- Live Status Badges (4 compact tiles) --&gt;
        &lt;UniformGrid Grid.Row="1" Columns="4" Margin="0,0,0,14"&gt;
            &lt;Border Background="#181825" CornerRadius="8" Padding="10,8" Margin="0,0,6,0" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;TextBlock Text="RETE" FontSize="10" FontWeight="Bold" Foreground="#7F849C"/&gt;
                    &lt;TextBlock x:Name="BadgeNet" Text="..." FontSize="12.5" FontWeight="SemiBold" Margin="0,2,0,0"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;
            &lt;Border Background="#181825" CornerRadius="8" Padding="10,8" Margin="3,0,3,0" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;TextBlock Text="PLAYBOOK REVIOS" FontSize="10" FontWeight="Bold" Foreground="#7F849C"/&gt;
                    &lt;TextBlock x:Name="BadgePb" Text="..." FontSize="12.5" FontWeight="SemiBold" Margin="0,2,0,0"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;
            &lt;Border Background="#181825" CornerRadius="8" Padding="10,8" Margin="3,0,3,0" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;TextBlock Text="DEFENDER" FontSize="10" FontWeight="Bold" Foreground="#7F849C"/&gt;
                    &lt;TextBlock x:Name="BadgeDef" Text="..." FontSize="12.5" FontWeight="SemiBold" Margin="0,2,0,0"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;
            &lt;Border Background="#181825" CornerRadius="8" Padding="10,8" Margin="6,0,0,0" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;TextBlock Text="LICENZA WINDOWS" FontSize="10" FontWeight="Bold" Foreground="#7F849C"/&gt;
                    &lt;TextBlock x:Name="BadgeAct" Text="..." FontSize="12.5" FontWeight="SemiBold" Margin="0,2,0,0"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;
        &lt;/UniformGrid&gt;

        &lt;!-- Step Cards --&gt;
        &lt;StackPanel Grid.Row="2"&gt;
            &lt;!-- Step 1 --&gt;
            &lt;Border Background="#181825" CornerRadius="10" Padding="14,11" Margin="0,0,0,10" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;Grid&gt;
                    &lt;Grid.RowDefinitions&gt;
                        &lt;RowDefinition Height="Auto"/&gt;
                        &lt;RowDefinition Height="Auto"/&gt;
                    &lt;/Grid.RowDefinitions&gt;
                    &lt;StackPanel Orientation="Horizontal" Margin="0,0,0,9"&gt;
                        &lt;Border Background="#313244" CornerRadius="10" Width="20" Height="20" Margin="0,0,8,0"&gt;
                            &lt;TextBlock Text="1" FontSize="11" FontWeight="Bold" Foreground="#89B4FA" HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;TextBlock Text="Sistema &amp;amp; Browser" FontSize="13.5" FontWeight="SemiBold" Foreground="#CDD6F4" VerticalAlignment="Center"/&gt;
                        &lt;TextBlock Text="  (opzionale)" FontSize="11.5" Foreground="#7F849C" VerticalAlignment="Center"/&gt;
                    &lt;/StackPanel&gt;
                    &lt;UniformGrid Grid.Row="1" Columns="4"&gt;
                        &lt;Button x:Name="BtnWifi" Style="{StaticResource PillBtn}" Content="&amp;#x1F4F6; Wi-Fi" Margin="0,0,4,0"/&gt;
                        &lt;Button x:Name="BtnHelium" Style="{StaticResource PillBtn}" Content="&amp;#x1F310; Helium" Margin="2,0,2,0"/&gt;
                        &lt;Button x:Name="BtnDrivers" Style="{StaticResource PillBtn}" Content="&amp;#x1F3AE; Driver Auto" Margin="2,0,2,0"/&gt;
                        &lt;Button x:Name="BtnPassword" Style="{StaticResource PillBtn}" Content="&amp;#x1F510; Password" Margin="4,0,0,0"/&gt;
                    &lt;/UniformGrid&gt;
                &lt;/Grid&gt;
            &lt;/Border&gt;

            &lt;!-- Step 2 --&gt;
            &lt;Border Background="#181825" CornerRadius="10" Padding="14,11" Margin="0,0,0,10" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;Grid&gt;
                    &lt;Grid.ColumnDefinitions&gt;
                        &lt;ColumnDefinition Width="*"/&gt;
                        &lt;ColumnDefinition Width="Auto"/&gt;
                    &lt;/Grid.ColumnDefinitions&gt;
                    &lt;StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,12,0"&gt;
                        &lt;StackPanel Orientation="Horizontal"&gt;
                            &lt;Border Background="#302A22" CornerRadius="10" Width="20" Height="20" Margin="0,0,8,0"&gt;
                                &lt;TextBlock Text="2" FontSize="11" FontWeight="Bold" Foreground="#F9E2AF" HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                            &lt;/Border&gt;
                            &lt;TextBlock Text="Disattiva temporaneamente Windows Defender" FontSize="13.5" FontWeight="SemiBold" Foreground="#CDD6F4"/&gt;
                        &lt;/StackPanel&gt;
                        &lt;TextBlock Text="Richiesto da AME Wizard (spegni Protezione in tempo reale e Tamper Protection; riattivabile poi dal Revision Tool)."
                                   FontSize="11.5" Foreground="#9399B2" Margin="28,3,0,0" TextWrapping="Wrap"/&gt;
                    &lt;/StackPanel&gt;
                    &lt;Button x:Name="BtnDefender" Grid.Column="1" Style="{StaticResource WarnBtn}" VerticalAlignment="Center"
                            Content="&amp;#x1F6E1; Apri Defender" Padding="14,9"/&gt;
                &lt;/Grid&gt;
            &lt;/Border&gt;

            &lt;!-- Step 3 --&gt;
            &lt;Border Background="#181825" CornerRadius="10" Padding="14,12" Margin="0,0,0,10" BorderBrush="#45475A" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;StackPanel Orientation="Horizontal" Margin="0,0,0,6"&gt;
                        &lt;Border Background="#23304A" CornerRadius="10" Width="20" Height="20" Margin="0,0,8,0"&gt;
                            &lt;TextBlock Text="3" FontSize="11" FontWeight="Bold" Foreground="#89B4FA" HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;TextBlock Text="Applica ReviOS 26.10" FontSize="13.5" FontWeight="SemiBold" Foreground="#CDD6F4"/&gt;
                        &lt;TextBlock Text="  &amp;#xB7;  Playbook gi&amp;#xE0; pronto in C:\ReviOS" FontSize="11.5" Foreground="#A6E3A1" VerticalAlignment="Center"/&gt;
                    &lt;/StackPanel&gt;
                    &lt;TextBlock Text="Scarica/avvia AME Wizard come Amministratore insieme a C:\ReviOS: trascina Revi-PB-26.10.apbx (puoi rimuovere Edge e mantenere WSL 2)."
                               FontSize="11.5" Foreground="#9399B2" Margin="28,0,0,10" TextWrapping="Wrap"/&gt;
                    &lt;Button x:Name="BtnLaunchAme" Style="{StaticResource PrimaryBtn}" Height="40"
                            Content="&amp;#x1F680; Avvia AME Wizard (Admin) + Apri C:\ReviOS"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;

            &lt;!-- Step 4 --&gt;
            &lt;Border Background="#181825" CornerRadius="10" Padding="14,11" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
                &lt;StackPanel&gt;
                    &lt;StackPanel Orientation="Horizontal" Margin="0,0,0,6"&gt;
                        &lt;Border Background="#1B2E28" CornerRadius="10" Width="20" Height="20" Margin="0,0,8,0"&gt;
                            &lt;TextBlock Text="4" FontSize="11" FontWeight="Bold" Foreground="#A6E3A1" HorizontalAlignment="Center" VerticalAlignment="Center"/&gt;
                        &lt;/Border&gt;
                        &lt;TextBlock Text="Ambiente Dev Ultra-Ottimizzato" FontSize="13.5" FontWeight="SemiBold" Foreground="#CDD6F4"/&gt;
                        &lt;TextBlock Text="  (dopo il riavvio di ReviOS)" FontSize="11.5" Foreground="#7F849C" VerticalAlignment="Center"/&gt;
                    &lt;/StackPanel&gt;
                    &lt;Button x:Name="BtnDevStack" Style="{StaticResource DevBtn}" Height="38"
                            Content="&amp;#x1F4BB; Installa Dev Stack (winget &amp;#xB7; choco &amp;#xB7; Git &amp;#xB7; Terminal &amp;#xB7; WSL 2 &amp;#xB7; Docker &amp;#xB7; Claude)"/&gt;
                &lt;/StackPanel&gt;
            &lt;/Border&gt;
        &lt;/StackPanel&gt;

        &lt;!-- Live Feedback Strip --&gt;
        &lt;Border Grid.Row="3" Background="#181825" CornerRadius="8" Padding="12,8" Margin="0,10,0,12" BorderBrush="#2A2B3D" BorderThickness="1"&gt;
            &lt;TextBlock x:Name="TxtLog" FontSize="11.5" Foreground="#BAC2DE" TextWrapping="Wrap"
                       Text="Utente predefinito: DevUser (Password iniziale: DevWin11!2026 - cambiala dal tasto 'Password'). Playbook Revi-PB-26.10.apbx, .wslconfig (sparseVhd) e .gitconfig gia' pronti."/&gt;
        &lt;/Border&gt;

        &lt;!-- Footer --&gt;
        &lt;Grid Grid.Row="4"&gt;
            &lt;Grid.ColumnDefinitions&gt;
                &lt;ColumnDefinition Width="*"/&gt;
                &lt;ColumnDefinition Width="Auto"/&gt;
                &lt;ColumnDefinition Width="Auto"/&gt;
            &lt;/Grid.ColumnDefinitions&gt;
            &lt;Button x:Name="BtnOpenFolder" Grid.Column="0" HorizontalAlignment="Left" Style="{StaticResource PillBtn}"
                    Content="&amp;#x1F4C2; C:\ReviOS" Padding="12,7"/&gt;
            &lt;Button x:Name="BtnSnooze" Grid.Column="1" Style="{StaticResource PillBtn}"
                    Content="&amp;#x23F0; Ricordamelo al riavvio" Padding="12,7" Margin="8,0"/&gt;
            &lt;Button x:Name="BtnDone" Grid.Column="2" Style="{StaticResource DoneBtn}"
                    Content="&amp;#x2705; Completato" Padding="16,7"/&gt;
        &lt;/Grid&gt;
    &lt;/Grid&gt;
&lt;/Window&gt;
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$BtnRefresh    = $window.FindName('BtnRefresh')
$BadgeNet      = $window.FindName('BadgeNet')
$BadgePb       = $window.FindName('BadgePb')
$BadgeDef      = $window.FindName('BadgeDef')
$BadgeAct      = $window.FindName('BadgeAct')
$TxtLog        = $window.FindName('TxtLog')
$BtnWifi       = $window.FindName('BtnWifi')
$BtnHelium     = $window.FindName('BtnHelium')
$BtnDrivers    = $window.FindName('BtnDrivers')
$BtnPassword   = $window.FindName('BtnPassword')
$BtnDefender   = $window.FindName('BtnDefender')
$BtnLaunchAme  = $window.FindName('BtnLaunchAme')
$BtnDevStack   = $window.FindName('BtnDevStack')
$BtnOpenFolder = $window.FindName('BtnOpenFolder')
$BtnSnooze     = $window.FindName('BtnSnooze')
$BtnDone       = $window.FindName('BtnDone')

$UpdateDashboard = {
    if (Test-InternetConnection) {
        $BadgeNet.Text = "Online"
        $BadgeNet.Foreground = '#A6E3A1'
    } else {
        $BadgeNet.Text = "Offline"
        $BadgeNet.Foreground = '#F38BA8'
    }

    $apbx = Find-PlaybookApbx
    if ($apbx) {
        $hash = (Get-FileHash -Path $apbx -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
        $BadgePb.Text = if ($hash -eq $ExpectedRevi2610Sha) { "26.10 Pronto" } else { "Pronto (.apbx)" }
        $BadgePb.Foreground = '#A6E3A1'
    } else {
        $BadgePb.Text = "Mancante"
        $BadgePb.Foreground = '#F9E2AF'
    }

    if (Get-DefenderReadyState) {
        $BadgeDef.Text = "Pronto per AME"
        $BadgeDef.Foreground = '#A6E3A1'
    } else {
        $BadgeDef.Text = "Da disattivare"
        $BadgeDef.Foreground = '#F9E2AF'
    }

    if (Get-WindowsProvisioningState) {
        $BadgeAct.Text = "Provisionata"
        $BadgeAct.Foreground = '#A6E3A1'
    } else {
        $BadgeAct.Text = "Opzionale"
        $BadgeAct.Foreground = '#9399B2'
    }
}

$BtnRefresh.Add_Click({
    &amp; $UpdateDashboard
    $TxtLog.Text = "Stato aggiornato."
})

$BtnWifi.Add_Click({ Start-Process 'ms-settings:network-wifi' })

$BtnPassword.Add_Click({
    Start-Process 'ms-settings:signinoptions'
    $TxtLog.Text = "Aperto Opzioni di accesso: clicca su 'Password' -&gt; 'Cambia' (password iniziale: DevWin11!2026) o aggiungi un PIN."
})

$BtnDrivers.Add_Click({
    $drvScript = 'C:\ReviOS\Install-AutoDrivers.ps1'
    if (-not (Test-Path $drvScript)) { $drvScript = 'C:\Win11\Tools\Install-AutoDrivers.ps1' }
    if (Test-Path $drvScript) {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-ExecutionPolicy', 'Bypass', '-NoProfile', '-File', "`"$drvScript`"") -Verb RunAs
        $TxtLog.Text = "Avviato rilevamento e installazione automatica silenziosa dei driver GPU, Chipset e VM (WHQL)!"
    }
})

$BtnHelium.Add_Click({
    $heliumExe = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
    if (Test-Path $heliumExe) {
        Start-Process -FilePath $heliumExe -ArgumentList '--make-default-browser' -ErrorAction SilentlyContinue
        Start-Process 'ms-settings:defaultapps'
        $TxtLog.Text = "Aperto App predefinite: seleziona Helium e clicca 'Imposta predefinito'."
    } elseif (Test-Path 'C:\Installers\helium-installer.exe') {
        $TxtLog.Text = "Avvio installazione Helium Browser..."
        Start-Process -FilePath 'C:\Installers\helium-installer.exe'
    }
})

$BtnDefender.Add_Click({
    try { Add-MpPreference -ExclusionPath 'C:\ReviOS', 'C:\Dev' -ErrorAction SilentlyContinue } catch {}
    Start-Process 'windowsdefender://threatsettings/'
    $TxtLog.Text = "Disattiva 'Protezione in tempo reale' e 'Protezione da manomissioni', poi torna qui e clicca 'Aggiorna'."
})

$BtnLaunchAme.Add_Click({
    $ameExe = Find-AmeWizardExe
    if (-not $ameExe) {
        if (-not (Test-InternetConnection)) {
            [System.Windows.MessageBox]::Show("Connettiti prima a Internet (o copia AME Wizard Beta.zip in C:\ReviOS).", "Offline", 'OK', 'Warning') | Out-Null
            return
        }
        $TxtLog.Text = "Download ed estrazione di AME Wizard Beta ufficiale in corso..."
        $window.Dispatcher.Invoke([action]{}, 'Background')
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $zipPath = Join-Path $ReviDir 'AME_Wizard_Beta.zip'
            if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
                &amp; curl.exe -fL $AmeDownloadUrl -o $zipPath
            } else {
                Invoke-WebRequest -Uri $AmeDownloadUrl -OutFile $zipPath -UseBasicParsing
            }
            if (-not (Test-Path $zipPath) -or ((Get-Item $zipPath).Length -lt 100000)) {
                throw "Download bloccato da Windows Defender: completa prima il passo 2 (Disattiva Protezione in tempo reale)."
            }
            Expand-Archive -Path $zipPath -DestinationPath $ReviDir -Force
            Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
            $ameExe = Find-AmeWizardExe
        } catch {
            [System.Windows.MessageBox]::Show("Impossibile scaricare/estrarre AME Wizard.`nAssicurati di aver completato il Passo 2 (Disattiva Defender)!`n`n$_", "Defender attivo", 'OK', 'Warning') | Out-Null
            return
        }
    }

    &amp; $UpdateDashboard
    Start-Process 'explorer.exe' -ArgumentList $ReviDir
    Start-Process -FilePath $ameExe -WorkingDirectory $ReviDir -Verb RunAs
    $TxtLog.Text = "AME Wizard avviato! Trascina Revi-PB-26.10.apbx dalla finestra C:\ReviOS dentro AME Wizard."
})

$BtnDevStack.Add_Click({
    $devScript = 'C:\ReviOS\Install-DevStack.ps1'
    if (-not (Test-Path $devScript)) { $devScript = 'C:\Win11\Tools\Install-DevStack.ps1' }
    if (-not (Test-Path $devScript)) {
        [System.Windows.MessageBox]::Show("Script Install-DevStack.ps1 non trovato in C:\ReviOS.", "Errore", 'OK', 'Error') | Out-Null
        return
    }
    $choice = [System.Windows.MessageBox]::Show(
        "Vuoi includere anche Docker Desktop oltre a winget + Chocolatey + Git + Windows Terminal + PowerShell 7 + WSL 2 (sparseVhd) + Claude Desktop?`n`n- SI: Includi Docker Desktop`n- NO: Solo stack leggero (ideale per Docker Engine dentro WSL 2)",
        "Dev Stack &amp; Docker",
        [System.Windows.MessageBoxButton]::YesNoCancel,
        [System.Windows.MessageBoxImage]::Question
    )
    if ($choice -eq [System.Windows.MessageBoxResult]::Cancel) { return }
    $argsList = @('-ExecutionPolicy', 'Bypass', '-NoProfile', '-File', "`"$devScript`"")
    if ($choice -eq [System.Windows.MessageBoxResult]::Yes) { $argsList += '-IncludeDockerDesktop' }
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argsList -Verb RunAs
    $TxtLog.Text = "Avviato Install-DevStack.ps1 come Amministratore!"
})

$BtnOpenFolder.Add_Click({ Start-Process 'explorer.exe' -ArgumentList $ReviDir })

$BtnSnooze.Add_Click({
    Enable-AutoStart
    $TxtLog.Text = "Promemoria impostato: questo assistente si riaprira' al prossimo riavvio."
    $window.Close()
})

$BtnDone.Add_Click({
    Disable-AutoStart
    $window.Close()
})

&amp; $UpdateDashboard
[void]$window.ShowDialog()

</File></Extensions>
</unattend>
