//! Le pagine di Orbit.
use crate::audit::CheckStatus;
use crate::ui::{Field, Job, Orbit, Tab};
use crate::{actions, backup, tools, tweaks, update};
use gpui::{div, prelude::*, px, rgb, rgba, AnyElement, Context, FontWeight, PathPromptOptions, SharedString};
use std::path::PathBuf;

const BIN: &str = r"C:\Program Files";

/// Gruppi e righe di `shortcuts.txt`.
pub fn shortcuts() -> Vec<(&'static str, Vec<(&'static str, &'static str)>)> {
    let mut v: Vec<(&str, Vec<_>)> = vec![];
    for l in include_str!("shortcuts.txt").lines().filter(|l| !l.starts_with('#')) {
        if let Some(g) = l.strip_prefix("== ") {
            v.push((g, vec![]));
        } else if let (Some(g), Some(r)) = (v.last_mut(), l.split_once(" | ")) {
            g.1.push(r);
        }
    }
    v
}

fn task(name: &str, msg: &str) -> Job {
    actions::exec_silent("schtasks.exe", &["/Run", "/TN", name]).map(|_| msg.to_string())
}

impl Orbit {
    pub fn page(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        match self.tab {
            Tab::Home => self.home(cx),
            Tab::Tuning => self.tweaks_of(tweaks::Page::Tuning, cx),
            Tab::Services => self.services(cx),
            Tab::Updates => self.updates_page(cx),
            Tab::Gpu => self.gpu_page(cx),
            Tab::Gaming => self.gaming_page(cx),
            Tab::Security => self.security_page(cx),
            Tab::Backup => self.backups(cx),
            Tab::Look => self.look(cx),
            Tab::Disk => self.disk(cx),
            Tab::Dev => self.develop(cx),
            Tab::Keys => self.keys(cx),
            Tab::Health => self.health(cx),
        }
    }

    fn kpi(&self, title: &str, value: String, sub: String, full: f32) -> AnyElement {
        let p = self.p;
        let color = if full > 0.9 { p.bad } else if full > 0.75 { p.warn } else { p.accent };
        self.card()
            .flex_1()
            .child(div().text_xs().text_color(rgb(p.muted)).child(title.to_string()))
            .child(div().text_2xl().font_weight(FontWeight::SEMIBOLD).child(value))
            .child(div().h(px(4.)).w_full().rounded_full().bg(rgb(p.raised)).child(div().h_full().w(gpui::relative(full.clamp(0.0, 1.0))).rounded_full().bg(rgb(color))))
            .child(div().text_xs().text_color(rgb(p.muted)).child(sub))
            .into_any_element()
    }

    fn home(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (l, m, p) = (self.live, &self.report.metrics, self.p);
        let ready = !self.report.checks.is_empty();
        let used = l.total_gb - l.free_gb;
        let kpis = div().flex().gap_2()
            .child(self.kpi("Memoria", format!("{:.1} GB", l.ram_used as f64 / 1024.0), format!("su {:.1} GB", l.ram_total as f64 / 1024.0), l.ram_used as f32 / l.ram_total.max(1) as f32))
            .child(self.kpi("Processore", format!("{}%", l.cpu), if ready { format!("{} processi, {} servizi", m.cpu_procs, m.running_services) } else { "...".into() }, l.cpu as f32 / 100.0))
            .child(self.kpi("Disco C:", format!("{:.0} GB liberi", l.free_gb), if ready { format!("{} GB di dati, {} GB per Windows", m.c_net_gb, m.c_sysfiles_gb) } else { format!("{used:.0} GB usati su {:.0}", l.total_gb) }, (used / l.total_gb.max(1.0)) as f32));

        let r = &self.report;
        let (txt, color) = if !ready { ("Verifica in corso...".to_string(), p.muted) } else if r.fail_count > 0 { (if r.fail_count == 1 { "Un problema da risolvere".into() } else { format!("{} problemi da risolvere", r.fail_count) }, p.bad) } else if r.warn_count > 0 { (if r.warn_count == 1 { "Tutto funziona, un avviso".into() } else { format!("Tutto funziona, {} avvisi", r.warn_count) }, p.ok) } else { ("Tutto a posto".to_string(), p.ok) };
        let mt = &r.maintenance;
        let last = match mt.status.as_str() {
            "never" => "Mai eseguita: parte da sola la domenica alle 3:30".to_string(),
            s if !ready => s.to_string(),
            s => format!("Ultima {} ({s}), {:+.0} MB in {:.0} s. Novità rispetto all'installazione: {}. Prossima: {}. Riparazione di Windows Update: {}", mt.last_run, mt.reclaimed_mb, mt.duration_sec, mt.drift_summary, if mt.next_run.is_empty() { "n/d" } else { &mt.next_run }, mt.selfheal_last),
        };
        let (u, b) = (&r.updates, &r.backup);
        vec![
            kpis.into_any_element(),
            self.row("Stato del sistema", if ready { format!("{} controlli superati. Profilo energetico: {}. Acceso da {} minuti.", r.pass_count, m.power_scheme, m.uptime_min) } else { "Qualche secondo.".into() }, vec![
                self.badge(txt, color),
                self.btn("go-health", "Dettagli", false, cx, |s, _, _| s.tab = Tab::Health),
            ]),
            self.row("Manutenzione settimanale", last, vec![
                self.badge(if mt.status == "ok" { "In regola" } else if mt.status == "never" { "In attesa" } else { "Da controllare" }, if mt.status == "ok" || mt.status == "never" { p.ok } else if ready { p.warn } else { p.muted }),
                self.job("maint", "Esegui ora", false, "Avvio...", cx, || task("CachyWin-Maintenance", "Manutenzione avviata: dura circa un minuto e mezzo, poi l'esito compare qui.")),
            ]),
            self.row("Aggiornamenti", format!("Ultimo controllo: {}. Ultima applicazione: {}.", u.last_check, u.last_apply), vec![
                self.badge(if u.pending > 0 { format!("{} disponibili", u.pending) } else { "Nessuno in attesa".into() }, if u.pending > 0 { p.warn } else { p.ok }),
                self.btn("go-apps", "Apri", false, cx, |s, _, _| s.tab = Tab::Updates),
            ]),
            self.row("Backup", format!("Sistema: {}. File: {}.", b.image.summary(), b.files.summary()), vec![
                if b.needs_attention() { self.badge("Da controllare", p.warn) } else { self.badge(if b.image.configured || b.files.configured { "Attivo" } else { "Da configurare" }, if b.image.configured || b.files.configured { p.ok } else { p.muted }) },
                self.btn("go-bak", "Apri", false, cx, |s, _, _| s.tab = Tab::Backup),
            ]),
            self.awake_row(cx),
        ]
    }

