import SwiftUI

struct SettingsView: View {
    @ObservedObject var browser: Browser
    @AppStorage("search") private var search = SearchEngine.google.rawValue
    @AppStorage("adblock") private var adblock = true
    @State private var cleared = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Search") {
                    Picker("Search engine", selection: $search) {
                        ForEach(SearchEngine.allCases) { Text($0.name).tag($0.rawValue) }
                    }
                }
                Section {
                    Toggle("Block ads and trackers", isOn: $adblock)
                } footer: {
                    Text("Uses WebKit content blocking. Open tabs reload when you change it.")
                }
                Section {
                    Button(cleared ? "Website data cleared" : "Clear website data", role: .destructive) {
                        Task {
                            await browser.clearWebsiteData()
                            cleared = true
                        }
                    }
                    .disabled(cleared)
                } footer: {
                    Text("Removes cookies, cache and site storage. You will be signed out of websites.")
                }
                Section("About") {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                    Link("Source on GitHub", destination: URL(string: "https://github.com/vkfq/mzry-ios")!)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: adblock) { _, on in browser.setAdBlock(on) }
        }
    }
}
