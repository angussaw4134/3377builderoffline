"""Set up the unsigned, visibly branded Larpit demo target after cap add ios."""
from pathlib import Path
import plistlib, re

app = Path('ios/App/App')
delegate = app / 'AppDelegate.swift'
swift = delegate.read_text()
unlock = Path('native/DeviceUnlock.swift').read_text()
register = 'bridge?.registerPluginInstance(DeviceUnlock())'
assert unlock.count(register) == 1
unlock = unlock.replace(register, register + '\n        bridge?.registerPluginInstance(HubQuickActions())')
swift, count = re.subn(r'(func application\([^{}]*?didFinishLaunchingWithOptions launchOptions:[^{}]*?\{)', r'''\1
        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem,
           HubQuickActions.receive(item) {
            return false // Already captured. UIKit should not deliver it twice.
        }''', swift, count=1)
assert count == 1
swift, count = re.subn(r'(class AppDelegate\s*:[^{}]+\{)', r'''\1
    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(HubQuickActions.receive(shortcutItem))
    }
''', swift, count=1)
assert count == 1
delegate.write_text(swift + '\n' + unlock + '\n' + Path('native/QuickActions.swift').read_text() + '\n')
storyboard = app / 'Base.lproj/Main.storyboard'
old = 'customClass="CAPBridgeViewController" customModule="Capacitor"'
text = storyboard.read_text()
assert text.count(old) == 1
storyboard.write_text(text.replace(old, 'customClass="OfflineViewController" customModule="App" customModuleProvider="target"'))
path = app / 'Info.plist'
info = plistlib.loads(path.read_bytes())
assert 'UIApplicationSceneManifest' not in info
info.update(CFBundleDisplayName='Larpit Demo',CFBundleName='Service NSW',
    CFBundleShortVersionString='3.1.0',CFBundleVersion='6',
    NSCameraUsageDescription='Use the camera for the optional scanner preview in Larpit Demo.',
    NSMotionUsageDescription='Use device tilt for motion effects on the demo cards.',
    NSPhotoLibraryUsageDescription='Select a photo for your local demo profile.',
    NSFaceIDUsageDescription='Unlock your Larpit Demo session on this device using Face ID.',
    UIApplicationShortcutItems=[
        dict(UIApplicationShortcutItemType='com.larpit.hub.demo.registration',
             UIApplicationShortcutItemTitle='Check registration',
             UIApplicationShortcutItemSubtitle='Scan or enter a plate',
             UIApplicationShortcutItemIconSymbolName='magnifyingglass'),
        dict(UIApplicationShortcutItemType='com.larpit.hub.demo.checkin',
             UIApplicationShortcutItemTitle='QR Code Check-in',
             UIApplicationShortcutItemSubtitle='Check in to a venue',
             UIApplicationShortcutItemIconSymbolName='camera')
    ])
path.write_bytes(plistlib.dumps(info))

# Capacitor creates the iOS asset catalogue during "cap add ios".
# Use the file named by its manifest so Xcode compiles our PNG for every size.
def install_app_icon():
    import json, shutil, struct, subprocess

    source = Path('native/AppIcon.png')
    if not source.is_file():
        print('No native/AppIcon.png supplied. Using the template icon.')
        return
    with source.open('rb') as png:
        header = png.read(24)
    if len(header) != 24 or not header.startswith(b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR'):
        print('::warning file=native/AppIcon.png::Expected a real PNG. Using the template icon. Export a square PNG instead of renaming a JPEG.')
        return
    width, height = struct.unpack('>II', header[16:])
    if width != height or not 0 < width <= 8192:
        raise SystemExit('native/AppIcon.png must be square. Recommended size: 1024 x 1024 pixels.')

    catalog = app / 'Assets.xcassets/AppIcon.appiconset'
    manifest = json.loads((catalog / 'Contents.json').read_text())
    slot, = [entry for entry in manifest['images']
             if entry.get('platform') == 'ios' and entry.get('size') == '1024x1024']
    target = catalog / slot['filename']
    if width == 1024:
        shutil.copyfile(source, target)
    else:
        subprocess.run(['/usr/bin/sips', '--resampleHeightWidth', '1024', '1024',
                        str(source), '--out', str(target)], check=True)
    with target.open('rb') as png:
        if png.read(24)[16:] != struct.pack('>II', 1024, 1024):
            raise SystemExit('The app icon did not render at 1024 x 1024.')
    print(f'Installed {source} ({width} x {height}) in {target}')

install_app_icon()