    fn awake_row(&self, cx: &mut Context<Self>) -> AnyElement {
        let mut right = vec![];
        if self.awake {
            right.push(self.badge("Sveglio", self.p.accent));
            right.push(self.job("aw-off", "Spegni", false, "Un attimo...", cx, || tools::set_awake(false, 0)));
        } else {
            right.push(self.job("aw-60", "Per un'ora", false, "Un attimo...", cx, || tools::set_awake(true, 60)));
            right.push(self.job("aw-on", "Finché non lo spengo", false, "Un attimo...", cx, || tools::set_awake(true, 0)));
        }
        self.row("Tieni sveglio il PC", "Niente sospensione e schermo acceso, anche dopo aver chiuso Orbit.", right)
    }

    fn need_admin(&self) -> Option<AnyElement> {
        (!self.admin()).then(|| div().px_4().py_2().rounded_lg().bg(rgba((self.p.warn << 8) | 0x22)).text_xs().child("Per cambiare tutte le voci serve \"Riavvia come amministratore\", in basso a sinistra.").into_any_element())
    }

    fn tweaks_of(&self, page: tweaks::Page, cx: &mut Context<Self>) -> Vec<AnyElement> {
        self.need_admin().into_iter().chain(tweaks::TWEAKS.iter().filter(|t| t.page == page).map(|t| self.tweak(t, cx)).collect::<Vec<_>>()).collect()
    }

    fn services(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let mut v = self.tweaks_of(tweaks::Page::Services, cx);
        v.push(self.row("Pannello di Backrest", "Il backup dei file nel browser. Si spegne da solo dopo 15 minuti senza uso.", vec![
            self.job("br-web", "Apri", false, "Avvio di Backrest...", cx, || backup::backrest("--backrest")),
            self.job("br-stop", "Ferma", false, "Arresto...", cx, || backup::backrest("--backrest-stop")),
        ]));
        v.push(self.heading("Programmi che partono con l'accesso"));
        if self.autostart.is_empty() {
            v.push(self.row("Nessuno", "Nessun programma si avvia da solo.", vec![]));
        }
        for (i, a) in self.autostart.iter().enumerate() {
            let b = a.clone();
            let right = if a.machine && !self.admin() { self.badge(if a.enabled { "Attivo" } else { "Spento" }, self.p.muted) } else { self.job(("auto", i), if a.enabled { "Spegni" } else { "Riaccendi" }, false, "Un attimo...", cx, move || tweaks::set_autostart(&b, !b.enabled)) };
            v.push(self.row(a.name.clone(), a.command.clone(), vec![self.badge(if a.enabled { "Parte da solo" } else { "Spento" }, if a.enabled { self.p.accent } else { self.p.muted }), right]));
        }
        v.push(self.heading("Programmi che usano più memoria adesso"));
        if self.procs.is_empty() {
            v.push(self.row("Lettura in corso...", "Un elenco dei processi per memoria privata.", vec![]));
        } else {
            let p = self.p;
            let rows = self.procs.iter().map(|pr| {
                div().flex().justify_between().gap_3().text_xs().py(px(2.))
                    .child(div().flex_1().min_w_0().child(if pr.count > 1 { format!("{} ×{}", pr.name, pr.count) } else { pr.name.clone() }))
                    .child(div().w(px(90.)).text_color(rgb(p.muted)).child(format!("{:.0} MB", pr.ram_mb)))
                    .child(div().w(px(80.)).text_color(rgb(p.muted)).child(format!("{:.0} s CPU", pr.cpu_sec)))
            });
            v.push(self.card().children(rows).into_any_element());
        }
        v
    }

