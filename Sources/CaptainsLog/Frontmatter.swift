import Foundation

/// The YAML frontmatter fields CaptainsLog writes, read without a YAML dependency.
/// Handles quoted, plain and block (`>`, `|`) scalars that continue over several
/// lines, plus block (`- item`) and flow (`[a, b]`) lists. Keys keep file order.
struct Frontmatter: Equatable, Sendable {
    enum Value: Equatable, Sendable {
        case text(String)
        case list([String])
    }

    struct Field: Equatable, Sendable {
        let key: String
        let value: Value
    }

    private(set) var fields: [Field] = []

    init(fields: [Field] = []) { self.fields = fields }

    func text(_ key: String) -> String? {
        guard case .text(let value)? = fields.first(where: { $0.key == key })?.value,
              !value.isEmpty else { return nil }
        return value
    }

    func list(_ key: String) -> [String] {
        switch fields.first(where: { $0.key == key })?.value {
        case .list(let items): return items
        case .text(let value): return value.isEmpty ? [] : [value]
        case nil: return []
        }
    }

    /// Empty when the content has no closed `---` frontmatter block.
    static func parse(document: String) -> Frontmatter {
        guard document.hasPrefix("---") else { return Frontmatter() }
        let afterOpening = document.dropFirst(3)
        guard let closing = afterOpening.range(of: "\n---") else { return Frontmatter() }
        return parse(yaml: String(afterOpening[..<closing.lowerBound]))
    }

    static func parse(yaml: String) -> Frontmatter {
        var result = Frontmatter()
        let lines = yaml.components(separatedBy: .newlines)
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            // Top-level keys start in column zero; anything else belongs to a previous key.
            guard let first = line.first, first != " ", first != "\t", first != "#",
                  let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let inline = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)

            // Collect the indented (or list) lines that belong to this key.
            var continuation: [String] = []
            while index < lines.count {
                let next = lines[index]
                let isTopLevelKey = next.first.map { $0 != " " && $0 != "\t" && $0 != "-" } ?? false
                if isTopLevelKey { break }
                continuation.append(next)
                index += 1
            }
            result.fields.append(Field(key: key, value: value(inline: inline, continuation: continuation)))
        }
        return result
    }

    private static func value(inline: String, continuation: [String]) -> Value {
        let trimmedContinuation = continuation.map { $0.trimmingCharacters(in: .whitespaces) }
        if inline.isEmpty, trimmedContinuation.contains(where: { $0.hasPrefix("- ") || $0 == "-" }) {
            return .list(trimmedContinuation.compactMap { item in
                guard item.hasPrefix("-") else { return nil }
                let value = unquote(String(item.dropFirst()).trimmingCharacters(in: .whitespaces))
                return value.isEmpty ? nil : value
            })
        }
        if inline.hasPrefix("["), inline.hasSuffix("]") {
            return .list(inline.dropFirst().dropLast().split(separator: ",").map {
                unquote($0.trimmingCharacters(in: .whitespaces))
            }.filter { !$0.isEmpty })
        }
        if let indicator = inline.first, indicator == ">" || indicator == "|" {
            // Literal blocks keep line breaks; folded blocks join lines, keeping paragraph breaks.
            let joined = indicator == "|"
                ? trimmedContinuation.joined(separator: "\n")
                : trimmedContinuation.split(separator: "", omittingEmptySubsequences: true)
                    .map { $0.joined(separator: " ") }.joined(separator: "\n")
            return .text(joined.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // Plain or quoted scalars may wrap; YAML folds the wrapped lines with spaces.
        let parts = [inline] + trimmedContinuation.filter { !$0.isEmpty }
        return .text(unquote(parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)))
    }

    private static func unquote(_ value: String) -> String {
        guard value.count >= 2, let quote = value.first, quote == "\"" || quote == "'",
              value.last == quote else { return value }
        let inner = String(value.dropFirst().dropLast())
        if quote == "'" { return inner.replacingOccurrences(of: "''", with: "'") }
        var output = ""
        var escaping = false
        for character in inner {
            if escaping {
                switch character {
                case "n": output.append("\n")
                case "t": output.append("\t")
                default: output.append(character)
                }
                escaping = false
            } else if character == "\\" {
                escaping = true
            } else {
                output.append(character)
            }
        }
        return output
    }
}
