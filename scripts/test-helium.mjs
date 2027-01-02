// CachyWin - prove di comportamento su Helium (docs/BROWSER.md, docs/HELIUM_BUILD.md). Profilo temporaneo, pagine locali.
// Uso: node scripts/test-helium.mjs --exe <chrome.exe o cachywin-helium.exe> --mode <prova> [--bf 1|6] [--ext cartella] [-- flag extra]
//   bfcache   quante pagine restano nella cache avanti/indietro (--bf: valore atteso)
//   https     una pagina HTTPS vera
//   discard   build custom: una scheda ferma viene scaricata dal browser stesso (tempo ridotto a 30 s, servono le policy di Memory Saver)
//   sleeper   estensione cachywin-tab-sleeper con attesa di mezzo minuto: scarica la scheda ferma, non quelle con testo, fissate o in chiamata
//             --payload <iso/assets>: prova il launcher vero, che trova l'estensione accanto a se' (niente --exe ne' --ext)
//   ext       --bf 1: l'estensione cachywin-tab-sleeper deve essere attiva; --bf 0: non deve esserlo
//   cmdline   riga di comando con cui gira il browser
// Esce con 0 se la prova riesce. "Scaricata" = la pagina ha chiuso la connessione aperta verso il server locale.
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';

const arg = (n, d) => { const i = process.argv.indexOf(n); return i > 0 ? process.argv[i + 1] : d; };
let exe = arg('--exe'); const mode = arg('--mode'), cut = process.argv.indexOf('--');
const extra = cut > 0 ? process.argv.slice(cut + 1) : [];
const sleep = ms => new Promise(r => setTimeout(r, ms));
const until = async (f, ms, step = 500) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(step)) { const v = await f(); if (v) return v; } return null; };

const live = new Map();   // nome pagina -> connessioni aperte
const server = http.createServer((q, r) => {
  const u = new URL(q.url, 'http://x');
  if (u.pathname === '/live') {
    const n = u.searchParams.get('n');
    live.set(n, (live.get(n) || 0) + 1); q.on('close', () => live.set(n, live.get(n) - 1));
    r.writeHead(200, { 'content-type': 'text/event-stream' }); r.write(':\n\n'); return;
  }
  r.setHeader('content-type', 'text/html');
  const n = u.searchParams.get('n');
  r.end(`<!doctype html><title>${u.pathname}</title><h1>${u.pathname}</h1><input id=i><video id=v muted></video><script>
addEventListener('pageshow',e=>window.fromCache=e.persisted);${n ? `new EventSource('/live?n=${n}')` : ''}</script>`);
});
await new Promise(r => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cw-helium-test-'));
let ext = arg('--ext', '');
const payload = arg('--payload', '');   // copia di Program Files\CachyWin senza CachyWin-Helium.ps1: il collegamento Start di chi prova non si tocca
if (payload) { ext = path.join(payload, 'windows/appconfig/helium-tab-sleeper'); exe = path.join(dir, 'cw', 'cachywin-helium.exe'); fs.mkdirSync(path.dirname(exe)); fs.copyFileSync(path.join(payload, 'tools/cachywin-helium.exe'), exe); }
if (ext) {   // copia con mezzo minuto al posto di 15: stesso codice, prova breve
  const to = payload ? path.join(dir, 'cw/appconfig/helium-tab-sleeper') : path.join(dir, 'ext'); fs.cpSync(ext, to, { recursive: true });
  const f = path.join(to, 'sleeper.js'), s = fs.readFileSync(f, 'utf8');
  if (!s.includes('const IDLE_MIN = 15;')) throw new Error('sleeper.js: IDLE_MIN non e\' 15');
  fs.writeFileSync(path.join(to, 'prova.html'), '');
  // --trace: annota ogni lettura e ogni decisione, per capire una prova fallita
  const t = !process.argv.includes('--trace') ? s : s.replace('    return r ? r.some', "    await note('letta', id, JSON.stringify(r)); return r ? r.some")
    .replace('    if (b === false) await', "    await note('decisa', t.id, [t.url.split('=').pop(), t.frozen, s?.busy, b, t.lastAccessed, s?.at].join(' ')); if (b === false) await")
    + '\nasync function note(w, id, v) { await chrome.storage.local.set({ [Date.now() + " " + w + " " + id + " " + Math.random()]: v }); }\n';
  fs.writeFileSync(f, t.replace('const IDLE_MIN = 15;', 'const IDLE_MIN = 0.5;')); if (!payload) extra.push(`--load-extension=${to}`);
}
const child = spawn(exe, [`--user-data-dir=${path.join(dir, 'p')}`, '--remote-debugging-port=0', '--no-first-run', '--no-default-browser-check',
  '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', ...extra, 'about:blank'], { stdio: 'ignore' });
child.on('error', e => { console.error(e.message); process.exit(1); });

let failed = 0;
const check = (ok, what) => { console.log(`${ok ? 'OK  ' : 'FAIL'} ${what}`); if (!ok) failed++; };
const port = path.join(dir, 'p', 'DevToolsActivePort');
if (!await until(() => fs.existsSync(port) && fs.readFileSync(port, 'utf8').includes('\n'), 40000, 200)) { console.error('FAIL Helium non parte'); process.exit(1); }
const [p, u] = fs.readFileSync(port, 'utf8').trim().split('\n');
const ws = new WebSocket(`ws://127.0.0.1:${p}${u}`); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let id = 0; const wait = new Map();
ws.onmessage = m => { const d = JSON.parse(m.data); wait.get(d.id)?.(d.result ?? d); wait.delete(d.id); };
const send = (method, params = {}, sessionId) => Promise.race([new Promise(r => { wait.set(++id, r); ws.send(JSON.stringify({ id, method, params, sessionId })); }), sleep(15000)]);
const attach = async targetId => (await send('Target.attachToTarget', { targetId, flatten: true })).sessionId;
const js = async (s, expression) => (await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true, userGesture: true }, s))?.result?.value;
// Al primo avvio uBlock annulla le richieste finche' non ha caricato le liste: si ricarica finche' la pagina non e' davvero collegata
const openLive = async n => {
  const id = await open(`${base}/${n}?n=${n}`), s = await attach(id);
  for (let i = 0; i < 20 && !await until(() => live.get(n) === 1, 2000, 100); i++) { console.log(`     ${n}: non collegata, ricarico`); await send('Page.reload', {}, s); }
  check(live.get(n) === 1, `scheda "${n}" collegata`); await send('Target.detachFromTarget', { sessionId: s }); return id;
};
const open = async url => { const { targetId } = await send('Target.createTarget', { url }); await sleep(1500); return targetId; };

