import SwiftUI
import WebKit

struct BrowserView: View {
    enum Sheet: String, Identifiable {
        case settings, downloads
        var id: String { rawValue }
    }

    @StateObject private var browser = Browser()
    @State private var sheet: Sheet?
    @State private var showTabs = false

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            if let tab = browser.current {
                TabScreen(tab: tab, browser: browser, sheet: $sheet, showTabs: $showTabs)
                    .id(tab.id)
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .settings: SettingsView(browser: browser).preferredColorScheme(.dark)
            case .downloads: DownloadsView(downloads: browser.downloads).preferredColorScheme(.dark)
            }
        }
        .fullScreenCover(isPresented: $showTabs) {
            TabsView(browser: browser, isPresented: $showTabs).preferredColorScheme(.dark)
        }
    }
}

/// One tab: the page edge to edge, with the glass toolbar floating over its bottom.
struct TabScreen: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var browser: Browser
    @Binding var sheet: BrowserView.Sheet?
    @Binding var showTabs: Bool

    @State private var editing = false
    @State private var query = ""
    @FocusState private var focused: Bool
    @Namespace private var glassNS

    var body: some View {
        ZStack(alignment: .bottom) {
            // Full screen: the page runs under the status bar too (WebKit still insets it so nothing starts hidden).
            WebHost(webView: tab.webView)
                .ignoresSafeArea()
                .opacity(tab.showsStart ? 0 : 1)
            if tab.showsStart {
                StartPage(incognito: tab.incognito)
            }
            statusBarBlur
            if editing {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { stopEditing() }
                    .transition(.opacity)
            }
            bar
        }
        // Status bar and glass follow the page: dark text on light sites, light text on dark ones.
        .preferredColorScheme(tab.showsStart || !tab.topIsLight ? .dark : .light)
    }

    /// Safari-style top edge. A fixed header's colour continues up under the clock; otherwise the page
    /// runs under a blur that is strongest at the very top and fades out just below the status bar.
    private var statusBarBlur: some View {
        GeometryReader { g in
            let h = g.safeAreaInsets.top
            let fade: CGFloat = 34
            Group {
                if tab.topSolid, let c = tab.topColor {
                    c.frame(height: h)
                } else {
                    // Real progressive blur (radius falls off toward the bottom), like Safari and system apps.
                    VariableBlur(maxRadius: 14, solidFraction: h / (h + fade) * 0.75)
                        .frame(height: h + fade)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
        .allowsHitTesting(false)
        .opacity(tab.showsStart ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: tab.topSolid)
    }

    /// The toolbar while scrolling: just the site, small, at the very bottom. Tap to bring the bar back.
    private var compactBar: some View {
        Button { tab.setCollapsed(false) } label: {
            HStack(spacing: 5) {
                Image(systemName: leadingSymbol).font(.system(size: 10, weight: .semibold))
                Text(displayText).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glass(Capsule(), interactive: true, id: "address", in: glassNS)
    }

    // MARK: toolbar

    /// Full bar and the compact pill live in one glass container: the address glass morphs into the pill
    /// and the round buttons melt into it (Apple's Liquid Glass transition on iOS 26).
    private var bar: some View {
        let collapsed = tab.chromeCollapsed && !editing
        return GlassGroup(spacing: 12) {
            if collapsed {
                compactBar
            } else {
                HStack(spacing: 10) {
                    if !editing {
                        GlassIconButton(symbol: "chevron.left", disabled: !tab.canGoBack, glassID: "back", ns: glassNS) {
                            tab.webView.goBack()
                        }
                    }
                    address
                    if !editing {
                        tabsButton
                        menu
                    }
                }
            }
        }
        .padding(.horizontal, collapsed ? 0 : 14)
        .padding(.bottom, collapsed ? 0 : 8)
        .offset(y: collapsed ? 20 : 0)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: editing)
    }

    private var address: some View {
        HStack(spacing: 8) {
            if editing {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.secondary)
                TextField("Search or enter address", text: $query)
                    .focused($focused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .onSubmit {
                        tab.load(query)
                        stopEditing()
                    }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button { startEditing() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: leadingSymbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.secondary)
                        Text(displayText)
                            .lineLimit(1)
                            .foregroundStyle(tab.showsStart ? Color.secondary : Color.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if !tab.showsStart {
                    Button {
                        if tab.isLoading { tab.webView.stopLoading() } else { tab.webView.reload() }
                    } label: {
                        Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .font(.system(size: 16, weight: .medium))
        .padding(.horizontal, 16)
        .frame(height: 46)
        .overlay(alignment: .bottom) { progressLine }
        .glass(Capsule(), interactive: !editing, tint: tab.incognito ? Theme.accent.opacity(0.35) : nil, id: "address", in: glassNS)
    }

    @ViewBuilder
    private var progressLine: some View {
        if tab.isLoading && !editing {
            GeometryReader { g in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: g.size.width * max(0.05, tab.progress), height: 2)
                    .animation(.easeOut(duration: 0.2), value: tab.progress)
            }
            .frame(height: 2)
            .padding(.horizontal, 20)
            .padding(.bottom, 3)
        }
    }

    private var tabsButton: some View {
        Button {
            Task {
                await tab.captureSnapshot()
                showTabs = true
            }
        } label: {
            Text("\(browser.tabs.count)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color.primary)
                .frame(width: 20, height: 20)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color.primary, lineWidth: 1.6))
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glass(Circle(), interactive: true, id: "tabs", in: glassNS)
    }

    private var menu: some View {
        Menu {
            Button { browser.newTab() } label: { Label("New Tab", systemImage: "plus.square.on.square") }
            Button { browser.newTab(incognito: true) } label: { Label("New Private Tab", systemImage: "eye.slash") }
            if !tab.showsStart {
                Divider()
                Button { tab.webView.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!tab.canGoForward)
                if let u = tab.url {
                    ShareLink(item: u) { Label("Share", systemImage: "square.and.arrow.up") }
                }
                Button { tab.findOnPage() } label: { Label("Find on Page", systemImage: "text.magnifyingglass") }
                Button { tab.toggleDesktop() } label: {
                    Label(tab.desktop ? "Request Mobile Site" : "Request Desktop Site",
                          systemImage: tab.desktop ? "iphone" : "desktopcomputer")
                }
            }
            Divider()
            Button { sheet = .downloads } label: { Label("Downloads", systemImage: "arrow.down.circle") }
            Button { sheet = .settings } label: { Label("Settings", systemImage: "gearshape") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .glass(Circle(), interactive: true, id: "menu", in: glassNS)
    }

    // MARK: helpers

    private var leadingSymbol: String {
        if tab.incognito { return "eye.slash" }
        if tab.showsStart { return "magnifyingglass" }
        return tab.url?.scheme == "https" ? "lock.fill" : "globe"
    }

    private var displayText: String {
        if tab.showsStart { return "Search or enter address" }
        if let host = tab.url?.host() {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return tab.title
    }

    private func startEditing() {
        query = tab.showsStart ? "" : (tab.url?.absoluteString ?? "")
        editing = true
        DispatchQueue.main.async { focused = true }
    }

    private func stopEditing() {
        focused = false
        editing = false
    }
}

/// Hosts the tab's WKWebView (the view is owned by the tab, so it survives SwiftUI updates).
struct WebHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        attach(to: v)
        return v
    }

    func updateUIView(_ v: UIView, context: Context) {
        if webView.superview !== v { attach(to: v) }
    }

    private func attach(to v: UIView) {
        v.subviews.forEach { $0.removeFromSuperview() }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            webView.topAnchor.constraint(equalTo: v.topAnchor),
            webView.bottomAnchor.constraint(equalTo: v.bottomAnchor),
        ])
    }
}

/// Progressive (variable-radius) blur: full strength over the top `solidFraction`, easing to none at the bottom.
/// Uses Core Animation's built-in variableBlur filter (the one iOS uses for its own bars); if that is ever
/// unavailable it falls back to a plain blur faded out with a mask.
struct VariableBlur: UIViewRepresentable {
    var maxRadius: CGFloat
    var solidFraction: CGFloat

    func makeUIView(context: Context) -> VariableBlurView {
        VariableBlurView(maxRadius: maxRadius, solidFraction: solidFraction)
    }

    func updateUIView(_ v: VariableBlurView, context: Context) {}
}

final class VariableBlurView: UIVisualEffectView {
    private var usesFilter = false
    private let solidFraction: CGFloat
    private let fallbackMask = CAGradientLayer()

    init(maxRadius: CGFloat, solidFraction: CGFloat) {
        self.solidFraction = min(max(solidFraction, 0.05), 0.95)
        var applied = false
        super.init(effect: UIBlurEffect(style: .regular))
        if let filter = Self.makeFilter(radius: maxRadius, mask: Self.maskImage(solid: self.solidFraction)),
           let backdrop = subviews.first?.layer {
            backdrop.filters = [filter]
            // Drop the material's tint and grain layers: pure blur only.
            for v in subviews.dropFirst() { v.alpha = 0 }
            applied = true
        }
        usesFilter = applied
        if !applied {
            fallbackMask.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
            fallbackMask.locations = [0, NSNumber(value: Double(self.solidFraction)), 1]
            layer.mask = fallbackMask
        }
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !usesFilter { fallbackMask.frame = bounds }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard usesFilter, let window, let backdrop = subviews.first?.layer else { return }
        backdrop.setValue(window.traitCollection.displayScale, forKey: "scale")
    }

    private static func makeFilter(radius: CGFloat, mask: CGImage?) -> NSObject? {
        guard let mask,
              let cls = NSClassFromString("CAFilter") as AnyObject as? NSObjectProtocol else { return nil }
        let sel = NSSelectorFromString("filterWithType:")
        guard cls.responds(to: sel),
              let filter = cls.perform(sel, with: "variableBlur")?.takeUnretainedValue() as? NSObject else { return nil }
        filter.setValue(radius, forKey: "inputRadius")
        filter.setValue(mask, forKey: "inputMaskImage")
        filter.setValue(true, forKey: "inputNormalizeEdges")
        return filter
    }

    /// Opaque = full blur. Opaque over the top `solid` part, then an eased fade to transparent.
    private static func maskImage(solid: CGFloat) -> CGImage? {
        let size = CGSize(width: 1, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let steps = 8
            var colors: [CGColor] = [UIColor.black.cgColor]
            var locations: [CGFloat] = [0]
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let alpha = 1 - (t * t * (3 - 2 * t)) // smoothstep fall-off
                colors.append(UIColor.black.withAlphaComponent(alpha).cgColor)
                locations.append(solid + (1 - solid) * t)
            }
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations) else { return }
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        return img.cgImage
    }
}
