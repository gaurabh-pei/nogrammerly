import Foundation
import Testing
import NogrammerlyCore
@testable import Nogrammerly

/// #26: names, places and links in e-mail signatures should not light up as misspellings.
struct SpellingRelaxTests {
    /// A Harper spelling finding at every occurrence of each word in `text`.
    static func findings(_ words: [String], in text: String, title: String = "Spell Check (Harper)", fixes: [String: String] = [:]) -> [WritingSuggestion] {
        let nsText = text as NSString
        return words.flatMap { word -> [WritingSuggestion] in
            var found: [WritingSuggestion] = []
            var search = NSRange(location: 0, length: nsText.length)
            while true {
                let range = nsText.range(of: word, options: [], range: search)
                guard range.location != NSNotFound else { break }
                found.append(WritingSuggestion(kind: .correctness, title: title, explanation: "", original: word,
                                               replacement: fixes[word] ?? "fix", range: range, isSpelling: title == "Spell Check (Harper)"))
                search = NSRange(location: NSMaxRange(range), length: nsText.length - NSMaxRange(range))
            }
            return found
        }
    }

    static func kept(_ suggestions: [WritingSuggestion], in text: String, apple: Set<String> = [], learned: Set<String> = []) -> [String] {
        MacWritingEngine.relaxSpelling(suggestions, in: text, appleAccepts: { apple.contains($0) },
                                       learned: { learned.contains($0) }).map(\.original)
    }

    @Test func capitalizedWordsAppleKnowsAreDropped() {
        let text = "I met Priya at the Karnataka office and recieved the deck from Gaurabh."
        let found = Self.findings(["Priya", "Karnataka", "recieved", "Gaurabh"], in: text)
        // Apple knows Priya and Karnataka; Gaurabh is unknown to both, so it stays. Lowercase typos never consult Apple.
        #expect(Self.kept(found, in: text, apple: ["Priya", "Karnataka", "recieved"]) == ["recieved", "Gaurabh"])
    }

    @Test func contractionFixesSurviveEvenWhenAppleAcceptsTheWord() {
        let text = "Im late and Ill call later."
        let found = Self.findings(["Im", "Ill"], in: text, fixes: ["Im": "I'm", "Ill": "I\u{2019}ll"])
        #expect(Self.kept(found, in: text, apple: ["Im", "Ill"]) == ["Im", "Ill"])
        let shouted = "IM late."
        #expect(Self.kept(Self.findings(["IM"], in: shouted, fixes: ["IM": "I'm"]), in: shouted, apple: ["IM"]) == ["IM"])
    }

    @Test func linksEmailsAndDigitsAreSkipped() {
        let text = "See www.nogrammerly.dev or mail gaurabh@nogrammerly.dev, ref KA560025 or https://example.com/Docz today, Teh."
        let found = Self.findings(["www", "nogrammerly", "gaurabh", "KA560025", "Docz", "Teh"], in: text)
        #expect(Self.kept(found, in: text) == ["Teh"])
    }

    @Test func everythingAfterASignatureDelimiterIsDropped() {
        for delimiter in ["--", "-- ", "------"] {
            let text = "Thanks, see you Tuesdya.\n\n\(delimiter)\nJaime Murillo-Mena\nRevOps lead, recieved"
            var found = Self.findings(["Tuesdya", "Mena", "RevOps", "recieved"], in: text)
            found += Self.findings(["--"], in: text, title: "Dashes (Harper)")
            #expect(Self.kept(found, in: text) == ["Tuesdya"], "delimiter \(delimiter.debugDescription)")
        }
    }

    @Test func dashesInsideALineAreNotADelimiter() {
        let text = "Plan -- ship Fridya.\nThanks"
        #expect(MacWritingEngine.signatureStart(in: text as NSString) == nil)
        #expect(Self.kept(Self.findings(["Fridya"], in: text), in: text) == ["Fridya"])
    }

