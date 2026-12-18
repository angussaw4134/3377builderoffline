import Capacitor
import LocalAuthentication
import Security
import CryptoKit

import UIKit
import WebKit

// Install a fully opaque view above the web view and any presented sheets.
// No animation or JavaScript round-trip before the app switcher snapshot.
private final class HubPrivacyShield: UIView {
    private let artwork = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 18.0 / 255.0, alpha: 1)
        isOpaque = true
        clipsToBounds = true
        accessibilityViewIsModal = true
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if let file = Bundle.main.path(forResource: "app-switcher-cover", ofType: "png", inDirectory: "public") {
            artwork.image = UIImage(contentsOfFile: file)
        }
        artwork.contentMode = .scaleAspectFit
        artwork.isAccessibilityElement = false
        addSubview(artwork)
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let offset = max(bounds.height * 0.12, bounds.height * 0.094 + 32)
        artwork.frame = bounds.offsetBy(dx: 0, dy: -offset)
    }
}

// WebKit retains the message handler, so keep its controller reference weak.
private final class PrivacyRoute: NSObject, WKScriptMessageHandler {
    weak var owner: OfflineViewController?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let url = message.frameInfo.request.url,
              url.scheme == "capacitor", url.host == "localhost",
              let enabled = message.body as? Bool else { return }
        owner?.setPrivacyRoute(enabled)
    }
}

class OfflineViewController: CAPBridgeViewController {
    private let shield = HubPrivacyShield(frame: .zero)
    private var protectedRoute = false
    private var resigning = false

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(DeviceUnlock())
        let route = PrivacyRoute()
        route.owner = self
        webView?.configuration.userContentController.add(route, name: "hubPrivacyRoute")
        let center = NotificationCenter.default
        for event in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                      UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification] {
            center.addObserver(self, selector: #selector(concealHub(_:)), name: event, object: nil)
        }
        for event in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
            center.addObserver(self, selector: #selector(restoreHub(_:)), name: event, object: nil)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let window = view.window else { return }
        if !resigning && isForeground(window) { shield.removeFromSuperview() }
        else if protectedRoute { protect(window) }
    }

    fileprivate func setPrivacyRoute(_ enabled: Bool) {
        protectedRoute = enabled
        // Never drop a cover mid-transition if a navigation finishes late.
        if enabled, let window = viewIfLoaded?.window, resigning || !isForeground(window) {
            protect(window)
        }
    }

    private func isForeground(_ window: UIWindow) -> Bool {
        guard UIApplication.shared.applicationState == .active else { return false }
        return window.windowScene.map { $0.activationState == .foregroundActive } ?? true
    }

    private func targetWindow(_ event: Notification) -> UIWindow? {
        guard let window = viewIfLoaded?.window ?? shield.window else { return nil }
        if let scene = event.object as? UIScene, scene !== window.windowScene { return nil }
        return window
    }

    private func protect(_ window: UIWindow) {
        UIView.performWithoutAnimation {
            shield.frame = window.bounds
            if shield.superview !== window { window.addSubview(shield) }
            window.bringSubviewToFront(shield)
            shield.setNeedsLayout()
            shield.layoutIfNeeded()
        }
    }

    @objc private func concealHub(_ event: Notification) {
        guard let window = targetWindow(event) else { return }
        resigning = true
        if protectedRoute { protect(window) }
    }

    @objc private func restoreHub(_ event: Notification) {
        guard let window = targetWindow(event), isForeground(window) else { return }
        resigning = false
        shield.removeFromSuperview()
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
