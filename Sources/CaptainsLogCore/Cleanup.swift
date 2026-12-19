import Foundation

public enum Cleanup {

    public static let defaultPromptPath = "Resources/prompts/cleanup.md"

    public typealias CommandOperation = @Sendable (
        _ transcript: String,
        _ config: CaptainsLogConfig,
        _ promptPath: String
    ) async throws -> String

    public static func cleanup(
        transcript: String,
        container: ModelContainer,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        promptPath: String = defaultPromptPath
    ) async throws -> String {
        let renderedPrompt = try renderedPrompt(transcript: transcript, config: config, promptPath: promptPath)

        Logger.llm.info("Running cleanup...")
        let start = Date()

        let result = try await LLM.generate(
            container: container,
            systemPrompt: renderedPrompt.systemPrompt,
            userMessage: renderedPrompt.userMessage
        )

        let elapsed = Date().timeIntervalSince(start)
        Logger.llm.info("Cleanup done in \(String(format: "%.1f", elapsed))s")

        return result
    }

    public static func renderedPrompt(
        transcript: String,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        promptPath: String = defaultPromptPath
    ) throws -> RenderedPrompt {
        RenderedPrompt(
            systemPrompt: try loadPrompt(from: promptPath, transcript: transcript, config: config),
            userMessage: userMessage(transcript: transcript)
        )
    }

    /// Runs the file and output part of the cleanup CLI command with an injectable inference operation.
    public static func runCommand(
        inputPath: String,
        outputPath: String? = nil,
        promptPath: String = defaultPromptPath,
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        printPrompt: Bool = false,
        operation: CommandOperation
    ) async throws -> String? {
        let transcript = try String(contentsOfFile: inputPath, encoding: .utf8)
        let renderedPrompt = try renderedPrompt(transcript: transcript, config: config, promptPath: promptPath)
        if printPrompt {
            print(PromptDebug.render(renderedPrompt))
            return nil
        }

        let result = try await operation(transcript, config, promptPath)
        let resolvedOutputPath = outputPath ?? URL(fileURLWithPath: inputPath).lastPathComponent
        try FileSystemGuard.writeText(result, to: resolvedOutputPath)
        print("Saved to \(resolvedOutputPath)")
        return result
    }

    private static func loadPrompt(from path: String, transcript: String, config: CaptainsLogConfig) throws -> String {
        let candidates = SpellingCorrection.candidates(config.readCorrections(), in: transcript)
        let suggestions = candidates.isEmpty ? "" : PromptXML.element("name_corrections", """
        Spelling review:
        Read each suggestion as "possible mishearing → possible intended spelling".
        Use the suggested spelling for a known person or term when supported by a full name, a role, the subject matter, other mentions or the speaker's background. A first name alone is insufficient.
        Protect personal names. Keep the name of a friend, relative or other individual as spoken unless the context identifies that particular person as the suggested one. In conversations, distinguish participants from people they discuss. Resolve each mention separately. If in doubt, keep the original spelling.
        Do not add details from the background or report the edits.

        \(candidates.joined(separator: "\n"))
        """)
        return try PromptLoader.load(
            path: path,
            replacements: [
                "{CLEANUP_SPEAKER_CONTEXT_SECTION}": speakerContextSection(config.readPersonalInfo()),
                "{CLEANUP_NAME_CORRECTIONS_SECTION}": suggestions,
            ]
        )
    }

    static func speakerContextSection(_ text: String?) -> String {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ""
        }
        return PromptXML.element("speaker_context", text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func userMessage(transcript: String) -> String {
        PromptXML.document([
            PromptXML.element("transcript", transcript),
        ])
    }
}
