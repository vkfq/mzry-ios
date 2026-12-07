import SwiftUI
import WebKit

@MainActor
final class Browser: ObservableObject {
    @Published private(set) var tabs: [BrowserTab] = []
    @Published var selectedID: UUID?

    let downloads = Downloads()
    private let adBlock = AdBlock()
    /// Shared by all private tabs; replaced when the last one closes, so nothing carries over.
    private var privateStore = WKWebsiteDataStore.nonPersistent()

    var current: BrowserTab? { tabs.first { $0.id == selectedID } ?? tabs.last }

    static var adBlockEnabled: Bool { UserDefaults.standard.object(forKey: "adblock") as? Bool ?? true }

    init() {
        adBlock.onReady = { [weak self] list in
            guard let self, Self.adBlockEnabled else { return }
            for t in self.tabs { t.webView.configuration.userContentController.add(list) }
        }
        adBlock.prepare()
        newTab()
    }

    private func configuration(incognito: Bool) -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = incognito ? privateStore : .default()
        c.allowsInlineMediaPlayback = true
        c.preferences.isElementFullscreenEnabled = true
        if Self.adBlockEnabled, let list = adBlock.list { c.userContentController.add(list) }
        return c
    }

    @discardableResult
    func newTab(incognito: Bool = false, url: URL? = nil) -> BrowserTab {
        let t = BrowserTab(configuration: configuration(incognito: incognito), incognito: incognito)
        insert(t)
        if let url { t.open(url) }
        return t
    }

    /// window.open / target=_blank: WebKit hands us the configuration the new view must use.
    func openPopup(configuration: WKWebViewConfiguration, incognito: Bool) -> BrowserTab {
        let t = BrowserTab(configuration: configuration, incognito: incognito)
        insert(t)
        return t
    }

    private func insert(_ t: BrowserTab) {
        t.browser = self
        tabs.append(t)
        selectedID = t.id
    }

    func select(_ t: BrowserTab) { selectedID = t.id }

    func close(_ t: BrowserTab) {
        guard let i = tabs.firstIndex(where: { $0 === t }) else { return }
        t.webView.stopLoading()
        tabs.remove(at: i)
        if !tabs.contains(where: { $0.incognito }) { privateStore = .nonPersistent() }
        if tabs.isEmpty {
            newTab()
        } else if selectedID == t.id {
            selectedID = tabs[min(i, tabs.count - 1)].id
        }
    }

    func setAdBlock(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "adblock")
        guard let list = adBlock.list else { return }
        for t in tabs {
            let ucc = t.webView.configuration.userContentController
            ucc.remove(list)
            if on { ucc.add(list) }
            if !t.showsStart { t.webView.reload() }
        }
    }

    func clearWebsiteData() async {
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    /// Turns what was typed into a URL: a full URL, a bare domain, or a search.
    static func url(for input: String) -> URL? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if let u = URL(string: s), let scheme = u.scheme?.lowercased(),
           ["http", "https", "about", "file", "data"].contains(scheme) {
            return u
        }
        if s.lowercased().hasPrefix("localhost") { return URL(string: "http://" + s) }
        if !s.contains(" "), s.contains("."), !s.hasSuffix("."),
           let u = URL(string: "https://" + s), u.host() != nil {
            return u
        }
        return SearchEngine.current.url(for: s)
    }
}

enum SearchEngine: String, CaseIterable, Identifiable {
    case google, duckduckgo, bing, brave

    var id: String { rawValue }

    var name: String {
        switch self {
        case .google: "Google"
        case .duckduckgo: "DuckDuckGo"
        case .bing: "Bing"
        case .brave: "Brave Search"
        }
    }

    private var base: String {
        switch self {
        case .google: "https://www.google.com/search"
        case .duckduckgo: "https://duckduckgo.com/"
        case .bing: "https://www.bing.com/search"
        case .brave: "https://search.brave.com/search"
        }
    }

    func url(for query: String) -> URL? {
        var c = URLComponents(string: base)
        c?.queryItems = [URLQueryItem(name: "q", value: query)]
        return c?.url
    }

    static var current: SearchEngine {
        SearchEngine(rawValue: UserDefaults.standard.string(forKey: "search") ?? "") ?? .google
    }
}
