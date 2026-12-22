import UIKit
import WebKit

@main
final class DemoDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let root = UIWindow(frame: UIScreen.main.bounds)
        root.rootViewController = HostedDemoController()
        window = root
        root.makeKeyAndVisible()
        return true
    }
}

// Keep hosted content out of the Capacitor bridge and the native keychain.
final class HostedDemoController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let entry = URL(string: "https://131.162.125.135:8443/access-entry.html")!
    private let browser = WKWebView(frame: .zero)
    private let retry = UIButton(type: .system)
    private let stamp = UILabel()
    private let privacy = UIView()
    private var showingCard = false
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone && !showingCard ? .portrait : .allButUpsideDown
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.07, alpha: 1)
        browser.navigationDelegate = self
        browser.uiDelegate = self
        browser.isOpaque = false
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        browser.frame = view.bounds
        browser.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        view.addSubview(browser)
        privacy.backgroundColor = view.backgroundColor
        privacy.frame = view.bounds
        privacy.autoresizingMask = browser.autoresizingMask
        privacy.isHidden = true
        view.addSubview(privacy)
        stamp.text = "DEMO"
        stamp.font = .systemFont(ofSize: 31, weight: .heavy)
        stamp.textColor = UIColor(red: 1, green: 0.87, blue: 0.21, alpha: 1)
        stamp.layer.shadowOpacity = 0.95
        stamp.layer.shadowRadius = 3
        stamp.layer.shadowOffset = CGSize(width: 0, height: 1)
        stamp.isUserInteractionEnabled = false
        stamp.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stamp)
        retry.setTitle("Unable to load Larpit. Tap to retry", for: .normal)
        retry.setTitleColor(.white, for: .normal)
        retry.addTarget(self, action: #selector(reloadEntry), for: .touchUpInside)
        retry.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(retry)
        NSLayoutConstraint.activate([
            stamp.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stamp.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            retry.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            retry.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: 72)
        ])
        let controller = browser.configuration.userContentController
        controller.add(CardVisibility(self), name: "demoCard")
        let setup = """
        const style=document.createElement('style');
        style.textContent='#demo-watermark,dialog[open]::after{visibility:hidden!important} #bypass{display:none!important}';
        document.head.appendChild(style);
        function notifyCard(){
          const visible=!!document.querySelector('#screen-license.active,#screen-walletDetail.active,#screen-walletClass.active');
          window.webkit.messageHandlers.demoCard.postMessage(visible);
        }
        document.querySelectorAll('.screen').forEach(node=>new MutationObserver(notifyCard).observe(node,{attributes:true,attributeFilter:['class']}));
        notifyCard();
        """
        controller.addUserScript(WKUserScript(source: setup, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(hideCard), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(resume), name: UIApplication.didBecomeActiveNotification, object: nil)
        reloadEntry()
    }
    @objc private func hideCard() { privacy.isHidden = !showingCard }
    @objc private func resume() { privacy.isHidden = true }
    @objc private func reloadEntry() {
        retry.isHidden = true
        browser.isHidden = false
        browser.load(URLRequest(url: entry, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))
    }
    private func trusted(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == entry.host && url.port == entry.port && url.user == nil && url.password == nil
    }
    @MainActor private final class CardVisibility: NSObject, WKScriptMessageHandler {
        weak var owner: HostedDemoController?
        init(_ owner: HostedDemoController) { self.owner = owner }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let page = owner, message.frameInfo.isMainFrame,
                  let url = message.frameInfo.request.url, page.trusted(url),
                  let visible = message.body as? Bool, visible != page.showingCard else { return }
            page.showingCard = visible
            if #available(iOS 16.0, *) {
                page.setNeedsUpdateOfSupportedInterfaceOrientations()
                if !visible && UIDevice.current.userInterfaceIdiom == .phone {
                    page.view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
                }
            } else { UIViewController.attemptRotationToDeviceOrientation() }
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        let localPage = trusted(url) && !url.path.hasPrefix("/hub-profile/") && !url.path.hasPrefix("/publish")
        if (localPage && action.targetFrame != nil) || (action.targetFrame?.isMainFrame == false && url.scheme == "about") {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated && url.scheme == "https" { UIApplication.shared.open(url) }
        }
    }
    private func failed(_ error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        browser.isHidden = true
        retry.isHidden = false
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { reloadEntry() }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let panel = UIAlertController(title: "Larpit Demo", message: message, preferredStyle: .alert)
        panel.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(panel, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let panel = UIAlertController(title: "Larpit Demo", message: message, preferredStyle: .alert)
        panel.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        panel.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(panel, animated: true)
    }
}
