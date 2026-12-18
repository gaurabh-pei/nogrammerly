import Foundation
import Testing
@testable import NogrammerlyCore

@Suite struct GrammarRulesTests {
    /// The text with every grammar-rule fix applied.
    static func fixed(_ text: String) -> String {
        let result = NSMutableString(string: text)
        for finding in GrammarRules.findings(in: text).sorted(by: { $0.range.location > $1.range.location }) {
            result.replaceCharacters(in: finding.range, with: finding.replacement ?? finding.original)
        }
        return result as String
    }

    static func flags(_ text: String) -> [String] { GrammarRules.findings(in: text).map(\.original) }

    @Test(arguments: [
        ("Between you and I, the deal is lost.", "Between you and me, the deal is lost."),
        ("Send the file to John and I.", "Send the file to John and me."),
        ("Me and him went to the meeting.", "He and I went to the meeting."),
        ("Him and me will handle it.", "He and I will handle it."),
        ("Me and John went early.", "John and I went early."),
        ("Please advice on next steps.", "Please advise on next steps."),
        ("I look forward to hear from you.", "I look forward to hearing from you."),
        ("Looking forward to meet you!", "Looking forward to meeting you!"),
        ("I seen the report yesterday.", "I saw the report yesterday."),
        ("If I was you, I would wait.", "If I were you, I would wait."),
        ("We can't hardly wait.", "We can hardly wait."),
        ("I don't need no help.", "I don't need any help."),
        ("He didn't do nothing wrong.", "He didn't do anything wrong."),
        ("There is three reasons for the delay.", "There are three reasons for the delay."),
        ("There was 12 deals in Q3.", "There were 12 deals in Q3."),
        ("She made me to wait.", "She made me wait."),
        ("Your welcome to join the call.", "You're welcome to join the call."),
        ("Thanks! Your welcome.", "Thanks! You're welcome."),
        ("I think your right about the forecast.", "I think you're right about the forecast."),
        ("Did you went to the meeting?", "Did you go to the meeting?"),
        ("He didn't knew about it.", "He didn't know about it."),
        ("Does she likes the plan?", "Does she like the plan?"),
        ("It doesn't matters.", "It doesn't matter."),
        ("We have less reps this year.", "We have fewer reps this year."),
        ("Lets go to lunch.", "Let's go to lunch."),
        ("Their are three accounts at risk.", "There are three accounts at risk."),
        ("Its going to be a busy week.", "It's going to be a busy week."),
        ("Thanks. Its been a long day.", "Thanks. It's been a long day."),
        // Curly apostrophes, line breaks and extra spaces between the words.
        ("I haven’t got no help.", "I haven’t got any help."),
        ("We didn’t get nothing from legal.", "We didn’t get anything from legal."),
        ("I look forward\nto hear from you.", "I look forward\nto hearing from you."),
        ("If I  was you, I'd wait.", "If I  were you, I'd wait."),
        ("Don't let them to rush you.", "Don't let them rush you."),
        ("I SEEN IT.", "I SAW IT."),
        ("We look forward to work with you.", "We look forward to working with you."),
        // Review on #39.
        ("Did she likes the plan?", "Did she like the plan?"),
        ("Did he goes there often?", "Did he go there often?"),
        ("There is two people waiting.", "There are two people waiting."),
        ("There's three men on the call.", "There are three men on the call."),
        ("Less reps showed up today.", "Fewer reps showed up today."),
        ("I saw it. Did you went there?", "I saw it. Did you go there?"),
        ("Fixed it. Does she likes it now?", "Fixed it. Does she like it now?"),
        ("Why does she likes it?", "Why does she like it?"),
        ("So did you went there?", "So did you go there?"),
        ("Didn't you knew about it?", "Didn't you know about it?"),
        ("Great call. Less meetings next week.", "Great call. Fewer meetings next week."),
    ])
    func fixesTheMistake(_ wrong: String, _ right: String) {
        #expect(Self.fixed(wrong) == right)
    }