    fn updates_page(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (p, admin) = (self.p, self.admin());
        let ck = self.updates.last_check.clone().unwrap_or_default();
        let pending = ck.pending();
        let can_undo = self.updates.last_apply.as_ref().is_some_and(|t| matches!(t.status.as_str(), "ok" | "applying"));
        let when = if ck.at.is_empty() { "Mai controllato.".to_string() } else if ck.ok { format!("Controllato {}: versione {} del {}, canale {}.", ck.at.replace('T', " "), ck.version, ck.released_at, self.update_cfg.channel) } else { format!("Controllo {} non riuscito: {}", ck.at.replace('T', " "), ck.error) };
        let applied = self.updates.last_apply.as_ref().map(|t| format!(" Ultima applicazione {}: {} {}", t.finished_at.replace('T', " "), t.status, t.error)).unwrap_or_default();
        let mut btns = vec![self.job("upd-check", "Controlla", pending == 0, "Controllo aggiornamenti...", cx, job_check)];
        if admin && pending > 0 {
            btns.push(self.job("upd-apply", "Aggiorna", true, "Scarico, verifico e applico...", cx, || job_apply(false)));
        }
        if admin {
            btns.push(self.job("upd-repair", "Ripara", false, "Verifico e ripristino i file modificati...", cx, || job_apply(true)));
        }
        if admin && can_undo {
            btns.push(self.job("upd-undo", "Torna indietro", false, "Rimetto i file di prima...", cx, job_rollback));
        }
        let mut v: Vec<_> = self.need_admin().into_iter().collect();
        v.push(self.row("Componenti di CachyWin", format!("{when}{applied}{}", if ck.notes.is_empty() { String::new() } else { format!(" Novità: {}", ck.notes) }), btns));
        let env = update::Env::system();
        let rows: Vec<update::Row> = if ck.components.is_empty() {
            update::installed(&env, &self.updates).into_values().map(|c| update::Row { name: c.id.clone(), id: c.id, current: c.version, available: String::new(), size: 0, status: String::new() }).collect()
        } else {
            ck.components
        };
        let list = rows.into_iter().map(|r| {
            let (c, t) = match r.status.as_str() {
                "up-to-date" => (p.ok, "aggiornato".to_string()),
                "update" => (p.warn, format!("disponibile {}", r.available)),
                "modified" => (p.bad, "file modificati: Ripara".into()),
                "newer" => (p.accent, "più recente del canale".into()),
                "blocked" => (p.bad, "serve un Orbit più nuovo".into()),
                "unsupported" => (p.muted, "da aggiornare a mano".into()),
                _ => (p.muted, "non controllato".into()),
            };
            div().flex().justify_between().gap_3().text_xs().py(px(2.))
                .child(div().flex_1().min_w_0().child(r.name))
                .child(div().w(px(80.)).text_color(rgb(p.muted)).child(r.current))
                .child(div().w(px(190.)).text_color(rgb(c)).child(t))
        });
        v.push(self.card().children(list).into_any_element());
        let (auto, beta) = (self.update_cfg.auto_apply, self.update_cfg.channel == "beta");
        v.push(self.row("Aggiornamento automatico", "Il controllo è settimanale. Spento, avvisa e basta.", vec![
            self.choice("upd-auto", &[("off", "Solo avviso"), ("on", "Applica da solo")], if auto { "on" } else { "off" }, cx, |s, v, cx| s.run("Salvo...", cx, move || job_config(|c| c.auto_apply = v == "on"))),
            self.choice("upd-chan", &[("stable", "Stabile"), ("beta", "Beta")], if beta { "beta" } else { "stable" }, cx, |s, v, cx| s.run("Salvo...", cx, move || job_config(|c| c.channel = v.into()))),
        ]));

        // il catalogo firmato serve a installazione, aggiornamento e ripristino dei programmi inclusi; tutto il resto lo fa UniGetUI
        let builtin: Vec<_> = self.catalog.iter().filter(|c| c.builtin || c.installed).collect();
        let names = |f: &dyn Fn(&backup::CatalogItem) -> bool| builtin.iter().filter(|c| f(c)).map(|c| c.name.as_str()).collect::<Vec<_>>().join(", ");
        let (old, gone) = (names(&|c| c.outdated), names(&|c| c.builtin && !c.installed));
        let mut b = vec![self.badge(if !old.is_empty() { "Da aggiornare" } else if !gone.is_empty() { "Ne mancano" } else { "In regola" }, if old.is_empty() && gone.is_empty() { p.ok } else { p.warn })];
        if admin && !old.is_empty() {
            b.push(self.job("apps-all", "Aggiorna", true, "Aggiorno i programmi inclusi...", cx, || backup::store("-Update", "")));
        }
        if admin && !gone.is_empty() {
            b.push(self.job("apps-restore", "Ripristina", old.is_empty(), "Scarico, verifico e reinstallo...", cx, || backup::store("-Restore", "")));
        }
        v.push(self.row("Programmi inclusi in CachyWin", match (old.is_empty(), gone.is_empty()) {
            (true, true) => format!("{} programmi, tutti alla versione provata.", builtin.len()),
            (false, true) => format!("Versione nuova per: {old}."),
            (true, false) => format!("Non installati: {gone}. Se li hai tolti tu, va bene così."),
            _ => format!("Versione nuova per: {old}. Non installati: {gone}."),
        }, b));
        v.push(self.row("Altri programmi", "UniGetUI cerca, installa e aggiorna da winget, Scoop, npm, pip e altri.", vec![self.job("unigetui", "Apri UniGetUI", false, "Apro UniGetUI...", cx, || tools::open_app(r"C:\Program Files\UniGetUI\UniGetUI.exe"))]));
        v
    }

