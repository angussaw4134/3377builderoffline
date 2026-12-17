"""Build-time snapshot of the public Hub. No accounts, cookies or API calls."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote
from urllib.request import Request, urlopen
import re

SITE = 'https://larpit-hub-v31.fejiofasj.workers.dev'
NATIVE = Path(__file__).resolve().parent
WEB = Path('html')


def site_files():
    return (NATIVE / 'site-files.txt').read_text(encoding='utf-8').splitlines()


def get(name):
    url = SITE + '/' + ('' if name == 'index.html' else quote(name))
    req = Request(url, headers={'User-Agent': 'LarpitDemoBuild/3.1', 'Cache-Control': 'no-cache'})
    with urlopen(req, timeout=35) as response:
        return response.read()


def adapt(files):
    # UI lifecycle is native in the IPA. Keep browser gesture handlers out.
    files['app-privacy.js'] = (NATIVE / 'app-privacy.js').read_bytes()
    diagnostics = files['app-privacy.css'].partition(b'#privacy-log-dialog {')
    files['app-privacy.css'] = (NATIVE / 'app-privacy.css').read_bytes() + diagnostics[1] + diagnostics[2]
    text = files['index.html'].decode('utf-8')
    text = re.sub(r'<title>[^<]*</title>', '<title>Larpit Demo</title>', text, count=1, flags=re.I)
    if 'src="quick-actions.js"' not in text:
        text = text.replace('</body>', '<script src="quick-actions.js"></script>\n</body>', 1)
    files['index.html'] = text.encode()
    files['quick-actions.js'] = (NATIVE / 'quick-actions.js').read_bytes()
    entry = files['access-entry.html'].decode().replace('Larpit Hub V3.1 Beta', 'Larpit Beta V3.1')
    entry = entry.replace('Larpit Demo', 'Larpit Beta')
    entry = re.sub(r'(?m)^([ \t]*)Larpit Hub(?=[ \t]*\r?$)', r'\1Larpit Beta', entry, count=1)
    files['access-entry.html'] = entry.encode()


def fetch():
    names = site_files()
    with ThreadPoolExecutor(max_workers=6) as pool:
        files = dict(zip(names, pool.map(get, names)))
    adapt(files)
    for name, data in files.items():
        dest = WEB / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    print(f'Bundled {len(names)} public files plus the native shortcut bridge.')


if __name__ == '__main__':
    fetch()
