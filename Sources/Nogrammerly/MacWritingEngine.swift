import AppKit
import NogrammerlyCore

/// The Mac app's checker: Harper (bundled harper-ls) when it is available, otherwise the shared `WritingEngine`
/// with the system dictionary. It lives in the Mac target, not NogrammerlyCore, because Harper is a spawned
/// process that only exists on macOS; Core stays the same for the iOS app and keyboard.
enum MacWritingEngine {
    private static let appleSecondary = ProcessInfo.processInfo.environment["NOGRAMMERLY_APPLE_SECONDARY"] == "1"
        || UserDefaults.standard.bool(forKey: "NogrammerlyAppleSecondary")

    /// How long the main thread waits for Harper. A warm keystroke takes about 14 ms; a pass that needs longer (a
    /// large paste, every chunk new) shows the Apple checker's results at once and Harper finishes in the background.
    static let mainThreadBudget: TimeInterval = 0.15

    /// The main-thread entry point (the editor and Everywhere mode poll): waits at most `mainThreadBudget`.
    static func analyze(_ text: String) -> WritingAnalysis {
        analyze(text, harper: HarperEngine.shared, budget: mainThreadBudget)
    }

    /// `harper` nil means the Apple checker (NOGRAMMERLY_ENGINE=apple, or harper-ls not bundled). A lint that
    /// fails or is not ready also falls back to the Apple checker. With a `budget`, a lint that misses it (or finds
    /// another lint running) falls back at once and hands the text to `catchUp(_:)`; without one it waits up to 1 s.
    static func analyze(_ text: String, harper: HarperEngine?, budget: TimeInterval? = nil) -> WritingAnalysis {
        guard let harper else { return WritingEngine.analyze(text) }
        let pass = budget.map { harper.lintPass(text, deadline: Date(timeIntervalSinceNow: $0), waitForLock: false) } ?? harper.lintPass(text)
        // A miss, or a pass whose fixes did not all arrive, is finished in the background; the findings that did
        // arrive are shown now.
        if budget != nil, pass?.complete != true { harper.catchUp(text) }
        guard let found = pass?.suggestions else { return WritingEngine.analyze(text) }
        // Harper is primary; the local phrase rules fill in what it does not cover ("utilize", "I think").
        // NOGRAMMERLY_APPLE_SECONDARY=1 also merges the Apple checker behind both.
        let kept = relaxSpelling(found, in: text, appleAccepts: appleAccepts)
        let analysis = WritingEngine.analyze(text, primary: preferAppleCorrections(kept, in: text), systemChecker: appleSecondary)
        guard appleSecondary else { return analysis }
        // The Apple checker runs over the whole text, so keep it from re-flagging the signature and links too.
        return WritingAnalysis(suggestions: dropSignatureAndLinkSpelling(analysis.suggestions, in: text),
                               words: analysis.words, readability: analysis.readability, tone: analysis.tone)
    }

    /// Spelling findings from any checker that sit below the signature or inside a URL, e-mail address or domain.
    static func dropSignatureAndLinkSpelling(_ suggestions: [WritingSuggestion], in text: String) -> [WritingSuggestion] {
        let nsText = text as NSString
        let signature = signatureStart(in: nsText)
        return suggestions.filter { suggestion in
            guard suggestion.isSpelling, suggestion.range.location != NSNotFound, NSMaxRange(suggestion.range) <= nsText.length else { return true }
            if let signature, suggestion.range.location >= signature { return false }
            let (token, tokenStart) = surroundingToken(of: suggestion.range, in: nsText)
            return !isInsideLink(NSRange(location: suggestion.range.location - tokenStart, length: suggestion.range.length), of: token)
        }
    }