    fn gpu_page(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (p, g, admin) = (self.p, &self.gpu, self.admin());
        let real = g.vulkan.iter().any(|d| d.kind != "software");
        let mut v: Vec<_> = self.need_admin().into_iter().collect();
        let (t, c) = if real { ("Accelerato", p.ok) } else if !g.vulkan.is_empty() { ("Solo software", p.warn) } else { ("Non disponibile", p.bad) };
        let mut b = vec![self.badge(if g.at.is_empty() { "Mai controllato" } else { t }, if g.at.is_empty() { p.muted } else { c })];
        if admin {
            b.push(self.job("gpu-check", "Ricontrolla", false, "Chiedo a Vulkan quali schede vede...", cx, || tools::gpu_script(&["-Setup"])));
            b.push(self.job("gpu-test", "Prova Upscayl", false, "Ingrandisco un'immagine di prova...", cx, || tools::gpu_script(&["-TestUpscale"])));
        }
        v.push(self.row("Vulkan", if g.vulkan.is_empty() { if g.error.is_empty() { "Serve a Upscayl e a diversi giochi.".to_string() } else { format!("{}. Serve a Upscayl e a diversi giochi.", g.error) } } else { g.vulkan.iter().map(|d| format!("{} ({}, versione {})", d.name, d.kind, d.api)).collect::<Vec<_>>().join("; ") }, b));
        if let Some(u) = &g.upscale {
            v.push(self.row("Ultima prova di Upscayl", if u.ok { format!("Riuscita in {} secondi, il {}.", u.seconds, u.at.replace('T', " alle ")) } else { u.error.clone() }, vec![self.badge(if u.ok { "Funziona" } else { "Non riuscita" }, if u.ok { p.ok } else { p.bad })]));
        }
        v.push(self.heading("Schede video e driver"));
        for c in &g.cards {
            v.push(self.row(c.name.clone(), format!("Driver {} del {}. Identificativo {}.", c.driver, c.date, c.pci), if c.basic { vec![self.badge("Driver generico", p.warn)] } else { vec![] }));
        }
        let mut b = vec![self.job("gpu-site", "Sito del produttore", false, "Apro il sito...", cx, || tools::gpu_script(&["-OpenDriver"])), self.job("gpu-find", "Cerca", false, "Cerco in Windows Update, può volerci un minuto...", cx, || tools::gpu_script(&["-FindDriver"]))];
        if admin {
            b.push(self.danger("gpu-inst", "Installa", "Faccio un backup e installo il driver...", cx, || tools::gpu_script(&["-InstallDriver"])));
        }
        v.push(self.row("Driver più recente", "CachyWin non cambia i driver da solo. Windows Update ha versioni provate, il sito del produttore (OEM HP sui PC HP) quelle più nuove. Prima di installare fa sempre un backup.", b));
        if admin {
            v.push(self.row("Backup e ripristino dei driver", "Il backup copia i driver attuali (pnputil /export-driver); il ripristino rimuove l'ultimo driver video installato e Windows torna al precedente.", vec![
                self.job("gpu-bk", "Backup driver", false, "Esporto i driver attuali...", cx, || tools::gpu_script(&["-BackupDrivers"])),
                self.danger("gpu-roll", "Ripristina il precedente", "Faccio un backup e rimuovo l'ultimo driver video...", cx, || tools::gpu_script(&["-RollbackDriver"])),
            ]));
        }
        v.push(self.row("Ripiego software", "Mesa lavapipe fa funzionare Vulkan con il processore: lento, ma utile nelle macchine virtuali. Automatico lo accende solo se nessuna scheda ha Vulkan.", vec![
            self.choice("gpu-fb", &[("auto", "Automatico"), ("on", "Attivo"), ("off", "Spento")], if g.fallback_mode.is_empty() { "auto" } else { &g.fallback_mode }, cx, |s, v, cx| s.run("Un attimo...", cx, move || tools::gpu_script(&["-Fallback", v]))),
        ]));
        v
    }

    fn gaming_page(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let p = self.p;
        let val = |id: &str| self.values.get(id).cloned().unwrap_or_default();
        // riassunto: modalità gioco attiva, cattura in background spenta, scheda più potente ai giochi
        let gm = val("gamemode") == "on";
        let dvr_off = val("gamedvr") == "off";
        let (txt, color) = if gm && dvr_off { ("Pronto per giocare", p.ok) } else { ("Da rifinire", p.warn) };
        let mut v: Vec<_> = self.need_admin().into_iter().collect();
        v.push(self.row("Impostazioni per i giochi", "Modalità gioco accesa, registrazione in background spenta: la ricetta consigliata.", vec![self.badge(txt, color)]));
        // le voci della pagina Giochi (modalità gioco, registrazione in background)
        v.extend(tweaks::TWEAKS.iter().filter(|t| t.page == tweaks::Page::Gaming).map(|t| self.tweak(t, cx)));
        v.push(self.heading("Scheda video"));
        // voci utili già presenti altrove, raccolte qui per comodità
        for id in ["gpupref", "hags", "mpo"] {
            if let Some(t) = tweaks::find(id) {
                v.push(self.tweak(t, cx));
            }
        }
        v.push(self.heading("Launcher e runtime"));
        v.push(self.row("Heronite", "Launcher di giochi open source (Steam, Epic, GOG, Game Pass) scritto in Rust. Si scarica e si aggiorna da UniGetUI; non è incluso nella ISO.", vec![
            self.job("heronite-ug", "Apri UniGetUI", false, "Apro UniGetUI...", cx, || tools::open_app(r"C:\Program Files\UniGetUI\UniGetUI.exe")),
            self.job("heronite-web", "Sito", false, "Apro il sito...", cx, || tools::open("https://github.com/search?q=heronite+launcher")),
        ]));
        v.push(self.row("Librerie di gioco (Visual C++ e DirectX)", "Alcuni giochi chiedono le vecchie librerie runtime. UniGetUI le installa (Microsoft.VCRedist, Microsoft.DirectX).", vec![
            self.job("vcredist", "Apri UniGetUI", false, "Apro UniGetUI...", cx, || tools::open_app(r"C:\Program Files\UniGetUI\UniGetUI.exe")),
        ]));
        v.push(self.row("Xbox e Game Pass", "L'app Xbox non è inclusa (richiede account e Store). I giochi del Game Pass si avviano da Heronite o dall'app Xbox installata a parte.", vec![
            self.job("xbox-doc", "Guida", false, "Apro la guida...", cx, || tools::open("https://support.xbox.com/help/games-apps/game-setup-and-play/xbox-app-for-windows")),
        ]));
        v.push(div().px_4().py_2().rounded_lg().bg(rgba((p.muted << 8) | 0x18)).text_xs().text_color(rgb(p.muted))
            .child("CachyWin non spegne Integrità della memoria (HVCI), non tocca i timer del kernel (bcdedit), le impostazioni TCP o le mitigazioni Spectre: cambiarli per guadagnare qualche fotogramma rischia anti-cheat e stabilità. Le voci qui sopra sono quelle sicure.").into_any_element());
        v
    }

