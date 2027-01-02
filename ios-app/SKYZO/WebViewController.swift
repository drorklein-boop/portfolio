import UIKit
import WebKit
import Network

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private let home = URL(string: "https://skyzo.co.il/")!
    private let host = "skyzo.co.il"
    private let reminders = Reminders()
    private let monitor = NWPathMonitor()
    private var web: WKWebView!
    private var offline: OfflineView?
    private var english = false

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "LaunchBackground")

        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.applicationNameForUserAgent = "SKYZOApp/1.0"
        if let url = Bundle.main.url(forResource: "inject", withExtension: "js"),
           let js = try? String(contentsOf: url, encoding: .utf8) {
            cfg.userContentController.addUserScript(
                WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        cfg.userContentController.add(self, name: "skyzo")

        let foot = UIView()   // מתחת לאתר, באותו צבע של שורת הקישורים
        foot.backgroundColor = UIColor(red: 0x16/255, green: 0x36/255, blue: 0x2A/255, alpha: 1)
        foot.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(foot)

        web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.isOpaque = false
        web.backgroundColor = view.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: safe.topAnchor),
            web.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            foot.topAnchor.constraint(equalTo: safe.bottomAnchor),
            foot.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            foot.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            foot.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        load()

        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            self.reminders.refresh(from: self)
        }

        // החיבור חזר: טוענים מחדש לבד
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async { if self?.offline != nil { self?.load() } }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    private func load() {
        web.load(URLRequest(url: home, timeoutInterval: 20))
    }

    private func showOffline() {
        guard offline == nil else { return }
        let v = OfflineView(english: english)
        v.onRetry = { [weak self] in self?.load() }
        v.frame = view.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(v)
        offline = v
    }

    // MARK: הודעות מהאתר
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, m.frameInfo.securityOrigin.host == host,
              let body = m.body as? [String: Any], let type = body["type"] as? String else { return }
        #if DEBUG
        NSLog("SKYZOTEST message %@", String(describing: body))
        #endif
        switch type {
        case "shoots":
            english = body["lang"] as? String == "en"
            let list = (body["shoots"] as? [[String: Any]] ?? []).compactMap(Shoot.init)
            reminders.sync(list, english: english, from: self)
        case "ics":
            guard let text = body["text"] as? String, text.hasPrefix("BEGIN:VCALENDAR") else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("SKYZO.ics")
            guard (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil else { return }
            let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            share.popoverPresentationController?.sourceView = view   // חובה במק
            share.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            present(share, animated: true)
        default: break
        }
    }

    // MARK: ניווט
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = a.request.url, a.targetFrame?.isMainFrame != false else { return decisionHandler(.allow) }
        if url.scheme == "https", url.host == host, a.targetFrame != nil { return decisionHandler(.allow) }
        if url.absoluteString == "about:blank" { return decisionHandler(.allow) }
        openOutside(url)
        decisionHandler(.cancel)
    }

    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration,
                 for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let url = a.request.url { openOutside(url) }
        return nil
    }

    private func openOutside(_ url: URL) {
        let ok = ["https", "http", "tel", "mailto", "sms", "whatsapp"]
        if let s = url.scheme?.lowercased(), ok.contains(s) { UIApplication.shared.open(url) }
    }

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        offline?.removeFromSuperview()
        offline = nil
        #if DEBUG
        // בדיקה אוטומטית בלבד, לא נכנס לגרסה של החנות: שומרים יום צילום עוד שבוע
        if ProcessInfo.processInfo.environment["SKYZO_TEST_SHOOT"] == "1" {
            let js = """
            setTimeout(function(){ var d=new Date(Date.now()+7*864e5).toISOString().slice(0,10);
            localStorage.setItem('flightcheck.shoots.v1', JSON.stringify([{id:'test1',name:'Test',place:'Test',date:d,done:false,status:'plan'}])); }, 3000); 1
            """
            w.evaluateJavaScript(js) { r, e in NSLog("SKYZOTEST inject %@ %@", String(describing: r), String(describing: e)) }
        }
        #endif
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let e = e as NSError
        if e.domain == NSURLErrorDomain && e.code != NSURLErrorCancelled { showOffline() }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }

    // MARK: חלונות של האתר
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String,
                 initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: english ? "OK" : "אישור", style: .default) { _ in done() })
        show(a, otherwise: done)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String,
                 initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: english ? "Cancel" : "ביטול", style: .cancel) { _ in done(false) })
        a.addAction(UIAlertAction(title: english ? "OK" : "אישור", style: .default) { _ in done(true) })
        show(a) { done(false) }
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt p: String, defaultText d: String?,
                 initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: p, preferredStyle: .alert)
        a.addTextField { $0.text = d }
        a.addAction(UIAlertAction(title: english ? "Cancel" : "ביטול", style: .cancel) { _ in done(nil) })
        a.addAction(UIAlertAction(title: english ? "OK" : "אישור", style: .default) { _ in done(a.textFields?.first?.text) })
        show(a) { done(nil) }
    }
    /// WebKit קורס אם לא עונים לו, ולכן עונים גם כשאי אפשר להציג חלון
    private func show(_ a: UIAlertController, otherwise fallback: () -> Void) {
        if presentedViewController == nil { present(a, animated: true) } else { fallback() }
    }
}
