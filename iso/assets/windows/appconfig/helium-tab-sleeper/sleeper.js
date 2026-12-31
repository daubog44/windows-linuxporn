// CachyWin Tab Sleeper: Memory Saver di Chromium scende al minimo a 2 ore, qui sono 15 minuti (docs/BROWSER.md).
// chrome.tabs.discard() salta le protezioni di Chromium (moduli compilati, chiamate, notifiche): le controlliamo noi.
// Per tenere sempre sveglia una scheda basta fissarla.
const IDLE_MIN = 15;
const IDLE = IDLE_MIN * 60000;
const store = chrome.storage.session;   // solo in memoria: sparisce alla chiusura del browser

// Eseguita nella pagina: true se scaricarla farebbe perdere qualcosa.
function busy() {
  const edited = [...document.querySelectorAll('input,textarea,select')].some(e =>
    e.type === 'checkbox' || e.type === 'radio' ? e.checked !== e.defaultChecked
      : e.tagName === 'SELECT' ? [...e.options].some(o => o.selected !== o.defaultSelected) && e.selectedIndex > 0
        : e.type !== 'hidden' && e.value !== e.defaultValue);
  const editor = [...document.querySelectorAll('[contenteditable=""],[contenteditable=true],[contenteditable=plaintext-only]')]
    .some(e => e.textContent.trim());
  const media = [...document.querySelectorAll('video,audio')].some(e => e.srcObject || (!e.paused && !e.muted));
  return edited || editor || media || !!document.pictureInPictureElement || globalThis.Notification?.permission === 'granted';
}

// true = occupata, false = libera, null = la pagina non risponde o non si puo' leggere
async function ask(id) {
  try {
    const r = await Promise.race([
      chrome.scripting.executeScript({ target: { tabId: id, allFrames: true }, func: busy, injectImmediately: true }),
      new Promise(ok => setTimeout(ok, 3000))
    ]);
    return r ? r.some(f => f.result !== false) : null;   // un riquadro che non risponde vale occupato
  } catch { return null; }
}

// Un solo risveglio, quando scade la prima scheda: niente controlli a vuoto
async function plan(at) {
  const a = await chrome.alarms.get('sweep');
  if (!a || a.scheduledTime > at) await chrome.alarms.create('sweep', { when: Math.max(at, Date.now() + 30000) });
}

// La scheda lasciata: l'utente non puo' piu' scriverci, quindi lo stato dei moduli letto adesso resta valido anche quando si congela
async function left(id) {
  const k = 't' + id, now = Date.now();
  await store.set({ [k]: { at: now, busy: true } });   // se il controllo non finisce, la scheda resta protetta
  await store.set({ [k]: { at: now, busy: await ask(id) } });
  await plan(now + IDLE);
}

chrome.tabs.onActivated.addListener(async ({ tabId, windowId }) => {
  // da qui l'utente puo' scriverci: la lettura vecchia non vale piu' (senza lettura la scheda congelata resta protetta)
  await store.remove('t' + tabId);
  const k = 'w' + windowId, prev = (await store.get(k))[k];
  await store.set({ [k]: tabId });
  if (prev && prev !== tabId) await left(prev);
});
chrome.tabs.onUpdated.addListener(async (id, change, tab) => {
  if (tab.active) return;
  // audio appena finito, o scheda aperta in secondo piano: i 15 minuti partono da qui
  if (change.audible === false || change.status === 'complete') await left(id);
});
chrome.tabs.onRemoved.addListener(id => store.remove('t' + id));
chrome.windows.onRemoved.addListener(id => store.remove('w' + id));

async function sweep() {
  const now = Date.now(), all = await store.get(null);
  let next = Infinity;
  for (const t of await chrome.tabs.query({ active: false, discarded: false, pinned: false, audible: false, autoDiscardable: true })) {
    if (t.status !== 'complete' || !/^https?:/.test(t.url || '')) continue;
    const s = all['t' + t.id];
    const at = Math.max(t.lastAccessed || 0, s?.at || 0) + IDLE;
    if (at > now) { next = Math.min(next, at); continue; }
    // congelata: vale la lettura fatta quando e' stata lasciata; altrimenti si chiede di nuovo (una chiamata puo' essere iniziata dopo)
    const b = t.frozen ? s?.busy ?? null : await ask(t.id);
    if (b === false) await chrome.tabs.discard(t.id).catch(() => {});
    else next = Math.min(next, now + IDLE);
  }
  if (next < Infinity) await plan(next);
}
chrome.alarms.onAlarm.addListener(sweep);

async function start() {
  for (const t of await chrome.tabs.query({ active: true })) await store.set({ ['w' + t.windowId]: t.id });
  await plan(Date.now() + 60000);
}
chrome.runtime.onStartup.addListener(start);
chrome.runtime.onInstalled.addListener(start);
