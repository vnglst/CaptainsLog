import CryptoKit
import Foundation

/// A value the activity log can hold. There is deliberately no case for arbitrary
/// text: names are compile-time literals and everything else is a number or an
/// identifier the code defines, so recordings, transcripts, filenames and model
/// output cannot reach the file.
public enum ActivityValue {
    case int(Int)
    case seconds(Double)
    case bool(Bool)
    case label(StaticString)
    case labels([StaticString])
    case stage(Pipeline.Stage)
    /// A recording stem, written as a short one-way hash so lines about one entry
    /// can be correlated without revealing its name.
    case entry(String)
    /// The error's type, enum case name and domain/code — never its message.
    case error(any Error)
    /// This build's version and macOS version, read here rather than passed in.
    case environment

    var rendered: String {
        switch self {
        case .int(let value): return String(value)
        case .seconds(let value): return String(format: "%.1fs", value)
        case .bool(let value): return value ? "yes" : "no"
        case .label(let value): return value.description
        case .labels(let values): return "[" + values.map(\.description).joined(separator: ",") + "]"
        case .stage(let stage): return stage.rawValue
        case .entry(let stem): return ActivityLog.entryID(stem)
        case .error(let error): return ActivityLog.errorFingerprint(error)
        case .environment:
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
            let build = info?["CFBundleVersion"] as? String ?? "dev"
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let memory = ProcessInfo.processInfo.physicalMemory / 1_073_741_824
            return "app=\(version)(\(build)) macos=\(os.majorVersion).\(os.minorVersion).\(os.patchVersion) memory=\(memory)GB"
        }
    }
}

/// An error whose payload is safe to log, such as token counts.
public protocol ActivityDescribable: Error {
    var activityFields: [ActivityLog.Field] { get }
}

/// An always-on, content-free record of app actions and their results that a
/// person can copy from Settings to report a problem without sharing their data.
public enum ActivityLog {
    public typealias Field = (StaticString, ActivityValue)

    static let maxBytes = 512 * 1024
    private static let queue = DispatchQueue(label: "nl.koenvangilst.captainslog.activity-log")

    /// Kept beside config.json, outside the data folder, so it never syncs with notes.
    private static var directory: URL { CaptainsLogConfig.configURL.deletingLastPathComponent() }
    public static var fileURL: URL { directory.appending(path: "activity.log") }
    static var previousFileURL: URL { directory.appending(path: "activity.1.log") }

    public static func record(_ event: StaticString, _ fields: [Field] = []) {
        let line = render(event, fields, at: Date())
        let current = fileURL, previous = previousFileURL
        queue.async { append(line, to: current, rotatingTo: previous) }
    }

    /// Waits for queued writes; used before reading and by tests.
    public static func flush() { queue.sync {} }

    /// The previous and current file, oldest first. The serial queue orders this after pending writes.
    public static func contents() -> String {
        queue.sync {
            [previousFileURL, fileURL]
                .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
                .joined()
        }
    }

    public static func clear() throws {
        try queue.sync {
            for url in [previousFileURL, fileURL] where FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    static func render(_ event: StaticString, _ fields: [Field], at date: Date) -> String {
        let timestamp = date.formatted(.iso8601)
        let values = fields.flatMap { key, value -> [String] in
            var rendered = ["\(key)=\(value.rendered)"]
            if case .error(let error as ActivityDescribable) = value {
                rendered += error.activityFields.map { "\(key).\($0.0)=\($0.1.rendered)" }
            }
            return rendered
        }
        return ([timestamp, event.description] + values).joined(separator: " ") + "\n"
    }

    static func entryID(_ stem: String) -> String {
        SHA256.hash(data: Data(stem.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    static func errorFingerprint(_ error: any Error) -> String {
        var parts = [String(reflecting: type(of: error))]
        let mirror = Mirror(reflecting: error)
        if mirror.displayStyle == .enum {
            if let caseName = mirror.children.first?.label {
                parts.append(caseName)
            } else if !(type(of: error) is CustomStringConvertible.Type) {
                // A payload-free case describes itself by its case name.
                parts.append(String(describing: error))
            }
        }
        let nsError = error as NSError
        parts.append("\(nsError.domain)#\(nsError.code)")
        return parts.joined(separator: "/")
    }

    private static func append(_ line: String, to url: URL, rotatingTo previous: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size >= maxBytes {
            try? fm.removeItem(at: previous)
            try? fm.moveItem(at: url, to: previous)
        }
        if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(line.utf8))
    }
}
