#!/usr/bin/env swift
import Foundation

struct Timing {
    var runs = 0
    var total = 0.0
    var minimum = Double.infinity
    var maximum = -Double.infinity
    var mean: Double { runs == 0 ? 0 : total / Double(runs) }
}

func padded(_ text: String, _ width: Int) -> String {
    text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
}

func fail(_ message: String, _ status: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
    fail("usage: pipeline-timings.swift LOG [LOG...]", 2)
}
let home = NSHomeDirectory() + "/Library/"
var order: [String] = []
var timings: [String: Timing] = [:]
for argument in arguments {
    let path = URL(fileURLWithPath: argument).standardizedFileURL.resolvingSymlinksInPath().path
    // APFS is case-insensitive by default, so ~/library names the same folder.
    if path.lowercased().hasPrefix(home.lowercased()) {
        fail("Refusing to read logs under ~/Library; use an isolated run's log.", 1)
    }
    let text: String
    do {
        text = try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
    } catch {
        fail("Cannot read \(path)", 1)
    }
    for line in text.split(separator: "\n") {
        let fields = line.split(separator: " ").map(String.init)
        guard fields.count >= 2 else { continue }
        let stage: String
        switch fields[1] {
        case "stage.completed":
            guard let field = fields.first(where: { $0.hasPrefix("stage=") }) else { continue }
            stage = String(field.dropFirst("stage=".count))
        case "llm.model-loaded":
            stage = "model-load"
        default:
            continue
        }
        guard let field = fields.first(where: { $0.hasPrefix("elapsed=") }), field.hasSuffix("s"),
              let elapsed = Double(field.dropFirst("elapsed=".count).dropLast()) else { continue }
        var timing = timings[stage] ?? Timing()
        timing.runs += 1
        timing.total += elapsed
        timing.minimum = min(timing.minimum, elapsed)
        timing.maximum = max(timing.maximum, elapsed)
        if timings[stage] == nil { order.append(stage) }
        timings[stage] = timing
    }
}
print("\(padded("stage", 14)) \(padded("runs", 5)) \(padded("mean", 8)) \(padded("min", 8)) max")
for stage in order {
    let timing = timings[stage]!
    print("\(padded(stage, 14)) \(padded(String(timing.runs), 5)) \(padded(String(format: "%.1f", timing.mean), 8)) \(padded(String(format: "%.1f", timing.minimum), 8)) \(String(format: "%.1f", timing.maximum))")
}
let total = order.reduce(0.0) { $0 + timings[$1]!.mean }
print("\(padded("sum of means", 14)) \(padded("", 5)) \(String(format: "%.1f", total))")
