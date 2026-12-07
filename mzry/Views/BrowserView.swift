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
                    // Real progressive blur: stacked system blurs that end one after another,
                    // so the blur is strongest at the top and weakens gradually downward.
                    ProgressiveBlur()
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
        DispatchQueue.main.async {
            focused = true
            // Whole address selected, so typing replaces it (like Safari).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
            }
        }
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

/// Progressive blur from public UIKit only: `layers` blur views stacked, each masked to end a little higher.
/// Where they overlap the blur compounds, so the radius really grows toward the top edge.
struct ProgressiveBlur: UIViewRepresentable {
    var layers = 4

    func makeUIView(context: Context) -> ProgressiveBlurView { ProgressiveBlurView(layers: layers) }
    func updateUIView(_ v: ProgressiveBlurView, context: Context) {}
}

final class ProgressiveBlurView: UIView {
    private var masks: [CAGradientLayer] = []

    init(layers: Int) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        for i in 0..<layers {
            let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            blur.frame = bounds
            blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            let end = 1 - CGFloat(i) / CGFloat(layers)          // 1, 0.75, 0.5, 0.25
            let m = CAGradientLayer()
            m.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
            m.locations = [0, NSNumber(value: Double(end * 0.45)), NSNumber(value: Double(end))]
            blur.layer.mask = m
            // Pure blur: keep only the backdrop (the blur itself), hide the material's tint/fill layers,
            // and pin the style so nothing flips between light and dark with the page.
            blur.overrideUserInterfaceStyle = .dark
            let parts = blur.subviews
            if parts.contains(where: { String(describing: type(of: $0)).contains("Backdrop") }) {
                for v in parts where !String(describing: type(of: v)).contains("Backdrop") { v.alpha = 0 }
            }
            masks.append(m)
            addSubview(blur)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for m in masks { m.frame = bounds }
    }
}

/// Marks a region as a bar over the page's scroll edge; iOS 26 then draws its soft edge blur under it.
@available(iOS 26.0, *)
struct ScrollEdgeElement: UIViewRepresentable {
    let scrollView: UIScrollView
    let edge: UIRectEdge

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        let i = UIScrollEdgeElementContainerInteraction()
        i.scrollView = scrollView
        i.edge = edge
        v.addInteraction(i)
        return v
    }

    func updateUIView(_ v: UIView, context: Context) {}
}

/// Before iOS 26: a blur faded out downward with a mask.
struct VariableBlur: UIViewRepresentable {
    var maxRadius: CGFloat
    var solidFraction: CGFloat

    func makeUIView(context: Context) -> FadingBlurView { FadingBlurView(solidFraction: solidFraction) }
    func updateUIView(_ v: FadingBlurView, context: Context) {}
}

final class FadingBlurView: UIVisualEffectView {
    private let fade = CAGradientLayer()

    init(solidFraction: CGFloat) {
        super.init(effect: UIBlurEffect(style: .systemThinMaterial))
        fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.locations = [0, NSNumber(value: Double(min(max(solidFraction, 0.05), 0.95))), 1]
        layer.mask = fade
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        fade.frame = bounds
    }
}
