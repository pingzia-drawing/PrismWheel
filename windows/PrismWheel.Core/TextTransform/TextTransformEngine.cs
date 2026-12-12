using System.Text.RegularExpressions;
using PrismWheel.Core.Models;

namespace PrismWheel.Core.TextTransform;

public static partial class TextTransformEngine
{
    public static string Transform(string input, TextTransformRule rule)
    {
        if (string.IsNullOrEmpty(input)) return string.Empty;
        var normalized = input.Replace("\r\n", "\n").Replace("\r", "\n");

        return rule switch
        {
            TextTransformRule.CleanPdfLineBreaks => CleanPdfLineBreaks(normalized),
            TextTransformRule.CollapseWhitespace => MultiSpaceRegex().Replace(normalized.Trim(), " "),
            TextTransformRule.NormalizePunctuation => NormalizePunctuation(normalized),
            TextTransformRule.PlainTextTrim => normalized.Trim(),
            TextTransformRule.MarkdownQuote => string.Join("\n", normalized.Trim().Split('\n').Select(line => $"> {line.Trim()}")),
            _ => normalized
        };
    }

    public static string RenderUrlTemplate(string template, string? clipboardText)
    {
        var encoded = Uri.EscapeDataString((clipboardText ?? string.Empty).Trim());
        return template
            .Replace("{clipboard}", encoded, StringComparison.OrdinalIgnoreCase)
            .Replace("{selection}", encoded, StringComparison.OrdinalIgnoreCase);
    }

    private static string CleanPdfLineBreaks(string text)
    {
        // Join English hyphenated wraps: "inter-\naction" -> "interaction"
        var step1 = HyphenWrapRegex().Replace(text, "$1$2");
        // Preserve double newlines as paragraph breaks
        var paragraphs = ParagraphSplitRegex().Split(step1);
        var cleaned = paragraphs.Select(p =>
        {
            // Remove line breaks between CJK characters without inserting space
            var cjkJoined = CjkNewlineRegex().Replace(p, "$1$2");
            // Replace remaining single newlines with a single space
            var singleLine = cjkJoined.Replace('\n', ' ');
            return MultiSpaceRegex().Replace(singleLine, " ").Trim();
        }).Where(p => p.Length > 0);
        return string.Join("\n\n", cleaned);
    }

    private static string NormalizePunctuation(string text)
    {
        var s = CjkLatinBoundaryRegex().Replace(text, "$1 $2");
        s = LatinCjkBoundaryRegex().Replace(s, "$1 $2");
        return MultiSpaceRegex().Replace(s, " ").Trim();
    }

    [GeneratedRegex(@"([A-Za-z])-\n([A-Za-z])")]
    private static partial Regex HyphenWrapRegex();

    [GeneratedRegex(@"\n{2,}")]
    private static partial Regex ParagraphSplitRegex();

    [GeneratedRegex(@"([\u4E00-\u9FFF\u3000-\u303F\uFF00-\uFFEF])\n([\u4E00-\u9FFF\u3000-\u303F\uFF00-\uFFEF])")]
    private static partial Regex CjkNewlineRegex();

    [GeneratedRegex(@"[ \t]+")]
    private static partial Regex MultiSpaceRegex();

    [GeneratedRegex(@"([\u4E00-\u9FFF])([A-Za-z0-9])")]
    private static partial Regex CjkLatinBoundaryRegex();

    [GeneratedRegex(@"([A-Za-z0-9])([\u4E00-\u9FFF])")]
    private static partial Regex LatinCjkBoundaryRegex();
}
