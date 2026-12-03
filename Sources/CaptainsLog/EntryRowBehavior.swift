import Foundation
import CaptainsLogCore

/// " 40%" after a stage name when the stage measures its progress, empty otherwise.
func stageProgressSuffix(_ fraction: Double?) -> String {
    guard let fraction else { return "" }
    return " \(Int((fraction * 100).rounded(.down)))%"
}

/// Menu and dialog label for a reprocessing start point, named after what is redone.
func reprocessTitle(_ stage: Pipeline.Stage) -> String {
    switch stage {
    case .categorizing: "Category, name and metadata"
    case .cleaning: "From cleanup (keep transcript)"
    case .transcribing: "Everything (from audio)"
    default: "From \(stage.rawValue)"
    }
}

/// What deleting outputs from a start point keeps and removes, for confirmations.
func reprocessSummary(_ stage: Pipeline.Stage, oneLog: Bool = false) -> (kept: String, deleted: String) {
    switch stage {
    case .transcribing where oneLog: ("original audio and settings", "transcripts, cleaned text and finished logs")
    case .categorizing: ("original audio, transcripts and cleaned text", "categories, names and finished logs")
    case .cleaning: ("original audio and transcripts", "cleaned text, categories, names and finished logs")
    default: ("original audio and settings", "transcripts, cleaned text, finished logs and previous reprocessing backups")
    }
}

enum EntryRowStatus: Equatable {
    case processed
    case failed
    case paused
    case queued
    case active(String)
}

/// User-visible row actions derived from entry state, kept independent of SwiftUI rendering.
struct EntryRowBehavior: Equatable {
    let status: EntryRowStatus
    let canOpen: Bool
    let canRevealInFinder: Bool
    let canResume: Bool
    let canReprocess: Bool
    let resumeTitle: String?
    /// Fills the summary line of a log that has no note yet.
    let waitingNote: String?
    let isFailure: Bool

    init(entry: LogEntry) {
        let failed = entry.processingError != nil
        let paused = entry.stage != .done && !entry.isActive && !entry.isQueued && !failed
        isFailure = failed
        waitingNote = entry.stage == .done || failed ? nil
            : entry.isActive ? "Turning your recording into a note…"
            : entry.isQueued ? "Waiting for processing"
            : "Not processed yet"
        canOpen = entry.stage == .done
        canRevealInFinder = !entry.path.isEmpty
        // A finished note whose reprocess failed is rerun through Reprocess; resuming
        // it would only clear the error.
        canResume = !entry.isActive && !entry.isQueued && entry.stage != .done && (paused || failed)
        canReprocess = entry.stage == .done && !entry.isActive && !entry.isQueued
        resumeTitle = canResume ? (failed ? "Retry processing" : "Resume processing") : nil

        if entry.isQueued {
            status = .queued
        } else if entry.stage == .done {
            status = .processed
        } else if failed {
            status = .failed
        } else if paused {
            status = .paused
        } else {
            status = .active(entry.stage.statusLabel + stageProgressSuffix(entry.stageFraction))
        }
    }
}

/// Where the Logs list was scrolled. A plain reference, so saving the offset on every
/// scroll frame does not invalidate any view.
final class ListScrollMemory {
    var offset: CGFloat = 0
}

struct EntryNavigationState {
    var categoryFilter = CategoryFilter()
    private(set) var selectedEntry: LogEntry?

    var selectedStem: String? { selectedEntry?.stem }

    mutating func show(_ entry: LogEntry) {
        selectedEntry = entry
    }

    mutating func returnToList() {
        selectedEntry = nil
    }
}

enum RecordDockPrimaryAction: Equatable {
    case start
    case stop
}

enum RecordDockPauseAction: Equatable {
    case pause
    case resume
}

struct RecordDockBehavior: Equatable {
    let primaryAction: RecordDockPrimaryAction
    let pauseAction: RecordDockPauseAction?
    let canSelectInputDevice: Bool
    let showsAudioLevel: Bool

    init(isRecording: Bool, isPaused: Bool, inputDeviceCount: Int, isFinishing: Bool = false) {
        primaryAction = isRecording ? .stop : .start
        pauseAction = isRecording && !isFinishing ? (isPaused ? .resume : .pause) : nil
        canSelectInputDevice = inputDeviceCount > 0
        showsAudioLevel = isRecording && !isPaused && !isFinishing
    }
}

enum QueueStripAction: Equatable {
    case pause
    case processPending
    case resume
    case retryFailed
    case retryDownload

    var title: String {
        switch self {
        case .pause: "Pause processing"
        case .processPending: "Process pending"
        case .resume: "Resume processing"
        case .retryFailed: "Retry"
        case .retryDownload: "Retry download"
        }
    }

    /// Pausing is a secondary choice; every other action is the next step.
    var isPrimary: Bool { self != .pause }
}

enum QueueStripModelSetup: Equatable {
    case ready
    case preparing
    case failed
}

/// The status line above the Logs list offers at most one action, the one that
/// moves the current state forward.
struct QueueStripBehavior: Equatable {
    let action: QueueStripAction?
    let statusLabel: String

    init(isProcessing: Bool, statusMessage: String, pendingCount: Int, hasScheduledWork: Bool = false,
         hasActivity: Bool = false, isRecording: Bool = false, modelSetup: QueueStripModelSetup = .ready,
         failedCount: Int = 0) {
        let waiting = pendingCount == 1 ? "1 log waiting" : "\(pendingCount) logs waiting"
        // Queued work cannot start without models, so a failed download needs its retry
        // even while logs are scheduled.
        if modelSetup == .failed && !isProcessing {
            action = .retryDownload
            statusLabel = statusMessage
            return
        }
        if isProcessing || hasScheduledWork {
            action = .pause
            statusLabel = statusMessage
            return
        }
        let isPaused = statusMessage == "Paused"
        switch modelSetup {
        case .failed: action = .retryDownload
        case .preparing: action = nil
        case .ready:
            if isRecording || pendingCount == 0 { action = nil }
            else if failedCount == pendingCount { action = .retryFailed }
            else { action = isPaused ? .resume : .processPending }
        }
        if isPaused && pendingCount > 0 { statusLabel = "Processing paused · \(waiting)" }
        else if !hasActivity { statusLabel = pendingCount == 0 ? "No logs waiting" : waiting }
        else { statusLabel = statusMessage }
    }
}