try {
  if (mode === 'bfcache') {
    const s = await attach(await open(`${base}/p0`));
    for (let i = 1; i <= 3; i++) { await send('Page.navigate', { url: `${base}/p${i}` }, s); await sleep(1200); }
    const back = async () => { await js(s, 'history.back()'); await sleep(1500); return [await js(s, 'document.title'), await js(s, 'window.fromCache===true')]; };
    const seen = [await back(), await back(), await back()];
    console.log('indietro:', JSON.stringify(seen));
    check(seen.map(x => x[0]).join() === '/p2,/p1,/p0', 'navigazione indietro');
    // Con 1 posto solo la prima arriva dalla cache. Con il predefinito anche la seconda; la terza (prima pagina della scheda) no, misurato
    check(seen[0][1] && seen[1][1] === (arg('--bf', '1') !== '1') && !(arg('--bf', '1') === '1' && seen[2][1]), `cache avanti/indietro da ${arg('--bf', '1')}`);
  } else if (mode === 'https') {
    const s = await attach(await open('https://example.com/'));
    check(/Example/.test(await until(() => js(s, 'document.title'), 15000) || ''), 'pagina HTTPS');
  } else if (mode === 'ext') {
    const s = await attach(await open('chrome://policy/')); await sleep(1500);
    const text = await js(s, `(function t(r){return [...r.childNodes].map(n=>n.nodeType===3?n.data:n.nodeType===1&&!/STYLE|SCRIPT/.test(n.tagName)?t(n)+(n.shadowRoot?t(n.shadowRoot):''):'').join(' ')})(document)`) || '';
    const row = text.replace(/\s+/g, ' ').match(/ExtensionInstallForcelist.{0,220}/);
    if (row) console.log('     chrome://policy:', row[0]);
    const sw = await until(async () => (await send('Target.getTargets')).targetInfos.find(x => x.url.endsWith('/sleeper.js')), 25000);
    check(!!sw === (arg('--bf') === '1'), `estensione ${sw ? 'attiva' : 'assente'}`);
  } else if (mode === 'cmdline') {
    const v = await send('Browser.getVersion'); const s = await attach(await open('chrome://version/'));
    console.log(v.product, '\n' + await js(s, 'document.querySelector("#command_line").textContent'));
  } else if (mode === 'discard') {
    await openLive('idle'); await openLive('front');
    const t = Date.now(); const gone = await until(() => live.get('idle') === 0, 150000);
    check(gone, `scheda ferma scaricata dal browser dopo ${Math.round((Date.now() - t) / 1000)} s`);
    check(live.get('front') === 1, 'scheda attiva intatta');
  } else if (mode === 'sleeper') {
    const sw = await until(async () => (await send('Target.getTargets')).targetInfos.find(x => x.type === 'service_worker' && x.url.endsWith('/sleeper.js')), 15000);
    check(sw, 'estensione caricata senza modalita\' sviluppatore');
    if (sw) {
      const typed = await openLive('typed'); let s = await attach(typed);
      await js(s, 'i.focus()'); await send('Input.insertText', { text: 'bozza' }, s);
      check(await js(s, 'i.value') === 'bozza', 'testo digitato'); await send('Target.detachFromTarget', { sessionId: s });
      const call = await openLive('call'); s = await attach(call);
      // Fotocamera finta; dove il sistema non la offre, un flusso da canvas: per l'estensione conta che un video riceva un flusso dal vivo
      const how = await js(s, `Promise.race([navigator.mediaDevices.getUserMedia({video:true}),new Promise((_,j)=>setTimeout(()=>j({name:'nessuna risposta'}),8000))])
        .then(m=>[m,'fotocamera finta'],e=>[(c=>(c.getContext('2d'),c.captureStream()))(document.createElement('canvas')),'flusso da canvas (fotocamera: '+e.name+')']).then(([m,t])=>{v.srcObject=m;return t})`);
      check(how, `chiamata simulata: ${how}`);
      await send('Target.detachFromTarget', { sessionId: s });
      const audio = await openLive('audio'); s = await attach(audio);   // suono vero, quasi impercettibile
      await js(s, "(async()=>{const c=new AudioContext(),o=c.createOscillator(),g=c.createGain();g.gain.value=.01;o.connect(g).connect(c.destination);o.start();await c.resume();window.c=c;return c.state})()");
      await send('Target.detachFromTarget', { sessionId: s });
      await openLive('idle'); await openLive('pinned');
      s = await attach(sw.targetId);
      check(await js(s, `chrome.tabs.query({url:'${base}/pinned*'}).then(t=>chrome.tabs.update(t[0].id,{pinned:true})).then(t=>t.pinned)`), 'scheda fissata');
      await send('Target.detachFromTarget', { sessionId: s });
      s = await attach(sw.targetId);
      check(await js(s, `chrome.tabs.query({url:'${base}/audio*'}).then(t=>t[0].audible)`), 'scheda con audio: il browser la segna udibile');
      await send('Target.detachFromTarget', { sessionId: s });
      await openLive('front');
      const t = Date.now(); const gone = await until(() => live.get('idle') === 0, 100000);
      check(gone, `scheda ferma scaricata dopo ${Math.round((Date.now() - t) / 1000)} s (attesa 30)`);
      await sleep(35000);
      for (const n of ['typed', 'call', 'audio', 'pinned', 'front']) check(live.get(n) === 1, `scheda "${n}" intatta (connessioni ${live.get(n)})`);
      const x = await attach(await open(sw.url.replace('sleeper.js', 'prova.html')));   // pagina della copia di prova: legge lo stato vero delle schede
      const [tabs, log] = JSON.parse(await js(x, "Promise.all([chrome.tabs.query({}),chrome.storage.local.get(null)]).then(r=>JSON.stringify(r))") || '[[],{}]');
      const asleep = tabs.filter(t => t.discarded).map(t => t.url.split('=').pop()).join();
      check(asleep === 'idle', `schede scaricate secondo il browser: ${asleep}`);
      if (process.argv.includes('--trace')) console.log(tabs.map(t => `     ${t.id} = ${t.url.split('=').pop()}`).concat(Object.keys(log).sort().map(k => `     ${k.replace(/ [^ ]+$/, '')}: ${log[k]}`)).join('\n'));
      const now = (await send('Target.getTargets')).targetInfos.find(x => x.url.includes('/idle'));
      check(now, 'la scheda scaricata resta nella barra');
      if (now) { await send('Target.activateTarget', { targetId: now.targetId }); check(await until(() => live.get('idle') === 1, 10000), 'si ricarica quando la si riapre'); }
    }
  } else { console.error('--mode bfcache|https|ext|cmdline|discard|sleeper'); failed = 1; }
} finally {
  await Promise.race([send('Browser.close'), sleep(2000)]); await sleep(1500);
  try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch (e) { console.error('profilo temporaneo non cancellato:', dir, e.code); }
}
process.exit(failed ? 1 : 0);
