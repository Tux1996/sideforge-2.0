import Foundation
import Testing

@testable import SideforgeCore

struct CRC32Tests {
    @Test func knownAnswerVector() {
        // "123456789" is the standard CRC-32 (ISO 3309/zip/gzip/png variant) check value.
        let digest = CRC32.checksum(Data("123456789".utf8))
        #expect(digest == 0xCBF4_3926)
    }

    @Test func emptyDataIsZero() {
        #expect(CRC32.checksum(Data()) == 0)
    }
}
