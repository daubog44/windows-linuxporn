//! Finestra di Orbit: tavolozza presa dal tema attivo, pezzi comuni (righe, pulsanti, campi) e cornice con la barra laterale.
use crate::{actions, audit::{run_full_audit, AuditReport}, backup, tools, tweaks, update};
use gpui::{div, prelude::*, px, rgb, AnyElement, ClickEvent, Context, ElementId, FocusHandle, FontWeight, KeyDownEvent, Render, SharedString, Window};
use std::collections::HashMap;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Tab {
    Home,
    Tuning,
    Services,
    Updates,
    Backup,
    Look,
    Gpu,
    Security,
    Disk,
    Dev,
    Keys,
    Health,
}

/// (pagina, nome per `--page`, voce della barra laterale, sottotitolo)
pub const TABS: [(Tab, &str, &str, &str); 12] = [
    (Tab::Home, "home", "Panoramica", "Come sta il PC adesso"),
    (Tab::Tuning, "ottimizzazioni", "Ottimizzazioni", "Ogni voce si può annullare"),
    (Tab::Services, "servizi", "Avvio e servizi", "Cosa parte da solo e cosa solo quando serve"),
    (Tab::Updates, "aggiornamenti", "Aggiornamenti", "Componenti di CachyWin e programmi inclusi, con firma e impronta verificate"),
    (Tab::Backup, "backup", "Backup e ripristino", "Tutto il PC e le versioni dei tuoi file"),
    (Tab::Look, "estetica", "Aspetto", "Temi, sfondo e barra"),
    (Tab::Gpu, "gpu", "GPU e Vulkan", "Scheda video, driver e ripiego software"),
    (Tab::Security, "sicurezza", "Sicurezza", "Firewall, Secure Boot e VBS"),
    (Tab::Disk, "disco", "Pulizia e disco", "Spazio, file inutili e doppi"),
    (Tab::Dev, "sviluppo", "Sviluppo", "WSL2, Docker e cartella Dev"),
    (Tab::Keys, "scorciatoie", "Scorciatoie", "Tutte le combinazioni di tasti"),
    (Tab::Health, "diagnostica", "Diagnostica", "Verifica completa e rapporto"),
];

pub fn tab_from(args: &[String]) -> Tab {
    let want = args.windows(2).find(|w| w[0] == "--page").map(|w| w[1].to_lowercase()).unwrap_or_default();
    // fino alla 0.43 la pagina si chiamava "app"
    let want = if want == "app" { "aggiornamenti".into() } else { want };
    TABS.iter().find(|t| t.1 == want).map_or(Tab::Home, |t| t.0)
}

// ---- colori ------------------------------------------------------------------------------------------------------

#[derive(Clone, Copy)]
pub struct Palette {
    pub bg: u32,
    pub side: u32,
    pub card: u32,
    pub raised: u32,
    pub border: u32,
    pub text: u32,
    pub muted: u32,
    pub accent: u32,
    pub on_accent: u32,
    pub ok: u32,
    pub warn: u32,
    pub bad: u32,
}

fn hex(s: &str) -> Option<u32> {
    s.strip_prefix('#').filter(|h| h.len() == 6).and_then(|h| u32::from_str_radix(h, 16).ok())
}

fn mix(a: u32, b: u32, t: f32) -> u32 {
    [16, 8, 0].iter().fold(0, |c, s| {
        let (x, y) = (((a >> s) & 255) as f32, ((b >> s) & 255) as f32);
        c | (((x + (y - x) * t).round() as u32) << s)
    })
}

fn luma(c: u32) -> f32 {
    (0.299 * ((c >> 16) & 255) as f32 + 0.587 * ((c >> 8) & 255) as f32 + 0.114 * (c & 255) as f32) / 255.0
}

