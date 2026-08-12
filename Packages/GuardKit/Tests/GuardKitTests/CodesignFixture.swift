import Foundation

/// Compiles a trivial native executable with `clang` and (optionally) ad-hoc signs it with
/// `codesign` — Apple's own tool, independent of the vendored Zsign engine that `GuardKit`
/// cannot depend on. Used to produce real, `MachOInspector`/`EntitlementsExtractor`-readable
/// fixtures rather than mocking out binary parsing entirely. Same "shell out to a real system
/// tool for fixtures" pattern as Phase 2's `/usr/bin/zip` interop test.
enum CodesignFixture {
    struct Failure: Error {}

    static func makeExecutable(entitlements: [String: Any]? = nil) throws -> URL {
        let fm = FileManager.default

        let sourceURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".c")
        try Data("int main(void) { return 0; }\n".utf8).write(to: sourceURL)
        defer { try? fm.removeItem(at: sourceURL) }

        let executableURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let clang = Process()
        clang.executableURL = URL(filePath: "/usr/bin/clang")
        clang.arguments = ["-arch", "arm64", "-o", executableURL.path, sourceURL.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure() }

        var codesignArguments = ["-s", "-", "-f"]
        var entitlementsURL: URL?
        if let entitlements {
            let plistData = try PropertyListSerialization.data(fromPropertyList: entitlements, format: .xml, options: 0)
            let url = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".entitlements")
            try plistData.write(to: url)
            entitlementsURL = url
            codesignArguments += ["--entitlements", url.path]
        }
        defer { if let entitlementsURL { try? fm.removeItem(at: entitlementsURL) } }
        codesignArguments.append(executableURL.path)

        let codesign = Process()
        codesign.executableURL = URL(filePath: "/usr/bin/codesign")
        codesign.arguments = codesignArguments
        codesign.standardOutput = Pipe()
        codesign.standardError = Pipe()
        try codesign.run()
        codesign.waitUntilExit()
        guard codesign.terminationStatus == 0 else { throw Failure() }

        return executableURL
    }
}