    /// Harper's dictionary has few names and places, so an e-mail signature lights up red ("Karnataka", "WeWork",
    /// "Nagar"; #26). Drops the Harper findings a person would not want:
    /// - everything below a signature delimiter, and the delimiter itself (see `signatureStart(in:)`);
    /// - spelling findings inside a URL, e-mail address or domain ("www", "nogrammerly" in www.nogrammerly.dev),
    ///   words with a digit ("KA560025"), and all-caps codes joined to digits ("KA" in "KA-560025", not "TEH(2)");
    /// - words the user taught macOS (Learn Spelling), in any case;
    /// - capitalized or camel-case spelling findings of three or more letters that Apple's checker accepts. Apple's
    ///   lexicon knows far more proper nouns, so a name stays flagged only when both checkers reject it. At the start
    ///   of a sentence a word is dropped only when Apple accepts it capitalized but not in lowercase (a proper noun),
    ///   so typos that happen to be capitalized there stay. Contraction fixes ("Im" → "I'm") are always kept.
    static func relaxSpelling(_ suggestions: [WritingSuggestion], in text: String,
                              appleAccepts: (String) -> Bool,
                              learned: (String) -> Bool = { NSSpellChecker.shared.hasLearnedWord($0) }) -> [WritingSuggestion] {
        guard suggestions.contains(where: { $0.title.hasSuffix("(Harper)") }) else { return suggestions }
        let nsText = text as NSString
        let signature = signatureStart(in: nsText)
        return suggestions.filter { suggestion in
            guard suggestion.title.hasSuffix("(Harper)") else { return true }
            if let signature, suggestion.range.location >= signature { return false }
            guard suggestion.isSpelling, suggestion.range.location != NSNotFound, NSMaxRange(suggestion.range) <= nsText.length else { return true }
            let word = suggestion.original
            let (token, tokenStart) = surroundingToken(of: suggestion.range, in: nsText)
            if word.rangeOfCharacter(from: .decimalDigits) != nil { return false }
            if word.count >= 2, word.allSatisfy(\.isUppercase), isJoinedToDigits(suggestion.range, in: nsText) { return false }
            if isInsideLink(NSRange(location: suggestion.range.location - tokenStart, length: suggestion.range.length), of: token) { return false }
            if let fix = suggestion.replacement, isContractionFix(word, fix) { return true }
            if learned(word) { return false }
            let scalars = Array(word.unicodeScalars)
            guard scalars.count >= 3 else { return true }
            let camel = scalars.dropFirst().contains { CharacterSet.uppercaseLetters.contains($0) } && !word.allSatisfy(\.isUppercase)
            guard CharacterSet.uppercaseLetters.contains(scalars[0]) || camel else { return true }
            if !camel, startsSentence(at: suggestion.range.location, in: nsText) {
                return !(appleAccepts(word) && !appleAccepts(word.lowercased()))
            }
            return !appleAccepts(word)
        }
    }

    /// Most lines a longer dash line ("------") may have under it and still count as a signature delimiter.
    static let signatureMaxLines = 8

