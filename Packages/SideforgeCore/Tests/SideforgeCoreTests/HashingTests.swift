import Foundation
import Testing

@testable import SideforgeCore

struct HashingTests {
    @Test func sha256OfKnownData() {
        // "abc" is the canonical SHA-256 known-answer test vector.
        let digest = Hashing.sha256(of: Data("abc".utf8))
        #expect(digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func sha256OfFileMatchesInMemoryHash() throws {
        let data = Data("Sideforge Guard fixture".utf8)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let fileDigest = try Hashing.sha256(ofFileAt: url)
        let memoryDigest = Hashing.sha256(of: data)
        #expect(fileDigest == memoryDigest)
    }
}
