import CatalogKit
import SideforgeCore
import SwiftUI

/// A catalog app's detail screen — minimal/functional per Phase 2–4's UI bar (Phase 6 owns
/// premium layout). Download drives `DownloadManager`, then runs the result through the exact
/// same `IPAImportInspection`/`ImportedAppView`/`SignSheet` flow a local file import uses — no
/// separate signing/inspection path for catalog-sourced apps.
struct CatalogAppDetailView: View {
    let app: CatalogApp
    /// Every build this source lists of the app, newest first — Discover shows them as one row.
    var versions: [CatalogApp] = []

    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isDownloading = false
    @State private var downloadProgress: Double?
    @State private var importedApp: ImportedAppState?
    @State private var errorMessage: String?
    @State private var libraryStatus: CatalogLibraryStatus = .notInLibrary
    /// True when the download was started from the Update button, so the review screen opens the
    /// Sign sheet itself.
    @State private var downloadIsUpdate = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    AppIconView(name: app.name, size: 64, iconURL: app.iconURL)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name).font(.title3.bold())
                        if let developerName = app.developerName {
                            Text(developerName).font(.subheadline).foregroundStyle(.secondary)
                        }
                        TrustLabel(trust: app.source.trust, font: .caption.weight(.medium))
                    }
                    Spacer()
                }
                .padding(.vertical, 6)

                if let version = app.version {
                    LabeledContent("Version", value: version)
                }
                if let size = app.declaredSizeInBytes, size > 0 {
                    LabeledContent("Size", value: ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                }
                if let minimumOS = app.minimumOSVersion, !minimumOS.isEmpty {
                    LabeledContent("Requires iOS", value: minimumOS)
                }
                LabeledContent("Source", value: app.source.name)

                if !OSRequirement.isMet(minimumOS: app.minimumOSVersion, currentOS: OSRequirement.currentOSVersionString) {
                    Label(
                        "Needs iOS \(app.minimumOSVersion ?? "") — this device runs \(OSRequirement.currentOSVersionString). It likely won't launch here.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }

            if versions.count > 1 {
                Section {
                    if app.id == versions.first?.id {
                        NavigationLink {
                            CatalogVersionsView(versions: versions)
                        } label: {
                            Label("All \(versions.count) Versions", systemImage: "square.stack.3d.up.fill")
                        }
                    } else {
                        Label("Older version", systemImage: "clock.arrow.circlepath")
                    }
                } header: {
                    Text("Grouped Versions")
                } footer: {
                    if app.id == versions.first?.id {
                        Text("\(app.source.name) lists this app \(versions.count) times. This is the newest.")
                    } else {
                        Text("The newest this source lists is \(versions.first?.version ?? "another build"). Go back to pick a different one.")
                    }
                }
            }

            if !app.screenshotURLs.isEmpty {
                Section("Preview") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(app.screenshotURLs, id: \.self) { url in
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image.resizable().scaledToFit()
                                    case .failure:
                                        Image(systemName: "photo").foregroundStyle(.secondary)
                                    default:
                                        ProgressView()
                                    }
                                }
                                .frame(height: 300)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }
            }

            if let summary = app.summary, !summary.isEmpty {
                Section("Description") {
                    Text(summary)
                }
            }

            if let releaseNotes = app.releaseNotes, !releaseNotes.isEmpty {
                Section("Release Notes") {
                    Text(Self.markdown(releaseNotes))
                        .font(.callout)
                }
            }

            Section {
                if case .updateAvailable(let newVersion) = libraryStatus {
                    Text("A newer version than the one in your Library is available. Updating downloads it, runs the Guard scan, shows you what changed, and opens signing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button {
                        startDownload(asUpdate: true)
                    } label: {
                        if isDownloading && downloadIsUpdate {
                            HStack {
                                ProgressView(value: downloadProgress)
                                Text(downloadProgress.map { "\(Int($0 * 100))%" } ?? "Downloading…")
                            }
                        } else {
                            Label("Update to \(newVersion)", systemImage: "arrow.triangle.2.circlepath")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(isDownloading)
                }
                Button(action: { startDownload(asUpdate: false) }) {
                    if isDownloading && !downloadIsUpdate {
                        HStack {
                            ProgressView(value: downloadProgress)
                            Text(downloadProgress.map { "\(Int($0 * 100))%" } ?? "Downloading…")
                        }
                    } else {
                        Text(libraryStatus == .notInLibrary ? "Download" : "Download Again")
                    }
                }
                .disabled(isDownloading)
            }

            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $importedApp) { state in
            ImportedAppView(state: state, autoPresentSign: downloadIsUpdate)
        }
        .onAppear(perform: refreshLibraryStatus)
        .sensoryFeedback(.success, trigger: importedApp)
    }

    private func startDownload(asUpdate: Bool) {
        downloadIsUpdate = asUpdate
        Task { await download() }
    }

    private func refreshLibraryStatus() {
        guard let dependencies else { return }
        let entries = (try? dependencies.libraryRepository.fetchAll()) ?? []
        libraryStatus = CatalogLibraryMatcher.status(for: app, in: entries)
    }

    private func download() async {
        guard let dependencies else { return }
        isDownloading = true
        downloadProgress = nil
        errorMessage = nil
        defer { isDownloading = false }

        let stagingDirectory = dependencies.storage.url(for: .cache).appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destinationURL = stagingDirectory.appendingPathComponent(app.downloadURL.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        defer { try? FileManager.default.removeItem(at: stagingDirectory) }

        let taskID = await dependencies.downloadManager.enqueue(
            sourceURL: app.downloadURL,
            destinationURL: destinationURL,
            expectedSHA256: app.declaredSHA256
        )

        // No completion callback exists on `DownloadManager` — progress is delivered by mutating
        // the polled `DownloadTask`, so waiting for a terminal state means polling it, same as
        // the equivalent test helper in `DownloadKitTests`.
        while true {
            guard let task = await dependencies.downloadManager.task(for: taskID) else { break }
            downloadProgress = task.fractionCompleted

            if task.state == .downloaded {
                do {
                    importedApp = try await IPAImportInspection.inspect(sourceFileURL: destinationURL, iconURL: app.iconURL, dependencies: dependencies)
                } catch {
                    errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
                }
                return
            }
            if task.state == .failed {
                errorMessage = task.failureReason ?? "The download failed."
                return
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// GitHub release bodies and many AltStore feeds are Markdown ("**Commit:**", links). Inline
    /// formatting and links are rendered; anything that fails to parse falls back to the plain text.
    private static func markdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}