    fn security_page(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (p, s, admin) = (self.p, &self.security, self.admin());
        let mut v: Vec<_> = self.need_admin().into_iter().collect();
        let all_on = !s.profiles.is_empty() && s.profiles.iter().all(|x| x.firewall);
        let engine_ok = s.engine.mps == "Running" && s.engine.bfe == "Running";
        let (txt, col) = if s.at.is_empty() { ("Mai controllato", p.muted) } else if all_on && engine_ok { ("Protetto", p.ok) } else if engine_ok { ("Firewall da controllare", p.warn) } else { ("Motore firewall fermo", p.bad) };
        v.push(self.row("Stato della sicurezza", if s.at.is_empty() { "Premi Ricontrolla per leggere firewall, antivirus, Secure Boot e VBS.".to_string() } else {
            format!("Motore MpsSvc {}, BFE {}. Secure Boot {}. Sicurezza basata su virtualizzazione: {}.", s.engine.mps, s.engine.bfe, s.secure_boot, match s.vbs { 2 => "attiva e in uso", 1 => "attivabile", 0 => "spenta", _ => "n/d" })
        }, vec![self.badge(txt, if s.at.is_empty() { p.muted } else { col }), self.job("sec-refresh", "Ricontrolla", false, "Controllo firewall e sicurezza...", cx, || tools::fw_script(&["-Status"]))]));
        v.push(self.heading("Firewall di Windows"));
        if s.profiles.is_empty() {
            v.push(self.row("Profili di rete", "Nessun dato ancora: premi Ricontrolla qui sopra.", vec![]));
        }
        for (i, pr) in s.profiles.iter().enumerate() {
            let (name, on) = (pr.name.clone(), pr.firewall);
            let label = match pr.name.as_str() { "domain" => "Rete aziendale (dominio)", "private" => "Rete privata", "public" => "Rete pubblica", _ => "Profilo di rete" };
            let mut right = vec![self.badge(if on { "Acceso" } else { "Spento" }, if on { p.ok } else { p.bad })];
            if admin {
                right.push(self.job(("fw", i), if on { "Spegni" } else { "Accendi" }, false, "Aggiorno il firewall...", cx, move || tools::fw_script(&["-Profile", &name, "-Set", if on { "off" } else { "on" }])));
            }
            v.push(self.row(label, format!("In ingresso: {}. In uscita: {}.", pr.default_inbound, pr.default_outbound), right));
        }
        v.push(self.row("Permetti un programma", format!("Apre una porta in ingresso per un'app (regola «CachyWin»). Permessi attivi: {}.", s.allow_apps_count), vec![
            self.btn("fw-allow", "Scegli un programma...", false, cx, |s, _, cx| s.allow_app(cx)),
        ]));
        v.push(self.heading("Antivirus"));
        let av = if s.antivirus.is_empty() { "Nessun antivirus registrato (Microsoft Defender è assente in CachyWin).".to_string() } else { s.antivirus.iter().map(|a| format!("{}{}", a.name, if a.enabled { "" } else { " (spento)" })).collect::<Vec<_>>().join(", ") };
        v.push(self.row("Antivirus installati", av, vec![]));
        v.push(self.row("Bitdefender Free (facoltativo)", "Antivirus leggero e gratuito, da installare da UniGetUI o dal sito. Usa circa 190 MB di memoria e rallenta un po' l'avvio; non parte da solo finché non lo configuri.", vec![
            self.job("bd-ug", "Apri UniGetUI", false, "Apro UniGetUI...", cx, || tools::open_app(r"C:\Program Files\UniGetUI\UniGetUI.exe")),
            self.job("bd-web", "Sito", false, "Apro il sito...", cx, || tools::open("https://www.bitdefender.com/solutions/free.html")),
        ]));
        v.push(self.row("Isolamento e regole avanzate (esperti)", "Sandboxie-Plus isola un programma; simplewall dà regole firewall dettagliate. Opzionali, da UniGetUI.", vec![
            self.job("sec-ug", "Apri UniGetUI", false, "Apro UniGetUI...", cx, || tools::open_app(r"C:\Program Files\UniGetUI\UniGetUI.exe")),
        ]));
        v
    }

    fn allow_app(&mut self, cx: &mut Context<Self>) {
        let rx = cx.prompt_for_paths(PathPromptOptions { files: true, directories: false, multiple: false, prompt: None });
        self.with_path(cx, async move { rx.await.ok()?.ok()??.pop() }, "Aggiungo il permesso...", |f| tools::fw_script(&["-AllowApp", f]));
    }

    fn backups(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let b = &self.report.backup;
        let state = |l: &backup::Level| self.badge(l.badge(), if l.problem() { self.p.warn } else if l.configured { self.p.ok } else { self.p.muted });
        let keep = |v: Vec<Option<AnyElement>>| v.into_iter().flatten().collect::<Vec<_>>();
        vec![
            self.row(format!("Tutto il PC: {}", b.image.summary()), "Immagine completa con Veeam Agent Free: si ripristina da zero con la chiavetta di ripristino.", keep(vec![
                Some(state(&b.image)),
                Some(self.job("bk-img", "Configura", !b.image.configured, "Procedura guidata aperta.", cx, || backup::open_guided("-SetupImage"))),
                b.image.configured.then(|| self.job("bk-img-run", "Esegui ora", false, "Backup del sistema in corso, può durare molto...", cx, || backup::run("-RunImage"))),
                b.image.installed.then(|| self.job("bk-media", "Chiavetta di ripristino", false, "Creo l'ISO di ripristino...", cx, || backup::run("-RecoveryMedia"))),
            ])),
            self.row(format!("File e documenti: {}", b.files.summary()), "Versioni cifrate con restic. Da Backrest si sfogliano e si ripristinano.", keep(vec![
                Some(state(&b.files)),
                Some(self.job("bk-files", "Configura", !b.files.configured, "Procedura guidata aperta.", cx, || backup::open_guided("-SetupFiles"))),
                b.files.configured.then(|| self.job("bk-files-run", "Esegui ora", false, "Backup dei file in corso...", cx, || backup::run("-RunFiles"))),
                b.files.installed.then(|| self.job("bk-web", "Apri Backrest", false, "Avvio di Backrest...", cx, || backup::backrest("--backrest"))),
                b.files.installed.then(|| self.job("bk-web-stop", "Ferma", false, "Arresto di Backrest...", cx, || backup::backrest("--backrest-stop"))),
            ])),
            self.row("Programmi di backup", self.catalog.iter().filter(|c| c.category.starts_with("backup")).map(|c| format!("{} {}", c.name, if c.outdated { "da aggiornare" } else if c.installed { "installato" } else if c.doc_only { "solo guida" } else { "non installato" })).collect::<Vec<_>>().join(", ") + ". Li installa la procedura Configura.", vec![]),
        ]
    }

