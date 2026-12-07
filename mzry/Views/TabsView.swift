import SwiftUI

struct TabsView: View {
    @ObservedObject var browser: Browser
    @Binding var isPresented: Bool
    @State private var privateMode = false

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    private var shown: [BrowserTab] { browser.tabs.filter { $0.incognito == privateMode } }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.canvas.ignoresSafeArea()
            ScrollView {
                if shown.isEmpty {
                    Text(privateMode ? "No private tabs" : "No tabs")
                        .foregroundStyle(Color.secondary)
                        .padding(.top, 160)
                }
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(shown) { t in
                        TabCard(tab: t, selected: t.id == browser.current?.id) {
                            withAnimation(.snappy) { browser.close(t) }
                        }
                        .onTapGesture {
                            browser.select(t)
                            isPresented = false
                        }
                    }
                }
                .padding(14)
                .padding(.bottom, 90)
            }
            GlassGroup {
                HStack(spacing: 10) {
                    Picker("Mode", selection: $privateMode) {
                        Text("Tabs").tag(false)
                        Text("Private").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                    Spacer()
                    GlassIconButton(symbol: "plus") {
                        browser.newTab(incognito: privateMode)
                        isPresented = false
                    }
                    Button { isPresented = false } label: {
                        Text("Done")
                            .font(.headline)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 20)
                            .frame(height: 46)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glass(Capsule(), interactive: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .onAppear { privateMode = browser.current?.incognito ?? false }
    }
}

private struct TabCard: View {
    @ObservedObject var tab: BrowserTab
    let selected: Bool
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Theme.canvas
                if let img = tab.snapshot, !tab.showsStart {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else {
                    MarkView(size: 40).opacity(0.8)
                }
            }
            .frame(height: 210)
            .clipped()
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
            .frame(height: 36)
        }
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? Theme.accent : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var title: String {
        if tab.showsStart { return "New Tab" }
        if !tab.title.isEmpty { return tab.title }
        return tab.url?.host() ?? ""
    }
}
