import Foundation

/// The YAML frontmatter fields CaptainsLog writes, read without a YAML dependency.
/// Handles quoted, plain and block (`>`, `|`) scalars that continue over several
/// lines, plus block (`- item`) and flow (`[a, b]`) lists. Keys keep file order.
package struct Frontmatter: Equatable, Sendable {
    package enum Value: Equatable, Sendable {
        case text(String)
        case list([String])
    }

    package struct Field: Equatable, Sendable {
        package let key: String
        package let value: Value

        package init(key: String, value: Value) {
            self.key = key
            self.value = value
        }
    }

    package private(set) var fields: [Field] = []

    package init(fields: [Field] = []) { self.fields = fields }

    package func text(_ key: String) -> String? {
        guard case .text(let value)? = fields.first(where: { $0.key == key })?.value,
              !value.isEmpty else { return nil }
        return value
    }

    package func list(_ key: String) -> [String] {
        switch fields.first(where: { $0.key == key })?.value {
        case .list(let items): return items
        case .text(let value): return value.isEmpty ? [] : [value]
        case nil: return []
        }
    }

    /// Empty when the content has no closed `---` frontmatter block.
    package static func parse(document: String) -> Frontmatter {
        guard document.hasPrefix("---") else { return Frontmatter() }
        let afterOpening = document.dropFirst(3)
        guard let closing = afterOpening.range(of: "\n---") else { return Frontmatter() }
        return parse(yaml: String(afterOpening[..<closing.lowerBound]))
    }

    package static func parse(yaml: String) -> Frontmatter {
        var result = Frontmatter()
        visitFields(yaml.components(separatedBy: .newlines)) { field, _ in
            result.fields.append(field)
        }
        return result
    }

    /// Keep unrelated YAML verbatim, including multiline summaries.
    static func filterPersons(in yaml: String, keeping matches: (String) -> Bool) -> String {
        var lines = yaml.components(separatedBy: "\n")
        var replacements: [(Range<Int>, String)] = []
        visitFields(lines) { field, range in
            guard field.key == "persons" else { return }
            let names: [String]
            switch field.value {
            case .list(let items): names = items
            case .text(let name): names = name.isEmpty ? [] : [name]
            }
            let kept = names.filter(matches)
            guard kept.count != names.count else { return }
            let items = kept.map { "  - '" + $0.replacingOccurrences(of: "'", with: "''") + "'" }
            let replacement = items.isEmpty ? "persons: []" : "persons:\n" + items.joined(separator: "\n")
            replacements.append((range, replacement))
        }
        for (range, replacement) in replacements.reversed() {
            lines.replaceSubrange(range, with: [replacement])
        }
        return lines.joined(separator: "\n")
    }

    private static func visitFields(_ lines: [String], visit: (Field, Range<Int>) -> Void) {
        var index = 0
        while index < lines.count {
            let start = index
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
            visit(Field(key: key, value: value(inline: inline, continuation: continuation)), start..<index)
        }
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
