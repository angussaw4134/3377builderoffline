"""Keep Build 7's launch URL and reject incomplete release archives."""
import json
import plistlib
from pathlib import Path
import sys
import zipfile

SCHEME = 'larpit-hub-demo'
PREFIX = 'Payload/App.app/'
DEEP_LINK = dict(CFBundleURLName='com.larpit.hub.demo.open', CFBundleTypeRole='Viewer',
                 CFBundleURLSchemes=[SCHEME])

def configure(build):
    path = Path('ios/App/App/Info.plist')
    info = plistlib.loads(path.read_bytes())
    info['CFBundleVersion'] = str(int(build))
    info['CFBundleURLTypes'] = [DEEP_LINK]
    path.write_bytes(plistlib.dumps(info))

def verify(path, build):
    with zipfile.ZipFile(path) as ipa:
        if ipa.testzip() or len(set(ipa.namelist())) != len(ipa.namelist()):
            raise ValueError('Invalid IPA archive')
        info = plistlib.loads(ipa.read(PREFIX + 'Info.plist'))
        if info['CFBundleIdentifier'] != 'com.larpit.hub.demo' or info['CFBundleVersion'] != str(build):
            raise ValueError('Unexpected app ID or build number')
        if DEEP_LINK not in info['CFBundleURLTypes'] or len(info['UIApplicationShortcutItems']) != 2:
            raise ValueError('Missing launch configuration')
        config = json.loads(ipa.read(PREFIX+'capacitor.config.json'))
        if config.get('server',{}).get('url'):
            raise ValueError('The launch page must be bundled inside the IPA')
        app = ipa.read(PREFIX + info['CFBundleExecutable'])
        if any(marker not in app for marker in [b'HubQuickActions', b'DeviceUnlock', b'application:openURL:options:']):
            raise ValueError('Missing native handlers')
        files = Path(__file__).with_name('site-files.txt').read_text(encoding='utf-8').splitlines()
        for name in files + ['quick-actions.js']:
            data = ipa.read(PREFIX + 'public/' + name)
            if not data or data != (Path('html') / name).read_bytes():
                raise ValueError('Missing or changed website asset: ' + name)
        page = ipa.read(PREFIX + 'public/index.html')
        labels = max(page.count(b'>DEMO<small>'), page.count(b'<div class="lic-demo-label">Demo</div>'))
        if b'Demo build shell' in page or b'quick-actions.js' not in page or labels < 4:
            raise ValueError('Incomplete demo page')
        print(f'Verified build {build}: {len(files)} web assets, bridge, launch URL and shortcuts.')

if __name__ == '__main__':
    if sys.argv[1] == 'configure':
        configure(sys.argv[2])
    elif sys.argv[1] == 'verify':
        verify(sys.argv[2], sys.argv[3])
    else:
        raise SystemExit('Expected configure or verify')
