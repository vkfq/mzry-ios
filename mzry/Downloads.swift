import Foundation
import WebKit

/// Files go to Documents/Downloads, which the Files app shows under "mzry".
@MainActor
final class Downloads: NSObject, ObservableObject {
    struct Item: Identifiable {
        enum State { case running, done, failed }
        let id = UUID()
        var name: String
        var file: URL?
        var progress: Double = 0
        var state: State = .running
    }

    @Published var items: [Item] = []
    private var ids: [ObjectIdentifier: UUID] = [:]
    private var watchers: [UUID: NSKeyValueObservation] = [:]

    static var folder: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func track(_ d: WKDownload) { d.delegate = self }

    func clearFinished() { items.removeAll { $0.state != .running } }

    private func update(_ d: WKDownload, _ change: (inout Item) -> Void) {
        guard let id = ids[ObjectIdentifier(d)], let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
        if items[i].state != .running { watchers[id] = nil }
    }

    private func unique(_ name: String) -> URL {
        let clean = name.isEmpty ? "download" : name
        var url = Self.folder.appendingPathComponent(clean)
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        var n = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = Self.folder.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        return url
    }
}

extension Downloads: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String) async -> URL? {
        let dest = unique(suggestedFilename)
        let item = Item(name: dest.lastPathComponent, file: dest)
        items.insert(item, at: 0)
        ids[ObjectIdentifier(download)] = item.id
        let id = item.id
        watchers[id] = download.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let v = p.fractionCompleted
            Task { @MainActor in
                guard let self, let i = self.items.firstIndex(where: { $0.id == id }) else { return }
                self.items[i].progress = v
            }
        }
        return dest
    }

    func downloadDidFinish(_ download: WKDownload) {
        update(download) { $0.state = .done; $0.progress = 1 }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        update(download) { $0.state = .failed }
    }
}
