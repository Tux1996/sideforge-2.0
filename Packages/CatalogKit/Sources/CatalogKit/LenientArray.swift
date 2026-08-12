import Foundation

/// Decodes each element of a JSON array independently, silently dropping ones that fail rather
/// than failing the whole array. Real-world source feeds occasionally have one malformed or
/// incomplete app entry — that shouldn't blank out every other app in an otherwise-good feed.
///
/// The naive version of this — `try? container.decode(Element.self)` inside a `while
/// !container.isAtEnd` loop — infinite-loops: confirmed empirically that `JSONDecoder`'s
/// unkeyed container does **not** advance its cursor when `decode(_:)` throws, so a failed
/// element gets retried forever. The fix is `FailableElement`, a wrapper whose own `init(from:)`
/// never throws (it catches the underlying decode error itself) — decoding *that* type always
/// succeeds from the container's point of view, which is what actually advances the cursor.
struct LenientArray<Element: Decodable>: Decodable {
    let elements: [Element]

    private struct FailableElement: Decodable {
        let value: Element?

        init(from decoder: Decoder) throws {
            value = try? Element(from: decoder)
        }
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let value = try container.decode(FailableElement.self).value {
                result.append(value)
            }
        }
        elements = result
    }
}
