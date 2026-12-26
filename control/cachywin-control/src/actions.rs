use serde::{Deserialize, Serialize};
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;

pub const CREATE_NO_WINDOW: u32 = 0x08000000;
const CONFIG_PATH: &str = r"C:\Program Files\CachyWin\config.json";

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OptimizerConfig {
    pub power_mode: String,
    pub smart_trim_enabled: bool,
    pub eco_qos_enabled: bool,
    pub timer_resolution_100ns: u32,
    #[serde(default)]
    pub ultimate_plan_guid: String,
    #[serde(default = "default_balanced_guid")]
    pub balanced_plan_guid: String,
}

fn default_balanced_guid() -> String {
    "381b4222-f694-41f0-9685-ff5bb260df2e".into()
}

impl Default for OptimizerConfig {
    fn default() -> Self {
        Self {
            power_mode: "auto".into(),
            smart_trim_enabled: true,
            eco_qos_enabled: true,
            timer_resolution_100ns: 5000,
            ultimate_plan_guid: String::new(),
            balanced_plan_guid: default_balanced_guid(),
        }
    }
}

pub fn load_config() -> OptimizerConfig {
    fs::read_to_string(CONFIG_PATH)
        .ok()
        .and_then(|s| serde_json::from_str::<OptimizerConfig>(&s).ok())
        .unwrap_or_default()
}

pub fn save_config(cfg: &OptimizerConfig) -> Result<(), String> {
    if let Some(parent) = Path::new(CONFIG_PATH).parent() {
        let _ = fs::create_dir_all(parent);
    }
    let s = serde_json::to_string_pretty(cfg).map_err(|e| e.to_string())?;
    fs::write(CONFIG_PATH, s).map_err(|e| format!("Errore salvataggio config (serve Admin?): {}", e))
}

pub fn exec_silent(prog: &str, args: &[&str]) -> Result<String, String> {
    let out = Command::new(prog)
        .args(args)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| format!("Avvio {} fallito: {}", prog, e))?;
    let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
    let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
    if out.status.success() {
        Ok(if stdout.is_empty() { "OK".into() } else { stdout })
    } else {
        Err(format!("rc={} {} {}", out.status.code().unwrap_or(-1), stdout, stderr))
    }
}

pub fn toggle_service(name: &str, mode: &str) -> Result<String, String> {
    match mode {
        "auto" => {
            exec_silent("sc.exe", &["config", name, "start=", "auto"])?;
            let _ = exec_silent("sc.exe", &["start", name]);
            Ok(format!("{} sempre attivo", name))
        }
        "start" => {
            exec_silent("sc.exe", &["config", name, "start=", "demand"])?;
            let _ = exec_silent("sc.exe", &["start", name]);
            Ok(format!("{} acceso", name))
        }
        "manual" => {
            let _ = exec_silent("sc.exe", &["stop", name]);
            exec_silent("sc.exe", &["config", name, "start=", "demand"])?;
            Ok(format!("{} parte solo su richiesta", name))
        }
        "disable" => {
            let _ = exec_silent("sc.exe", &["stop", name]);
            exec_silent("sc.exe", &["config", name, "start=", "disabled"])?;
            Ok(format!("{} disattivato", name))
        }
        _ => Err("Modo non valido".into()),
    }
}

pub fn toggle_hypervisor(enable_auto: bool) -> Result<String, String> {
    let val = if enable_auto { "Auto" } else { "Off" };
    exec_silent("bcdedit.exe", &["/set", "hypervisorlaunchtype", val])?;
    Ok(format!("Hypervisor {}: riavviare il PC.", if enable_auto { "attivo" } else { "spento" }))
}

pub fn set_power_mode(mode: &str) -> Result<String, String> {
    let mut cfg = load_config();
    cfg.power_mode = mode.to_string();
    save_config(&cfg)?;
    if mode == "ultimate" {
        // v36 final: use the Ultimate plan GUID actually created at install time (config.json),
        // falling back to the classic GUID only when the config has none.
        let guid = cfg.ultimate_plan_guid.trim();
        let target = if guid.is_empty() { "c7c5c482-c4cc-4117-b5e8-edbaa9b6c599" } else { guid };
        let _ = exec_silent("powercfg.exe", &["/setactive", target]);
    } else if mode == "balanced" {
        let guid = cfg.balanced_plan_guid.trim();
        let target = if guid.is_empty() { "381b4222-f694-41f0-9685-ff5bb260df2e" } else { guid };
        let _ = exec_silent("powercfg.exe", &["/setactive", target]);
    }
    Ok(format!("Profilo energetico: {}.", match mode { "ultimate" => "sempre massimo", "balanced" => "sempre bilanciato", _ => "automatico" }))
}

