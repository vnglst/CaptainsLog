import Foundation

public enum PromptLoader {
    public static func load(
        path: String,
        replacements: [String: String] = [:]
    ) throws -> String {
        guard let url = resolvePromptPath(path) else {
            throw Pipeline.PipelineError.promptNotFound(stage: "PromptLoader", path: path)
        }
        return render(try String(contentsOf: url, encoding: .utf8), replacements: replacements)
    }

    /// Replaces placeholders in one pass over the template, so inserted text
    /// (such as user-written category details) is never expanded again.
    static func render(_ template: String, replacements: [String: String]) -> String {
        let keys = replacements.keys.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
        guard !keys.isEmpty,
              let expression = try? NSRegularExpression(
                pattern: keys.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
              )
        else { return template }
        var output = ""
        var cursor = template.startIndex
        for match in expression.matches(in: template, range: NSRange(template.startIndex..., in: template)) {
            guard let range = Range(match.range, in: template) else { continue }
            output += template[cursor..<range.lowerBound]
            output += replacements[String(template[range])] ?? String(template[range])
            cursor = range.upperBound
        }
        output += template[cursor...]
        return output
    }
}
