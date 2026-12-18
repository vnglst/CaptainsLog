import Foundation

public enum Enrich {

    public static let defaultPromptPath = "Resources/prompts/enrich.md"
    public static let defaultMaxTokens = 4_096
    public static let defaultTemperature: Float = 0.3

    public typealias CommandOperation = @Sendable (
        _ logText: String,
        _ date: String,
        _ recordingTime: String?,
        _ config: CaptainsLogConfig,
        _ promptPath: String
    ) async throws -> String

    public static func enrich(
        logText: String,
        date: String,
        recordingTime: String? = nil,
        container: ModelContainer,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        promptPath: String = defaultPromptPath,
        seed: UInt32? = nil,
        diagnostic: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        let renderedPrompt = try renderedPrompt(
            logText: logText,
            date: date,
            recordingTime: recordingTime,
            config: config,
            promptPath: promptPath
        )

        Logger.llm.info("Enriching...")
        let start = Date()

        let yaml = try await generateAccepted { attempt in
            try await LLM.generate(
                container: container,
                systemPrompt: renderedPrompt.systemPrompt,
                userMessage: renderedPrompt.userMessage,
                maxTokens: defaultMaxTokens,
                temperature: defaultTemperature,
                preventRepetition: true,
                seed: seed.map { $0 &+ UInt32(attempt) },
                diagnostic: diagnostic
            )
        }

        let elapsed = Date().timeIntervalSince(start)
        Logger.llm.info("Enriched in \(String(format: "%.1f", elapsed))s")

        return document(yaml: yaml, logText: logText)
    }

    static func document(yaml: String, logText: String) -> String {
        let filtered = Frontmatter.filterPersons(in: yaml) { name in
            let literal = NSRegularExpression.escapedPattern(for: name)
            let pattern = #"(?<![\w-])"# + literal + #"(?![\w-])"#
            return logText.range(of: pattern, options: .regularExpression) != nil
        }
        return "---\n\(filtered)\n---\n\n\(logText)"
    }

    public static func renderedPrompt(
        logText: String,
        date: String,
        recordingTime: String? = nil,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        promptPath: String = defaultPromptPath
    ) throws -> RenderedPrompt {
        RenderedPrompt(
            systemPrompt: try loadPrompt(
                from: promptPath,
                date: date,
                recordingTime: recordingTime,
                config: config
            ),
            userMessage: userMessage(logText: logText)
        )
    }

    /// Runs the file and output part of the enrich CLI command with an injectable inference operation.
    public static func runCommand(
        inputPath: String,
        outputPath: String? = nil,
        date: String,
        recordingTime: String? = nil,
        promptPath: String = defaultPromptPath,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        printPrompt: Bool = false,
        operation: CommandOperation
    ) async throws -> String? {
        let logText = try String(contentsOfFile: inputPath, encoding: .utf8)
        let renderedPrompt = try renderedPrompt(
            logText: logText,
            date: date,
            recordingTime: recordingTime,
            config: config,
            promptPath: promptPath
        )
        if printPrompt {
            print(PromptDebug.render(renderedPrompt))
            return nil
        }

        let result = try await operation(logText, date, recordingTime, config, promptPath)
        let resolvedOutputPath = outputPath ?? URL(fileURLWithPath: inputPath).lastPathComponent
        try FileSystemGuard.writeText(result, to: resolvedOutputPath)
        print("Saved to \(resolvedOutputPath)")
        return result
    }

    static func loadPrompt(
        from path: String,
        date: String,
        recordingTime: String? = nil,
        config: CaptainsLogConfig = CaptainsLogConfig.load()
    ) throws -> String {
        var replacements: [String: String] = [
            "{date}": date,
            "{ENRICH_SPEAKER_CONTEXT_SECTION}": "", // Older custom prompts.
        ]
        if let recordingTime {
            replacements["{recording_time}"] = recordingTime
        } else {
            replacements["{recording_time}"] = ""
        }
        var prompt = try PromptLoader.load(path: path, replacements: replacements)
        // Strip recording_time field from prompt when no value is provided,
        // so the model doesn't output an empty or hallucinated time.
        if recordingTime == nil || recordingTime!.isEmpty {
            prompt = prompt.components(separatedBy: CharacterSet.newlines)
                .filter { line in
                    let trimmedLine = line.trimmingCharacters(in: .whitespaces)
                    let yamlField = trimmedLine.hasPrefix("- ")
                        ? String(trimmedLine.dropFirst(2))
                        : trimmedLine
                    return !yamlField.hasPrefix("recording_time:")
                }
                .joined(separator: "\n")
        }
        return prompt
    }

    static let maxAttempts = 3

    /// Unconstrained sampling can stop before the final schema key, or loop in a
    /// list until it hits the output limit. Each attempt uses a different seed, so
    /// retry both instead of writing a log whose frontmatter lacks its summary.
    static func generateAccepted(
        _ generate: @Sendable (_ attempt: Int) async throws -> String
    ) async throws -> String {
        for attempt in 0..<maxAttempts {
            let number = attempt + 1
            let yaml: String
            do {
                yaml = try await generate(attempt)
            } catch LLM.LLMError.outputLimitReached(let tokens) where number < maxAttempts {
                Logger.llm.info("Enrichment reached its \(tokens)-token output limit (attempt \(number)).")
                ActivityLog.record("enrich.rejected", [("attempt", .int(number)), ("reason", .label("output-limit"))])
                continue
            }
            if hasSummary(yaml) {
                ActivityLog.record("enrich.accepted", [("attempt", .int(number))])
                return yaml
            }
            Logger.llm.info("Enrichment output has no summary (attempt \(number)).")
            ActivityLog.record("enrich.rejected", [("attempt", .int(number))] + OutputShape(yaml).fields)
        }
        throw EnrichError.missingSummary
    }

