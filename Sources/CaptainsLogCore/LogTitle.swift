import Foundation

/// A readable title for a log, derived from its file name.
///
/// Processed logs are named `<date>-<slug>` and unprocessed ones `<date>-<time>`;
/// the date and time are shown separately in the UI, so the title is only the slug.
public enum LogTitle {
    public static let untitled = "Untitled recording"

    // A leading date with an optional HHmm time, e.g. "2025-01-16-0900-".
    nonisolated(unsafe) private static let datePrefix = try! Regex(#"^\d{4}-\d{2}-\d{2}(-\d{4})?(-|$)"#)

    /// The title, or for a log without one yet its recording date and time,
    /// e.g. "Recording from 2025-01-16 09:00".
    public static func label(from fileName: String) -> String {
        let title = make(from: fileName)
        guard title == untitled else { return title }
        let parts = fileName.split(separator: "-")
        guard parts.count >= 4, parts[3].count == 4 else { return title }
        return "Recording from \(parts[0])-\(parts[1])-\(parts[2]) \(parts[3].prefix(2)):\(parts[3].suffix(2))"
    }

    public static func make(from fileName: String) -> String {
        var rest = Substring(fileName)
        if let date = rest.firstMatch(of: datePrefix) {
            rest = rest[date.range.upperBound...]
        }
        let words = rest.split(separator: "-", omittingEmptySubsequences: true).joined(separator: " ")
        guard let first = words.first, !words.allSatisfy(\.isNumber) else { return untitled }
        return first.uppercased() + words.dropFirst()
    }
}
