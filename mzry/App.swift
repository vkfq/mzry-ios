import SwiftUI

@main
struct MzryApp: App {
    var body: some Scene {
        WindowGroup {
            BrowserView()
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum Theme {
    static let canvas = Color(red: 0.04, green: 0.043, blue: 0.055)
    static let accent = Color(red: 0.37, green: 0.42, blue: 0.82)
}
