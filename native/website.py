"""Build a public Larpit Demo snapshot without accounts, cookies or API calls."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
from pathlib import Path, PurePosixPath
import re
import time
from urllib.parse import quote, urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request

SITE = 'https://larpit-hub-v31.fejiofasj.workers.dev'
NATIVE = Path(__file__).resolve().parent
WEB = Path('html')
FILES = (NATIVE / 'site-files.txt').read_text(encoding='utf-8-sig').splitlines()
EXT = {'.css', '.js', '.html', '.png', '.jpeg', '.jpg', '.svg', '.mp4', '.md', '.txt'}
MAX_BYTES = 32 * 1024 * 1024


class SameSite(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        dest = urlsplit(newurl)
        if dest.scheme != 'https' or dest.netloc != urlsplit(SITE).netloc:
            raise ValueError('Unexpected redirect outside the Hub')
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def get(name):
    path = PurePosixPath(name)
    if (path.is_absolute() or path.suffix.lower() not in EXT
            or '\\' in name or ':' in name or any(p.startswith('.') for p in path.parts)):
        raise ValueError('Unexpected asset path: ' + name)

    url = SITE + '/' + ('' if name == 'index.html' else quote(name))
    req = Request(url, headers={'User-Agent': 'LarpitDemoBuild/3.1', 'Cache-Control': 'no-cache'})
    for attempt in range(3):
        try:
            with build_opener(SameSite).open(req, timeout=35) as response:
                data = response.read(MAX_BYTES + 1)
                mime = response.headers.get_content_type()
                if response.status != 200 or not data or len(data) > MAX_BYTES:
                    raise ValueError('Invalid response size or status')
                if (mime == 'text/html') != (path.suffix.lower() == '.html'):
                    raise ValueError('Unexpected content type: ' + mime)
                return data
        except (OSError, ValueError) as exc:
            if attempt == 2:
                raise RuntimeError(f'Hub download failed for {name}: {exc}') from exc
            time.sleep(2 ** attempt)


def adapt(files):
    """Keep the demo labels and install the native bridge across layout changes."""
    text = files['index.html'].decode('utf-8')
    text = re.sub(r'<title\b[^>]*>.*?</title\s*>', '<title>Service NSW</title>',
                  text, count=1, flags=re.I | re.S)

    # Keep existing markings. Provide a visible fallback for a changed template.
    additions = []
    if not re.search(r'''aria-label\s*=\s*["']Larpit Hub demo["']|id=["']larpit-demo-badge["']''',
                     text, re.I):
        additions.append(
            '<span id="larpit-demo-badge" aria-label="" '
            'style="position:fixed;right:12px;bottom:calc(12px + env(safe-area-inset-bottom,0px));'
            'color:#ffdf28;background:#151515;padding:4px 8px;border-radius:5px;'
            'font:800 13px system-ui;pointer-events:none;z-index:2147483647">DEMO</span>'
        )
    if not re.search(r'''<script\b[^>]*\ssrc\s*=\s*["']?(?:\./|/)?quick-actions\.js(?=[?#"'\s>])''',
                     text, re.I):
        additions.append('<script src="quick-actions.js"></script>')
    if additions:
        end = re.search(r'</body\s*>|</html\s*>', text, re.I)
        pos = end.start() if end else len(text)
        text = text[:pos] + '\n'.join(additions) + '\n' + text[pos:]

    files['index.html'] = text.encode('utf-8')
    files['quick-actions.js'] = (NATIVE / 'quick-actions.js').read_bytes()
    if 'access-entry.html' in files:
        entry = files['access-entry.html'].decode('utf-8')
        entry = entry.replace('Larpit Hub V3.1 Beta', 'Larpit Beta V3.1')
        entry = re.sub(r'(?m)^([ \t]*)Larpit Hub(?=[ \t]*\r?$)', r'\1Larpit Beta', entry, count=1)
        files['access-entry.html'] = entry.encode('utf-8')


def fetch():
    # Fetch the homepage once. Use the local copy of the native bridge.
    names = dict.fromkeys(['index.html'] + [line.strip() for line in FILES if line.strip()])
    names.pop('quick-actions.js', None)
    with ThreadPoolExecutor(max_workers=6) as pool:
        files = dict(zip(names, pool.map(get, names)))
    adapt(files)
    root = WEB.resolve()
    for name, data in files.items():
        dest = (root / name).resolve()
        dest.relative_to(root)  # Reject symlinks that point outside the output folder.
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    print(f'Bundled {len(files) - 1} public files plus the native shortcut bridge.')
    print('Home page SHA-256:', hashlib.sha256(files['index.html']).hexdigest())


if __name__ == '__main__':
    fetch()
