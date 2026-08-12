import Foundation

/// Static extraction of URL/hostname/IP-shaped strings from a binary — spec item 12. A string
/// embedded in a binary is not proof the app ever contacts it — every result here is a "static
/// indicator," never a "contacted host," and callers must preserve that framing.
public enum DomainAnalyzer {
    private static let minimumStringLength = 6
    /// Sanity bound against pathologically string-dense input — no real binary needs more than
    /// this many candidate strings considered.
    private static let maximumStringsScanned = 200_000

    private static let urlPattern = #"^[a-zA-Z][a-zA-Z0-9+.-]*://\S+$"#
    private static let ipv4Pattern = #"^(\d{1,3}\.){3}\d{1,3}$"#
    private static let hostnamePattern = #"^(?=.{4,253}$)([a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$"#

    public static func extractIndicators(fromBinaryAt url: URL) -> [NetworkIndicator] {
        guard let data = try? Data(contentsOf: url) else { return [] }

        var counts: [String: (kind: NetworkIndicator.Kind, count: Int)] = [:]
        for string in extractPrintableStrings(from: data) {
            guard let kind = classify(string) else { continue }
            counts[string, default: (kind, 0)].count += 1
        }

        return counts
            .map { NetworkIndicator(kind: $0.value.kind, value: $0.key, occurrenceCount: $0.value.count) }
            .sorted { $0.value < $1.value }
    }

    private static func extractPrintableStrings(from data: Data) -> [String] {
        var strings: [String] = []
        var current: [UInt8] = []
        current.reserveCapacity(64)

        for byte in data {
            if byte >= 0x20, byte < 0x7F {
                current.append(byte)
            } else {
                flush(&current, into: &strings)
                if strings.count >= maximumStringsScanned { return strings }
            }
        }
        flush(&current, into: &strings)
        return strings
    }

    private static func flush(_ current: inout [UInt8], into strings: inout [String]) {
        defer { current.removeAll(keepingCapacity: true) }
        guard current.count >= minimumStringLength else { return }
        strings.append(String(decoding: current, as: UTF8.self))
    }

    private static func classify(_ string: String) -> NetworkIndicator.Kind? {
        if string.range(of: urlPattern, options: .regularExpression) != nil {
            return .url
        }
        if string.range(of: ipv4Pattern, options: .regularExpression) != nil, isPlausibleIPv4(string) {
            return .ipAddress
        }
        if string.range(of: hostnamePattern, options: .regularExpression) != nil {
            return .hostname
        }
        return nil
    }

    private static func isPlausibleIPv4(_ string: String) -> Bool {
        string.split(separator: ".").allSatisfy { component in
            guard let value = Int(component) else { return false }
            return value >= 0 && value <= 255
        }
    }
}
