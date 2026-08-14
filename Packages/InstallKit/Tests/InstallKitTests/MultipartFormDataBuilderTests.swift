import Foundation
import Testing

@testable import InstallKit

@Suite struct MultipartFormDataBuilderTests {
    @Test func producesWellFormedBodyWithFixedBoundary() {
        let result = MultipartFormDataBuilder.build(
            fieldName: "file",
            fileName: "App.ipa",
            fileData: Data("hello ipa bytes".utf8),
            boundary: "TESTBOUNDARY"
        )

        #expect(result.contentType == "multipart/form-data; boundary=TESTBOUNDARY")

        let expected = Data(
            (
                "--TESTBOUNDARY\r\n"
                    + "Content-Disposition: form-data; name=\"file\"; filename=\"App.ipa\"\r\n"
                    + "Content-Type: application/octet-stream\r\n\r\n"
            ).utf8
        )
            + Data("hello ipa bytes".utf8)
            + Data("\r\n--TESTBOUNDARY--\r\n".utf8)

        #expect(result.body == expected)
    }

    @Test func fileBytesSurviveByteForByte() {
        // Non-UTF-8 binary data must come through unmangled — a real risk if the builder ever
        // routed file bytes through a String at any point instead of appending raw Data.
        let binaryData = Data([0x00, 0xFF, 0x10, 0x80, 0x7F, 0xAB])
        let result = MultipartFormDataBuilder.build(fieldName: "file", fileName: "x.ipa", fileData: binaryData, boundary: "B")
        #expect(result.body.range(of: binaryData) != nil)
    }

    @Test func differentCallsGetDifferentDefaultBoundaries() {
        let first = MultipartFormDataBuilder.build(fieldName: "file", fileName: "a.ipa", fileData: Data())
        let second = MultipartFormDataBuilder.build(fieldName: "file", fileName: "a.ipa", fileData: Data())
        #expect(first.contentType != second.contentType)
    }
}
