using System.Text.RegularExpressions;

namespace Nogrammerly.Core;

/// <summary>
/// Fast, synchronous checks: local style rules plus a spelling pass supplied by the platform
/// (the Windows spell checker in the app, nothing in tests). Deeper grammar, clarity and tone checks
/// come asynchronously from the on-device model.
/// </summary>
public static class WritingEngine
{
    /// <summary>Fields longer than this are skipped to keep system-wide polling cheap.</summary>
    public const int MaxLength = 20_000;

    private static readonly (string Phrase, string? Replacement, string Title, SuggestionKind Kind)[] StyleRules =
    [
        ("utilize", "use", "Prefer simpler wording", SuggestionKind.Clarity),
        ("utilise", "use", "Prefer simpler wording", SuggestionKind.Clarity),
        ("in order to", "to", "Make this more concise", SuggestionKind.Clarity),
        ("a large number of", "many", "Make this more concise", SuggestionKind.Clarity),
        ("prior to", "before", "Make this more concise", SuggestionKind.Clarity),
        ("for the purpose of", "for", "Make this more concise", SuggestionKind.Clarity),
        ("with regard to", "about", "Make this more concise", SuggestionKind.Clarity),
        ("has the ability to", "can", "Make this more concise", SuggestionKind.Clarity),
        ("in spite of the fact that", "although", "Make this more concise", SuggestionKind.Clarity),
        ("due to the fact that", "because", "Make this more concise", SuggestionKind.Clarity),
        ("at this point in time", "now", "Make this more concise", SuggestionKind.Clarity),
        ("in the event that", "if", "Make this more concise", SuggestionKind.Clarity),
        ("very", null, "Consider a more precise word", SuggestionKind.Style),
        ("really", null, "Consider a more precise word", SuggestionKind.Style),
        ("just", null, "This may weaken your message", SuggestionKind.Delivery),
        ("I think", null, "Sound more confident", SuggestionKind.Delivery),
        ("sorry to bother you", null, "This may undercut your request", SuggestionKind.Delivery),
    ];

    /// <summary>Phrases whose short form only fits some contexts: the match is skipped when the next word matches
    /// ("a large number of them" → "many them" is wrong). Mirrors the Swift engine.</summary>
    private static readonly Dictionary<string, Regex> SkipWhenFollowedBy = new()
    {
        ["a large number of"] = new Regex(@"\G\s+(?:the|these|those|this|that|them|us|you|our|your|their|his|her|its|my|which|whom)\b", RegexOptions.IgnoreCase),
    };

    public static WritingAnalysis Analyze(string text, Func<string, IEnumerable<WritingSuggestion>>? spelling = null)
    {
        var suggestions = new List<WritingSuggestion>();
        foreach (var rule in StyleRules)
        {
            foreach (var span in WordSpans(rule.Phrase, text))
            {
                if (SkipWhenFollowedBy.TryGetValue(rule.Phrase, out var skip) && skip.IsMatch(text, span.Start + span.Length)) continue;
                var original = text.Substring(span.Start, span.Length);
                var replacement = rule.Replacement is null ? null : MatchCase(original, rule.Replacement);
                suggestions.Add(new WritingSuggestion(rule.Kind, rule.Title,
                    replacement is null ? $"“{original}” can make the sentence less direct." : $"Replace “{original}” with “{replacement}”.",
                    original, replacement, span));
            }
        }
        foreach (Match match in Regex.Matches(text, " {2,}"))
        {
            suggestions.Add(new WritingSuggestion(SuggestionKind.Correctness, "Extra space", "Use one space between words.", match.Value, " ", new TextSpan(match.Index, match.Length)));
        }
        foreach (var span in SentenceSpans(text))
        {
            var count = CountWords(text.Substring(span.Start, span.Length));
            if (count > 28)
            {
                suggestions.Add(new WritingSuggestion(SuggestionKind.Clarity, "Long sentence", $"This sentence has {count} words. Consider splitting it.", text.Substring(span.Start, span.Length), null, span));
            }
        }
        foreach (Match match in Regex.Matches(text, "!{2,}"))
        {
            suggestions.Add(new WritingSuggestion(SuggestionKind.Delivery, "Repeated exclamation marks", "One exclamation mark is enough, if any.", match.Value, "!", new TextSpan(match.Index, match.Length)));
        }
        // Specific phrase rules win over the dictionary where they overlap (e.g. "utilize" → "use", not "utilise").
        var merged = Merge(suggestions, spelling?.Invoke(text) ?? []);
        return new WritingAnalysis(merged, CountWords(text));
    }