impl Palette {
    pub fn of(t: Option<&tools::Theme>) -> Self {
        let dark = t.is_none_or(|t| t.dark);
        let bg = t.and_then(|t| hex(&t.background)).unwrap_or(0x0f151c);
        let accent = t.and_then(|t| hex(&t.accent)).unwrap_or(0x2dd4bf);
        let ink = if dark { 0xffffff } else { 0x0b1220 };
        Self {
            bg,
            side: mix(bg, if dark { 0x000000 } else { 0x0b1220 }, if dark { 0.25 } else { 0.04 }),
            card: if dark { mix(bg, ink, 0.045) } else { 0xffffff },
            raised: mix(bg, ink, if dark { 0.10 } else { 0.07 }),
            border: mix(bg, ink, 0.13),
            text: mix(ink, bg, 0.06),
            muted: mix(ink, bg, 0.38),
            accent,
            on_accent: if luma(accent) > 0.55 { 0x06120f } else { 0xffffff },
            ok: if dark { 0x34d399 } else { 0x047857 },
            warn: if dark { 0xfbbf24 } else { 0xb45309 },
            bad: if dark { 0xf87171 } else { 0xb91c1c },
        }
    }
}

// ---- stato -------------------------------------------------------------------------------------------------------

/// Campi di testo della finestra.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Field {
    Search,
    DevPath,
    ThemeName,
}

/// Letture lente (processi, registro): si fanno fuori dal thread della finestra.
struct Slow {
    tweaks: HashMap<&'static str, String>,
    autostart: Vec<tweaks::Autostart>,
    dev: String,
    awake: bool,
    themes: Vec<tools::Theme>,
    active: Option<tools::Theme>,
    catalog: Vec<backup::CatalogItem>,
    gpu: tools::Gpu,
    drivers: tools::Drivers,
    security: tools::Security,
    procs: Vec<tools::ProcInfo>,
}

fn read_slow() -> Slow {
    Slow {
        tweaks: tweaks::TWEAKS.iter().map(|t| (t.id, t.read())).collect(),
        autostart: tweaks::autostart(),
        dev: tools::dev_target(),
        awake: tools::awake(),
        themes: tools::themes(),
        active: tools::active_theme(),
        catalog: backup::catalog(),
        gpu: tools::gpu(),
        drivers: tools::drivers(),
        security: tools::security(),
        procs: tools::top_processes(),
    }
}

pub struct Orbit {
    pub tab: Tab,
    pub p: Palette,
    pub report: AuditReport,
    pub values: HashMap<&'static str, String>,
    pub autostart: Vec<tweaks::Autostart>,
    pub dev: String,
    pub awake: bool,
    pub themes: Vec<tools::Theme>,
    pub active: Option<tools::Theme>,
    pub catalog: Vec<backup::CatalogItem>,
    pub gpu: tools::Gpu,
    pub drivers: tools::Drivers,
    pub security: tools::Security,
    pub procs: Vec<tools::ProcInfo>,
    pub updates: update::State,
    pub update_cfg: update::Config,
    pub live: tools::Live,
    pub fields: [String; 3],
    focus: [FocusHandle; 3],
    pub only_problems: bool,
    pub auditing: bool,
    /// Serve una nuova verifica, anche se ne sta girando una partita prima della modifica.
    stale: bool,
    /// Un solo lavoro lungo alla volta.
    pub busy: bool,
    /// Azione irreversibile in attesa del secondo clic.
    confirm: Option<ElementId>,
    msg: SharedString,
    err: bool,
}

/// Un lavoro in background: restituisce la frase da mostrare.
pub type Job = Result<String, String>;

