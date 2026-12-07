import QuickLook
import SwiftUI

struct DownloadsView: View {
    @ObservedObject var downloads: Downloads
    @State private var preview: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if downloads.items.isEmpty {
                    Text("Downloads show up here. Finished files are also in the Files app, under mzry.")
                        .foregroundStyle(Color.secondary)
                }
                ForEach(downloads.items) { item in
                    Button {
                        if item.state == .done { preview = item.file }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: symbol(item.state))
                                .font(.title3)
                                .foregroundStyle(item.state == .failed ? Color.red : Theme.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .lineLimit(1)
                                    .foregroundStyle(Color.primary)
                                switch item.state {
                                case .running:
                                    ProgressView(value: item.progress)
                                case .done:
                                    Text("Done · tap to open").font(.caption).foregroundStyle(Color.secondary)
                                case .failed:
                                    Text("Failed").font(.caption).foregroundStyle(Color.red)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Downloads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { downloads.clearFinished() }
                        .disabled(!downloads.items.contains { $0.state != .running })
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .quickLookPreview($preview)
        }
    }

    private func symbol(_ s: Downloads.Item.State) -> String {
        switch s {
        case .running: "arrow.down.circle"
        case .done: "checkmark.circle.fill"
        case .failed: "exclamationmark.circle"
        }
    }
}
