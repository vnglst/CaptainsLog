import SwiftUI

/// The Recording menu. Its shortcuts are app-level so ⌘R and ⌘⇧P work on every
/// screen, not only while the record dock is visible.
public struct RecordingCommands: Commands {
    let appState: AppState

    public init(appState: AppState) { self.appState = appState }

    public var body: some Commands {
        CommandMenu("Recording") {
            let finishing = appState.lifecycle.recording == .finishing
            Button(appState.isRecording ? "Stop Recording" : "Start Recording") {
                if appState.isRecording { appState.stopRecording() } else { appState.startRecording() }
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(appState.needsFirstRun || finishing || (!appState.isRecording && !appState.canStartRecording))
            Button(appState.isRecordingPaused ? "Resume Recording" : "Pause Recording") {
                if appState.isRecordingPaused { appState.resumeRecording() } else { appState.pauseRecording() }
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(!appState.isRecording || finishing)
        }
    }
}
