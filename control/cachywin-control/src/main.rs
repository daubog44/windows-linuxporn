#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
//! Orbit: centro di controllo di CachyWin. Senza argomenti (o con `--page nome`) apre la finestra, altrimenti riga di comando.

mod actions;
mod audit;
mod backrest;
mod backup;
mod pages;
mod tools;
mod tweaks;
mod ui;
mod update;
mod wsl;

use audit::{run_full_audit, AuditReport, CheckStatus};
use gpui::{prelude::*, px, size, App, Application, Bounds, TitlebarOptions, WindowBounds, WindowOptions};

/// --check-updates | --apply-updates [--dry-run] [--repair] | --rollback-updates | --set-updates | --install-update-task
/// Opzioni comuni: --channel stable|beta, --source URL|cartella (solo per questa esecuzione; con --set-updates si salva),
/// --json, --out file. Uscita: 0 ok, 1 errore, 2 uso errato, 10 aggiornamenti disponibili (solo --check-updates).
fn update_cli(args: &[String]) -> Option<(i32, String)> {
    let has = |n: &str| args.iter().any(|a| a == n);
    let val = |n: &str| args.windows(2).find(|w| w[0] == n).map(|w| w[1].clone());
    let env = update::Env::system();
    let mut cfg = update::load_config(&env);
    if let Some(c) = val("--channel") {
        if c != "stable" && c != "beta" {
            return Some((2, format!("Canale '{c}' sconosciuto: stable o beta")));
        }
        cfg.channel = c;
    }
    if let Some(s) = val("--source") {
        cfg.source = if s == "default" { String::new() } else { s };
    }
    let tx_out = |r: Result<update::Transaction, String>| match r {
        Ok(t) if has("--json") => (0, serde_json::to_string_pretty(&t).unwrap_or_default()),
        Ok(t) => (0, format!("{} versione {}: {}", t.status, t.version, if t.components.is_empty() { "nessun componente".into() } else { t.components.join(", ") })),
        Err(e) if has("--json") => (1, serde_json::json!({ "status": "error", "error": e }).to_string()),
        Err(e) => (1, format!("ERRORE: {e}")),
    };
    if has("--check-updates") {
        let c = update::check(&env, &cfg);
        let pending = c.pending();
        if has("--scheduled") && cfg.auto_apply && pending > 0 {
            return Some(tx_out(update::apply(&env, &cfg, &update::ApplyOptions { dry_run: false, repair: false })));
        }
        let text = if has("--json") {
            serde_json::to_string_pretty(&c).unwrap_or_default()
        } else if !c.ok {
            format!("ERRORE: {}", c.error)
        } else {
            let mut s = format!("Canale {} versione {} ({}): {} aggiornamenti\n", c.channel, c.version, c.released_at, pending);
            for r in &c.components {
                s.push_str(&format!("  {:<20} {:<12} -> {:<12} {}\n", r.id, r.current, r.available, r.status));
            }
            s
        };
        // il task pianificato non deve risultare "fallito" solo perche' ci sono novita' o manca la rete
        let code = if has("--scheduled") { 0 } else if !c.ok { 1 } else if pending > 0 { 10 } else { 0 };
        return Some((code, text));
    }
    if has("--apply-updates") {
        return Some(tx_out(update::apply(&env, &cfg, &update::ApplyOptions { dry_run: has("--dry-run"), repair: has("--repair") })));
    }
    if has("--rollback-updates") {
        return Some(tx_out(update::rollback(&env)));
    }
    if has("--set-updates") {
        match val("--auto-apply").as_deref() {
            Some("on") => cfg.auto_apply = true,
            Some("off") => cfg.auto_apply = false,
            Some(_) => return Some((2, "--auto-apply on|off".into())),
            None => {}
        }
        return Some(match update::save_config(&env, &cfg) {
            Ok(()) => (0, serde_json::to_string_pretty(&cfg).unwrap_or_default()),
            Err(e) => (1, format!("ERRORE: {e}")),
        });
    }
    if has("--install-update-task") {
        return Some(match update::install_task() {
            Ok(m) => (0, m),
            Err(e) => (1, format!("ERRORE: {e}")),
        });
    }
    None
}

/// Testo di `--verify` e del rapporto. `real_fail`: FAIL che contano con `--ignore-user`.
pub fn verify_text(rep: &AuditReport, real_fail: Option<usize>) -> String {
    let mut s = format!(
        "Orbit {} Audit: PASS={} WARN={} FAIL={}{} | RAM={}/{}MB (uptime {} min) Procs={} Svcs={} C={}GB (netti {}GB, pagefile/swap {}GB)\n",
        env!("CARGO_PKG_VERSION"),
        rep.pass_count,
        rep.warn_count,
        rep.fail_count,
        real_fail.map_or_else(String::new, |n| format!(" (FAIL reali esclusi HKCU={n})")),
        rep.metrics.ram_used_mb,
        rep.metrics.ram_total_mb,
        rep.metrics.uptime_min,
        rep.metrics.cpu_procs,
        rep.metrics.running_services,
        rep.metrics.c_used_gb,
        rep.metrics.c_net_gb,
        rep.metrics.c_sysfiles_gb
    );
    s.push_str(&format!(
        "Manutenzione: status={} last={} reclaimed={:.1}MB drift={} | weekly={} | selfheal={} (ultimo {}, ripristinati {})\n",
        rep.maintenance.status,
        rep.maintenance.last_run,
        rep.maintenance.reclaimed_mb,
        rep.maintenance.drift_summary,
        rep.maintenance.weekly_task,
        rep.maintenance.selfheal_task,
        rep.maintenance.selfheal_last,
        rep.maintenance.selfheal_restored
    ));
    s.push_str(&format!(
        "Aggiornamenti: {} disponibili | ultimo controllo {} | ultima applicazione {}\nBackup: immagine {} | file {}\n",
        rep.updates.pending, rep.updates.last_check, rep.updates.last_apply, rep.backup.image.summary(), rep.backup.files.summary()
    ));
    for c in &rep.checks {
        let tag = match c.status {
            CheckStatus::Pass => "PASS",
            CheckStatus::Warn => "WARN",
            CheckStatus::Fail => "FAIL",
        };
        s.push_str(&format!("[{tag}] {} :: {} -> {} (expected: {})\n", c.category, c.name, c.actual, c.expected));
    }
    s
}

