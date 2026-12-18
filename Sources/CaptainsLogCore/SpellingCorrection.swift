import Foundation

/// Shared by the spelling editor and the cleanup prompt. The editor also
/// needs incomplete pairs while the user is typing.
package struct SpellingCorrection {
    package let misspelling: String
    package let spelling: String

    package init?(_ line: String) {
        guard let separator = line.range(of: "→") ?? line.range(of: "->") else { return nil }
        misspelling = line[..<separator.lowerBound].trimmingCharacters(in: .whitespaces)
        spelling = line[separator.upperBound...].trimmingCharacters(in: .whitespaces)
    }

    /// Match the original transcript once, preferring longer phrases. A replacement
    /// must never become input to a second correction.
    static func apply(_ list: String?, to transcript: String) -> String {
        guard let list else { return transcript }
        var replacements: [String: String] = [:]
        for line in list.components(separatedBy: .newlines) {
            guard let pair = SpellingCorrection(line),
                  !pair.misspelling.isEmpty, !pair.spelling.isEmpty else { continue }
            replacements[pair.misspelling.lowercased()] = pair.spelling
        }
        let terms = replacements.keys.sorted { $0.count > $1.count }
        guard !terms.isEmpty else { return transcript }
        let alternatives = terms.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        guard let pattern = try? NSRegularExpression(
            pattern: #"(?<![\w-])(?:"# + alternatives + #")(?![\w-])"#, options: .caseInsensitive
        ) else { return transcript }

        var result = ""
        var start = transcript.startIndex
        for match in pattern.matches(in: transcript, range: NSRange(transcript.startIndex..., in: transcript)) {
            guard let range = Range(match.range, in: transcript),
                  let spelling = replacements[transcript[range].lowercased()] else { continue }
            result += transcript[start..<range.lowerBound]
            result += spelling
            start = range.upperBound
        }
        result += transcript[start...]
        return result
    }
}