    public enum EnrichError: LocalizedError {
        case missingSummary

        public var errorDescription: String? {
            "Enrichment returned metadata without a summary."
        }
    }

    /// True when the mapping has a top-level `summary:` key with a value.
    static func hasSummary(_ yaml: String) -> Bool {
        let lines = yaml.components(separatedBy: .newlines)
        guard let index = lines.firstIndex(where: { $0.hasPrefix("summary:") }) else { return false }
        let inline = lines[index].dropFirst("summary:".count).trimmingCharacters(in: .whitespaces)
        if !inline.isEmpty, ![">", "|", ">-", "|-"].contains(inline), inline != "\"\"" { return true }
        // Block scalar: the value is on the following indented line.
        return lines.dropFirst(index + 1).first.map {
            $0.hasPrefix(" ") && !$0.trimmingCharacters(in: .whitespaces).isEmpty
        } ?? false
    }

    /// Describes a rejected enrichment by structure only, for the activity log.
    /// Model-written key names are matched against the schema and only the
    /// schema's own literals are written; unknown keys are counted, never named.
    struct OutputShape {
        static let schemaKeys: [StaticString] = [
            "date", "recording_time", "language", "categories", "tags",
            "persons", "projects", "companies", "entities", "summary",
        ]
        private static let listKeys: [StaticString] = ["categories", "tags", "persons", "projects", "companies", "entities"]

        var keys: [StaticString] = []
        var unknownKeys = 0
        var repeatedKeys = 0
        var listCounts: [String: Int] = [:]
        var repeatedListItems = 0
        var summaryForm: StaticString = "absent"
        var lines = 0
        var bytes = 0
        var fenced = false
        var thinking = false
        var frontmatterDelimiters = 0

        init(_ yaml: String) {
            let allLines = yaml.components(separatedBy: .newlines)
            lines = allLines.count
            bytes = yaml.utf8.count
            fenced = yaml.contains("```")
            thinking = yaml.contains("<think>") || yaml.contains("</think>")
            frontmatterDelimiters = allLines.filter { $0.trimmingCharacters(in: .whitespaces) == "---" }.count
            summaryForm = Self.summaryForm(allLines)

            var seen: Set<String> = []
            var currentList: String?
            var items: [String: [String]] = [:]
            for line in allLines {
                if let colon = line.firstIndex(of: ":"), colon > line.startIndex,
                   !line.hasPrefix(" "), !line.hasPrefix("-"), !line.hasPrefix("\t") {
                    let key = String(line[..<colon])
                    currentList = Self.listKeys.contains { $0.description == key } ? key : nil
                    if let literal = Self.schemaKeys.first(where: { $0.description == key }) {
                        if seen.insert(key).inserted { keys.append(literal) } else { repeatedKeys += 1 }
                    } else {
                        unknownKeys += 1
                    }
                    continue
                }
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if let currentList, trimmed.hasPrefix("- ") {
                    items[currentList, default: []].append(String(trimmed.dropFirst(2)).lowercased())
                }
            }
            for (key, values) in items {
                listCounts[key] = values.count
                repeatedListItems += values.count - Set(values).count
            }
        }

        private static func summaryForm(_ lines: [String]) -> StaticString {
            // Acceptance is hasSummary's decision; only rejected forms are classified here.
            if Enrich.hasSummary(lines.joined(separator: "\n")) { return "accepted" }
            if lines.contains(where: { $0.hasPrefix("summary:") }) { return "empty" }
            let trimmed = lines.map { $0.trimmingCharacters(in: .whitespaces) }
            if trimmed.contains(where: { $0.hasPrefix("summary:") }) { return "indented" }
            if trimmed.contains(where: { $0.hasPrefix("- summary:") }) { return "bulleted" }
            if trimmed.contains(where: { $0.lowercased().hasPrefix("\"summary\"") }) { return "quoted-key" }
            if trimmed.contains(where: { $0.lowercased().hasPrefix("summary:") }) { return "capitalized" }
            if lines.contains(where: { $0.lowercased().contains("summary") }) { return "mentioned" }
            return "absent"
        }

        var fields: [ActivityLog.Field] {
            var result: [ActivityLog.Field] = [
                ("summary", .label(summaryForm)),
                ("keys", .labels(keys)),
                ("unknown_keys", .int(unknownKeys)),
                ("repeated_keys", .int(repeatedKeys)),
            ]
            for key in Self.listKeys {
                if let count = listCounts[key.description] { result.append((key, .int(count))) }
            }
            result += [
                ("repeated_items", .int(repeatedListItems)),
                ("lines", .int(lines)),
                ("bytes", .int(bytes)),
                ("fenced", .bool(fenced)),
                ("think_tags", .bool(thinking)),
                ("delimiters", .int(frontmatterDelimiters)),
            ]
            return result
        }
    }

    static func userMessage(logText: String) -> String {
        PromptXML.document([
            PromptXML.element("log_entry", logText),
        ])
    }

}
