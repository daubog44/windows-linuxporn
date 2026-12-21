#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod actions;
mod audit;

use actions::{read_toggle_states, ToggleStates};
use audit::{run_full_audit, AuditReport, CheckStatus};
use gpui::{
    div, prelude::*, px, rgb, size, App, Application, Bounds, Context, Render, Window,
    WindowBounds, WindowOptions,
};

#[derive(Clone, Copy, PartialEq, Eq)]
enum Tab {
    Dashboard,
    Toggles,
    DevWsl,
    HardwareUefi,
}

struct ControlApp {
    tab: Tab,
    report: AuditReport,
    toggles: ToggleStates,
    status_msg: String,
    status_err: bool,
}

impl ControlApp {
    fn new() -> Self {
        Self {
            tab: Tab::Dashboard,
            report: run_full_audit(),
            toggles: read_toggle_states(),
            status_msg: "Audit iniziale completato â€” tutte le verifiche eseguite in locale.".into(),
            status_err: false,
        }
    }

    fn refresh(&mut self) {
        self.report = run_full_audit();
        self.toggles = read_toggle_states();
    }

    fn apply_action(&mut self, res: Result<String, String>) {
        match res {
            Ok(msg) => {
                self.status_msg = msg;
                self.status_err = false;
            }
            Err(err) => {
                self.status_msg = err;
                self.status_err = true;
            }
        }
        self.refresh();
    }

    fn render_kpi(&self, title: &str, value: String, sub: &str, accent: u32) -> impl IntoElement {
        div()
            .flex_1()
            .flex()
            .flex_col()
            .gap_1()
            .p_3()
            .rounded_md()
            .bg(rgb(0x181c24))
            .border_1()
            .border_color(rgb(0x283040))
            .child(div().text_xs().text_color(rgb(0x94a3b8)).child(title.to_string()))
            .child(div().text_lg().font_weight(gpui::FontWeight::BOLD).text_color(rgb(accent)).child(value))
            .child(div().text_xs().text_color(rgb(0x64748b)).child(sub.to_string()))
    }

    fn tab_button(&self, id: &'static str, label: &str, target: Tab, cx: &mut Context<Self>) -> impl IntoElement {
        let active = self.tab == target;
        div()
            .id(id)
            .px_3()
            .py_2()
            .rounded_md()
            .cursor_pointer()
            .bg(if active { rgb(0x1f2937) } else { rgb(0x111318) })
            .border_1()
            .border_color(if active { rgb(0x2dd4bf) } else { rgb(0x232936) })
            .text_sm()
            .font_weight(if active { gpui::FontWeight::SEMIBOLD } else { gpui::FontWeight::NORMAL })
            .text_color(if active { rgb(0x2dd4bf) } else { rgb(0xcbd5e1) })
            .on_click(cx.listener(move |this, _ev, _w, cx| {
                this.tab = target;
                cx.notify();
            }))
            .child(label.to_string())
    }

    fn action_btn(
        &self,
        id: &'static str,
        label: &str,
        active: bool,
        cx: &mut Context<Self>,
        f: impl Fn(&mut Self) + 'static,
    ) -> impl IntoElement {
        div()
            .id(id)
            .px_2p5()
            .py_1()
            .rounded_sm()
            .cursor_pointer()
            .bg(if active { rgb(0x0f766e) } else { rgb(0x232a36) })
            .border_1()
            .border_color(if active { rgb(0x2dd4bf) } else { rgb(0x364152) })
            .text_xs()
            .text_color(if active { rgb(0xf0fdfa) } else { rgb(0xcbd5e1) })
            .on_click(cx.listener(move |this, _ev, _w, cx| {
                f(this);
                cx.notify();
            }))
            .child(label.to_string())
    }

