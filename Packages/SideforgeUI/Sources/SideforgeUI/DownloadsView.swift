import SwiftUI

struct DownloadsView: View {
    @State private var maxConcurrentDownloads = DownloadSettings.maxConcurrentDownloads

    var body: some View {
        Form {
            Section {
                Stepper(
                    "Max Concurrent Downloads: \(maxConcurrentDownloads)",
                    value: $maxConcurrentDownloads,
                    in: DownloadSettings.maxConcurrentDownloadsRange
                )
                .onChange(of: maxConcurrentDownloads) { _, newValue in
                    DownloadSettings.maxConcurrentDownloads = newValue
                }
            } footer: {
                Text("Takes effect the next time Sideforge launches — the download session is set up once when the app starts.")
            }
        }
        .navigationTitle("Downloads")
    }
}
