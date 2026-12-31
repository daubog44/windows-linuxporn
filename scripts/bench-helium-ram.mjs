// CachyWin - misura della RAM di Helium con un profilo temporaneo (docs/BROWSER.md).
// Uso: node scripts/bench-helium-ram.mjs [--reps 3] [--only base,limit4] [--warm cartella] [--out risultati.json]
// - Mai il profilo dell'utente: --user-data-dir e' una cartella nuova in %TEMP%, cancellata alla fine.
// - --empty-only --idle 45: solo pagina vuota, a caldo e dopo 45 s. --nav: scenario per la cache avanti/indietro.
// - --stress: prove di tenuta (crash del processo GPU, pagina con molti oggetti JS), senza misure di RAM.
// - Offline: le pagine vengono da un server locale su 127.0.0.1, con sei siti distinti (*.test) e un iframe di un altro sito
//   per pagina, quindi l'isolamento dei siti lavora come sul web vero.
// - Si contano solo i processi discendenti da quello avviato qui: le altre finestre di Helium restano fuori e aperte.
// - "private" = PrivatePageCount (memoria privata, comprende quella compressa o su pagefile): e' il numero da confrontare.
// - Prima di misurare si forza il GC di V8 in ogni scheda: senza, la stessa configurazione oscilla di 500 MB a seconda che il GC
//   sia gia' passato o no, e i flag non si possono confrontare.
// - "scaricate" = dopo lo scaricamento di tutte le schede in secondo piano (quello che fa Memory Saver), chiesto a chrome://discards.
//   "wsPrivate" = working set privato (quello di Gestione attivita'): scende se Windows e' a corto di RAM.
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, execFileSync } from 'node:child_process';

const arg = (n, d) => { const i = process.argv.indexOf(n); return i > 0 ? process.argv[i + 1] : d; };
const reps = Number(arg('--reps', 3));
const only = arg('--only', '').split(',').filter(Boolean);
const out = arg('--out', '');
const ext = path.resolve(arg('--ext', path.join(import.meta.dirname, '../iso/assets/windows/appconfig/helium-tab-sleeper')));
const settle = Number(arg('--settle', 3500));
const exe = arg('--exe', path.join(process.env.LOCALAPPDATA, 'imput', 'Helium', 'Application', 'chrome.exe'));

const VARIANTS = {
  base: [],
  // v48: cio' che aggiunge cachywin-helium.exe (docs/BROWSER.md). sleeper: solo il costo dell'estensione, lo scarico ha test-helium.mjs
  sleeper: [`--load-extension=${ext}`],
  cachywin: ['--enable-features=BackForwardCacheSize:cache_size/1', '--renderer-process-limit=4', `--load-extension=${ext}`],
  limit4: ['--renderer-process-limit=4'],
  perSite: ['--process-per-site'],
  noCast: ['--media-router=0'],
  jsSize: ['--js-flags=--optimize-for-size'],
  noIsolation: ['--disable-site-isolation-trials'],
  noGpu: ['--disable-gpu'],
  noSpare: ['--disable-features=SpareRendererForSitePerProcess'],
  // secondo giro di prove
  inGpu: ['--in-process-gpu'],
  limit2: ['--renderer-process-limit=2'],
  limit1: ['--renderer-process-limit=1'],
  lowEnd: ['--enable-low-end-device-mode'],
  noBf: ['--disable-features=BackForwardCache'],                      // conta solo con --nav
  bf1: ['--enable-features=BackForwardCacheSize:cache_size/1'],         // idem: una sola pagina precedente per scheda
  heap128: ['--js-flags=--max-old-space-size=128'],
  heap256: ['--js-flags=--max-old-space-size=256'],
  netIn: ['--enable-features=NetworkServiceInProcess2'],
  purge: ['--enable-features=MemoryPurgeOnFreeze,MemoryPurgeOnFreezeLimit'],   // serve --settle 20000: le schede devono congelarsi
  noGpuComp: ['--disable-gpu-compositing'],
  inGpuL2: ['--in-process-gpu', '--renderer-process-limit=2'],
  inGpuL2NoBf: ['--in-process-gpu', '--renderer-process-limit=2', '--disable-features=BackForwardCache'],
};
const names = (only.length ? only : Object.keys(VARIANTS));
for (const n of names) if (!VARIANTS[n]) { console.error(`variante sconosciuta: ${n} (${Object.keys(VARIANTS).join(', ')})`); process.exit(1); }
const nav = process.argv.includes('--nav');          // ogni scheda visita altri due siti: riempie la cache avanti/indietro
const idle = Number(arg('--idle', 0));               // secondi: misura anche la sola pagina vuota dopo questa attesa
const emptyOnly = process.argv.includes('--empty-only');
const light = process.argv.includes('--light');      // stesse otto schede e stessi processi, ma pagine piccole: per PC con poca RAM libera
const sleep = ms => new Promise(r => setTimeout(r, ms));

