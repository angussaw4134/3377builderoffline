import Capacitor
import LocalAuthentication
import Security
import CryptoKit

class OfflineViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(DeviceUnlock())
    }
}

@objc(DeviceUnlock)
final class DeviceUnlock: CAPPlugin, CAPBridgedPlugin {
    let identifier = "DeviceUnlock"
    let jsName = "DeviceUnlock"
    let pluginMethods: [CAPPluginMethod] = [CAPPluginMethod(name: "perform", returnType: CAPPluginReturnPromise)]
    private var active: LAContext?

    @objc func perform(_ call: CAPPluginCall) {
        DispatchQueue.main.async { self.handle(call) }
    }

    private func handle(_ call: CAPPluginCall) {
        guard let url = bridge?.webView?.url, url.scheme == "capacitor", url.host == "localhost",
              let token = call.getString("account"), token.count == 64, token.allSatisfy({ $0.isHexDigit }),
              let action = call.getString("action") else { call.reject("Invalid local session."); return }
        let account = SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.larpit.hub.device-unlock", kSecAttrAccount as String: account]
        let flag = "device-unlock." + account
        let context = LAContext()
        let supported = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) && context.biometryType == .faceID
        if action == "status" {
            call.resolve(["supported": supported, "enabled": supported && UserDefaults.standard.bool(forKey: flag)]); return
        }
        if action == "remove" {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { call.reject("Could not disable Face ID."); return }
            UserDefaults.standard.removeObject(forKey: flag)
            call.resolve(["enabled": false]); return
        }
        guard supported, active == nil, ["enroll", "authenticate"].contains(action) else { call.reject("Face ID is unavailable. Use your PIN."); return }
        active = context
        context.localizedFallbackTitle = ""
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock Larpit Hub on this iPhone.") { ok, _ in
            DispatchQueue.main.async {
                defer { self.active = nil; context.invalidate() }
                guard ok else { call.reject("Face ID was not completed. Use your PIN or try again."); return }
                var item = query
                item[kSecUseAuthenticationContext as String] = context
                if action == "enroll" {
                    guard let acl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, nil) else { call.reject("Could not secure Face ID."); return }
                    item[kSecAttrAccessControl as String] = acl
                    item[kSecValueData as String] = Data(account.utf8)
                    SecItemDelete(query as CFDictionary)
                    guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { call.reject("Could not save Face ID."); return }
                    UserDefaults.standard.set(true, forKey: flag)
                } else {
                    item[kSecReturnData as String] = true
                    var stored: CFTypeRef?
                    guard SecItemCopyMatching(item as CFDictionary, &stored) == errSecSuccess, stored as? Data == Data(account.utf8) else {
                        UserDefaults.standard.removeObject(forKey: flag)
                        call.reject("Use your PIN and set up Face ID again."); return
                    }
                }
                call.resolve(["verified": true, "enabled": true])
            }
        }
    }
}