    /// UTF-16 offset where an e-mail signature starts, or nil. A delimiter is a line of dashes that starts at the left
    /// margin, sits below some text, outside a code fence and outside front matter. The standard `--` (or `-- `)
    /// always counts. A longer dash line counts only after a blank line and with at most `signatureMaxLines` non-empty
    /// lines under it, so a Markdown `---` (a setext heading, a section break in a long note) does not. One pass.
    static func signatureStart(in text: NSString) -> Int? {
        var lines: [(text: String, location: Int)] = []
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: [.byLines]) { line, range, _, _ in
            lines.append((line ?? "", range.location))
        }
        func isBlank(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).isEmpty }
        func dashLine(_ line: String) -> Int {
            let trimmed = line.reversed().drop(while: { $0 == " " || $0 == "\t" })
            return trimmed.count >= 2 && trimmed.allSatisfy({ $0 == "-" }) ? trimmed.count : 0
        }
        // Non-empty lines below each line, counted once from the end.
        var below = [Int](repeating: 0, count: lines.count)
        var count = 0
        for index in lines.indices.reversed() { below[index] = count; if !isBlank(lines[index].text) { count += 1 } }
        var start = 0
        // YAML front matter: a first line of exactly "---" up to the next "---" or "..." line.
        if let first = lines.first, first.text.trimmingCharacters(in: .whitespaces) == "---",
           let close = lines.indices.dropFirst().first(where: { ["---", "..."].contains(lines[$0].text.trimmingCharacters(in: .whitespaces)) }) {
            start = close + 1
        }
        var fence = 0, textAbove = start > 0
        for index in lines.indices.dropFirst(start) {
            let line = lines[index].text
            let leading = line.drop(while: { $0 == " " })
            let ticks = leading.prefix(while: { $0 == "`" }).count
            if ticks >= 3 {
                // CommonMark: a fence closes only with at least as many backticks and nothing after them.
                if fence == 0 { fence = ticks } else if ticks >= fence, leading.dropFirst(ticks).allSatisfy(\.isWhitespace) { fence = 0 }
                textAbove = true
                continue
            }
            if fence > 0 { continue }
            let dashes = dashLine(line)
            guard dashes > 0 else { if !isBlank(line) { textAbove = true }; continue }
            guard textAbove else { continue }
            if dashes == 2 { return lines[index].location }
            if index > 0, isBlank(lines[index - 1].text), below[index] <= signatureMaxLines { return lines[index].location }
        }
        return nil
    }

    /// Whether the word at `location` opens a sentence: only spaces and opening quotes or brackets (“Por, (Teh, ¿Que)
    /// separate it from the start of the text, a line break, sentence-ending punctuation, or a colon before a quote.
    static func startsSentence(at location: Int, in text: NSString) -> Bool {
        let spaces: Set<unichar> = [0x20, 0x09]
        let openers: Set<unichar> = [0x22, 0x27, 0x28, 0x5B, 0x7B, 0x2018, 0x201C, 0x00BF, 0x00A1, 0x00AB]
        var index = location, opened = false
        while index > 0 {
            let unit = text.character(at: index - 1)
            if spaces.contains(unit) { index -= 1; continue }
            if openers.contains(unit) { opened = true; index -= 1; continue }
            // A closing quote or bracket after the end of a sentence: wait.” (Teh
            if [0x22, 0x27, 0x29, 0x5D, 0x7D, 0x2019, 0x201D, 0x00BB].contains(unit), index >= 2,
               [0x2E, 0x21, 0x3F].contains(text.character(at: index - 2)) { return true }
            // A quote opened after a colon starts a sentence too: He said: “Por now.”
            return [0x0A, 0x0D, 0x2E, 0x21, 0x3F, 0x2028, 0x2029].contains(unit) || (opened && unit == 0x3A)
        }
        return true
    }

    /// The whitespace-delimited token around a range (a finding for "nogrammerly" sits inside www.nogrammerly.dev)
    /// and its UTF-16 offset. Searches with NSString so surrogate pairs (emoji) are not mistaken for breaks.
    static func surroundingToken(of range: NSRange, in text: NSString) -> (token: String, start: Int) {
        let breaks = CharacterSet.whitespacesAndNewlines
        let left = text.rangeOfCharacter(from: breaks, options: .backwards, range: NSRange(location: 0, length: range.location))
        let start = left.location == NSNotFound ? 0 : NSMaxRange(left)
        let tail = NSMaxRange(range)
        let right = text.rangeOfCharacter(from: breaks, options: [], range: NSRange(location: tail, length: text.length - tail))
        let end = right.location == NSNotFound ? text.length : right.location
        return (text.substring(with: NSRange(location: start, length: end - start)), start)
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    /// "recieved.It", "end.Next": a missing space after a period, not a domain, even though .it and .next are TLDs.
    /// Only a two-part bare "word.Word" reads that way; www.WeWork.com and WeWork.com stay links.
    private static let missingSpace = try? NSRegularExpression(pattern: "^\\p{L}*\\p{Ll}\\.\\p{Lu}\\p{L}*$")

    /// Whether `range` (within `token`) lies inside a URL, e-mail address or bare domain the token contains.
    static func isInsideLink(_ range: NSRange, of token: String) -> Bool {
        guard token.contains(".") || token.contains("@") || token.contains("://"), let linkDetector else { return false }
        let nsToken = token as NSString
        for match in linkDetector.matches(in: token, options: [], range: NSRange(location: 0, length: nsToken.length))
        where NSLocationInRange(range.location, match.range) && NSMaxRange(range) <= NSMaxRange(match.range) {
            let link = nsToken.substring(with: match.range)
            let bareDomain = !link.contains("://") && !link.contains("@")
            if bareDomain, let missingSpace, missingSpace.firstMatch(in: link, range: NSRange(location: 0, length: (link as NSString).length)) != nil { continue }
            return true
        }
        return false
    }

    /// Whether the word at `range` is joined to digits, directly or by a hyphen ("KA560025", "KA-560025", "19-KA").
    static func isJoinedToDigits(_ range: NSRange, in text: NSString) -> Bool {
        func isDigit(_ index: Int) -> Bool { index >= 0 && index < text.length && (0x30...0x39).contains(text.character(at: index)) }
        func isHyphen(_ index: Int) -> Bool { index >= 0 && index < text.length && text.character(at: index) == 0x2D }
        let after = NSMaxRange(range), before = range.location - 1
        return isDigit(after) || (isHyphen(after) && isDigit(after + 1)) || isDigit(before) || (isHyphen(before) && isDigit(before - 1))
    }

    /// "Im" → "I'm", "ILL" → "I'll": the fix only adds apostrophes (letter case aside).
    static func isContractionFix(_ word: String, _ fix: String) -> Bool {
        let apostrophes: Set<Character> = ["'", "\u{2019}"]
        return fix.contains(where: apostrophes.contains)
            && fix.filter { !apostrophes.contains($0) }.caseInsensitiveCompare(word) == .orderedSame
    }

    /// Harper decides well what is misspelled, but Apple's checker usually picks the better word ("acess" → "access",
    /// not "ace's"; "wenesday" → "Wednesday", not "weekday"). For a Harper spelling finding that Apple also considers
    /// misspelled, use Apple's correction and keep Harper's as an alternative. Words Apple accepts keep Harper's fix.
    static func preferAppleCorrections(_ suggestions: [WritingSuggestion], in text: String) -> [WritingSuggestion] {
        let nsText = text as NSString
        return suggestions.map { suggestion in
            guard suggestion.isSpelling, suggestion.title.hasSuffix("(Harper)"), NSMaxRange(suggestion.range) <= nsText.length,
                  let apple = appleCorrection(for: suggestion.original),
                  apple != suggestion.original, apple != suggestion.replacement else { return suggestion }
            let message = suggestion.explanation.components(separatedBy: " Replace with ").first ?? suggestion.explanation
            return WritingSuggestion(kind: suggestion.kind, title: suggestion.title,
                                     explanation: HarperMapper.explanation(message, replacement: apple, alternatives: [suggestion.replacement].compactMap { $0 }),
                                     original: suggestion.original, replacement: apple, range: suggestion.range, isSpelling: true)
        }
    }

    private static let spellTag = NSSpellChecker.uniqueSpellDocumentTag()
    private static let correctionLock = NSLock()
    nonisolated(unsafe) private static var corrections: [String: String?] = [:]
    nonisolated(unsafe) private static var accepted: [String: Bool] = [:]

    /// Whether Apple's checker (its dictionary plus the words the user taught macOS) accepts a word. Cached per word
    /// and language like `appleCorrection(for:)`, since every keystroke re-checks every finding in the field.
    static func appleAccepts(_ word: String) -> Bool {
        let checker = NSSpellChecker.shared
        let language = checker.language()
        let key = language + "|" + word
        correctionLock.lock()
        if let cached = accepted[key] { correctionLock.unlock(); return cached }
        correctionLock.unlock()
        var count = 0
        let answer = checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false,
                                           inSpellDocumentWithTag: spellTag, wordCount: &count).location == NSNotFound
        correctionLock.lock()
        if accepted.count > 4_000 { accepted.removeAll() }
        accepted[key] = answer
        correctionLock.unlock()
        return answer
    }

    /// Apple's correction for a word it considers misspelled, or nil (also when it accepts the word). Cached per
    /// word and language, because every keystroke re-checks every misspelling in the field while Harper's own
    /// results come from its chunk cache; without this a 20,000-character field pays ~80 ms per keystroke.
    static func appleCorrection(for word: String) -> String? {
        let checker = NSSpellChecker.shared
        let key = checker.language() + "|" + word
        correctionLock.lock()
        if let cached = corrections[key] { correctionLock.unlock(); return cached }
        correctionLock.unlock()
        let range = NSRange(location: 0, length: (word as NSString).length)
        var answer: String?
        if checker.checkSpelling(of: word, startingAt: 0).location != NSNotFound {
            answer = checker.correction(forWordRange: range, in: word, language: checker.language(), inSpellDocumentWithTag: spellTag)
                ?? checker.guesses(forWordRange: range, in: word, language: nil, inSpellDocumentWithTag: spellTag)?.first
        }
        correctionLock.lock()
        if corrections.count > 4_000 { corrections.removeAll() }
        corrections[key] = .some(answer)
        correctionLock.unlock()
        return answer
    }
}