    @Test func markdownRuleAboveLongTextIsNotASignature() {
        let body = (1...12).map { "Section line \($0) with a typo Fridya." }.joined(separator: "\n")
        let text = "# Notes\n\n---\n\(body)"
        #expect(MacWritingEngine.signatureStart(in: text as NSString) == nil)
        // The standard "--" still counts however much follows it (quoted replies sit under signatures).
        let mail = "Thanks\n--\nJaime\n\n\(body)"
        #expect(MacWritingEngine.signatureStart(in: mail as NSString) == (mail as NSString).range(of: "--").location)
    }

    @Test func sentenceStartAndShortWordsStayFlagged() {
        // "Te" (for "The") is too short to trust Apple; "Por" (for "For") is a word Apple accepts in lowercase too.
        let text = "Te plan is set. Por now, wait. Karnataka is far. We met Priya."
        let found = Self.findings(["Te", "Por", "Karnataka", "Priya"], in: text)
        #expect(Self.kept(found, in: text, apple: ["Te", "Por", "por", "Karnataka", "Priya"]) == ["Te", "Por"])
    }

    @Test func learnedWordsAndCamelCaseAreTrusted() {
        let text = "Ping the revops channel from my iPhone about Gaurabh."
        let found = Self.findings(["revops", "iPhone", "Gaurabh"], in: text)
        #expect(Self.kept(found, in: text, apple: ["iPhone"], learned: ["revops", "Gaurabh"]) == [])
    }

    @Test func digitsOnlyCountInTheWordItself() {
        let text = "A 10-minuts call, see recieved[1] and KA-560025."
        let found = Self.findings(["minuts", "recieved", "KA"], in: text)
        #expect(Self.kept(found, in: text) == ["minuts", "recieved"])
    }

    @Test func missingSpaceAfterAPeriodIsNotADomain() {
        let text = "I recieved.It works, and see \u{1F680}www.nogrammerly.dev too."
        let found = Self.findings(["recieved", "nogrammerly"], in: text)
        #expect(Self.kept(found, in: text) == ["recieved"])
    }

    @Test func onlyRealSignatureDelimitersCount() {
        let cases: [(String, Bool)] = [
            ("--\nJaime", false),                                   // nothing above it
            ("Code:\n    --\nselect 1", false),                     // indented
            ("Notes\n```\n--\n```\nMore", false),                   // inside a code fence
            ("Title\n---\nBody", false),                             // setext heading
            ("---\ntitle: x\n---\nBody", false),                    // front matter
            ("Thanks\n\n------\nJaime\nRevOps", true),             // long dashes after a blank line, short tail
            ("Thanks\n--\nJaime", true),
        ]
        for (text, isSignature) in cases {
            #expect((MacWritingEngine.signatureStart(in: text as NSString) != nil) == isSignature, "\(text.debugDescription)")
        }
    }

    @Test func linkFindingsAreDroppedAtEveryOccurrence() {
        let text = "See www.nogrammerly.dev or mail gaurabh@nogrammerly.dev today."
        let found = Self.findings(["nogrammerly"], in: text)
        #expect(found.count == 2)
        #expect(Self.kept(found, in: text).isEmpty)
    }

