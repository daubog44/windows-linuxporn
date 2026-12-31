#!/usr/bin/env python3
"""CachyWin - rinnova iso/assets/windows/appconfig/helium-channel.json dalle release GitHub (docs/HELIUM_BUILD.md).

  scripts/helium-channel.py [--check]     --check: esce con 10 se c'e' qualcosa di nuovo, senza scrivere

official: ultima release stabile di Helium. cachy: la nostra build, solo se ha la stessa versione; altrimenti null, e chi sta sul canale cachy
riceve l'ufficiale. Gli installer si scaricano e si ricalcola lo SHA-256: quello dichiarato da GitHub deve coincidere. Poi: update-publish.sh."""
import hashlib
import json
import re
import sys
import urllib.request
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / 'iso/assets/windows/appconfig/helium-channel.json'
UPSTREAM, FORK = 'imputnet/helium-windows', 'daubog44/helium-windows'


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'curl/8'}), timeout=60)


def api(path):
    with get(f'https://api.github.com/repos/{path}') as r:
        return json.load(r)


def asset(release, name):
    a = next((a for a in release['assets'] if a['name'] == name), None)
    if not a:
        sys.exit(f"ERRORE: {release['tag_name']} senza {name}")
    return a


def verified(a):
    h, n = hashlib.sha256(), 0
    with get(a['browser_download_url']) as r:
        while b := r.read(1 << 20):
            h.update(b)
            n += len(b)
    if n != a['size'] or a.get('digest') not in (None, 'sha256:' + h.hexdigest()):
        sys.exit(f"ERRORE: {a['name']}: dimensione o SHA-256 diversi da quelli della release")
    return {'url': a['browser_download_url'], 'size': n, 'sha256': h.hexdigest()}


def pick_cachy(releases, version):
    """La revisione piu' alta della nostra build per questa versione ufficiale"""
    found = [(int(m[1]), r) for r in releases if not r['draft'] and (m := re.fullmatch(re.escape(version) + r'-cachy\.(\d+)', r['tag_name']))]
    return max(found, key=lambda x: x[0], default=(0, None))


def main():
    old = json.loads(OUT.read_text(encoding='utf-8'))
    up = api(f'{UPSTREAM}/releases/latest')
    ver = up['tag_name']
    if not re.fullmatch(r'\d+(\.\d+){3}', ver):
        sys.exit(f'ERRORE: tag inatteso {ver}')
    rev, mine = pick_cachy(api(f'{FORK}/releases?per_page=100'), ver)
    now = (old['official']['version'], (old['cachy'] or {}).get('version'), (old['cachy'] or {}).get('rev', 0))
    new = (ver, ver if mine else None, rev)
    print(f'catalogo {now} -> {new}')
    if now == new:
        return
    if '--check' in sys.argv:
        sys.exit(10)
    hc = api(f'{UPSTREAM}/contents/helium-chromium?ref={ver}')['sha']
    with get(f'https://raw.githubusercontent.com/imputnet/helium/{hc}/chromium_version.txt') as r:
        chromium = r.read().decode().strip()
    doc = {'schemaVersion': 1, 'official': {'version': ver, 'chromium': chromium, **verified(asset(up, f'helium_{ver}_x64-mini-installer.exe'))}, 'cachy': None}
    if mine:
        with get(asset(mine, 'helium-cachy.json')['browser_download_url']) as r:
            info = json.load(r)
        got = verified(asset(mine, info['file']))
        if (info['version'], info['rev'], info['sha256']) != (ver, rev, got['sha256']):
            sys.exit('ERRORE: helium-cachy.json non descrive il file pubblicato')
        doc['cachy'] = {'version': ver, 'rev': rev, 'chromium': info['chromium'], **got}
    OUT.write_text(json.dumps(doc, indent=2) + '\n', encoding='utf-8', newline='\n')
    print('scritto', OUT)


if __name__ == '__main__':
    main()
