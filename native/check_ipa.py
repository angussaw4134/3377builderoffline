"""Set the build number and launch URL in the iOS Info.plist."""
import plistlib
from pathlib import Path
import sys

SCHEME = 'larpit-hub-demo'
DEEP_LINK = dict(CFBundleURLName='com.larpit.hub.demo.open', CFBundleTypeRole='Viewer',
                 CFBundleURLSchemes=[SCHEME])


def configure(build):
    path = Path('ios/App/App/Info.plist')
    info = plistlib.loads(path.read_bytes())
    info['CFBundleVersion'] = str(int(build))
    info['CFBundleURLTypes'] = [DEEP_LINK]
    path.write_bytes(plistlib.dumps(info))


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == 'configure':
        configure(sys.argv[2])
    else:
        raise SystemExit('Expected: check_ipa.py configure <build>')