// Pagina tipo: 1500 righe di DOM, ~8 MB di oggetti JS, un canvas, un iframe di un altro sito.
const page = (n) => `<!doctype html><meta charset=utf-8><title>sito ${n}</title><style>div.r{padding:4px;border-bottom:1px solid #ccc}</style>
<h1>sito ${n}</h1><canvas id=c width=600 height=300></canvas><iframe src="http://ads.test:PORT/frame" width=300 height=100></iframe><div id=l></div>
<script>const l=document.getElementById('l');let h='';for(let i=0;i<${light ? 300 : 1500};i++)h+='<div class=r><b>riga '+i+'</b> <a href="#'+i+'">testo di prova '+i*${n}+'</a></div>';l.innerHTML=h;
window.d=Array.from({length:${light ? 6000 : 60000}},(_,i)=>({i,s:'v'+i,a:[i,i+1]}));const x=c.getContext('2d');for(let i=0;i<300;i++){x.fillStyle='hsl('+i+',60%,50%)';x.fillRect(i*2,i%200,20,20)}
const t=performance.now();let s=0;for(let k=0;k<40;k++)for(const o of window.d)s=(s+o.i*k+o.a[1])%1000003;window.cpu=performance.now()-t;addEventListener('pageshow',e=>{window.fromCache=e.persisted});</script>`;
const server = http.createServer((q, r) => {
  r.setHeader('content-type', 'text/html');
  const n = Number((q.headers.host.match(/^s(\d+)/) || [])[1] || 0);
  r.end(q.url === '/frame' ? '<body>annuncio<script>window.d=Array.from({length:' + (light ? 2000 : 20000) + '},(_,i)=>({i}))</script>' : page(n + 1).replaceAll('PORT', server.address().port));
});

// Processi discendenti da root, con memoria. Una sola interrogazione CIM.
function measure(root) {
  const ps = `$p=Get-CimInstance Win32_Process -Property ProcessId,ParentProcessId,PrivatePageCount,WorkingSetSize,CommandLine -Filter "Name='chrome.exe'";
$w=@{};Get-CimInstance Win32_PerfRawData_PerfProc_Process -Property IDProcess,WorkingSetPrivate -Filter "Name LIKE 'chrome%'"|%{$w[[int]$_.IDProcess]=$_.WorkingSetPrivate};
ConvertTo-Json -Compress @($p|%{[pscustomobject]@{id=$_.ProcessId;pp=$_.ParentProcessId;priv=$_.PrivatePageCount;ws=$_.WorkingSetSize;wsp=$w[[int]$_.ProcessId];type=([regex]::Match($_.CommandLine,'--type=([\\w-]+)').Groups[1].Value)}})`;
  const all = JSON.parse(execFileSync('powershell.exe', ['-NoProfile', '-Command', ps], { encoding: 'utf8' }));
  const ids = new Set([root]);
  for (let grown = true; grown;) { grown = false; for (const p of all) if (ids.has(p.pp) && !ids.has(p.id)) { ids.add(p.id); grown = true; } }
  const mine = all.filter(p => ids.has(p.id));
  const mb = k => Math.round(mine.reduce((a, p) => a + Number(p[k] || 0), 0) / 1048576);
  const types = {};
  for (const p of mine) { const t = p.type || 'browser'; (types[t] ??= { n: 0, priv: 0 }).n++; types[t].priv += Math.round(Number(p.priv) / 1048576); types[t].max = Math.max(types[t].max || 0, Math.round(Number(p.priv) / 1048576)); }
  return { procs: mine.length, private: mb('priv'), wsPrivate: mb('wsp'), types };
}

async function cdp(url) {
  const ws = new WebSocket(url); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let id = 0; const wait = new Map();
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.method === 'Page.backForwardCacheNotUsed') console.log('             cache avanti/indietro non usata:', d.params.notRestoredExplanations.map(e => e.reason).join(', '));
    if (d.method === 'Target.targetCrashed') console.log('             scheda andata in crash:', d.params.status); if (wait.has(d.id)) { wait.get(d.id)(d.result ?? d); wait.delete(d.id); } };
  return { send: (method, params = {}, sessionId) => new Promise(r => { wait.set(++id, r); ws.send(JSON.stringify({ id, method, params, sessionId })); }) };
}