impl Orbit {
    pub fn new(cx: &mut Context<Self>) -> Self {
        let env = update::Env::system();
        let active = tools::active_theme();
        let mut me = Self {
            tab: tab_from(&std::env::args().collect::<Vec<_>>()),
            p: Palette::of(active.as_ref()),
            report: AuditReport::quick(),
            values: HashMap::new(),
            autostart: vec![],
            dev: String::new(),
            awake: false,
            themes: vec![],
            active,
            catalog: vec![],
            gpu: tools::Gpu::default(),
            drivers: tools::Drivers::default(),
            security: tools::Security::default(),
            procs: vec![],
            updates: update::load_state(&env),
            update_cfg: update::load_config(&env),
            live: tools::Live::default(),
            fields: Default::default(),
            focus: [cx.focus_handle(), cx.focus_handle(), cx.focus_handle()],
            only_problems: false,
            auditing: false,
            stale: true,
            busy: false,
            confirm: None,
            msg: "Pronto.".into(),
            err: false,
        };
        me.live.sample();
        me.reload(cx);
        me.audit(cx);
        cx.spawn(async move |this, cx| loop {
            cx.background_executor().timer(std::time::Duration::from_secs(2)).await;
            let alive = this.update(cx, |this, cx| {
                // fuori dalla panoramica non serve: niente lavoro e niente ridisegni
                if this.tab == Tab::Home {
                    this.live.sample();
                    cx.notify();
                }
            });
            if alive.is_err() {
                break;
            }
        })
        .detach();
        me
    }

    pub fn admin(&self) -> bool {
        self.report.metrics.is_admin
    }

    /// Verifica completa in background, se serve.
    pub fn audit(&mut self, cx: &mut Context<Self>) {
        if !self.stale || self.auditing {
            return;
        }
        (self.stale, self.auditing) = (false, true);
        cx.spawn(async move |this, cx| {
            let report = cx.background_executor().spawn(async { run_full_audit() }).await;
            let _ = this.update(cx, |this, cx| {
                this.report = report;
                this.auditing = false;
                this.audit(cx);
                cx.notify();
            });
        })
        .detach();
    }

    pub fn reaudit(&mut self, cx: &mut Context<Self>) {
        self.stale = true;
        self.audit(cx);
    }

    fn reload(&mut self, cx: &mut Context<Self>) {
        let env = update::Env::system();
        self.updates = update::load_state(&env);
        self.update_cfg = update::load_config(&env);
        cx.spawn(async move |this, cx| {
            let s = cx.background_executor().spawn(async { read_slow() }).await;
            let _ = this.update(cx, |this, cx| {
                this.p = Palette::of(s.active.as_ref());
                this.values = s.tweaks;
                this.autostart = s.autostart;
                this.dev = s.dev;
                this.awake = s.awake;
                this.themes = s.themes;
                this.active = s.active;
                this.catalog = s.catalog;
                this.gpu = s.gpu;
                this.security = s.security;
                this.procs = s.procs;
                cx.notify();
            });
        })
        .detach();
    }

    pub fn say(&mut self, r: Job) {
        self.err = r.is_err();
        self.msg = r.unwrap_or_else(|e| e).into();
    }

    /// Esegue fuori dal thread della finestra; alla fine rilegge lo stato.
    pub fn run(&mut self, started: &str, cx: &mut Context<Self>, job: impl FnOnce() -> Job + Send + 'static) {
        if self.busy {
            return;
        }
        self.busy = true;
        self.say(Ok(started.to_string()));
        cx.notify();
        cx.spawn(async move |this, cx| {
            let res = cx.background_executor().spawn(async move { job() }).await;
            let _ = this.update(cx, |this, cx| {
                this.busy = false;
                this.say(res);
                this.reload(cx);
                cx.notify();
            });
        })
        .detach();
    }

    // ---- pezzi comuni --------------------------------------------------------------------------------------------

    /// `primary` = pieno, colore del tema. Il clic non parte mentre un lavoro e' in corso.
    pub fn btn(&self, id: impl Into<ElementId>, label: &str, primary: bool, cx: &mut Context<Self>, f: impl Fn(&mut Self, &mut Window, &mut Context<Self>) + 'static) -> AnyElement {
        let p = self.p;
        let (bg, fg) = if primary { (p.accent, p.on_accent) } else { (p.raised, p.text) };
        div()
            .id(id.into())
            .flex_none()
            .px_3()
            .py_1()
            .rounded_md()
            .cursor_pointer()
            .bg(rgb(bg))
            .hover(move |s| s.bg(rgb(mix(bg, p.text, 0.15))))
            .text_xs()
            .font_weight(if primary { FontWeight::SEMIBOLD } else { FontWeight::NORMAL })
            .text_color(rgb(fg))
            .when(self.busy, |d| d.opacity(0.5))
            .on_click(cx.listener(move |this, _: &ClickEvent, w, cx| {
                if !this.busy {
                    this.confirm = None;
                    f(this, w, cx);
                    cx.notify();
                }
            }))
            .child(label.to_string())
            .into_any_element()
    }

