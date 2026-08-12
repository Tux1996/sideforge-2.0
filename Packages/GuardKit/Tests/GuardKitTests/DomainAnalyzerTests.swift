import Foundation
import Testing

@testable import GuardKit

struct DomainAnalyzerTests {
    private static func write(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        return url
    }

    @Test func extractsURLHostnameAndIPFromNoisyBinaryData() throws {
        var data = Data([0x00, 0x01, 0xFF, 0xFE, 0x02])
        data += Data("https://api.example.com/v1/endpoint".utf8)
        data += Data([0x00, 0x00])
        data += Data("analytics.example.net".utf8)
        data += Data([0xFF])
        data += Data("192.168.1.100".utf8)
        data += Data([0x00])

        let url = try Self.write(data)
        defer { try? FileManager.default.removeItem(at: url) }

        let indicators = DomainAnalyzer.extractIndicators(fromBinaryAt: url)
        let byValue = Dictionary(uniqueKeysWithValues: indicators.map { ($0.value, $0) })

        #expect(byValue["https://api.example.com/v1/endpoint"]?.kind == .url)
        #expect(byValue["analytics.example.net"]?.kind == .hostname)
        #expect(byValue["192.168.1.100"]?.kind == .ipAddress)
    }

    @Test func countsOccurrences() throws {
        var data = Data()
        for _ in 0..<3 {
            data += Data("cdn.example.com".utf8)
            data += Data([0x00])
        }
        let url = try Self.write(data)
        defer { try? FileManager.default.removeItem(at: url) }

        let indicators = DomainAnalyzer.extractIndicators(fromBinaryAt: url)
        #expect(indicators.first { $0.value == "cdn.example.com" }?.occurrenceCount == 3)
    }

    @Test func ignoresPlainTextWithNoNetworkShapedStrings() throws {
        let data = Data("Hello, this is just some regular text without any special formatting.".utf8)
        let url = try Self.write(data)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(DomainAnalyzer.extractIndicators(fromBinaryAt: url).isEmpty)
    }

    @Test func doesNotDoubleClassifyIPAddressAsHostname() throws {
        let url = try Self.write(Data("10.0.0.1".utf8))
        defer { try? FileManager.default.removeItem(at: url) }

        let indicators = DomainAnalyzer.extractIndicators(fromBinaryAt: url)
        #expect(indicators.count == 1)
        #expect(indicators.first?.kind == .ipAddress)
    }
}