    fn look(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let p = self.p;
        let now = self.active.as_ref().map(|t| t.id.clone()).unwrap_or_default();
        let sw = |c: &str| div().size(px(22.)).rounded_md().border_1().border_color(rgb(p.border)).bg(rgb(u32::from_str_radix(c.trim_start_matches('#'), 16).unwrap_or(0)));
        let mut v = vec![];
        for (i, t) in self.themes.iter().enumerate() {
            let (id, id2, id3) = (t.id.clone(), t.id.clone(), t.id.clone());
            let on = t.id == now;
            let mut b = vec![div().flex().gap_1().child(sw(&t.background)).child(sw(&t.accent)).into_any_element()];
            if on {
                b.push(self.badge("Attivo", p.accent));
            }
            b.push(self.job(("th-on", i), if on { "Riapplica" } else { "Applica" }, !on, "Applico il tema...", cx, move || tools::theme(&["-Apply", &id])));
            b.push(self.btn(("th-exp", i), "Esporta", false, cx, move |s, _, cx| s.export_theme(id2.clone(), cx)));
            if t.own {
                let f = tools::own_themes().join(format!("{}.json", t.id));
                b.push(self.job(("th-edit", i), "Modifica", false, "Apro il tema...", cx, move || tools::open(&f.to_string_lossy()).map(|_| "Salva il file, poi premi Applica.".into())));
                b.push(self.danger(("th-del", i), "Elimina", "Elimino...", cx, move || tools::theme(&["-Delete", &id3])));
            }
            v.push(self.row(t.name.clone(), t.description.clone(), b));
        }
        let save = |s: &mut Self, cx: &mut Context<Self>| {
            let n = std::mem::take(&mut s.fields[Field::ThemeName as usize]);
            if n.trim().is_empty() {
                s.say(Err("Scrivi prima un nome per il tema.".into()));
            } else {
                s.run("Salvo il tema...", cx, move || tools::theme(&["-Save", n.trim()]));
            }
        };
        v.push(self.card().child(div().text_sm().font_weight(FontWeight::MEDIUM).child("Un tema tuo")).child(div().text_xs().text_color(rgb(p.muted)).child("Salva l'aspetto di adesso (sfondo, colori, barra, bordi) oppure aggiungi un tema ricevuto da altri."))
            .child(div().flex().items_center().gap_2().pt_1()
                .child(self.input(Field::ThemeName, "Nome del tema", cx, save))
                .child(self.btn("th-save", "Salva", true, cx, move |s, _, cx| save(s, cx)))
                .child(self.btn("th-imp", "Importa...", false, cx, |s, _, cx| s.import_theme(cx))))
            .into_any_element());
        v.push(self.row("Colori dal tuo sfondo", "Prende i colori dell'immagine che hai sul desktop e li usa ovunque. Si calcola una volta sola.", vec![self.job("th-dyn", "Crea il tema", false, "Leggo i colori...", cx, || tools::theme(&["-FromWallpaper"]))]));
        v.push(self.row("Cosa cambia un tema", "Barra Smooth, bordi di GlazeWM, colori e sfondo di Windows, WezTerm, Zed, prompt e Orbit. Il resto delle tue impostazioni non si tocca.", vec![self.job("th-wall", "Sfondi", false, "Apro la cartella...", cx, || tools::open(r"C:\Program Files\CachyWin\wallpapers"))]));
        v.extend(self.tweaks_of(tweaks::Page::Look, cx));
        v.push(self.row("File di configurazione (dotfiles)", "WezTerm, Zed, GlazeWM, Smooth, prompt, PowerShell, Claude Code. Rimetti gli originali salva prima una copia dei tuoi; Annulla la ripristina.", vec![
            self.job("dot-st", "Stato", false, "Confronto i file...", cx, || tools::dotfiles(&["-Status"])),
            self.danger("dot-ap", "Rimetti gli originali", "Copio i file...", cx, || tools::dotfiles(&["-Apply"])),
            self.job("dot-back", "Annulla", false, "Ripristino la copia...", cx, || tools::dotfiles(&["-Restore"])),
        ]));
        v.push(self.row("Collegamento a una pagina web", "Un'icona sul desktop per il router, il NAS o qualsiasi pagina.", vec![self.job("weblink", "Crea", false, "Finestra aperta.", cx, backup::web_link)]));
        v
    }

    fn export_theme(&mut self, id: String, cx: &mut Context<Self>) {
        let dir = PathBuf::from(std::env::var("USERPROFILE").unwrap_or_default()).join("Documents");
        let rx = cx.prompt_for_new_path(&dir, Some(&format!("{id}.json")));
        self.with_path(cx, async move { rx.await.ok()?.ok()? }, "Esporto il tema...", move |f| tools::theme(&["-Export", &id, "-To", f]));
    }

    fn import_theme(&mut self, cx: &mut Context<Self>) {
        let rx = cx.prompt_for_paths(PathPromptOptions { files: true, directories: false, multiple: false, prompt: None });
        self.with_path(cx, async move { rx.await.ok()?.ok()??.pop() }, "Importo il tema...", |f| tools::theme(&["-Import", f]));
    }

    fn with_path(&mut self, cx: &mut Context<Self>, pick: impl std::future::Future<Output = Option<PathBuf>> + 'static, started: &'static str, job: impl FnOnce(&str) -> Job + Send + 'static) {
        cx.spawn(async move |this, cx| {
            if let Some(f) = pick.await {
                let _ = this.update(cx, |this, cx| this.run(started, cx, move || job(&f.to_string_lossy())));
            }
        })
        .detach();
    }

