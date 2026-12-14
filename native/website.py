"""Build-time snapshot of the public Hub. No accounts, cookies or API calls."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path, PurePosixPath
from urllib.parse import quote, urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request
import hashlib
import re
import sys
import time

SITE = 'https://larpit-hub-v31.fejiofasj.workers.dev'
NATIVE = Path(__file__).resolve().parent
WEB = Path('html')
FILES = (NATIVE / 'site-files.txt').read_text(encoding='utf-8').splitlines()
EXT = {'.css','.js','.html','.png','.jpeg','.jpg','.svg','.mp4','.md','.txt'}

class SameSite(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        dest = urlsplit(newurl)
        if dest.scheme != 'https' or dest.netloc != urlsplit(SITE).netloc:
            raise ValueError('Unexpected redirect outside the Hub')
        return super().redirect_request(req, fp, code, msg, headers, newurl)

def get(name):
    path = PurePosixPath(name)
    if path.is_absolute() or path.suffix not in EXT or '\\' in name or any(p.startswith('.') for p in path.parts):
        raise ValueError('Unexpected asset path: ' + name)
    url = SITE + '/' + ('' if name == 'index.html' else quote(name))
    req = Request(url, headers={'User-Agent':'LarpitDemoBuild/3.1', 'Cache-Control':'no-cache'})
    for attempt in range(3):
        try:
            with build_opener(SameSite).open(req, timeout=35) as response:
                data = response.read(32 * 1024 * 1024 + 1)
                html = response.headers.get_content_type() == 'text/html'
                if response.status != 200 or not data or len(data) > 32 * 1024 * 1024:
                    raise ValueError('Invalid response size or status')
                if html != (path.suffix == '.html'):
                    raise ValueError('Unexpected content type: ' + response.headers.get_content_type())
                return data
        except (OSError, ValueError) as e:
            if attempt == 2:
                raise RuntimeError(f'Hub download failed for {name}: {e}') from e
            time.sleep(2**attempt)

def adapt(files):
    # Preserve the existing native shortcut bridge and Build 7 demo presentation.
    text = files['index.html'].decode('utf-8')
    labels = max(text.count('>DEMO<small>'), text.count('<div class="lic-demo-label">Demo</div>'))
    if labels < 4 or 'screen-home' not in text or 'screen-walletDetail' not in text:
        raise ValueError('The public response is not the expected Hub demo')
    text = re.sub(r'<title>[^<]*</title>', '<title>Larpit Demo</title>', text, count=1)
    topbar = '<header class="topbar">'
    qr = '<section id="screen-qrcheck" class="screen" style="background:#000">'
    if topbar not in text or qr not in text or text.count('</body>') != 1:
        raise ValueError('Review updated web screen structure before packaging')
    # Omit the old native home badge, even if it is already in the snapshot.
    head, opening, rest = text.partition(topbar)
    header, closing, tail = rest.partition('</header>')
    if not closing:
        raise ValueError('Missing closing tag for the home header')
    header = re.sub(
        r"""<span\b[^>]*\baria-label=["']Larpit Hub demo["'][^>]*>\s*DEMO\s*</span>""",
        '', header,
    )
    text = head + opening + header + closing + tail
    badge = '<span style="position:absolute;right:18px;bottom:22px;color:#ffdf28;font:800 14px system-ui;pointer-events:none;z-index:24"></span>'
    if badge not in text:
        text = text.replace(qr, qr + badge, 1)
    if 'src="quick-actions.js"' not in text:
        text = text.replace('</body>', '<script src="quick-actions.js"></script>\n</body>')
    files['index.html'] = text.encode()
    files['quick-actions.js'] = (NATIVE / 'quick-actions.js').read_bytes()
    entry = files['access-entry.html'].decode().replace('Larpit Hub V3.1 Beta','Larpit Beta V3.1')
    entry = entry.replace('Larpit Demo', 'Larpit Beta')
    entry = re.sub(r'(?m)^([ \t]*)Larpit Hub(?=[ \t]*\r?$)', r'\1Larpit Beta', entry, count=1)
    files['access-entry.html'] = entry.encode()
    for key, marker in [('access-entry.html',b'entry-key'),('offline-access.js',b'capacitor:'),
                        ('larpit-session.js',b'window.HubDevice'),('wallet-demo.js',b'backup-export'),
                        ('quick-actions.js',b'HubQuickActions')]:
        if marker not in files[key]:
            raise ValueError('Missing required feature in ' + key)

def fetch():
    if len(set(FILES)) != len(FILES):
        raise ValueError('Duplicate site paths')
    with ThreadPoolExecutor(max_workers=6) as pool:
        files = dict(zip(FILES, pool.map(get, FILES)))
    if get('index.html') != files['index.html']:
        raise RuntimeError('Homepage changed during download. Retry this build.')
    adapt(files)
    for name, data in files.items():
        dest = WEB / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    print(f'Bundled {len(FILES)} public files plus the native shortcut bridge.')
    print('Home page SHA-256:',hashlib.sha256(files['index.html']).hexdigest())

if __name__ == '__main__':
    fetch()