    /// <summary>Combines suggestion lists, dropping any whose span overlaps one already kept (earlier lists win).</summary>
    public static IReadOnlyList<WritingSuggestion> Merge(IEnumerable<WritingSuggestion> primary, IEnumerable<WritingSuggestion> secondary)
    {
        var kept = new List<WritingSuggestion>();
        foreach (var suggestion in primary.Concat(secondary))
        {
            if (!kept.Any(k => k.Span.Overlaps(suggestion.Span) || k.Span == suggestion.Span)) kept.Add(suggestion);
        }
        return kept.OrderBy(s => s.Span.Start).ToList();
    }

    /// <summary>Rule-based rewrite used when the on-device model is unavailable.</summary>
    public static string Rewrite(string text, WritingTone tone)
    {
        var result = text;
        foreach (var suggestion in Analyze(text).Suggestions.Reverse())
        {
            if (suggestion.Replacement is { } replacement)
                result = result.Remove(suggestion.Span.Start, suggestion.Span.Length).Insert(suggestion.Span.Start, replacement);
        }
        return tone switch
        {
            WritingTone.Professional => result.Replace("!", "."),
            WritingTone.Confident => DropWords(result, "I think"),
            WritingTone.Concise => DropWords(result, "just|very|really"),
            _ => result,
        };
    }

    /// <summary>
    /// Removes whole-word occurrences of <paramref name="words"/> (a regex alternation) with the space after them.
    /// A word that opened a sentence hands its capital letter to the word that now does.
    /// </summary>
    private static string DropWords(string text, string words)
    {
        var sentenceStarts = SentenceSpans(text).Select(s => s.Start).ToHashSet();
        return Regex.Replace(text, $@"(?<![\p{{L}}\p{{N}}'])(?:{words}) +(?<next>\p{{L}})?", match =>
        {
            var next = match.Groups["next"].Value;
            return sentenceStarts.Contains(match.Index) && char.IsUpper(match.Value[0]) ? next.ToUpperInvariant() : next;
        }, RegexOptions.IgnoreCase);
    }

    /// <summary>Span of the sentence containing <paramref name="span"/>, without surrounding whitespace.</summary>
    public static TextSpan SentenceSpan(TextSpan span, string text)
    {
        foreach (var sentence in SentenceSpans(text))
        {
            if (sentence.Contains(span.Start))
            {
                var start = Math.Min(sentence.Start, span.Start);
                return new TextSpan(start, Math.Max(sentence.End, span.End) - start);
            }
        }
        return span;
    }

    /// <summary>
    /// Sentences end after a run of . ! or ? followed by whitespace, or at a line break.
    /// Each span excludes leading and trailing whitespace.
    /// </summary>
    public static IEnumerable<TextSpan> SentenceSpans(string text)
    {
        var start = 0;
        for (var i = 0; i <= text.Length; i++)
        {
            var atEnd = i == text.Length;
            var boundary = atEnd || text[i] == '\n' || text[i] == '\r'
                || (".!?".Contains(text[i]) && (i + 1 == text.Length || char.IsWhiteSpace(text[i + 1])));
            if (!boundary) continue;
            var end = atEnd || char.IsWhiteSpace(text[i]) ? i : i + 1;
            var s = start;
            while (s < end && char.IsWhiteSpace(text[s])) s++;
            var e = end;
            while (e > s && char.IsWhiteSpace(text[e - 1])) e--;
            if (e > s) yield return new TextSpan(s, e - s);
            start = end;
        }
    }

    /// <summary>Case-insensitive whole-word occurrences of <paramref name="phrase"/>.</summary>
    public static IEnumerable<TextSpan> WordSpans(string phrase, string text) =>
        Regex.Matches(text, $@"(?<![\p{{L}}\p{{N}}']){Regex.Escape(phrase)}(?![\p{{L}}\p{{N}}])", RegexOptions.IgnoreCase)
            .Select(m => new TextSpan(m.Index, m.Length));

    private static int CountWords(string text) => text.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).Length;

    private static string MatchCase(string original, string replacement) =>
        original.Length > 0 && char.IsUpper(original[0]) ? char.ToUpperInvariant(replacement[0]) + replacement[1..] : replacement;
}
