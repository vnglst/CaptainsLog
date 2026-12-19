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

    /// Select possible spellings without deciding what any occurrence means.
    static func candidates(_ list: String?, in transcript: String) -> [String] {
        guard let list else { return [] }
        return list.components(separatedBy: .newlines).compactMap { line in
            guard let pair = SpellingCorrection(line),
                  !pair.misspelling.isEmpty, !pair.spelling.isEmpty else { return nil }
            let literal = NSRegularExpression.escapedPattern(for: pair.misspelling)
            let pattern = #"(?<![\w-])"# + literal + #"(?![\w-])"#
            guard transcript.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else {
                return nil
            }
            return "\(pair.misspelling) → \(pair.spelling)"
        }
    }
}
