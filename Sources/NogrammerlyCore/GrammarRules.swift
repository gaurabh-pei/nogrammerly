import Foundation

/// High-confidence grammar patterns that Harper 3.4 and Apple's checker both miss. Each rule matches a narrow,
/// common mistake ("between you and I", "look forward to hear", "I don't need no help") and flags only the words
/// that are wrong. They are deliberately narrow: a missed mistake costs less than a false underline.
enum GrammarRules {
    struct Rule {
        let title: String
        /// Cheap pre-check: the pattern only runs when the text contains one of these (lowercase). Keywords hold no
        /// spaces, so a line break or double space between words can never hide a real match.
        let keywords: [String]
        let pattern: NSRegularExpression
        /// For a match, the range to flag (inside the match) and its fix, or nil to skip the match.
        let fix: (NSTextCheckingResult, NSString) -> (range: NSRange, replacement: String, explanation: String)?
    }

    static func findings(in text: String) -> [WritingSuggestion] {
        guard !text.isEmpty else { return [] }
        let nsText = text as NSString
        // One lowercased copy and literal NSString searches: a case-insensitive String search per keyword re-bridges
        // the whole text each time and costs more than the patterns it is meant to skip.
        let lowered = text.lowercased() as NSString
        var found: [WritingSuggestion] = []
        for rule in rules where rule.keywords.contains(where: { lowered.range(of: $0, options: .literal).location != NSNotFound }) {
            for match in rule.pattern.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
                guard let fix = rule.fix(match, nsText), fix.range.location != NSNotFound,
                      NSMaxRange(fix.range) <= nsText.length else { continue }
                let original = nsText.substring(with: fix.range)
                guard original != fix.replacement,
                      !found.contains(where: { NSIntersectionRange($0.range, fix.range).length > 0 }) else { continue }
                found.append(WritingSuggestion(kind: .correctness, title: rule.title, explanation: fix.explanation,
                                               original: original, replacement: fix.replacement, range: fix.range))
            }
        }
        return found.sorted { $0.range.location < $1.range.location }
    }

    // MARK: Helpers

    private static func regex(_ pattern: String, caseInsensitive: Bool = true) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    /// Group `index` of `match`, or nil when it did not take part.
    private static func group(_ match: NSTextCheckingResult, _ index: Int, _ text: NSString) -> (range: NSRange, text: String)? {
        let range = match.range(at: index)
        return range.location == NSNotFound ? nil : (range, text.substring(with: range))
    }

    /// `replacement` with the capitalization of `original`: all caps stays all caps, a capital first letter stays.
    private static func matchCase(_ original: String, _ replacement: String) -> String {
        let letters = original.filter(\.isLetter)
        if letters.count > 1, letters.allSatisfy(\.isUppercase) { return replacement.uppercased() }
        guard let first = original.first, first.isUppercase else { return replacement }
        return replacement.prefix(1).uppercased() + replacement.dropFirst()
    }

    /// Up to `count` words before `location`, lowercased, nearest last.
    private static func wordsBefore(_ location: Int, in text: NSString, count: Int = 1) -> [String] {
        let head = text.substring(to: location)
        let words = head.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }).map { $0.lowercased() }
        return Array(words.suffix(count))
    }

    /// The text before `location`, lowercased, with trailing whitespace removed.
    private static func headBefore(_ location: Int, in text: NSString) -> String {
        text.substring(to: location).lowercased().replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
    }

    /// A sentence start: the beginning of the text, a line break, or ". ", "! ", "? " before optional spaces.
    private static let sentenceStart = "(?:^|(?<=[.!?]\\s)|(?<=\\n))\\s*"
    /// Not part of a hyphenated word ("no-shows", "left-click", "always-on").
    private static let noHyphen = "(?![-\u{2010}\u{2011}])"

    /// Words that make "did/does" a main verb when they come right before it: "how he did it made sense".
    private static let subjects: Set<String> = ["i", "you", "we", "they", "he", "she", "it", "this", "that", "who", "what", "which"]

    private static let ingForms: [String: String] = [
        "hear": "hearing", "see": "seeing", "speak": "speaking", "receive": "receiving", "connect": "connecting",
        "discuss": "discussing", "learn": "learning", "join": "joining", "collaborate": "collaborating",
        "meet": "meeting", "work": "working", "talk": "talking", "chat": "chatting", "get": "getting",
        "catch": "catching", "read": "reading", "help": "helping", "welcome": "welcoming", "visit": "visiting",
        "partner": "partnering"
    ]
    /// These double as nouns ("partner updates", "help from your team", "work tomorrow"): flagged only before a
    /// word that makes them a verb ("look forward to work with you").
    private static let nounLikeVerbs: Set<String> = ["meet", "work", "talk", "chat", "get", "catch", "read", "help", "welcome", "visit", "partner"]
    private static let clearObjects = "(?:you|your|everyone|everybody|them|him|her|us|it|with|soon|again|back|up)"

    private static let baseForms: [String: String] = [
        // past → base, after "did"
        "knew": "know", "went": "go", "saw": "see", "came": "come", "took": "take", "got": "get", "made": "make",
        "said": "say", "told": "tell", "gave": "give", "wrote": "write", "thought": "think", "bought": "buy",
        "brought": "bring", "ate": "eat", "ran": "run", "spoke": "speak", "sent": "send", "left": "leave",
        "found": "find", "heard": "hear", "met": "meet", "paid": "pay", "sold": "sell", "understood": "understand",
        "began": "begin", "felt": "feel", "kept": "keep",
        // third person → base, after "does"
        "likes": "like", "wants": "want", "needs": "need", "knows": "know", "goes": "go", "has": "have",
        "works": "work", "thinks": "think", "says": "say", "sees": "see", "gets": "get", "makes": "make",
        "takes": "take", "comes": "come", "gives": "give", "uses": "use", "feels": "feel", "seems": "seem",
        "looks": "look", "means": "mean", "lives": "live", "loves": "love", "plays": "play", "runs": "run",
        "sends": "send", "calls": "call", "tells": "tell", "agrees": "agree", "matters": "matter", "helps": "help",
        "starts": "start", "happens": "happen", "applies": "apply", "tries": "try", "cares": "care",
        "includes": "include"
    ]

    private static let subjectForms: [String: String] = ["me": "I", "him": "he", "her": "she", "them": "they", "us": "we", "i": "I"]

    private static let positiveForms: [String: String] = [
        "no": "any", "nothing": "anything", "nobody": "anybody", "no one": "anyone", "nowhere": "anywhere"
    ]

    /// Words after "there is two/three…" that make it an amount or a non-noun: "there is 10 times more traffic",
    /// "there is five minutes left", "there's two as well".
    private static let notCountedNouns: Set<String> = [
        "minutes", "mins", "hours", "hrs", "days", "weeks", "months", "years", "yrs", "seconds", "secs", "ms",
        "milliseconds", "dollars", "bucks", "cents", "pesos", "euros", "pounds", "percent", "miles", "kilometers",
        "meters", "feet", "inches", "lbs", "kilos", "grams", "gigabytes", "megabytes", "terabytes", "kilobytes",
        "bytes", "points", "degrees", "calories", "times", "quarters", "thirds", "halves", "fps", "plus", "less",
        "as", "vs", "versus", "this", "is", "us", "was", "has", "its", "his", "hers", "yours", "ours", "theirs"
    ]

    /// Verbs that read as "forced to" after "made/let me": "made me wait", not "the dress she made me to wear".
    private static let causedVerbs = "(?:wait|go|feel|think|leave|stay|do|work|pay|sign|cry|laugh|smile|stop|change|believe|understand|redo|rewrite|repeat|apologize|apologise|quit|resign|come|move|wonder|realize|realise|question|doubt|reconsider|look|sound|seem|panic|worry|start|restart|rush|miss|lose|hurry|fail|forget|regret)"

    /// After "and I", these start a new clause ("between Monday and I think Wednesday", "to John and I will").
    private static let clauseVerbs: Set<String> = [
        "think", "guess", "mean", "believe", "feel", "would", "will", "am", "was", "were", "have", "had", "can",
        "could", "should", "did", "do", "went", "need", "want", "know", "agree", "also", "just", "both", "hope", "may", "might"
    ]

    // MARK: Rules

    static let rules: [Rule] = [
        // "between you and I" → "between you and me"; "for John and I." → "for John and me." The I is matched
        // case-sensitively. After "between" it may be followed by more words unless they start a new clause; after
        // "for/with/to/from" it must end the phrase ("send it to John and I will check" is fine).
        Rule(title: "Pronoun case", keywords: ["and"], pattern: regex("\\b((?i:between|for|with|to|from))\\s+(?:you|him|her|them|us|\\p{Lu}\\p{Ll}+)\\s+(?i:and)\\s+(I)\\b(?![-/'\u{2019}])", caseInsensitive: false)) { match, text in
            guard let lead = group(match, 1, text), let i = group(match, 2, text) else { return nil }
            let after = text.substring(from: NSMaxRange(i.range))
            let endsPhrase = after.range(of: "^\\s*([.,!?;:)]|$)", options: .regularExpression) != nil
            if lead.text.lowercased() == "between" {
                let next = after.split(whereSeparator: { !$0.isLetter }).first.map { $0.lowercased() } ?? ""
                guard endsPhrase || !clauseVerbs.contains(next) else { return nil }
            } else {
                guard endsPhrase else { return nil }
            }
            return (i.range, "me", "After a preposition, use “me”: “between you and me”, “for John and me”.")
        },
        // "Me and him went" → "He and I went" (sentence start, before a verb).
        Rule(title: "Pronoun case", keywords: ["and"], pattern: regex(sentenceStart + "((Me|Him|Her|Them|Us)\\s+and\\s+(I|me|him|her|them|\\p{Lu}\\p{Ll}+)|(\\p{Lu}\\p{Ll}+|He|She|They)\\s+and\\s+(me))(?=\\s+(?:went|are|were|will|have|had|did|got|can|could|should|need|want|met|talked|spoke|agree|agreed|think|thought|decided|came)\\b" + noHyphen + ")", caseInsensitive: false)) { match, text in
            guard let whole = group(match, 1, text),
                  let first = group(match, 2, text) ?? group(match, 4, text),
                  let second = group(match, 3, text) ?? group(match, 5, text) else { return nil }
            let a = subjectForms[first.text.lowercased()] ?? first.text, b = subjectForms[second.text.lowercased()] ?? second.text
            guard a.lowercased() != b.lowercased() else { return nil }
            // "I" goes last: "Me and John" → "John and I".
            let fixed = matchCase(whole.text, a == "I" ? "\(b) and I" : "\(a) and \(b)")
            return (whole.range, fixed, "Use the subject forms before a verb: “\(fixed)”.")
        },
        // "Please advice" → "Please advise" (not "your kindly advice").
        Rule(title: "Advise or advice", keywords: ["advice"], pattern: regex("\\b(?:please|kindly)\\s+(advice)\\b" + noHyphen)) { match, text in
            guard let word = group(match, 1, text),
                  !["my", "your", "his", "her", "their", "our", "some", "any", "the", "a", "for"].contains(wordsBefore(match.range.location, in: text).last ?? "") else { return nil }
            return (word.range, matchCase(word.text, "advise"), "“Advise” is the verb; “advice” is the noun.")
        },
        // "look forward to hear" → "look forward to hearing".
        Rule(title: "Look forward to + -ing", keywords: ["forward"], pattern: regex("\\blook(?:s|ed|ing)?\\s+forward\\s+to\\s+(\\p{L}+)\\b" + noHyphen + "(\\s+" + clearObjects + "\\b)?")) { match, text in
            guard let verb = group(match, 1, text), let ing = ingForms[verb.text.lowercased()] else { return nil }
            if nounLikeVerbs.contains(verb.text.lowercased()), group(match, 2, text) == nil { return nil }
            return (verb.range, matchCase(verb.text, ing), "After “look forward to”, use the -ing form: “look forward to \(ing)”.")
        },
        // "I seen it" → "I saw it" (not "have you seen", "were you seen", "what've you seen", "have any of you seen").
        Rule(title: "Seen or saw", keywords: ["seen"], pattern: regex("\\b(?:I|you|we|they|he|she)\\s+(seen)\\b" + noHyphen)) { match, text in
            guard let seen = group(match, 1, text) else { return nil }
            let before = wordsBefore(match.range.location, in: text, count: 4)
            let helpers: Set<String> = ["have", "has", "had", "haven't", "hasn't", "hadn't", "haven’t", "hasn’t", "hadn’t",
                                        "am", "is", "are", "was", "were", "be", "been", "being", "of", "and", "or"]
            if let last = before.last, helpers.contains(last) || ["'ve", "’ve", "'s", "’s", "'d", "’d"].contains(where: { last.hasSuffix($0) }) { return nil }
            if before.contains(where: { ["have", "has", "had"].contains($0) }) { return nil }
            return (seen.range, matchCase(seen.text, "saw"), "“Seen” needs “have”: “I saw it” or “I've seen it”.")
        },
        // "If I was you" → "If I were you".
        Rule(title: "If I were you", keywords: ["was"], pattern: regex("\\bif\\s+I\\s+(was)\\s+you\\b" + noHyphen)) { match, text in
            guard let was = group(match, 1, text) else { return nil }
            return (was.range, matchCase(was.text, "were"), "Use “were” for something that isn't true: “if I were you”.")
        },
        // "can't hardly" → "can hardly".
        Rule(title: "Double negative", keywords: ["hardly", "barely", "scarcely"], pattern: regex("\\b(can't|can’t|cannot|couldn't|couldn’t)\\s+(?:hardly|barely|scarcely)\\b")) { match, text in
            guard let modal = group(match, 1, text) else { return nil }
            let positive = modal.text.lowercased().hasPrefix("could") ? "could" : "can"
            return (modal.range, matchCase(modal.text, positive), "“Hardly” is already negative: “\(positive) hardly”.")
        },
        // "don't need no help" → "don't need any help"; "didn't do nothing" → "didn't do anything".
        // Lowercase "no"/"nothing" only, so "No. 3", "no-shows" and the "Nothing" phone stay.
        Rule(title: "Double negative", keywords: ["n't", "n’t"], pattern: regex("\\b(?i:don't|don’t|doesn't|doesn’t|didn't|didn’t|won't|won’t|wouldn't|wouldn’t|ain't|ain’t|isn't|isn’t|wasn't|wasn’t|haven't|haven’t|hasn't|hasn’t)\\s+(?:(?i:need|have|want|got)\\s+(no)\\b(?![-.\u{2010}\u{2011}])|(?i:need|have|want|got|get|know|see|do|hear|find|tell|did)\\s+(nothing|nobody|no one|nowhere)\\b" + noHyphen + ")", caseInsensitive: false)) { match, text in
            guard let negative = group(match, 1, text) ?? group(match, 2, text), let positive = positiveForms[negative.text] else { return nil }
            return (negative.range, positive, "Two negatives cancel out. Use “\(positive)”.")
        },
        // "There is three reasons" → "There are three reasons" (not amounts: "there is five minutes left").
        Rule(title: "There is or there are", keywords: ["there"], pattern: regex("\\b(there\\s+is|there\\s+was|there's|there’s)\\s+(?:two|three|four|five|six|seven|eight|nine|ten|several|many|[2-9]|\\d{2,})\\s+(\\p{L}+s)\\b" + noHyphen)) { match, text in
            guard let verb = group(match, 1, text), let noun = group(match, 2, text),
                  !notCountedNouns.contains(noun.text.lowercased()), noun.text.count > 3 else { return nil }
            let past = verb.text.lowercased().hasSuffix("was")
            return (verb.range, matchCase(verb.text, past ? "there were" : "there are"), "The noun is plural, so use “\(past ? "were" : "are")”.")
        },
        // "made me to wait" → "made me wait" (only verbs that read as "forced to"; lowercase "us", not "US to EU").
        Rule(title: "Make or let + verb", keywords: ["made", "make", "let"], pattern: regex("\\b(?i:made|make|makes|making|let|lets|letting)\\s+(?:(?i:me|him|her|them|you|everyone|everybody)|us)\\s+((?i:to)\\s+((?i:" + causedVerbs + ")))\\b" + noHyphen, caseInsensitive: false)) { match, text in
            guard let toVerb = group(match, 1, text), let verb = group(match, 2, text) else { return nil }
            return (toVerb.range, verb.text, "After “make” or “let”, drop “to”: “made me \(verb.text)”.")
        },
        // "Your welcome." → "You're welcome." (not "your warmth, your welcome, and your kindness").
        Rule(title: "Your or you're", keywords: ["welcome"], pattern: regex("(?:^|(?<=[.!?]\\s)|(?<=\\n))\\s*(your)\\s+welcome\\b(?=\\s*[.!]|\\s*$|\\s*,(?!\\s*and\\b)|\\s+to\\s+(?:join|use|come|stay|ask|call|reach|bring|attend|try|contact|stop|share)\\b)")) { match, text in
            guard let your = group(match, 1, text) else { return nil }
            return (your.range, matchCase(your.text, "you're"), "“You're” means “you are”: “you're welcome”.")
        },
        // "I think your right" → "I think you're right" (not "your left and your right", "your right to vote").
        Rule(title: "Your or you're", keywords: ["right", "wrong", "correct"], pattern: regex("\\b(?:think|guess|believe|maybe|probably|sure|hope|if|so|ok|okay|yeah|yes)\\s+(your)\\s+(?:right|wrong|correct)\\b(?=\\s*[.!?,]|\\s*$|\\s+about\\b)|(?:^|(?<=[.!?]\\s)|(?<=\\n))\\s*(your)\\s+(?:right|wrong|correct)\\s+about\\b")) { match, text in
            guard let your = group(match, 1, text) ?? group(match, 2, text) else { return nil }
            return (your.range, matchCase(your.text, "you're"), "“You're” means “you are”: “you're right”.")
        },
        // "Did you went" / "didn't knew" → base form. Skipped when "did" is the main verb: "how he did it made sense".
        Rule(title: "Verb after did", keywords: ["did"], pattern: regex("\\b(?:(didn't|didn’t|did\\s+not)\\s+(?:(?:I|you|we|they|he|she|it)\\s+)?|(did)\\s+(?:I|you|we|they|he|she|it)\\s+)(\\p{L}+)\\b" + noHyphen)) { match, text in
            guard let verb = group(match, 3, text), let base = baseForms[verb.text.lowercased()],
                  !verb.text.lowercased().hasSuffix("s") else { return nil }
            if let did = group(match, 2, text), subjects.contains(wordsBefore(did.range.location, in: text).last ?? "") { return nil }
            return (verb.range, matchCase(verb.text, base), "After “did”, use the base form: “\(base)”.")
        },
        // "Does she likes" / "doesn't knows" → base form. Skipped when "does" is the main verb: "how it does this works".
        Rule(title: "Verb after does", keywords: ["does"], pattern: regex("\\b(?:(doesn't|doesn’t|does\\s+not)\\s+(?:(?:he|she|it|this|that)\\s+)?|(does)\\s+(?:he|she|it|this|that)\\s+)(\\p{L}+)\\b" + noHyphen)) { match, text in
            guard let verb = group(match, 3, text), verb.text.lowercased().hasSuffix("s"), let base = baseForms[verb.text.lowercased()] else { return nil }
            if let does = group(match, 2, text), subjects.contains(wordsBefore(does.range.location, in: text).last ?? "") { return nil }
            return (verb.range, matchCase(verb.text, base), "After “does”, use the base form: “\(base)”.")
        },
        // "less reps" → "fewer reps" (countable nouns only; not "more or less", "much less", "more/less").
        // Words that are also verbs ("less leads to", "calls for") and durations ("less days") are left out.
        Rule(title: "Fewer or less", keywords: ["less"], pattern: regex("\\b(less)\\s+(?:people|reps|items|employees|mistakes|errors|meetings|emails|customers|deals|words|cars|things|options|issues|problems|questions|steps|users|accounts|tickets|clicks|visits|jobs|books|students|members)\\b" + noHyphen, caseInsensitive: false)) { match, text in
            guard let less = group(match, 1, text) else { return nil }
            let head = headBefore(match.range.location, in: text)
            for blocker in ["or", "no", "much", "/"] where head == blocker || head.hasSuffix(" " + blocker) || (blocker == "/" && head.hasSuffix("/")) { return nil }
            return (less.range, "fewer", "Use “fewer” for things you can count.")
        },
        // "Their are three accounts" → "There are three accounts" at the start of a sentence.
        Rule(title: "Their or there", keywords: ["their"], pattern: regex(sentenceStart + "(Their)\\s+(?:is|are|was|were|will\\s+be|has\\s+been|have\\s+been)\\b", caseInsensitive: false)) { match, text in
            guard let their = group(match, 1, text) else { return nil }
            return (their.range, "There", "“There is/are” points to something; “their” means “belonging to them”.")
        },
        // "Its going to be" → "It's going to be" at the start of a sentence ("Its true value", "Its own team" stay).
        Rule(title: "Its or it's", keywords: ["its"], pattern: regex(sentenceStart + "(Its)\\s+(?:been|not|gonna|already|probably|going\\s+to|getting)\\b" + noHyphen, caseInsensitive: false)) { match, text in
            guard let its = group(match, 1, text) else { return nil }
            return (its.range, "It's", "“It's” means “it is” or “it has”; “its” means “belonging to it”.")
        },
        // "Lets go" → "Let's go" at the start of a sentence (capital L only: "the app\nlets go of the lock" stays).
        Rule(title: "Lets or let's", keywords: ["lets"], pattern: regex(sentenceStart + "(Lets)\\s+(?:go|do|meet|try|get|see|start|talk|discuss|schedule|chat|plan|review|catch|hop|connect|keep|make|take|grab|move|focus|work|circle|sync|regroup|aim|wait)\\b" + noHyphen, caseInsensitive: false)) { match, text in
            guard let lets = group(match, 1, text) else { return nil }
            return (lets.range, "Let's", "“Let's” is short for “let us”.")
        }
    ]
}