    fn disk(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (m, l) = (&self.report.metrics, self.live);
        let used = l.total_gb - l.free_gb;
        let app = |id: &'static str, title: &'static str, desc: &'static str, exe: &'static str, cx: &mut Context<Self>| self.row(title, desc, vec![self.job(id, "Apri", false, "Apro...", cx, move || tools::open_app(&format!(r"{BIN}\{exe}")))]);
        let mut v = vec![
            div().flex().child(self.kpi("Disco C:", format!("{:.1} GB liberi su {:.0}", l.free_gb, l.total_gb), if m.c_net_gb.is_empty() { "Calcolo dei dettagli...".into() } else { format!("Dati {} GB, file di Windows per memoria e sospensione {} GB, compressione di sistema {}", m.c_net_gb, m.c_sysfiles_gb, m.compact_os) }, (used / l.total_gb.max(1.0)) as f32)).into_any_element(),
            self.row("Manutenzione completa", "Come quella della domenica: file temporanei, componenti superati di Windows, compressione, controllo delle novità.", vec![self.job("d-maint", "Esegui ora", true, "Avvio...", cx, || task("CachyWin-Maintenance", "Manutenzione avviata: dura circa un minuto e mezzo."))]),
            self.row("Residui di installazione", "Cartelle di lavoro lasciate da programmi e installazione, collegamenti doppi.", vec![self.job("d-res", "Pulisci", false, "Pulisco...", cx, actions::cleanup_residuals)]),
            self.row("Cestino", "Elimina per sempre i file nel Cestino.", vec![self.danger("d-bin", "Svuota", "Svuoto il Cestino...", cx, || actions::exec_silent("powershell.exe", &["-NoProfile", "-Command", "Clear-RecycleBin -Force -ErrorAction SilentlyContinue"]).map(|_| "Cestino vuoto.".into()))]),
        ];
        v.push(self.heading("Strumenti"));
        for (id, t, d, e) in [
            ("d-map", "Mappa del disco", "Quali cartelle occupano spazio (WizTree di WinRust).", r"winrust-disk\wiztree.exe"),
            ("d-clean", "FluentCleaner", "File temporanei di Windows e delle app, con anteprima.", r"FluentCleaner\FluentCleaner.Classic.exe"),
            ("d-dup", "Krokiet", "File doppi, vuoti, molto grandi e immagini simili.", r"Krokiet\krokiet.exe"),
            ("d-purge", "Disinstallazione completa", "Toglie un programma e ciò che lascia (purge di WinRust).", r"purge\purge.exe"),
            ("d-debloat", "Componenti di Windows", "Toglie app e funzioni di Windows (debloat di WinRust). Da usare con criterio: non tutto si rimette da qui.", r"debloat\debloat.exe"),
        ] {
            v.push(app(id, t, d, e, cx));
        }
        v
    }

    fn develop(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let p = self.p;
        let link = |s: &mut Self, cx: &mut Context<Self>| {
            let path = s.fields[Field::DevPath as usize].clone();
            if path.trim().is_empty() {
                s.say(Err(r"Scrivi la cartella, per esempio D:\dev oppure \\nas\dev.".into()));
            } else {
                s.run("Provo la cartella...", cx, move || tools::dev_link(&path));
            }
        };
        let local = self.dev.eq_ignore_ascii_case(&tools::local_dev());
        let mut row = div().flex().items_center().gap_2().pt_1().child(self.input(Field::DevPath, r"D:\dev oppure \\nas\dev", cx, link)).child(self.btn("dev-set", "Collega", true, cx, move |s, _, cx| link(s, cx)));
        if !local && !self.dev.is_empty() {
            row = row.child(self.job("dev-local", "Torna a questo PC", false, "Un attimo...", cx, || tools::dev_link("")));
        }
        let info = |t: &'static str, d: &'static str| self.row(t, d, vec![]);
        vec![
            self.card()
                .child(div().text_sm().font_weight(FontWeight::MEDIUM).child("Cartella Dev sul desktop"))
                .child(div().text_xs().text_color(rgb(p.muted)).child(if self.dev.is_empty() { "Il collegamento non c'è: collega una cartella o torna a quella di questo PC.".to_string() } else { format!("Adesso apre {}{}.", self.dev, if local { ", su questo PC" } else { "" }) }))
                .child(div().text_xs().text_color(rgb(p.muted)).child("Può stare su un disco di rete (iSCSI, con una sua lettera) o su una cartella condivisa. I file non si spostano. Consigli in docs/DEV_NAS.md."))
                .child(row)
                .into_any_element(),
            self.row("Docker in WSL2", "Docker Engine dentro Ubuntu, senza Docker Desktop. Apre il terminale e chiede conferma.", vec![self.job("wsl", "Prepara", false, "Apro il terminale...", cx, || {
                actions::launch_wsl2_docker_setup();
                Ok("Continua nel terminale.".into())
            })]),
            self.row("Spegni WSL adesso", "Chiude anche i container e i terminali Linux aperti, e restituisce la memoria. Da solo lo fa quando non serve: pagina Avvio e servizi.", vec![self.danger("wsl-off", "Spegni WSL", "Spengo WSL...", cx, crate::wsl::shutdown)]),
            self.row("Claude Code", "Assistente di programmazione nel terminale. La prima volta chiede l'accesso con il tuo account.", vec![
                self.job("claude", "Apri", false, "Apro il terminale...", cx, tools::open_claude),
                self.job("claude-doc", "Guida", false, "Apro la guida...", cx, || tools::open("https://code.claude.com/docs")),
            ]),
            self.row("Rust", "Compilatore ufficiale con rustup, dal sito rust-lang.org. sccache è già configurato.", vec![self.job("rustup", "Installa", false, "Apro il terminale...", cx, tools::install_rust)]),
            self.row("Disco per sviluppatori", "Volume ReFS che copia i file senza duplicarli: utile per repository e build.", vec![self.job("refs", "Apri Dischi e volumi", false, "Apro...", cx, || {
                actions::open_dev_drive_settings();
                Ok("Aperte le impostazioni di archiviazione.".into())
            })]),
            info("Già pronti nel terminale", "git, gh, node, python, uv, sccache, rg, fd, bat, eza, biome, npiperelay. Cargo usa sccache; WSL2 restituisce la memoria che non usa."),
        ]
    }