    fn render_dashboard(&self, cx: &mut Context<Self>) -> impl IntoElement {
        let m = &self.report.metrics;
        let rows = self.report.checks.iter().enumerate().map(|(i, c)| {
            let (badge_bg, badge_fg, badge_txt) = match c.status {
                CheckStatus::Pass => (0x064e3b, 0x34d399, "PASS"),
                CheckStatus::Warn => (0x78350f, 0xfbbf24, "WARN"),
                CheckStatus::Fail => (0x7f1d1d, 0xf87171, "FAIL"),
            };
            div()
                .id(("chk-row", i))
                .flex()
                .items_center()
                .justify_between()
                .px_3()
                .py_1p5()
                .rounded_sm()
                .bg(if i % 2 == 0 { rgb(0x151922) } else { rgb(0x181c26) })
                .child(
                    div()
                        .flex()
                        .flex_col()
                        .w(px(330.))
                        .child(div().text_xs().text_color(rgb(0x64748b)).child(c.category.clone()))
                        .child(div().text_sm().text_color(rgb(0xe2e8f0)).child(c.name.clone())),
                )
                .child(div().w(px(210.)).text_xs().text_color(rgb(0x94a3b8)).child(format!("Atteso: {}", c.expected)))
                .child(div().w(px(260.)).text_xs().text_color(rgb(0xdbeafe)).child(c.actual.clone()))
                .child(
                    div()
                        .px_2()
                        .py_0p5()
                        .rounded_sm()
                        .bg(rgb(badge_bg))
                        .text_xs()
                        .font_weight(gpui::FontWeight::BOLD)
                        .text_color(rgb(badge_fg))
                        .child(badge_txt),
                )
        });

        div()
            .flex()
            .flex_col()
            .flex_1()
            .min_h_0()
            .gap_3()
            .child(
                div()
                    .flex()
                    .gap_2()
                    .child(self.render_kpi("RAM In Uso", format!("{} / {} MB", m.ram_used_mb, m.ram_total_mb), &format!("{} GB fisici | uptime {} min", m.total_ram_gb, m.uptime_min), 0x2dd4bf))
                    .child(self.render_kpi("Processi / SvcHost", format!("{} / {}", m.cpu_procs, m.svchost_procs), &format!("{} servizi attivi", m.running_services), 0x38bdf8))
                    .child(self.render_kpi("Disco C: dati netti", format!("{} GB netti", m.c_net_gb), &format!("{} GB usati (pagefile/swap {} GB) | {} | {} GB liberi", m.c_used_gb, m.c_sysfiles_gb, m.compact_os, m.c_free_gb), 0xa78bfa))
                    .child(self.render_kpi("VBS / ETW Loggers", format!("VBS={} | ETW={}", m.vbs_status, m.active_autologgers), &m.power_scheme, 0x34d399)),
            )
            .child({
                let mt = &self.report.maintenance;
                let st_color = if mt.status == "ok" { 0x34d399 } else if mt.status == "never" { 0xfbbf24 } else { 0xf87171 };
                let next_run = if mt.next_run.is_empty() { "n/d".to_string() } else { mt.next_run.clone() };
                div()
                    .flex()
                    .flex_col()
                    .gap_1()
                    .px_3()
                    .py_2()
                    .rounded_md()
                    .bg(rgb(0x181c24))
                    .border_1()
                    .border_color(rgb(0x283040))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .justify_between()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap_2()
                                    .child(div().text_sm().font_weight(gpui::FontWeight::BOLD).text_color(rgb(0x2dd4bf)).child("Manutenzione Zero-Touch & Self-Healing (v39)"))
                                    .child(div().px_2().py_0p5().rounded_sm().bg(rgb(0x0f172a)).text_xs().text_color(rgb(st_color)).child(format!("Ultimo task: {} ({})", mt.status, mt.last_run))),
                            )
                            .child(
                                div()
                                    .flex()
                                    .gap_2()
                                    .child(self.action_btn("btn-run-maint", "Esegui Manutenzione Ora", true, cx, |this| {
                                        let r = actions::exec_silent("schtasks.exe", &["/Run", "/TN", "CachyWin-Maintenance"])
                                            .map(|_| "Manutenzione avviata in background come SYSTEM. Attendere 15-90s e premere 'Riesegui Verifica'.".to_string());
                                        this.apply_action(r);
                                    }))
                                    .child(self.action_btn("btn-run-selfheal", "Esegui Self-Heal Ora", false, cx, |this| {
                                        let r = actions::exec_silent("schtasks.exe", &["/Run", "/TN", "CachyWin-SelfHeal-WU"])
                                            .map(|_| "Self-Healing Windows Update avviato come SYSTEM.".to_string());
                                        this.apply_action(r);
                                    })),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .gap_4()
                            .text_xs()
                            .text_color(rgb(0x94a3b8))
                            .child(format!("Spazio C: {:+.1} MB in {:.0}s", mt.reclaimed_mb, mt.duration_sec))
                            .child(format!("Drift vs golden: {}", mt.drift_summary))
                            .child(format!("Prossima esecuzione: {}", next_run))
                            .child(format!("Task self-heal WU: {}", mt.selfheal_task)),
                    )
                    .child(
                        div()
                            .text_xs()
                            .text_color(rgb(0x64748b))
                            .child(format!("Self-Healing Windows Update (Event 19/43): ultimo {} â€” servizi ripristinati {}", mt.selfheal_last, mt.selfheal_restored)),
                    )
            })            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .px_3()
                    .py_2()
                    .rounded_md()
                    .bg(rgb(0x181c24))
                    .border_1()
                    .border_color(rgb(0x283040))
                    .child(
                        div()
                            .flex()
                            .gap_3()
                            .text_sm()
                            .child(div().text_color(rgb(0x34d399)).child(format!("PASS: {}", self.report.pass_count)))
                            .child(div().text_color(rgb(0xfbbf24)).child(format!("WARN: {}", self.report.warn_count)))
                            .child(div().text_color(rgb(0xf87171)).child(format!("FAIL: {}", self.report.fail_count))),
                    )
                    .child(
                        div()
                            .flex()
                            .gap_2()
                            .child(self.action_btn("btn-reverify", "Riesegui Verifica", true, cx, |this| {
                                this.refresh();
                                this.status_msg = "Verifica completa aggiornata.".into();
                                this.status_err = false;
                            }))
                            .child(self.action_btn("btn-clean-res", "Pulisci Residui", false, cx, |this| {
                                let r = actions::cleanup_residuals();
                                this.apply_action(r);
                            })),
                    ),
            )
            .child(
                div()
                    .id("audit-scroll")
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_h_0()
                    .overflow_y_scroll()
                    .gap_1()
                    .pr_1()
                    .children(rows),
            )
    }

    fn toggle_row(&self, title: &str, desc: &str, state_txt: &str, buttons: Vec<gpui::AnyElement>) -> impl IntoElement {
        div()
            .flex()
            .items_center()
            .justify_between()
            .px_3()
            .py_2p5()
            .rounded_md()
            .bg(rgb(0x161a23))
            .border_1()
            .border_color(rgb(0x252d3d))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap_0p5()
                    .child(div().text_sm().font_weight(gpui::FontWeight::SEMIBOLD).text_color(rgb(0xf1f5f9)).child(title.to_string()))
                    .child(div().text_xs().text_color(rgb(0x94a3b8)).child(desc.to_string())),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap_2()
                    .child(div().px_2().py_0p5().rounded_sm().bg(rgb(0x0f172a)).text_xs().text_color(rgb(0x38bdf8)).child(state_txt.to_string()))
                    .children(buttons),
            )
    }

    fn render_toggles(&self, cx: &mut Context<Self>) -> impl IntoElement {
        let t = &self.toggles;
        div()
            .id("toggles-scroll")
            .flex()
            .flex_col()
            .flex_1()
            .min_h_0()
            .overflow_y_scroll()
            .gap_2()
            .child(self.toggle_row(
                "Stampante (Servizio Spooler)",
                "Su Manual occupa 0 MB in idle e parte automaticamente alla stampa; Avvia per forzare.",
                &t.spooler,
                vec![
                    self.action_btn("sp-man", "Manual", t.spooler == "Manual", cx, |s| { let r = actions::toggle_service("Spooler", "manual"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("sp-on", "Avvia", t.spooler == "Running", cx, |s| { let r = actions::toggle_service("Spooler", "start"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("sp-off", "Disabilita", t.spooler == "Disabled", cx, |s| { let r = actions::toggle_service("Spooler", "disable"); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Bluetooth (bthserv)",
                "Su Manual occupa 0 MB finchÃ© non colleghi auricolari, controller o periferiche BT.",
                &t.bluetooth,
                vec![
                    self.action_btn("bt-man", "Manual", t.bluetooth == "Manual", cx, |s| { let r = actions::toggle_service("bthserv", "manual"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("bt-off", "Disabilita", t.bluetooth == "Disabled", cx, |s| { let r = actions::toggle_service("bthserv", "disable"); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Condivisione File & Rete SMB (LanmanServer)",
                "Impostalo su Manual o Disabilitato se non condividi cartelle Windows in LAN.",
                &t.smb_server,
                vec![
                    self.action_btn("smb-man", "Manual", t.smb_server == "Manual", cx, |s| { let r = actions::toggle_service("LanmanServer", "manual"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("smb-on", "Avvia", t.smb_server == "Running", cx, |s| { let r = actions::toggle_service("LanmanServer", "start"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("smb-off", "Disabilita", t.smb_server == "Disabled", cx, |s| { let r = actions::toggle_service("LanmanServer", "disable"); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Hyper-V VM Management (vmms) on-demand",
                "Manual = 0 MB in idle (WSL2/Docker non ne hanno bisogno). Avvia prima di usare Hyper-V Manager o Get-VM.",
                &t.vmms,
                vec![
                    self.action_btn("vmms-on", "Avvia Hyper-V", t.vmms == "Running", cx, |s| { let r = actions::toggle_service("vmms", "start"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("vmms-man", "Ferma (Manual)", t.vmms == "Manual", cx, |s| { let r = actions::toggle_service("vmms", "manual"); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Hypervisor Ring -1 (WSL2 & Docker vs Bare-Metal Gaming)",
                "Auto richiesto per WSL2/Docker/Hyper-V; Off avvia il kernel direttamente bare-metal (richiede riavvio).",
                &t.hypervisor,
                vec![
                    self.action_btn("hv-auto", "Auto (WSL2/Docker)", t.hypervisor.starts_with("Auto"), cx, |s| { let r = actions::toggle_hypervisor(true); s.apply_action(r); }).into_any_element(),
                    self.action_btn("hv-off", "Off (Bare-Metal)", t.hypervisor.starts_with("Off"), cx, |s| { let r = actions::toggle_hypervisor(false); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Energia & CachyWin-Optimizer (AC/DC Dinamico)",
                "Auto AC/DC usa Ultimate Performance + 0.5ms su corrente e Bilanciato su batteria.",
                &t.cfg.power_mode,
                vec![
                    self.action_btn("pw-auto", "Auto AC/DC", t.cfg.power_mode == "auto", cx, |s| { let r = actions::set_power_mode("auto"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("pw-ult", "Sempre Ultimate", t.cfg.power_mode == "ultimate", cx, |s| { let r = actions::set_power_mode("ultimate"); s.apply_action(r); }).into_any_element(),
                    self.action_btn("pw-bal", "Sempre Bilanciato", t.cfg.power_mode == "balanced", cx, |s| { let r = actions::set_power_mode("balanced"); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "SmartTrim RAM & EcoQoS Background",
                "Sposta in Standby compressa la RAM di app in background inattive e instrada updater su EcoQoS.",
                if t.cfg.smart_trim_enabled { "Attivi" } else { "Parziali" },
                vec![
                    self.action_btn("trim-tog", if t.cfg.smart_trim_enabled { "SmartTrim: ON" } else { "SmartTrim: OFF" }, t.cfg.smart_trim_enabled, cx, |s| { let next = !s.toggles.cfg.smart_trim_enabled; let r = actions::toggle_smart_trim(next); s.apply_action(r); }).into_any_element(),
                    self.action_btn("eco-tog", if t.cfg.eco_qos_enabled { "EcoQoS: ON" } else { "EcoQoS: OFF" }, t.cfg.eco_qos_enabled, cx, |s| { let next = !s.toggles.cfg.eco_qos_enabled; let r = actions::toggle_eco_qos(next); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Task Manager Predefinito (Ctrl+Shift+Esc)",
                "Sostituisce taskmgr.exe con Argus (scritto in Rust + GPUI) tramite IFEO reversibile.",
                if t.argus_taskmgr { "Argus (Rust)" } else { "Windows Taskmgr" },
                vec![
                    self.action_btn("tm-arg", "Argus (Rust)", t.argus_taskmgr, cx, |s| { let r = actions::toggle_argus_taskmgr(true); s.apply_action(r); }).into_any_element(),
                    self.action_btn("tm-win", "Classico", !t.argus_taskmgr, cx, |s| { let r = actions::toggle_argus_taskmgr(false); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Compositor DWM: Trasparenze & MPO",
                "Trasparenze OFF riducono VRAM/RAM DWM; MPO OFF puÃ² eliminare stutter su alcune GPU (richiede riavvio).",
                if t.mpo_disabled { "MPO Off" } else { "MPO On" },
                vec![
                    self.action_btn("tr-off", "Trasparenze OFF", t.transparency_off, cx, |s| { let next = !s.toggles.transparency_off; let r = actions::toggle_transparency(next); s.apply_action(r); }).into_any_element(),
                    self.action_btn("mpo-tog", if t.mpo_disabled { "Abilita MPO" } else { "Disabilita MPO" }, t.mpo_disabled, cx, |s| { let next = !s.toggles.mpo_disabled; let r = actions::toggle_mpo(next); s.apply_action(r); }).into_any_element(),
                ],
            ))
            .child(self.toggle_row(
                "Protocollo IPv6 & Notifiche Push (WpnUserService)",
                "Mantieni IPv6 se richiesto da ISP/Docker; disattivalo se usi solo IPv4 puro.",
                if t.ipv6_enabled { "IPv6 ON" } else { "IPv6 OFF" },
                vec![
                    self.action_btn("v6-tog", if t.ipv6_enabled { "Disabilita IPv6" } else { "Abilita IPv6" }, !t.ipv6_enabled, cx, |s| { let next = !s.toggles.ipv6_enabled; let r = actions::toggle_ipv6(next); s.apply_action(r); }).into_any_element(),
                    self.action_btn("wpn-tog", if t.push_notif_disabled { "Riattiva Push" } else { "Blocca Push" }, t.push_notif_disabled, cx, |s| { let next = !s.toggles.push_notif_disabled; let r = actions::toggle_push_notif(next); s.apply_action(r); }).into_any_element(),
                ],
            ))
    }

    fn render_dev_wsl(&self, cx: &mut Context<Self>) -> impl IntoElement {
        div()
            .flex()
            .flex_col()
            .gap_3()
            .child(self.toggle_row(
                "Docker Engine / Podman Nativo in WSL 2 (Zero Docker Desktop Bloat)",
                "Usa Ubuntu/Debian WSL2 con Docker Engine nativo + npiperelay.exe preinstallato (nessuna app Electron pesante).",
                "npiperelay Pronto",
                vec![self.action_btn("wsl-dock", "Avvia Setup WSL2 Docker", true, cx, |s| {
                    actions::launch_wsl2_docker_setup();
                    s.status_msg = "Aperto Setup-WSL2-Docker.sh in WezTerm / editor.".into();
                    s.status_err = false;
                }).into_any_element()],
            ))
            .child(self.toggle_row(
                "Dev Drive ReFS (Copy-on-Write / Block Cloning)",
                "Crea una partizione reale ReFS o VHDX per build, repository Git e node_modules (zero overhead NTFS).",
                "Windows 11 ReFS",
                vec![self.action_btn("dev-drv", "Apri Dischi & Volumi", false, cx, |s| {
                    actions::open_dev_drive_settings();
                    s.status_msg = "Aperta impostazione Archiviazione Windows per Dev Drive ReFS.".into();
                    s.status_err = false;
                }).into_any_element()],
            ))
            .child(
                div()
                    .p_3()
                    .rounded_md()
                    .bg(rgb(0x161a23))
                    .border_1()
                    .border_color(rgb(0x252d3d))
                    .flex()
                    .flex_col()
                    .gap_1p5()
                    .child(div().text_sm().font_weight(gpui::FontWeight::SEMIBOLD).text_color(rgb(0x2dd4bf)).child("Toolchain Rust & Dev CLI Preinstallata Offline"))
                    .child(div().text_xs().text_color(rgb(0xcbd5e1)).child("â€¢ App GUI Rust: Argus (Task Manager), RustyFiles (File Manager), DigUp (Ricerca Semantica), WezTerm (Terminale GPU), Zed (IDE), Oculante (Immagini)."))
                    .child(div().text_xs().text_color(rgb(0xcbd5e1)).child("â€¢ Rust CLI Power Pack su PATH: uv + uvx (Python 10-50x), sccache (cache build), rg (ripgrep), fd, bat, eza, biome (ESLint+Prettier), npiperelay."))
                    .child(div().text_xs().text_color(rgb(0x94a3b8)).child("â€¢ Snippet Cargo (lld-link + sccache) e .wslconfig dinamico (autoMemoryReclaim=gradual, sparseVhd=true) in Desktop\\Dev.")),
            )
    }

    fn render_hardware(&self) -> impl IntoElement {
        let info_cards = self.report.uefi_summary.iter().enumerate().map(|(i, (k, v))| {
            div()
                .id(("hw-row", i))
                .flex()
                .justify_between()
                .px_3()
                .py_2()
                .rounded_sm()
                .bg(if i % 2 == 0 { rgb(0x151922) } else { rgb(0x181c26) })
                .child(div().text_xs().font_weight(gpui::FontWeight::SEMIBOLD).text_color(rgb(0x94a3b8)).child(k.clone()))
                .child(div().w(px(560.)).text_xs().text_color(rgb(0xe2e8f0)).child(v.clone()))
        });

        let uefi_tips = [
            "1. Resizable BAR (ReBAR) + Above 4G Decoding -> ENABLED",
            "2. RAM XMP / EXPO + Divisore 1:1 (UCLK=MCLK / Gear 1) + tREFI/tRFC ottimizzati",
            "3. Intel VT-x + VT-d / AMD SVM + IOMMU -> ENABLED (richiesto per WSL 2 e Docker)",
            "4. PCIe ASPM -> DISABLED su Desktop; HPET (High Precision Event Timer) -> DISABLED",
            "5. CSM -> DISABLED (UEFI puro); iGPU UMA Buffer -> Disabilitata o 64 MB minimo",
            "6. Topologia fisica: SSD NVMe nello slot M.2 diretto su CPU; Mouse/Tastiera su porte USB dirette CPU",
            "7. Disabilita nel BIOS controller integrati inutilizzati (SATA/LAN/Audio extra) per tagliare DMA e IRQ",
        ];

        div()
            .flex()
            .flex_col()
            .flex_1()
            .min_h_0()
            .gap_3()
            .child(div().flex().flex_col().gap_1().children(info_cards))
            .child(
                div()
                    .p_3()
                    .rounded_md()
                    .bg(rgb(0x161a23))
                    .border_1()
                    .border_color(rgb(0x252d3d))
                    .flex()
                    .flex_col()
                    .gap_1()
                    .child(div().text_sm().font_weight(gpui::FontWeight::SEMIBOLD).text_color(rgb(0xfbbf24)).child("Checklist Hardware / Firmware UEFI BIOS (non scrivibile da ISO/OS)"))
                    .children(uefi_tips.into_iter().map(|line| div().text_xs().text_color(rgb(0xcbd5e1)).child(line))),
            )
    }
}

impl Render for ControlApp {
    fn render(&mut self, _window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let admin_ok = self.report.metrics.is_admin;
        let body = match self.tab {
            Tab::Dashboard => self.render_dashboard(cx).into_any_element(),
            Tab::Toggles => self.render_toggles(cx).into_any_element(),
            Tab::DevWsl => self.render_dev_wsl(cx).into_any_element(),
            Tab::HardwareUefi => self.render_hardware().into_any_element(),
        };

        div()
            .size_full()
            .flex()
            .flex_col()
            .p_4()
            .gap_3()
            .bg(rgb(0x111318))
            .text_color(rgb(0xf1f5f9))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap_2()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .justify_between()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap_3()
                                    .child(div().text_lg().font_weight(gpui::FontWeight::BOLD).text_color(rgb(0x2dd4bf)).child("CachyWin Control Center v39"))
                                    .child(div().px_2().py_0p5().rounded_sm().bg(rgb(0x1e293b)).text_xs().text_color(rgb(0x94a3b8)).child("Rust + GPUI")),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap_2()
                                    .when(!admin_ok, |el| {
                                        el.child(self.action_btn("btn-uac", "Riavvia come Admin", true, cx, |_| {
                                            if actions::relaunch_as_admin() {
                                                std::process::exit(0);
                                            }
                                        }))
                                    })
                                    .when(admin_ok, |el| {
                                        el.child(div().px_2().py_0p5().rounded_sm().bg(rgb(0x064e3b)).text_xs().text_color(rgb(0x34d399)).child("Admin Attivo"))
                                    }),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap_2()
                            .child(self.tab_button("tab-dash", "Dashboard & Verifica", Tab::Dashboard, cx))
                            .child(self.tab_button("tab-tog", "Toggle Servizi & OS", Tab::Toggles, cx))
                            .child(self.tab_button("tab-dev", "Dev, WSL2 & ReFS", Tab::DevWsl, cx))
                            .child(self.tab_button("tab-hw", "Hardware & UEFI BIOS", Tab::HardwareUefi, cx)),
                    ),
            )
            .child(body)
            .child(
                div()
                    .px_3()
                    .py_1p5()
                    .rounded_sm()
                    .bg(if self.status_err { rgb(0x450a0a) } else { rgb(0x132a27) })
                    .border_1()
                    .border_color(if self.status_err { rgb(0xef4444) } else { rgb(0x0f766e) })
                    .text_xs()
                    .text_color(if self.status_err { rgb(0xfca5a5) } else { rgb(0x99f6e4) })
                    .child(self.status_msg.clone()),
            )
    }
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
            let mut s = format!(
                "CachyWin v39 Audit: PASS={} WARN={} FAIL={}{} | RAM={}/{}MB (uptime {} min) Procs={} Svcs={} C={}GB (netti {}GB, pagefile/swap {}GB)\n",
                rep.pass_count,
                rep.warn_count,
                rep.fail_count,
                if ignore_user { format!(" (FAIL reali esclusi HKCU={})", eff_fail) } else { String::new() },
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
            for c in &rep.checks {
                let tag = match c.status {
                    CheckStatus::Pass => "PASS",
                    CheckStatus::Warn => "WARN",
                    CheckStatus::Fail => "FAIL",
                };
                s.push_str(&format!("[{tag}] {} :: {} -> {} (expected: {})\n", c.category, c.name, c.actual, c.expected));
            }
            s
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
        let bounds = Bounds::centered(None, size(px(1100.), px(720.)), cx);
        cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                ..Default::default()
            },
            |_window, cx| cx.new(|_| ControlApp::new()),
        )
        .unwrap();
        cx.activate(true);
    });
}
