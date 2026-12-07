# mzry for iOS

The iPhone and iPad version of [mzry](https://github.com/vkfq/mzry), a minimalist dark browser. It's written in SwiftUI on top of WebKit, with Liquid Glass controls on iOS 26.

- **Floating glass toolbar:** back, the address bar and the tab and menu buttons float over the page. On iOS 26 they use Liquid Glass; on iOS 17 and 18 they use a frosted material.
- **Tabs:** a grid of tab previews, with private tabs kept apart. Private tabs use their own in-memory website data, which is dropped when the last private tab closes.
- **Built-in ad and tracker blocking:** uses WebKit content rules, so no JavaScript is injected into pages.
- **Downloads:** files are saved where the Files app can see them (On My iPhone › mzry) and open in Quick Look.
- **Also included:** find on page, request desktop site, a choice of search engine (Google, DuckDuckGo, Bing, Brave), and a button to clear website data.
- **No history:** mzry doesn't keep a history, use accounts or sync, and doesn't track you.

## Install

1. Download `mzry.ipa` from the [latest release](https://github.com/vkfq/mzry-ios/releases/latest). Every build is also attached to its run on the [Actions](https://github.com/vkfq/mzry-ios/actions) tab.
2. Install it with [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io), signing it with your Apple ID.

With a free Apple ID, the app has to be re-signed every 7 days.

Requires iOS 17 or later. Liquid Glass needs iOS 26.

## Build

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open mzry.xcodeproj
```

The GitHub Actions workflow in `.github/workflows/build.yml` builds an unsigned `.ipa` on every push. Pushing a `v*` tag also publishes a release.

## License

MIT
