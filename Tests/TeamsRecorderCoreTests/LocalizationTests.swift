import Foundation
import Testing

/// The UI strings live in `Resources/Localization/<language>.lproj/Localizable.strings`, with the Dutch text as the key.
struct LocalizationTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func strings(_ language: String) throws -> [String: String] {
        let url = Self.root.appendingPathComponent("Resources/Localization/\(language).lproj/Localizable.strings")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try #require(plist as? [String: String])
    }

    @Test func dutchAndEnglishHaveTheSameKeys() throws {
        let dutch = try strings("nl"), english = try strings("en")
        #expect(!dutch.isEmpty)
        #expect(Set(dutch.keys).subtracting(english.keys).isEmpty, "missing in en")
        #expect(Set(english.keys).subtracting(dutch.keys).isEmpty, "missing in nl")
    }

    @Test func dutchValuesAreTheKeys() throws {
        for (key, value) in try strings("nl") { #expect(key == value) }
    }

    @Test func englishKeepsEveryFormatSpecifier() throws {
        for (key, value) in try strings("en") {
            #expect(specifiers(in: key).sorted() == specifiers(in: value).sorted(), "\(key)")
        }
    }

    private func specifiers(in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|ld|d|@|f|u)")
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }
    }
}