// Scarica le schede di prova dalla pagina chrome://discards (lo stesso meccanismo di Memory Saver).
const DISCARD = `(()=>{const f=(r,o=[])=>{for(const e of r.querySelectorAll('*')){if(e.shadowRoot)f(e.shadowRoot,o);if(e.dataset?.id&&/urgent discard/i.test(e.textContent))o.push(e)}return o};const l=f(document);l.forEach(e=>e.click());return l.length})()`;

async function run(name, port) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cw-helium-'));
  fs.cpSync(warm, dir, { recursive: true });
  const child = spawn(exe, [`--user-data-dir=${dir}`, '--remote-debugging-port=0', '--no-first-run', '--no-default-browser-check', '--window-size=1200,800',
    '--host-resolver-rules=MAP *.test 127.0.0.1', ...VARIANTS[name], 'about:blank'], { stdio: 'ignore' });
  const exited = new Promise(r => child.on('exit', r));
  try {
    const f = path.join(dir, 'DevToolsActivePort');
    for (let i = 0; i < 100 && !(fs.existsSync(f) && fs.readFileSync(f, 'utf8').includes('\n')); i++) await sleep(150);
    const [p, u] = fs.readFileSync(f, 'utf8').trim().split('\n');
    const b = await cdp(`ws://127.0.0.1:${p}${u}`);
    await sleep(3000);
    const empty = measure(child.pid);
    const info = await Promise.race([b.send('SystemInfo.getInfo'), sleep(5000)]);
    const st = info?.gpu?.featureStatus ?? {};
    const gpu = [st.gpu_compositing, st.rasterization, st.video_decode, st.webgl].join('/');
    let idled = null;
    if (idle) { await sleep(idle * 1000); idled = measure(child.pid); }
    if (emptyOnly) {
      await Promise.race([b.send('Browser.close'), sleep(1500)]); await Promise.race([exited, sleep(4000)]);
      return { name, gpu, empty, idled, pagesOk: 8 };
    }
    // sei siti, i primi due aperti in due schede: otto schede
    const targets = [];
    for (const n of [0, 1, 2, 3, 4, 5, 0, 1]) targets.push((await b.send('Target.createTarget', { url: `http://s${n}.test:${port}/`, background: true })).targetId);
    await sleep(settle);
    let fromCache = 0;
    const left = Math.round(os.freemem() / 1048576);
    if (left < 250) throw new Error(`interrotto: solo ${left} MB liberi`);   // meglio perdere un giro che bloccare il PC
    if (nav) for (let k = 1; k <= 2; k++) {
      await Promise.all(targets.map(async (t, i) => {
        const { sessionId } = await b.send('Target.attachToTarget', { targetId: t, flatten: true });
        await b.send('Page.navigate', { url: `http://s${(i + k) % 6}.test:${port}/?${k}` }, sessionId);
        await b.send('Target.detachFromTarget', { sessionId });
      }));
      await sleep(settle);
    }
    let ok = 0; const cpu = [];
    await Promise.all(targets.map(async (t) => {
      const { sessionId } = await b.send('Target.attachToTarget', { targetId: t, flatten: true });
      const v = await Promise.race([b.send('Runtime.evaluate', { expression: 'window.cpu' }, sessionId), sleep(3000)]);
      if (v?.result?.type === 'number') { ok++; cpu.push(v.result.value); }
      await Promise.race([b.send('HeapProfiler.collectGarbage', {}, sessionId), sleep(3000)]);
      await b.send('Target.detachFromTarget', { sessionId });
    }));
    await sleep(1500);
    const loaded = measure(child.pid);
    let discarded = null;
    if (!nav) {
      const { targetId } = await b.send('Target.createTarget', { url: 'chrome://discards/' });
      await sleep(1500);
      const { sessionId } = await b.send('Target.attachToTarget', { targetId, flatten: true });
      const v = await b.send('Runtime.evaluate', { returnByValue: true, expression: DISCARD }, sessionId);
      await sleep(2500);
      discarded = { ...measure(child.pid), clicked: v?.result?.value };
    }
    if (nav) {   // controprova: tornando indietro la pagina arriva davvero dalla cache?
      const { sessionId } = await b.send('Target.attachToTarget', { targetId: targets[0], flatten: true });
      await b.send('Page.enable', {}, sessionId);
      await b.send('Runtime.evaluate', { expression: 'history.back()' }, sessionId);
      await sleep(1500);
      const v = await Promise.race([b.send('Runtime.evaluate', { expression: 'window.fromCache===true' }, sessionId), sleep(3000)]);
      fromCache = v?.result?.value ? 1 : 0;
    }
    await Promise.race([b.send('Browser.close'), sleep(1500)]);
    await Promise.race([exited, sleep(4000)]);
    return { name, gpu, empty, idled, fromCache, loaded, discarded, pagesOk: ok, cpuMs: Math.round(cpu.sort((a, c) => a - c)[cpu.length >> 1] ?? -1) };
  } finally {
    if (child.exitCode === null) { try { execFileSync('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' }); } catch { /* gia' chiuso */ } }
    await sleep(500);
    try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 }); } catch (e) { console.error('profilo temporaneo non cancellato:', dir, e.code); }
  }
}