pub fn toggle_smart_trim(enable: bool) -> Result<String, String> {
    let mut cfg = load_config();
    cfg.smart_trim_enabled = enable;
    save_config(&cfg)?;
    Ok(format!("Recupero della memoria {}.", if enable { "attivo" } else { "spento" }))
}

pub fn toggle_eco_qos(enable: bool) -> Result<String, String> {
    let mut cfg = load_config();
    cfg.eco_qos_enabled = enable;
    save_config(&cfg)?;
    Ok(format!("Programmi secondari a basso consumo: {}.", if enable { "attivo" } else { "spento" }))
}

pub fn toggle_argus_taskmgr(enable: bool) -> Result<String, String> {
    let key = r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe";
    if enable {
        exec_silent("reg.exe", &["add", key, "/v", "Debugger", "/t", "REG_SZ", "/d", r"C:\Program Files\Argus\argus.exe", "/f"])?;
        Ok("Ctrl+Maiusc+Esc apre Argus.".into())
    } else {
        let _ = exec_silent("reg.exe", &["delete", key, "/v", "Debugger", "/f"]);
        Ok("Ctrl+Maiusc+Esc apre il gestore di Windows.".into())
    }
}

pub fn toggle_ipv6(enable: bool) -> Result<String, String> {
    let cmd = if enable { "Enable-NetAdapterBinding -Name '*' -ComponentID ms_tcpip6" } else { "Disable-NetAdapterBinding -Name '*' -ComponentID ms_tcpip6" };
    exec_silent("powershell.exe", &["-NoProfile", "-Command", cmd])?;
    Ok(if enable { "IPv6 attivo su tutte le schede.".into() } else { "IPv6 spento su tutte le schede.".into() })
}

pub fn cleanup_residuals() -> Result<String, String> {
    let ps = r#"
$targets = @('C:\Dev','C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\prep.log','C:\Windows\Temp\pkg','C:\Program Files\ImDisk','C:\Program Files\CachyWin\VramRamDisk-Manager.ps1','C:\Users\Public\Desktop\Argus.lnk',"$env:USERPROFILE\Desktop\DigUp.lnk")
if (Test-Path 'C:\ProgramData\CachyWin\WSL\Ubuntu\ext4.vhdx') { $targets += 'C:\ProgramData\CachyWin\WSL\rootfs.tar.gz' }
$removed = 0
foreach ($t in $targets) { if (Test-Path $t) { Remove-Item $t -Recurse -Force -EA SilentlyContinue; $removed++ } }
Get-Volume | ? { $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq '' -and $_.Size -eq 0 -and $_.DriveLetter } | % { cmd /c "mountvol $($_.DriveLetter): /d" 2>$null; $removed++ }
Write-Output "Rimossi $removed residui."
"#;
    exec_silent("powershell.exe", &["-NoProfile", "-Command", ps])
}

pub fn open_dev_drive_settings() {
    let _ = Command::new("cmd.exe").args(["/c", "start", "", "ms-settings:disksandvolumes"]).creation_flags(CREATE_NO_WINDOW).spawn();
}

pub fn launch_wsl2_docker_setup() {
    let user_prof = std::env::var("USERPROFILE").unwrap_or_else(|_| r"C:\Users\DevUser".into());
    let script = format!(r"{}\Dev\Setup-WSL2-Docker.sh", user_prof);
    if Path::new(r"C:\Program Files\WezTerm\wezterm-gui.exe").exists() {
        let wsl_path = format!("/mnt/c/Users/{}/Dev/Setup-WSL2-Docker.sh", std::path::Path::new(&user_prof).file_name().and_then(|s| s.to_str()).unwrap_or("DevUser"));
        let _ = Command::new(r"C:\Program Files\WezTerm\wezterm-gui.exe")
            .args(["start", "--", "wsl.exe", "bash", "-lc", &format!("cat '{}'; echo; echo 'Premi Invio per eseguire il setup Docker nativo WSL2 o Ctrl+C per uscire'; read; bash '{}'", wsl_path, wsl_path)])
            .spawn();
    } else {
        let _ = Command::new("cmd.exe").args(["/c", "start", "", &script]).spawn();
    }
}

pub fn relaunch_as_admin(page: &str) -> bool {
    if let Ok(exe) = std::env::current_exe() {
        let p = exe.to_string_lossy().replace('\'', "''");
        // il rifiuto del consenso lascia aperta la finestra di adesso
        let ps = format!("try {{ Start-Process -FilePath '{p}' -ArgumentList '--page','{page}' -Verb RunAs -ErrorAction Stop }} catch {{ exit 1 }}");
        return exec_silent("powershell.exe", &["-NoProfile", "-Command", &ps]).is_ok();
    }
    false
}