    pub fn job(&self, id: impl Into<ElementId>, label: &str, primary: bool, started: &'static str, cx: &mut Context<Self>, job: impl Fn() -> Job + Clone + Send + 'static) -> AnyElement {
        self.btn(id, label, primary, cx, move |this, _, cx| this.run(started, cx, job.clone()))
    }

    /// Per cio' che non si annulla: serve un secondo clic.
    pub fn danger(&self, id: impl Into<ElementId>, label: &str, started: &'static str, cx: &mut Context<Self>, job: impl Fn() -> Job + Clone + Send + 'static) -> AnyElement {
        let id = id.into();
        let armed = self.confirm.as_ref() == Some(&id);
        let key = id.clone();
        self.btn(id, if armed { "Confermi?" } else { label }, armed, cx, move |this, _, cx| {
            if armed {
                this.run(started, cx, job.clone());
            } else {
                this.confirm = Some(key.clone());
            }
        })
    }

    /// Scelta fra piu' valori, uno acceso.
    pub fn choice(&self, id: &'static str, options: &'static [(&'static str, &'static str)], now: &str, cx: &mut Context<Self>, pick: impl Fn(&mut Self, &'static str, &mut Context<Self>) + Clone + 'static) -> AnyElement {
        let p = self.p;
        div()
            .flex()
            .flex_none()
            .p(px(2.))
            .gap(px(2.))
            .rounded_md()
            .bg(rgb(p.raised))
            .children(options.iter().enumerate().map(|(i, (v, label))| {
                let (on, pick) = (*v == now, pick.clone());
                div()
                    .id((id, i))
                    .px_2p5()
                    .py_1()
                    .rounded_sm()
                    .cursor_pointer()
                    .text_xs()
                    .when(on, |d| d.bg(rgb(p.accent)).text_color(rgb(p.on_accent)).font_weight(FontWeight::SEMIBOLD))
                    .when(!on, |d| d.text_color(rgb(p.muted)).hover(move |s| s.text_color(rgb(p.text))))
                    .when(self.busy, |d| d.opacity(0.5))
                    .on_click(cx.listener(move |this, _: &ClickEvent, _, cx| {
                        if !this.busy && !on {
                            pick(this, v, cx);
                            cx.notify();
                        }
                    }))
                    .child(*label)
            }))
            .into_any_element()
    }

    pub fn card(&self) -> gpui::Div {
        div().flex().flex_col().gap_1().px_4().py_3().rounded_lg().bg(rgb(self.p.card)).border_1().border_color(rgb(self.p.border))
    }

    pub fn row(&self, title: impl Into<SharedString>, desc: impl Into<SharedString>, right: Vec<AnyElement>) -> AnyElement {
        div()
            .flex()
            .items_center()
            .justify_between()
            .gap_4()
            .px_4()
            .py_2p5()
            .rounded_lg()
            .bg(rgb(self.p.card))
            .border_1()
            .border_color(rgb(self.p.border))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_w_0()
                    .child(div().text_sm().font_weight(FontWeight::MEDIUM).child(title.into()))
                    .child(div().text_xs().text_color(rgb(self.p.muted)).child(desc.into())),
            )
            .child(div().flex().flex_none().items_center().gap_2().children(right))
            .into_any_element()
    }

    pub fn badge(&self, txt: impl Into<SharedString>, color: u32) -> AnyElement {
        div().flex_none().px_2().py(px(2.)).rounded_sm().bg(rgb(mix(self.p.card, color, 0.16))).text_xs().text_color(rgb(color)).child(txt.into()).into_any_element()
    }

    pub fn heading(&self, txt: impl Into<SharedString>) -> AnyElement {
        div().pt_2().text_sm().font_weight(FontWeight::SEMIBOLD).text_color(rgb(self.p.muted)).child(txt.into()).into_any_element()
    }