// Profilo assestato: al primo avvio uBlock Origin (integrato in Helium) compila le liste e per ~30 s sale a ~465 MB, poi scende a ~82.
// Si crea una volta, si lascia assestare e se ne usa una copia per ogni giro.
let warm = arg('--warm', '');
const ownWarm = !warm;
if (!warm || !fs.existsSync(path.join(warm, 'Local State'))) {
  warm ||= fs.mkdtempSync(path.join(os.tmpdir(), 'cw-helium-warm-'));
  fs.mkdirSync(warm, { recursive: true });
  fs.writeFileSync(path.join(warm, 'Local State'), '{"internal_only_uis_enabled":true}');   // serve a chrome://discards
  console.log('preparo il profilo di prova (3 minuti, serve la rete per le liste di uBlock)');
  const c = spawn(exe, [`--user-data-dir=${warm}`, '--remote-debugging-port=0', '--no-first-run', '--no-default-browser-check', 'about:blank'], { stdio: 'ignore' });
  const gone = new Promise(r => c.on('exit', r));
  await sleep(180000);   // con 60 s uBlock non ha ancora salvato le liste compilate: +100 MB in ogni giro
  const [p, u] = fs.readFileSync(path.join(warm, 'DevToolsActivePort'), 'utf8').trim().split('\n');
  (await cdp(`ws://127.0.0.1:${p}${u}`)).send('Browser.close');
  await Promise.race([gone, sleep(6000)]);
}
fs.rmSync(path.join(warm, 'DevToolsActivePort'), { force: true });

await new Promise(r => server.listen(0, '127.0.0.1', r));
// Prove di tenuta: cosa succede quando qualcosa va storto. Nessuna misura di RAM.
async function stress(name, port) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cw-helium-'));
  fs.cpSync(warm, dir, { recursive: true });
  const child = spawn(exe, [`--user-data-dir=${dir}`, '--remote-debugging-port=0', '--no-first-run', '--no-default-browser-check',
    '--host-resolver-rules=MAP *.test 127.0.0.1', ...VARIANTS[name], 'about:blank'], { stdio: 'ignore' });
  let dead = false; const exited = new Promise(r => child.on('exit', c => { dead = true; r(c); }));
  try {
    const f = path.join(dir, 'DevToolsActivePort');
    for (let i = 0; i < 100 && !(fs.existsSync(f) && fs.readFileSync(f, 'utf8').includes('\n')); i++) await sleep(150);
    const [p, u] = fs.readFileSync(f, 'utf8').trim().split('\n');
    const b = await cdp(`ws://127.0.0.1:${p}${u}`);
    await b.send('Target.setDiscoverTargets', { discover: true });
    const tab = async (url) => { const { targetId } = await b.send('Target.createTarget', { url }); return (await b.send('Target.attachToTarget', { targetId, flatten: true })).sessionId; };
    const js = async (expression, s, ms) => (await Promise.race([b.send('Runtime.evaluate', { expression, returnByValue: true }, s), sleep(ms)]))?.result?.value ?? 'NESSUNA RISPOSTA';
    const s1 = await tab(`http://s0.test:${port}/`), s2 = await tab(`http://s1.test:${port}/`);
    await sleep(2500);
    // 300 MB di array di double, un MB per volta: stanno nell'heap di V8 e superano i limiti di heap128 e heap256
    const heavy = await js("(()=>{window.big=[];for(let i=0;i<300;i++)big.push(new Array(131072).fill(1.1));return big.length+' MB allocati'})()", s1, 15000);
    const alive = await js('1+1', s1, 3000) === 2 ? 'viva' : 'MORTA';
    const other = await js('document.title', s2, 4000);
    b.send('Browser.crashGpuProcess');
    await sleep(4000);
    const after = dead ? 'BROWSER CHIUSO' : `browser vivo, seconda scheda: ${await js('document.title', s2, 4000)}`;
    console.log(`${name.padEnd(12)} pagina pesante: ${heavy}, scheda ${alive} | altra scheda: ${other} | dopo il crash della GPU: ${after}`);
  } finally {
    if (!dead) { try { execFileSync('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' }); } catch { /* gia' chiuso */ } }
    await Promise.race([exited, sleep(3000)]); await sleep(500);
    try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 }); } catch (e) { console.error('profilo temporaneo non cancellato:', dir, e.code); }
  }
}
if (process.argv.includes('--stress')) {
  for (const n of names) {
    if (os.freemem() / 1048576 < 900) { console.log(`${n.padEnd(12)} saltata: servono 900 MB liberi`); continue; }
    await stress(n, server.address().port);
  }
  if (ownWarm) fs.rmSync(warm, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 });
  process.exit();
}

