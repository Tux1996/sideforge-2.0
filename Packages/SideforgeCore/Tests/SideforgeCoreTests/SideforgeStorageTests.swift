import Foundation
import Testing

@testable import SideforgeCore

struct SideforgeStorageTests {
    @Test func initializerCreatesAllDocumentedSubdirectories() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let storage = try SideforgeStorage(rootURL: root)

        for directory in SideforgeStorage.Directory.allCases {
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: storage.url(for: directory).path, isDirectory: &isDirectory)
            #expect(exists)
            #expect(isDirectory.boolValue)
        }
    }

    @Test func temporaryWorkspacesAreUniqueAndCreated() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try SideforgeStorage(rootURL: root)

        let first = try storage.makeTemporaryWorkspace()
        let second = try storage.makeTemporaryWorkspace()

        #expect(first != second)
        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
    }
}