    pub fn input(&self, f: Field, hint: &str, cx: &mut Context<Self>, enter: impl Fn(&mut Self, &mut Context<Self>) + 'static) -> AnyElement {
        let p = self.p;
        let handle = &self.focus[f as usize];
        let (text, fh) = (self.fields[f as usize].clone(), handle.clone());
        div()
            .id(("field", f as usize))
            .track_focus(handle)
            .flex()
            .flex_1()
            .min_w(px(200.))
            .px_3()
            .py_1()
            .rounded_md()
            .cursor_text()
            .bg(rgb(p.raised))
            .border_1()
            .border_color(rgb(p.border))
            .focus(move |s| s.border_color(rgb(p.accent)))
            .text_sm()
            .on_click(cx.listener(move |_, _: &ClickEvent, w, _| w.focus(&fh)))
            .on_key_down(cx.listener(move |this, e: &KeyDownEvent, _, cx| {
                let (k, s) = (&e.keystroke, &mut this.fields[f as usize]);
                match k.key.as_str() {
                    "backspace" if k.modifiers.control => s.clear(),
                    "backspace" => drop(s.pop()),
                    "escape" => s.clear(),
                    "enter" => enter(this, cx),
                    "v" if k.modifiers.control && !k.modifiers.alt => {
                        if let Some(t) = cx.read_from_clipboard().and_then(|c| c.text()) {
                            s.extend(t.chars().filter(|c| !c.is_control()).take(300));
                        }
                    }
                    _ => {
                        if let Some(c) = k.key_char.as_ref().filter(|_| k.modifiers.control == k.modifiers.alt) {
                            s.push_str(c); // Ctrl+Alt insieme e' AltGr
                        }
                    }
                }
                cx.notify();
            }))
            .child(if text.is_empty() { div().text_color(rgb(p.muted)).child(hint.to_string()) } else { div().child(format!("{text}|")) })
            .into_any_element()
    }

    /// Riga di un'ottimizzazione: cosa fa, stato, scelta, ritorno al valore di CachyWin.
    pub fn tweak(&self, t: &'static tweaks::Tweak, cx: &mut Context<Self>) -> AnyElement {
        let now = self.values.get(t.id).cloned().unwrap_or_default();
        let mut right = vec![];
        if now == "missing" {
            return self.row(t.title, t.desc, vec![self.badge("Non presente", self.p.muted)]);
        }
        if t.admin && !self.admin() {
            right.push(self.badge(if now.is_empty() { "...".into() } else { t.label(&now) }, self.p.muted));
        } else {
            if !now.is_empty() && now != t.default() {
                right.push(self.job(SharedString::from(format!("reset-{}", t.id)), "Predefinito", false, "Ripristino...", cx, move || tweaks::apply(t.id, t.default())));
            }
            right.push(self.choice(t.id, t.options, &now, cx, move |this, v, cx| this.run("Applico...", cx, move || tweaks::apply(t.id, v))));
        }
        self.row(t.title, t.desc, right)
    }