const minFree = emptyOnly || (light && !nav) ? 750 : 1300;   // pagina vuota ~350 MB, otto schede leggere ~500, normali ~700
const rows = [];
for (let i = 0; i < reps; i++) for (const n of names) {       // giri alternati: la deriva del PC pesa su tutte le varianti
  // servono ~700 MB per giro: sotto 1300 MB liberi Windows pagina, le pagine non rispondono e i numeri non valgono
  let freeMB = Math.round(os.freemem() / 1048576);
  for (let k = 0; k < 60 && freeMB < minFree; k++) { await sleep(5000); freeMB = Math.round(os.freemem() / 1048576); }
  if (freeMB < minFree) { console.error(`RAM libera ${freeMB} MB: mi fermo per non mettere in crisi il PC`); process.exitCode = 2; break; }
  let r;
  try { r = { rep: i + 1, freeMB, light, ...await run(n, server.address().port) }; } catch (e) { console.log(`${n.padEnd(12)} #${i + 1} scartato: ${e.message}`); continue; }
  rows.push(r);
  if (out) fs.writeFileSync(out, JSON.stringify(rows, null, 1));   // dopo ogni giro: un'interruzione non perde nulla
  const comp = m => Object.entries(m.types).map(([k, t]) => `${k} ${t.n}x=${t.priv}`).join(', ');
  if (emptyOnly) { console.log(`${n.padEnd(12)} #${i + 1} libera=${freeMB} | vuoto ${r.empty.private} MB${r.idled ? ` -> dopo ${idle} s ${r.idled.private} MB, ${r.idled.procs}p (${comp(r.idled)})` : ''} | gpu ${r.gpu}`); continue; }
  console.log(`${n.padEnd(12)} #${i + 1} libera=${freeMB} | vuoto ${r.empty.procs}p ${r.empty.private} MB (ws ${r.empty.wsPrivate}) | 8 schede ${r.loaded.procs}p ${r.loaded.private} MB (ws ${r.loaded.wsPrivate}) ${r.discarded ? `| scaricate ${r.discarded.procs}p ${r.discarded.private} MB (${r.discarded.clicked} clic) ` : ''}| ok ${r.pagesOk}/8 cpu ${r.cpuMs} ms | gpu ${r.gpu}${nav ? ` | dalla cache ${r.fromCache}` : ''}\n             ${comp(r.loaded)}`);
}
server.close();
if (ownWarm) fs.rmSync(warm, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 });
const med = a => a.sort((x, y) => x - y)[a.length >> 1];
const rng = a => { const v = [...a].sort((x, y) => x - y); return `${v[v.length >> 1]} (${v[0]}-${v.at(-1)})`; };
console.log('\nmediane (MB privati)');
for (const n of names) {
  const v = rows.filter(r => r.name === n && r.pagesOk === 8);   // un giro con pagine mute non conta
  if (!v.length) { console.log(`${n.padEnd(12)} nessun giro valido`); continue; }
  const line = [`vuoto ${rng(v.map(r => r.empty.private))}`];
  if (idle) line.push(`dopo ${idle} s ${rng(v.map(r => r.idled.private))}`);
  if (!emptyOnly) {
    line.push(`8 schede ${rng(v.map(r => r.loaded.private))}`);
    if (!nav) line.push(`scaricate ${rng(v.map(r => r.discarded.private))}`);
    line.push(`processi ${med(v.map(r => r.loaded.procs))}`, `cpu ${med(v.map(r => r.cpuMs))} ms`);
  }
  console.log(`${n.padEnd(12)} ${line.join(' | ')} | giri ${v.length}`);
}
process.exit();