/// --tweaks [--json] | --tweak id=valore | --undo | --awake [minuti] [--display] | --awake-stop | --dev-link percorso|local
/// --wsl-idle [--now] (task CachyWin-WslIdle) | --wsl-stop | --claude (voce del menu Start)
fn tools_cli(args: &[String]) -> Option<(i32, String)> {
    let has = |n: &str| args.iter().any(|a| a == n);
    let val = |n: &str| args.windows(2).find(|w| w[0] == n).map(|w| w[1].clone());
    let out = |r: Result<String, String>| match r {
        Ok(s) => (0, s),
        Err(e) => (1, format!("ERRORE: {e}")),
    };
    if has("--tweaks") {
        let list: Vec<_> = tweaks::TWEAKS.iter().map(|t| (t, t.read())).collect();
        return Some((0, if has("--json") {
            serde_json::to_string_pretty(&list.iter().map(|(t, v)| serde_json::json!({ "id": t.id, "value": v, "default": t.default(), "options": t.options.iter().map(|o| o.0).collect::<Vec<_>>() })).collect::<Vec<_>>()).unwrap_or_default()
        } else {
            list.iter().map(|(t, v)| format!("{:<13} {:<10} (CachyWin: {}) {}\n", t.id, v, t.default(), t.title)).collect()
        }));
    }
    if has("--tweak") {
        let v = val("--tweak").unwrap_or_default();
        return Some(match v.split_once('=') {
            Some((id, v)) => out(tweaks::apply(id, v)),
            None => (2, "--tweak id=valore; l'elenco con --tweaks".into()),
        });
    }
    if has("--undo") {
        return Some(out(tweaks::undo()));
    }
    if has("--wsl-idle") {
        return Some(out(wsl::idle(has("--now"))));
    }
    if has("--wsl-stop") {
        return Some(out(wsl::shutdown()));
    }
    if has("--claude") {
        return Some(out(tools::open_claude()));
    }
    if has("--awake-stop") {
        return Some(out(tools::set_awake(false, 0)));
    }
    if has("--awake") {
        return Some((tools::awake_run(args), String::new()));
    }
    if has("--dev-link") {
        let v = val("--dev-link").unwrap_or_default();
        return Some(out(tools::dev_link(if v == "local" { "" } else { &v })));
    }
    None
}

fn handle_cli() -> Option<i32> {
    let args: Vec<String> = std::env::args().collect();
    if args.len() <= 1 {
        return None;
    }
    unsafe {
        windows_sys::Win32::System::Console::AttachConsole(u32::MAX);
    }
    let is_json = args.iter().any(|a| a == "--json");
    // --ignore-user: esclude i check HKCU/profilo-utente (user_scoped) dal codice di uscita.
    // Usato dal gate golden (Audit Mode come Administrator) e per i verify come SYSTEM via QGA.
    let ignore_user = args.iter().any(|a| a == "--ignore-user");
    let out_file = args
        .windows(2)
        .find(|w| w[0] == "--out")
        .map(|w| w[1].clone());

    // Backrest a richiesta: --backrest [--idle-minutes N] [--no-browser] | --backrest-stop [--quiet]
    if args.iter().any(|a| a == "--backrest-stop") {
        return Some(backrest::stop(&args));
    }
    if args.iter().any(|a| a == "--backrest") {
        return Some(backrest::open(&args));
    }

    if let Some((code, text)) = update_cli(&args).or_else(|| tools_cli(&args)) {
        if let Some(path) = &out_file {
            let _ = std::fs::write(path, &text);
        }
        println!("{text}");
        return Some(code);
    }

    if args.iter().any(|a| a == "--verify") {
        let rep = run_full_audit();
        let eff_fail = if ignore_user {
            rep.checks
                .iter()
                .filter(|c| !c.user_scoped && c.status == CheckStatus::Fail)
                .count()
        } else {
            rep.fail_count
        };
        let text = if is_json {
            serde_json::to_string_pretty(&rep).unwrap_or_default()
        } else {
            verify_text(&rep, ignore_user.then_some(eff_fail))
        };
        if let Some(path) = out_file {
            let _ = std::fs::write(&path, &text);
        }
        println!("{}", text);
        return Some(if eff_fail == 0 { 0 } else { 1 });
    }
    None
}

fn main() {
    if let Some(code) = handle_cli() {
        std::process::exit(code);
    }

    Application::new().run(|cx: &mut App| {
        let bounds = Bounds::centered(None, size(px(1180.), px(760.)), cx);
        cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                titlebar: Some(TitlebarOptions { title: Some("Orbit".into()), ..Default::default() }),
                window_min_size: Some(size(px(820.), px(520.))),
                ..Default::default()
            },
            |_, cx| cx.new(ui::Orbit::new),
        )
        .unwrap();
        cx.on_window_closed(|cx| cx.quit()).detach();
        cx.activate(true);
    });
}