    fn sidebar(&self, cx: &mut Context<Self>) -> AnyElement {
        let p = self.p;
        let pending = self.updates.last_check.as_ref().map_or(0, update::Check::pending);
        div()
            .flex()
            .flex_col()
            .flex_none()
            .w(px(214.))
            .h_full()
            .p_3()
            .gap_1()
            .bg(rgb(p.side))
            .child(
                div().px_2().pt_1().pb_4().flex().items_baseline().gap_2()
                    .child(div().text_xl().font_weight(FontWeight::BOLD).child("Orbit"))
                    .child(div().text_xs().text_color(rgb(p.muted)).child(concat!("CachyWin ", env!("CARGO_PKG_VERSION")))),
            )
            .children(TABS.iter().enumerate().map(|(i, (tab, _, name, _))| {
                let on = self.tab == *tab;
                let dot = match tab {
                    Tab::Updates if pending > 0 => Some(p.warn),
                    Tab::Backup if self.report.backup.needs_attention() => Some(p.warn),
                    Tab::Health if self.report.fail_count > 0 => Some(p.bad),
                    _ => None,
                };
                div()
                    .id(("tab", i))
                    .flex()
                    .items_center()
                    .justify_between()
                    .px_3()
                    .py_1p5()
                    .rounded_md()
                    .cursor_pointer()
                    .text_sm()
                    .when(on, |d| d.bg(rgb(p.raised)).text_color(rgb(p.accent)).font_weight(FontWeight::SEMIBOLD))
                    .when(!on, |d| d.text_color(rgb(p.muted)).hover(move |s| s.bg(rgb(p.card)).text_color(rgb(p.text))))
                    .on_click(cx.listener(move |this, _: &ClickEvent, _, cx| {
                        this.tab = *tab;
                        this.confirm = None;
                        cx.notify();
                    }))
                    .child(*name)
                    .when_some(dot, |d, c| d.child(div().size(px(7.)).rounded_full().bg(rgb(c))))
            }))
            .child(div().flex_1())
            .child(if self.admin() {
                div().px_3().text_xs().text_color(rgb(p.muted)).child("Amministratore").into_any_element()
            } else {
                self.btn("uac", "Riavvia come amministratore", false, cx, |this, _, cx| {
                    let page = TABS.iter().find(|t| t.0 == this.tab).map_or("home", |t| t.1);
                    if actions::relaunch_as_admin(page) {
                        cx.quit();
                    }
                })
            })
            .into_any_element()
    }
}

impl Render for Orbit {
    fn render(&mut self, _w: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let p = self.p;
        let (_, _, title, sub) = TABS.iter().find(|t| t.0 == self.tab).unwrap();
        let body = self.page(cx);
        let undo = tweaks::history().last().cloned();
        div()
            .size_full()
            .flex()
            .bg(rgb(p.bg))
            .text_color(rgb(p.text))
            .child(self.sidebar(cx))
            .child(
                div()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_w_0()
                    .h_full()
                    .child(
                        div().px_6().pt_5().pb_3().flex().flex_col()
                            .child(div().text_xl().font_weight(FontWeight::SEMIBOLD).child(*title))
                            .child(div().text_sm().text_color(rgb(p.muted)).child(*sub)),
                    )
                    .child(div().id("page").flex().flex_col().flex_1().min_h_0().overflow_y_scroll().px_6().pb_4().gap_2().children(body))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap_3()
                            .px_6()
                            .py_2()
                            .border_t_1()
                            .border_color(rgb(p.border))
                            .child(div().flex_1().min_w_0().text_xs().text_color(rgb(if self.err { p.bad } else { p.muted })).child(self.msg.clone()))
                            .when_some(undo.filter(|c| tweaks::find(&c.id).is_some()), |d, c| {
                                let t = tweaks::find(&c.id).unwrap();
                                d.child(self.job("undo", &format!("Annulla: {}", t.title), false, "Annullo...", cx, tweaks::undo))
                            }),
                    ),
            )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pages_and_palette() {
        let a = |s: &str| tab_from(&["orbit.exe".into(), "--page".into(), s.into()]);
        assert!(a("backup") == Tab::Backup && a("Estetica") == Tab::Look && a("app") == Tab::Updates && a("gpu") == Tab::Gpu && a("boh") == Tab::Home && tab_from(&["x".into(), "--page".into()]) == Tab::Home);
        assert_eq!(mix(0x000000, 0xffffff, 0.5), 0x808080);
        // testo leggibile su ogni tema spedito
        for f in std::fs::read_dir("../../iso/assets/windows/themes").unwrap().flatten() {
            let t: tools::Theme = serde_json::from_str(&std::fs::read_to_string(f.path()).unwrap()).unwrap();
            let p = Palette::of(Some(&t));
            for (fg, bg) in [(p.text, p.bg), (p.text, p.card), (p.muted, p.card), (p.on_accent, p.accent)] {
                assert!((luma(fg) - luma(bg)).abs() > 0.3, "{}: {fg:06x} su {bg:06x}", t.id);
            }
        }
    }
}