    @Test func frontMatterAndNestedFencesAreNotSignatures() {
        let cases = [
            "---\ntitle: Notes\n\n---\nI recieved the deck.",           // closing front matter after a blank line
            "Intro\n````md\n```\n--\n```\n````\nMore text",            // ``` inside a four-backtick fence
        ]
        for text in cases { #expect(MacWritingEngine.signatureStart(in: text as NSString) == nil, "\(text.debugDescription)") }
        // After front matter, a real signature still counts.
        let mail = "---\ntitle: x\n---\nThanks\n--\nJaime"
        #expect(MacWritingEngine.signatureStart(in: mail as NSString) == (mail as NSString).range(of: "\n--\n").location + 1)
    }

    @Test func manyDashLinesStayFast() {
        let text = String(repeating: "Heading\n---\nBody\n", count: 5_000) as NSString
        let start = Date()
        #expect(MacWritingEngine.signatureStart(in: text) == nil)
        #expect(Date().timeIntervalSince(start) < 1)
    }

    @Test func openingQuotesStillStartASentence() {
        let text = "He said: \u{201C}Por now, wait.\u{201D} (Teh plan is set.)"
        let found = Self.findings(["Por", "Teh"], in: text)
        #expect(Self.kept(found, in: text, apple: ["Por", "por", "Teh", "teh"]) == ["Por", "Teh"])
        let leading = "\u{201C}Por now, wait.\u{201D}"
        #expect(Self.kept(Self.findings(["Por"], in: leading), in: leading, apple: ["Por", "por"]) == ["Por"])
    }

    @Test func allCapsTypoNextToAReferenceStays() {
        let text = "See TEH(2) and KA-560025 and 19-KA."
        let found = Self.findings(["TEH", "KA"], in: text)
        #expect(Self.kept(found, in: text) == ["TEH"])
    }

    @Test func mixedCaseDomainsAreLinks() {
        let text = "Book at www.WeWork.com or WeWork.com today."
        #expect(Self.kept(Self.findings(["WeWork"], in: text), in: text).isEmpty)
    }

    @Test func appleSecondaryFindingsAreKeptOutOfSignatureAndLinks() {
        let text = "Tuesdya works.\n\n--\nGaurabh\nwww.nogrammerly.dev"
        let apple = Self.findings(["Tuesdya", "Gaurabh", "nogrammerly"], in: text, title: "Spelling")
            .map { WritingSuggestion(kind: $0.kind, title: $0.title, explanation: "", original: $0.original, replacement: nil, range: $0.range, isSpelling: true) }
        #expect(MacWritingEngine.dropSignatureAndLinkSpelling(apple, in: text).map(\.original) == ["Tuesdya"])
        let link = "Visit www.nogrammerly.dev today, Tuesdya."
        let inLink = Self.findings(["nogrammerly", "Tuesdya"], in: link, title: "Spelling")
            .map { WritingSuggestion(kind: $0.kind, title: $0.title, explanation: "", original: $0.original, replacement: nil, range: $0.range, isSpelling: true) }
        #expect(MacWritingEngine.dropSignatureAndLinkSpelling(inLink, in: link).map(\.original) == ["Tuesdya"])
    }

    @Test func nonHarperFindingsAreUntouched() {
        let text = "Karnataka\n--\nwww.example.com"
        let phrase = WritingSuggestion(kind: .clarity, title: "Wordy phrase", explanation: "", original: "www.example.com",
                                       replacement: nil, range: (text as NSString).range(of: "www.example.com"))
        #expect(Self.kept([phrase], in: text) == ["www.example.com"])
    }
}

@Suite(.serialized, .enabled(if: HarperTestSupport.available))
struct SpellingRelaxIntegrationTests {
    /// The live Harper sidecar on a real signature: the link pieces and everything below the delimiter go away, the
    /// typo in the body stays. (Proper-noun results depend on Apple's lexicon, so they are covered above instead.)
    @Test func signatureFromIssue26() throws {
        let engine = try HarperTestSupport.makeEngine(); defer { engine.stop() }
        let text = "Hi Priya,\n\nI recieved the deck and will review it by Friday.\n\nBest regards,\nGaurabh\nwww.nogrammerly.dev | gaurabh@nogrammerly.dev\n\n--\nJaime Murillo-Mena\nRevOps, Jalisco"
        let raw = try #require(engine.lintPass(text, deadline: HarperTestSupport.patient())).suggestions
        #expect(raw.contains { $0.original == "www" } && raw.contains { $0.original == "Jalisco" }, "Harper 3.2.0 flags these unfiltered")
        let kept = MacWritingEngine.relaxSpelling(raw, in: text, appleAccepts: MacWritingEngine.appleAccepts).map(\.original)
        #expect(kept.contains("recieved"))
        for gone in ["www", "nogrammerly", "--", "Mena", "RevOps", "Jalisco"] { #expect(!kept.contains(gone), "\(gone)") }
    }
}
