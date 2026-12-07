import Foundation
import WebKit

/// A small built-in blocker: compiled once into a WebKit content rule list (runs inside WebKit, no JS).
@MainActor
final class AdBlock {
    private(set) var list: WKContentRuleList?
    var onReady: ((WKContentRuleList) -> Void)?

    func prepare() {
        let store: WKContentRuleListStore? = WKContentRuleListStore.default()
        store?.compileContentRuleList(forIdentifier: "mzry-adblock-1", encodedContentRuleList: Self.rules) { [weak self] list, _ in
            guard let list else { return }
            Task { @MainActor in
                self?.list = list
                self?.onReady?(list)
            }
        }
    }

    private static let domains = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "googletagservices.com",
        "google-analytics.com", "adservice.google.com", "amazon-adsystem.com", "adnxs.com",
        "taboola.com", "outbrain.com", "criteo.com", "criteo.net", "pubmatic.com", "rubiconproject.com",
        "openx.net", "casalemedia.com", "advertising.com", "adsrvr.org", "moatads.com",
        "scorecardresearch.com", "quantserve.com", "zedo.com", "yieldmo.com", "teads.tv",
        "smartadserver.com", "media.net", "revcontent.com", "mgid.com", "propellerads.com",
        "popads.net", "popcash.net", "adcash.com", "exoclick.com", "juicyads.com", "trafficjunky.net",
        "bidswitch.net", "sharethrough.com", "33across.com", "indexww.com", "3lift.com", "adform.net",
        "serving-sys.com", "doubleverify.com", "adsafeprotected.com", "hotjar.com", "ads.yahoo.com",
    ]

    static var rules: String {
        var r: [[String: Any]] = domains.map { d in
            let escaped = d.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": ["url-filter": "^[^:]+://+([^:/]+\\.)?" + escaped + "[:/]", "load-type": ["third-party"]],
                "action": ["type": "block"],
            ]
        }
        r.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none",
                       "selector": "ins.adsbygoogle, .adsbygoogle, [id^='google_ads_iframe'], [id^='div-gpt-ad'], .ad-slot, .advertisement"],
        ])
        let data = (try? JSONSerialization.data(withJSONObject: r)) ?? Data("[]".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}
