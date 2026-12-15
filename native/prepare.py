"""Set up the unsigned Larpit Demo target after cap add ios."""

import json
import plistlib
import re
import subprocess
from pathlib import Path

app = Path('ios/App/App')
delegate = app / 'AppDelegate.swift'
swift = delegate.read_text(encoding='utf-8')
unlock = Path('native/DeviceUnlock.swift').read_text(encoding='utf-8')
actions = Path('native/QuickActions.swift').read_text(encoding='utf-8')
register = 'bridge?.registerPluginInstance(DeviceUnlock())'
quick_register = 'bridge?.registerPluginInstance(HubQuickActions())'
if quick_register not in unlock:
    unlock = unlock.replace(register, register + '\n        ' + quick_register, 1)

# Replace our generated Swift on each run, including output from the old script.
native_code = '\n' + unlock + '\n' + actions + '\n'
begin = '// BEGIN Larpit generated plugins'
end = '// END Larpit generated plugins'
swift = re.sub(r'\n' + begin + r'\n.*?\n' + end + r'\n', '', swift, flags=re.DOTALL)
swift = swift.replace(native_code, '')

launch_action = '''
        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem,
           HubQuickActions.receive(item) {
            return false // Already captured. UIKit should not deliver it twice.
        }'''
shortcut_method = '''
    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(HubQuickActions.receive(shortcutItem))
    }
'''
swift = swift.replace(launch_action, '').replace(shortcut_method, '')
swift = re.sub(
    r'func application\([^{}]*?didFinishLaunchingWithOptions launchOptions:[^{}]*?\{',
    lambda match: match.group() + launch_action, swift, count=1,
)
swift = re.sub(
    r'class AppDelegate\s*:[^{}]+\{',
    lambda match: match.group() + shortcut_method, swift, count=1,
)
delegate.write_text(swift + '\n' + begin + native_code + end + '\n', encoding='utf-8')

storyboard = app / 'Base.lproj/Main.storyboard'
old = 'customClass="CAPBridgeViewController" customModule="Capacitor"'
new = 'customClass="OfflineViewController" customModule="App" customModuleProvider="target"'
text = storyboard.read_text(encoding='utf-8')
storyboard.write_text(text.replace(old, new), encoding='utf-8')

path = app / 'Info.plist'
info = plistlib.loads(path.read_bytes())
info.update(
    CFBundleDisplayName='Service NSW',
    CFBundleName='Service NSW',
    CFBundleShortVersionString='3.1.0',
    CFBundleVersion='6',
    NSCameraUsageDescription='Use the camera for the optional scanner preview in Larpit Hub.',
    NSMotionUsageDescription='Use device tilt for motion effects on the demo cards.',
    NSPhotoLibraryUsageDescription='Select a photo for your local demo profile.',
    NSFaceIDUsageDescription='Unlock your Service NSW session on this device using Face ID.',
    UIApplicationShortcutItems=[
        dict(UIApplicationShortcutItemType='com.larpit.hub.demo.registration',
             UIApplicationShortcutItemTitle='Check registration',
             UIApplicationShortcutItemSubtitle='Scan or enter a plate',
             UIApplicationShortcutItemIconSymbolName='magnifyingglass'),
        dict(UIApplicationShortcutItemType='com.larpit.hub.demo.checkin',
             UIApplicationShortcutItemTitle='QR Code Check-in',
             UIApplicationShortcutItemSubtitle='Check in to a venue',
             UIApplicationShortcutItemIconSymbolName='camera'),
    ],
)
path.write_bytes(plistlib.dumps(info))


def install_app_icon():
    """Use the optional native icon when the catalogue has an iOS slot."""
    source = Path('native/AppIcon.png')
    if not source.is_file():
        return
    catalog = app / 'Assets.xcassets/AppIcon.appiconset'
    manifest = json.loads((catalog / 'Contents.json').read_text(encoding='utf-8'))
    for slot in manifest.get('images', []):
        if slot.get('platform') == 'ios' and slot.get('size') == '1024x1024' and slot.get('filename'):
            target = catalog / slot['filename']
            subprocess.run(['xcrun', 'swift', 'native/BuildIcon.swift',
                            str(source), 'html/logo.png', str(target)])
            return


install_app_icon()
