import Foundation
import Testing
@testable import Nogrammerly
@testable import NogrammerlyCore

@Suite struct FixAllTests {
    static func fix(_ original: String, _ replacement: String?, at location: Int, length: Int? = nil) -> WritingSuggestion {
        WritingSuggestion(kind: .correctness, title: "t", explanation: "", original: original, replacement: replacement,
                          range: NSRange(location: location, length: length ?? (original as NSString).length))
    }

    /// Applies the fixes the way the app does: last in the text first.
    static func apply(_ fixes: [WritingSuggestion], to text: String) -> String {
        let result = NSMutableString(string: text)
        for fix in fixes.reversed() { result.replaceCharacters(in: fix.range, with: fix.replacement ?? fix.original) }
        return result as String
    }

    @Test func fixesComeBackInTextOrder() {
        let text = "so i didnt know i was late"
        let fixes = [Self.fix("i", "I", at: 16), Self.fix("i", "I", at: 3), Self.fix("didnt", "didn't", at: 5)]
        let chosen = WritingEngine.fixable(fixes, in: text)
        #expect(chosen.map(\.range.location) == [3, 5, 16])
        #expect(Self.apply(chosen, to: text) == "so I didn't know I was late")
    }

    @Test func skipsStaleNoOpAndUnfixable() {
        let text = "teh end"
        let fixes = [Self.fix("teh", "the", at: 0), Self.fix("xyz", "abc", at: 4), Self.fix("end", nil, at: 4),
                     Self.fix("end", "end", at: 4)]
        #expect(WritingEngine.fixable(fixes, in: text).map(\.original) == ["teh"])
    }

    @Test func overlapsKeepTheEarlierAndAdjacentFixesBothApply() {
        let text = "abcdefgh"
        // (0,4) and (2,3) overlap: the earlier wins. (4,2) starts where (0,4) ends: it is kept.
        let fixes = [Self.fix("cde", "X", at: 2), Self.fix("abcd", "Y", at: 0), Self.fix("ef", "Z", at: 4)]
        let chosen = WritingEngine.fixable(fixes, in: text)
        #expect(chosen.map(\.original) == ["abcd", "ef"])
        #expect(Self.apply(chosen, to: text) == "YZgh")
    }

    @Test func sameStartPicksTheShorterWhateverTheInputOrder() {
        let text = "teh the end"
        let short = Self.fix("teh", "the", at: 0), long = Self.fix("teh the", "the", at: 0)
        #expect(WritingEngine.fixable([long, short], in: text).map(\.original) == ["teh"])
        #expect(WritingEngine.fixable([short, long], in: text).map(\.original) == ["teh"])
    }

    @Test func emojiOffsetsAreUTF16() {
        let text = "👋 i didnt"
        let fixes = [Self.fix("i", "I", at: 3), Self.fix("didnt", "didn't", at: 5)]
        #expect(Self.apply(WritingEngine.fixable(fixes, in: text), to: text) == "👋 I didn't")
    }

    @Test func invalidRangesAreSkipped() {
        let text = "end"
        let fixes = [Self.fix("x", "y", at: NSNotFound, length: 1), Self.fix("x", "y", at: -1, length: 1),
                     Self.fix("end", "fin", at: 1, length: 5), Self.fix("x", "y", at: 2, length: Int.max)]
        #expect(WritingEngine.fixable(fixes, in: text).isEmpty)
        #expect(WritingEngine.fixable([], in: "").isEmpty)
    }

    @MainActor @Test func shortcutIsOffByDefault() {
        let defaults = UserDefaults(suiteName: "nogrammerly-fixall-\(UUID().uuidString)")!
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.fixAllShortcut == false)
        preferences.fixAllShortcut = true
        #expect(AppPreferences(defaults: defaults).fixAllShortcut)
    }
}
