import SwiftUI
import WebKit

@MainActor
final class BrowserTab: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    let webView: WKWebView
    let incognito: Bool
    weak var browser: Browser?

    @Published var title = ""
    @Published var url: URL?
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var snapshot: UIImage?
    @Published var desktop = false
    /// Safari-style: the toolbar shrinks to a small pill while scrolling down the page.
    @Published var chromeCollapsed = false
    private var lastOffset: CGFloat = 0

    /// What the page shows at the top edge, so the status-bar area can match it like Safari:
    /// a fixed header's colour continues up under the clock, otherwise a tinted gradual blur.
    @Published var topColor: Color?
    @Published var topSolid = false
    @Published var topIsLight = false
    private var sampleTask: Task<Void, Never>?

    /// A tab with nothing loaded shows the mzry start page.
    var showsStart: Bool { url == nil }

    private var observations: [NSKeyValueObservation] = []

    init(configuration: WKWebViewConfiguration, incognito: Bool) {
        self.incognito = incognito
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isFindInteractionEnabled = true
        webView.isInspectable = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Theme.canvas)
        webView.scrollView.backgroundColor = UIColor(Theme.canvas)
        webView.scrollView.keyboardDismissMode = .interactive
        // The toolbar floats over the page: leave room so the end of a page can scroll clear of it.
        webView.scrollView.contentInset.bottom = 64
        webView.scrollView.verticalScrollIndicatorInsets.bottom = 64
        if #available(iOS 26.0, *) {
            webView.scrollView.topEdgeEffect.style = .soft
            webView.scrollView.bottomEdgeEffect.style = .soft
        }
        webView.navigationDelegate = self
        webView.uiDelegate = self
        observe()
    }

    private func observe() {
        func watch<V>(_ kp: KeyPath<WKWebView, V>, _ apply: @escaping @MainActor (BrowserTab, V) -> Void) {
            observations.append(webView.observe(kp, options: [.initial, .new]) { [weak self] wv, _ in
                let value = wv[keyPath: kp]
                MainActor.assumeIsolated {
                    if let self { apply(self, value) }
                }
            })
        }
        watch(\.title) { $0.title = $1 ?? "" }
        watch(\.url) { tab, u in if let u { tab.url = u } }
        watch(\.estimatedProgress) { $0.progress = $1 }
        watch(\.isLoading) { $0.isLoading = $1 }
        watch(\.canGoBack) { $0.canGoBack = $1 }
        watch(\.canGoForward) { $0.canGoForward = $1 }
        observations.append(webView.scrollView.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
            let y = sv.contentOffset.y
            let top = -sv.adjustedContentInset.top
            let end = sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom
            let user = sv.isTracking || sv.isDecelerating
            MainActor.assumeIsolated { self?.scrolled(y: y, top: top, end: end, user: user) }
        })
    }

    private func scrolled(y: CGFloat, top: CGFloat, end: CGFloat, user: Bool) {
        defer { lastOffset = y }
        if abs(y - lastOffset) > 0.5 { sampleTop() }
        guard user else { return }
        let dy = y - lastOffset
        if y <= top + 4 || (end > top && y >= end - 4) {
            setCollapsed(false)
        } else if dy > 6 {
            setCollapsed(true)
        } else if dy < -10 {
            setCollapsed(false)
        }
    }

    /// Reads the colour at the top of the page (debounced while scrolling).
    func sampleTop(after delay: Double = 0.12) {
        sampleTask?.cancel()
        sampleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled, !self.showsStart else { return }
            let result = try? await self.webView.evaluateJavaScript(Self.sampleJS)
            guard let s = result as? String, let d = s.data(using: .utf8),
                  let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  let rgb = Self.parseRGB(o["color"] as? String ?? "") else { return }
            let lum = 0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b
            self.topColor = Color(red: rgb.r, green: rgb.g, blue: rgb.b)
            self.topSolid = o["fixed"] as? Bool ?? false
            self.topIsLight = lum > 0.6
        }
    }

    private static let sampleJS = """
    (() => {
      const op = c => c && c !== 'transparent' && !/,\\s*0(\\.0+)?\\)$/.test(c);
      let n = document.elementFromPoint(innerWidth / 2, 2), color = null, fixed = false;
      for (; n && n !== document.documentElement; n = n.parentElement) {
        const s = getComputedStyle(n);
        if (!color && op(s.backgroundColor)) color = s.backgroundColor;
        if ((s.position === 'fixed' || s.position === 'sticky') && n.getBoundingClientRect().top <= 2) { fixed = !!color; break; }
      }
      if (!color) for (const e of [document.body, document.documentElement]) {
        const c = e && getComputedStyle(e).backgroundColor;
        if (op(c)) { color = c; break; }
      }
      return JSON.stringify({ fixed, color: color || 'rgb(255,255,255)' });
    })()
    """

    private static func parseRGB(_ s: String) -> (r: Double, g: Double, b: Double)? {
        guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"), open < close else { return nil }
        let parts = s[s.index(after: open)..<close]
            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" })
            .compactMap { Double($0) }
        guard parts.count >= 3 else { return nil }
        return (parts[0] / 255, parts[1] / 255, parts[2] / 255)
    }

    func setCollapsed(_ c: Bool) {
        guard chromeCollapsed != c else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { chromeCollapsed = c }
    }

    func load(_ input: String) {
        guard let u = Browser.url(for: input) else { return }
        open(u)
    }

    func open(_ u: URL) {
        url = u
        webView.load(URLRequest(url: u))
    }

    func toggleDesktop() {
        desktop.toggle()
        webView.reloadFromOrigin()
    }

    func findOnPage() {
        webView.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    func captureSnapshot() async {
        guard !showsStart else { snapshot = nil; return }
        if let img = try? await webView.takeSnapshot(configuration: nil) { snapshot = img }
    }
}

extension BrowserTab: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        preferences.preferredContentMode = desktop ? .desktop : .mobile
        guard let u = action.request.url, let scheme = u.scheme?.lowercased() else { return (.allow, preferences) }
        if ["http", "https", "about", "blob", "data", "file", "javascript"].contains(scheme) {
            return (action.shouldPerformDownload ? .download : .allow, preferences)
        }
        // tel:, mailto:, App Store links and other apps.
        _ = await UIApplication.shared.open(u)
        return (.cancel, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let http = response.response as? HTTPURLResponse,
           let cd = http.value(forHTTPHeaderField: "Content-Disposition"),
           cd.lowercased().hasPrefix("attachment") {
            return .download
        }
        return response.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        browser?.downloads.track(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        browser?.downloads.track(download)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        setCollapsed(false)
        sampleTop(after: 0.3)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sampleTop(after: 0.05)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

extension BrowserTab: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        browser?.openPopup(configuration: configuration, incognito: incognito).webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        browser?.close(self)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        await Dialogs.alert(message)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await Dialogs.confirm(message)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await Dialogs.prompt(prompt, defaultText: defaultText)
    }
}

/// Native alerts for the page's alert(), confirm() and prompt().
@MainActor
enum Dialogs {
    private static func top() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.keyWindow?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }

    static func alert(_ message: String) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume() })
            guard let t = top() else { c.resume(); return }
            t.present(a, animated: true)
        }
    }

    static func confirm(_ message: String) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) })
            guard let t = top() else { c.resume(returning: false); return }
            t.present(a, animated: true)
        }
    }

    static func prompt(_ message: String, defaultText: String?) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: nil) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: a.textFields?.first?.text ?? "") })
            guard let t = top() else { c.resume(returning: nil); return }
            t.present(a, animated: true)
        }
    }
}
