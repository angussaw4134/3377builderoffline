import UIKit
import Capacitor

// Keep the last iOS request until the local Hub page has finished signing in.
// Only the two declared routes can be passed to the web layer.
@objc(HubQuickActions)
final class HubQuickActions: CAPPlugin, CAPBridgedPlugin {
    let identifier = "HubQuickActions"
    let jsName = "HubQuickActions"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "take", returnType: CAPPluginReturnPromise)
    ]
    private static var pending: String?
    private static weak var instance: HubQuickActions?

    override func load() {
        super.load()
        HubQuickActions.instance = self
    }

    static func receive(_ item: UIApplicationShortcutItem) -> Bool {
        switch item.type {
        case "com.larpit.hub.demo.registration": pending = "registrations"
        case "com.larpit.hub.demo.checkin": pending = "qrcheck"
        default: return false
        }
        instance?.notifyListeners("shortcut", data: [:])
        return true
    }

    @objc func take(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard let url = self.bridge?.webView?.url,
                  url.scheme == "capacitor", url.host == "localhost",
                  ["", "/", "/index.html"].contains(url.path) else {
                call.reject("Open the local Hub page first.")
                return
            }
            let route = HubQuickActions.pending ?? ""
            HubQuickActions.pending = nil
            call.resolve(["route": route])
        }
    }
}