    fn keys(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let p = self.p;
        let q = self.fields[Field::Search as usize].to_lowercase();
        let mut v = vec![div().flex().child(self.input(Field::Search, "Cerca: tasti o azione", cx, |_, _| {})).into_any_element()];
        for (g, rows) in shortcuts() {
            let hit: Vec<_> = rows.into_iter().filter(|(k, d)| q.split_whitespace().all(|w| k.to_lowercase().contains(w) || d.to_lowercase().contains(w))).collect();
            if hit.is_empty() {
                continue;
            }
            v.push(self.heading(g));
            v.push(self.card().children(hit.into_iter().map(|(k, d)| {
                div().flex().items_center().gap_3().text_sm().py(px(2.))
                    .child(div().w(px(250.)).flex_none().child(div().flex().child(div().px_2().rounded_sm().bg(rgb(p.raised)).text_xs().child(k))))
                    .child(div().flex_1().min_w_0().child(d))
            })).into_any_element());
        }
        if v.len() == 1 {
            v.push(self.row("Nessun risultato", "Prova con un'altra parola. Esc svuota il campo.", vec![]));
        }
        v
    }

    fn health(&self, cx: &mut Context<Self>) -> Vec<AnyElement> {
        let (p, r) = (self.p, &self.report);
        let state = if self.auditing { "Verifica in corso...".to_string() } else { format!("{} superati, {} avvisi, {} problemi", r.pass_count, r.warn_count, r.fail_count) };
        let mut top = vec![
            self.choice("h-filter", &[("all", "Tutti"), ("bad", "Solo da vedere")], if self.only_problems { "bad" } else { "all" }, cx, |s, v, _| s.only_problems = v == "bad"),
            self.btn("h-again", "Ripeti", false, cx, |s, _, cx| s.reaudit(cx)),
        ];
        if !r.checks.is_empty() {
            let rep = r.clone();
            top.push(self.job("h-export", "Esporta rapporto", true, "Salvo il rapporto...", cx, move || tools::export_report(&rep)));
        }
        top.push(self.job("h-logs", "Registri", false, "Apro la cartella...", cx, || tools::open(r"C:\ProgramData\CachyWin")));
        let mut v = vec![self.row(state, "Gli stessi controlli di orbit --verify.", top)];
        let mut cat = "";
        for c in r.checks.iter().filter(|c| !self.only_problems || c.status != CheckStatus::Pass) {
            if c.category != cat {
                cat = &c.category;
                v.push(self.heading(c.category.clone()));
            }
            let (color, t) = match c.status {
                CheckStatus::Pass => (p.ok, "OK"),
                CheckStatus::Warn => (p.warn, "Avviso"),
                CheckStatus::Fail => (p.bad, "Problema"),
            };
            let desc: SharedString = if c.status == CheckStatus::Pass { c.actual.clone().into() } else { format!("{} (atteso: {})", c.actual, c.expected).into() };
            v.push(self.row(c.name.clone(), desc, vec![self.badge(t, color)]));
        }
        if !r.uefi_summary.is_empty() {
            v.push(self.heading("Hardware"));
            v.push(self.card().children(r.uefi_summary.iter().map(|(k, x)| div().flex().gap_3().text_xs().py(px(2.)).child(div().w(px(270.)).flex_none().text_color(rgb(p.muted)).child(k.clone())).child(div().flex_1().min_w_0().child(x.clone())))).into_any_element());
            v.push(self.heading("Da controllare nel firmware (BIOS/UEFI)"));
            v.push(self.card().text_xs().children([
                "Resizable BAR e Above 4G Decoding: attivi",
                "Profilo della memoria XMP o EXPO: attivo",
                "Virtualizzazione (Intel VT-x e VT-d, AMD SVM e IOMMU): attiva, serve a WSL2, Docker e Hyper-V",
                "CSM: spento. Risparmio energetico PCIe (ASPM): spento sui PC fissi",
                "SSD NVMe nello slot collegato al processore",
            ].map(|t| div().child(t))).into_any_element());
        }
        v
    }
}

// ---- aggiornamenti -----------------------------------------------------------------------------------------------

fn job_check() -> Result<String, String> {
    let env = update::Env::system();
    let c = update::check(&env, &update::load_config(&env));
    if !c.ok {
        return Err(format!("Controllo non riuscito: {}", c.error));
    }
    Ok(match c.pending() {
        0 => format!("Tutto aggiornato ({} {}).", c.channel, c.version),
        n => format!("{n} aggiornamenti disponibili (versione {}).", c.version),
    })
}

fn job_apply(repair: bool) -> Result<String, String> {
    let env = update::Env::system();
    let t = update::apply(&env, &update::load_config(&env), &update::ApplyOptions { dry_run: false, repair })?;
    if t.status == "up-to-date" {
        return Ok("Niente da applicare.".into());
    }
    let restart = if t.components.iter().any(|c| c.starts_with("orbit ")) { " Chiudi e riapri Orbit per usare la nuova versione." } else { "" };
    let shell = if t.components.iter().any(|c| c.starts_with("cachywin-shell ")) { " La nuova shell parte al prossimo accesso." } else { "" };
    Ok(format!("Applicati: {}.{restart}{shell}", t.components.join(", ")))
}

fn job_rollback() -> Result<String, String> {
    update::rollback(&update::Env::system()).map(|t| format!("Annullato: {}. File precedenti ripristinati.", t.components.join(", ")))
}

fn job_config(f: impl Fn(&mut update::Config)) -> Result<String, String> {
    let env = update::Env::system();
    let mut c = update::load_config(&env);
    f(&mut c);
    update::save_config(&env, &c).map(|_| format!("Canale {}, applicazione automatica {}.", c.channel, if c.auto_apply { "attiva" } else { "disattivata" }))
}

