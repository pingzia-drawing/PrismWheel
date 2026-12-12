import Foundation

public enum TextTransformEngine {
    public static func transform(_ input: String, using rule: TextTransformRule) -> String {
        switch rule {
        case .cleanPDFLineBreaks:
            return cleanPDFLineBreaks(input)
        case .collapseWhitespace:
            return collapseWhitespace(input)
        case .normalizePunctuation:
            return normalizePunctuation(input)
        case .plainTextTrim:
            return input.trimmingCharacters(in: .whitespacesAndNewlines)
        case .markdownQuote:
            let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "" }
            return trimmed
                .components(separatedBy: .newlines)
                .map { line in line.isEmpty ? ">" : "> \(line)" }
                .joined(separator: "\n")
        }
    }

    /// Expands `{selection}` and `{clipboard}` placeholders inside a URL template with proper percent-encoding.
    public static func renderURLTemplate(
        _ template: String,
        selection: String?,
        clipboard: String?
    ) -> String {
        let encodedSelection = encodeQueryValue(selection ?? "")
        let encodedClipboard = encodeQueryValue(clipboard ?? "")
        return template
            .replacingOccurrences(of: "{selection}", with: encodedSelection)
            .replacingOccurrences(of: "{clipboard}", with: encodedClipboard)
    }

    private static func encodeQueryValue(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? trimmed
    }

    private static func cleanPDFLineBreaks(_ input: String) -> String {
        // Normalize CRLF/CR to LF
        let normalized = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // Preserve double newlines as intentional paragraph breaks
        let paragraphs = normalized.components(separatedBy: "\n\n")
        let cleaned = paragraphs.map { paragraph -> String in
            let lines = paragraph
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }

            var joined = ""
            for line in lines {
                if joined.isEmpty {
                    joined = line
                    continue
                }
                // Remove English hyphenation across line breaks (e.g., "multi-\nmodal" -> "multimodal")
                if joined.hasSuffix("-"), let first = line.first, first.isASCII, first.isLetter {
                    joined.removeLast()
                    joined += line
                } else if isCJK(joined.last) || isCJK(line.first) {
                    joined += line
                } else {
                    joined += " " + line
                }
            }
            return collapseInlineSpaces(joined)
        }

        return cleaned.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private static func collapseWhitespace(_ input: String) -> String {
        let parts = input.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        return parts.joined(separator: " ")
    }

    private static func normalizePunctuation(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // Remove stray spaces between CJK characters
        let chars = Array(text)
        var out: [Character] = []
        for i in 0..<chars.count {
            let c = chars[i]
            if c == " ", i > 0, i + 1 < chars.count, isCJK(chars[i - 1]), isCJK(chars[i + 1]) {
                continue
            }
            out.append(c)
        }
        text = String(out)
        // Normalize half-width punctuation immediately following CJK
        let pairs: [(String, String)] = [(",", "，"), (";", "；"), ("?", "？"), ("!", "！")]
        var result = ""
        for ch in text {
            let s = String(ch)
            if let last = result.last, isCJK(last), let mapped = pairs.first(where: { $0.0 == s })?.1 {
                result += mapped
            } else {
                result.append(ch)
            }
        }
        return collapseInlineSpaces(result)
    }

    private static func collapseInlineSpaces(_ s: String) -> String {
        var result = ""
        var prevSpace = false
        for ch in s {
            if ch == " " || ch == "\t" {
                if !prevSpace {
                    result.append(" ")
                    prevSpace = true
                }
            } else {
                result.append(ch)
                prevSpace = false
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    private static func isCJK(_ char: Character?) -> Bool {
        guard let scalar = char?.unicodeScalars.first else { return false }
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0x3000...0x303F).contains(v)
            || (0xFF00...0xFFEF).contains(v)
    }
}