    /// Look-alikes that are correct and must stay unflagged.
    @Test(arguments: [
        "Send it to John and I will check it.",
        "Between the two of us, it works.",
        "Have you seen the report?",
        "I've seen it, and they have seen it too.",
        "If I was late, I apologize.",
        "I can't say no to her.",
        "Don't take no for an answer.",
        "There is five minutes left.",
        "There is one reason for the delay.",
        "There are three reasons.",
        "I have them to thank for it.",
        "Your welcome package is on the way.",
        "Protect your right to vote.",
        "Your right hand is on the table.",
        "What he did made sense.",
        "What she does helps the team.",
        "Did you know about it?",
        "It doesn't matter.",
        "We have less time this year.",
        "It costs more or less people than last year.",
        "The app lets go of the lock.",
        "I look forward to the meeting.",
        "Me and my dog.",
        "Please advise on next steps.",
        "Thank you, you're welcome to join.",
        "Their team is great.",
        "Their answers are in.",
        "Its own team handles it.",
        "Its packaging is new.",
        // False flags found in review (agy, 2026-12-15).
        "She has more experience than John and I.",
        "Choose between CPU and I/O.",
        "Somewhere between Monday and I think Wednesday.",
        "Thank you for your kindly advice.",
        "We look forward to partner feedback.",
        "I look forward to help from your team.",
        "I look forward to work-life balance.",
        "We look forward to welcome drinks at 6.",
        "Were you seen there?",
        "Are we seen as reliable?",
        "Have any of you seen this?",
        "What've you seen so far?",
        "We don't need no-shows.",
        "We don't have No. 3 in stock.",
        "There is 10 times more traffic today.",
        "There's three times as much data.",
        "There is 50 ms of latency.",
        "There is 200 calories in a slice.",
        "There's two as well.",
        "The dress she made me to wear.",
        "We make US to EU transfers simple.",
        "We appreciated your warmth, your welcome, and your kindness.",
        "Check your left and your right.",
        "Which hand? Your right.",
        "How he did it made sense.",
        "When I did it felt right.",
        "How it does this works well.",
        "Why he does that matters.",
        "Spending less leads to higher margins.",
        "We can't handle one team, much less customers from three regions.",
        "We need more/less meetings.",
        "Its true value is higher.",
        "Its fine print says otherwise.",
        "Its always-on display is great.",
        "Its OK button is disabled.",
        "The app\nlets go of the lock.",
        "Me and I went.",
        "Did you left-click it?",
        "Fix Less errors in the stylesheet.",
        "How he did it goes back to training.",
        // Review of the #39 follow-up (agy, 2026-12-17).
        "How the team did it works well.",
        "The way John did it makes sense.",
        "If you didn't it means you skipped it.",
        "How he\ndid it goes back to training.",
        "How it\u{00A0}does this works is clever.",
        "There's two children's toys here.",
    ])
    func leavesCorrectTextAlone(_ text: String) {
        #expect(Self.flags(text).isEmpty, "\(text) → \(Self.flags(text))")
    }

    @Test func findingsAreCorrectnessWithExplanations() {
        let findings = GrammarRules.findings(in: "Please advice. I seen it.")
        #expect(findings.count == 2)
        #expect(findings.allSatisfy { $0.kind == .correctness && !$0.explanation.isEmpty })
    }

    /// A long text full of matches stays fast: the overlap and context checks are bounded.
    @Test func manyMatchesStayFast() {
        let text = String(repeating: "I seen it. Did you went? There is three reasons. ", count: 400)
        let start = Date()
        let findings = GrammarRules.findings(in: text)
        #expect(findings.count == 1200, "\(findings.count) \(Set(findings.map(\.original)))")
        #expect(Date().timeIntervalSince(start) < 1)
    }

    @Test func analyzeIncludesGrammarFindings() {
        // systemChecker false: NSSpellChecker is shared and not thread-safe, and tests run in parallel.
        let suggestions = WritingEngine.analyze("I look forward to hear from you.", primary: [], systemChecker: false).suggestions
        #expect(suggestions.contains { $0.original == "hear" && $0.replacement == "hearing" })
    }
}
