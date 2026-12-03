import AppKit
import CaptainsLogCore
import SwiftUI

/// The production Field Notes shell. It intentionally retains the existing AppState
/// actions so the visual migration does not change the local pipeline's behaviour.
public struct FieldNotesContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @CLState private var section: Section = .entries
    @CLState private var deleteTarget: LogEntry?
    @CLState private var navigation = EntryNavigationState()
    @CLState private var listScroll = ListScrollMemory()
    private let bootstrap: Bool

    private var selectedEntry: LogEntry? { navigation.selectedEntry }

    enum Section { case entries, context, settings }

    public init(bootstrap: Bool = true) {
        self.bootstrap = bootstrap
        #if DEBUG
        if ProcessInfo.processInfo.environment["CAPTAINSLOG_UI_FIXTURE"] == "eval-settings" {
            _section = CLState(wrappedValue: .settings)
        }
        #endif
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                FieldNotesSidebar(section: $section) {
                    returnToList()
                }
                Rectangle().fill(FieldNotes.ColorToken.stroke).frame(width: 1)

                ZStack(alignment: .bottom) {
                    Group {
                        switch section {
                        case .entries:
                            if let selectedEntry {
                                FieldNotesEntryDetailView(entry: selectedEntry) {
                                    returnToList()
                                }
                                .transition(detailTransition)
                            } else {
                                FieldNotesEntriesView(deleteTarget: $deleteTarget, categoryFilter: $navigation.categoryFilter,
                                                      scrollMemory: listScroll) { entry in
                                    show(entry)
                                }
                                .transition(listTransition)
                            }
                        case .context: FieldNotesContextView()
                        case .settings: FieldNotesSettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The list reserves room for the dock itself; other screens get it here.
                    .padding(.bottom, appState.isRecording && !(section == .entries && selectedEntry == nil) ? 104 : 0)

                    // An active recording keeps its controls on every screen.
                    if (section == .entries && selectedEntry == nil) || appState.isRecording {
                        FieldNotesRecordDock()
                            .frame(maxWidth: 1040)
                            .padding(.horizontal, FieldNotes.Spacing.xl)
                            .padding(.bottom, FieldNotes.Spacing.l)
                            .transition(
                                .opacity.combined(with: .scale(scale: 0.97, anchor: .bottom))
                            )
                    }
                }
                .clipped()
                .disabled(section == .entries && (appState.updates.isInstalling || appState.updates.needsRestart))
            }
            .disabled(appState.needsFirstRun)
            .accessibilityHidden(appState.needsFirstRun)

            if appState.needsFirstRun {
                FieldNotes.ColorToken.canvas.opacity(0.85).ignoresSafeArea()
                FieldNotesOnboardingView()
                    .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.card))
            }
        }
        .frame(minWidth: 720, minHeight: 780)
        .background(FieldNotes.ColorToken.canvas)
        .preferredColorScheme(.dark)
        .sheet(item: $deleteTarget) { target in
            FieldNotesDeleteDialog(entry: target) {
                Task { await appState.deleteEntry(stem: target.stem, slug: target.slug) }
            }
        }
        .task {
            guard bootstrap else { return }
            await appState.bootstrap()
        }
        .task {
            guard bootstrap else { return }
            let state = appState
            state.updates.startMonitoring { [weak state] in
                guard let state else { return false }
                return state.canInstallUpdate
            }
        }
    }

    private var listTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .leading).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private var detailTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .trailing).combined(with: .opacity)
        )
    }

    private func show(_ entry: LogEntry) {
        updateSelection(entry)
    }

    private func returnToList() {
        updateSelection(nil)
    }

    private func updateSelection(_ entry: LogEntry?) {
        if reduceMotion {
            setSelection(entry)
        } else {
            withAnimation(.snappy(duration: 0.3, extraBounce: 0)) {
                setSelection(entry)
            }
        }
    }

    private func setSelection(_ entry: LogEntry?) {
        if let entry {
            navigation.show(entry)
        } else {
            navigation.returnToList()
        }
    }
}

private struct FieldNotesSidebar: View {
    @Environment(AppState.self) private var appState
    @Binding var section: FieldNotesContentView.Section
    let onShowEntries: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.s) {
            HStack(spacing: FieldNotes.Spacing.s) {
                Image(systemName: "waveform")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(FieldNotes.ColorToken.amber)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().stroke(FieldNotes.ColorToken.amber, lineWidth: 1))
                Text("CaptainsLog")
                    .font(FieldNotes.Typography.title(20))
                    .foregroundStyle(FieldNotes.ColorToken.primaryText)
            }
            .padding(.bottom, FieldNotes.Spacing.xxl)

            FieldNotesSidebarItem(title: "Logs", icon: "doc.text", isSelected: section == .entries) {
                section = .entries
                onShowEntries()
            }
            FieldNotesSidebarItem(title: "Context", icon: "pencil", isSelected: section == .context) {
                section = .context
            }
            FieldNotesSidebarItem(title: "Settings", icon: "gearshape", isSelected: section == .settings) {
                section = .settings
            }
            .overlay(alignment: .trailing) {
                Circle()
                    .fill(FieldNotes.ColorToken.amber)
                    .frame(width: 6, height: 6)
                    .padding(.trailing, 12)
                    .opacity(appState.updates.availableVersion != nil || appState.updates.needsRestart ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Update available")
            }

            Spacer()
            Text("PRIVATE VOICE NOTES")
                .font(FieldNotes.Typography.metadata(10))
                .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
        }
        .padding(FieldNotes.Spacing.xl)
        .frame(width: 248, alignment: .leading)
        .background(FieldNotes.ColorToken.surface)
    }

}

private struct FieldNotesSidebarItem: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    @CLState private var isHovered = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(FieldNotes.Typography.body(15, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isSelected || isHovered ? FieldNotes.ColorToken.primaryText : FieldNotes.ColorToken.secondaryText)
                .padding(.horizontal, FieldNotes.Spacing.s)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous))
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    private var background: Color {
        if isSelected { return FieldNotes.ColorToken.raisedSurface }
        return isHovered ? FieldNotes.ColorToken.raisedSurface.opacity(0.55) : .clear
    }
}

private struct FieldNotesEntriesView: View {
    @Environment(AppState.self) private var appState
    @Binding var deleteTarget: LogEntry?
    @Binding var categoryFilter: CategoryFilter
    let scrollMemory: ListScrollMemory
    let onSelect: (LogEntry) -> Void
    @CLState private var scrollPosition: ScrollPosition

    init(deleteTarget: Binding<LogEntry?>, categoryFilter: Binding<CategoryFilter>,
         scrollMemory: ListScrollMemory, onSelect: @escaping (LogEntry) -> Void) {
        _deleteTarget = deleteTarget
        _categoryFilter = categoryFilter
        self.scrollMemory = scrollMemory
        self.onSelect = onSelect
        // The list is rebuilt after an entry closes; start where the reader left it.
        _scrollPosition = CLState(initialValue: ScrollPosition(y: scrollMemory.offset))
    }

    private var availableCategories: [String] {
        Set(appState.config.categories.compactMap { Categorize.Category(rawValue: $0)?.folderName }
            + appState.allEntries.map { CategoryFilter.key(for: $0.path) }).sorted()
    }
    private var visibleEntries: [LogEntry] {
        appState.allEntries.filter { categoryFilter.includes($0.category) }
    }
    private var visibleSearchResults: [SearchResult] {
        appState.search.results.filter { categoryFilter.includes(path: $0.path) }
    }

    private var groups: [(date: Date, entries: [LogEntry])] {
        let calendar = Calendar.current
        return Dictionary(grouping: visibleEntries) { entry in
            guard let date = entry.sortDate ?? entry.recordingDate else { return Date.distantPast }
            return calendar.startOfDay(for: date)
        }
        .map { (date: $0.key, entries: $0.value) }
        .sorted { $0.date > $1.date }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !appState.pendingEntries.isEmpty || appState.lifecycle.hasActivity || appState.errorMessage != nil { queueStrip }
            if appState.search.isActive {
                searchContent
            } else if appState.allEntries.isEmpty {
                emptyState
            } else if visibleEntries.isEmpty {
                searchStatus(icon: "line.3.horizontal.decrease.circle", title: "No logs in selected categories",
                             detail: "Select another category or choose All categories.", showProgress: false)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.date) { group in
                            dateHeader(label(for: group.date))
                            ForEach(group.entries) { entry in
                                FieldNotesEntryRow(entry: entry, deleteTarget: $deleteTarget) {
                                    onSelect(entry)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, FieldNotes.Spacing.xl)
                    .padding(.bottom, 120)
                }
                .scrollPosition($scrollPosition)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, offset in
                    scrollMemory.offset = offset
                }
            }
        }
        .frame(maxWidth: 1040)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: categoryFilter.excluded) { _, excluded in
            appState.search.updateCategoryFilter(excluded, dataDir: appState.dataDir)
        }
    }

    private var header: some View {
        VStack(spacing: FieldNotes.Spacing.m) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Logs")
                        .font(FieldNotes.Typography.title(28))
                        .foregroundStyle(FieldNotes.ColorToken.primaryText)
                    Text("Your thoughts, captured and organized")
                        .font(FieldNotes.Typography.body(13))
                        .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                }
                Spacer()
                Text(categoryFilter.includesAll ? "\(appState.allEntries.count) logs" : "\(visibleEntries.count) of \(appState.allEntries.count) logs")
                    .font(FieldNotes.Typography.metadata())
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
            }
            HStack(spacing: FieldNotes.Spacing.s) {
                FieldNotesSearchField(
                    text: Binding(
                        get: { appState.search.query },
                        set: { appState.search.updateQuery($0, dataDir: appState.dataDir) }
                    ),
                    isWorking: searchIsWorking
                )
                FieldNotesCategoryFilterButton(categories: availableCategories, filter: $categoryFilter)
            }
        }
        .padding(.horizontal, FieldNotes.Spacing.xl)
        .padding(.vertical, FieldNotes.Spacing.xl)
    }

    private var searchIsWorking: Bool {
        switch appState.search.state {
        case .preparingModel, .indexing, .searching: true
        case .idle, .ready, .error: false
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        switch appState.search.state {
        case .idle, .preparingModel:
            searchStatus(icon: "arrow.down.circle", title: "Preparing smart search",
                         detail: "Find related thoughts, even when you use different words.")
        case .indexing(let message, let completed, let total):
            searchStatus(icon: "text.magnifyingglass", title: "Preparing your logs for search",
                         detail: total > 0 ? "\(message) · \(completed) of \(total)" : message)
        case .searching:
            searchStatus(icon: "waveform.path.ecg", title: "Finding related logs",
                         detail: "Looking for logs related to your search.")
        case .ready:
            if visibleSearchResults.isEmpty {
                searchStatus(icon: "scope", title: "No matching logs",
                             detail: categoryFilter.includesAll ? "Try describing the idea another way." : "Try another category or choose All categories.", showProgress: false)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: FieldNotes.Spacing.s) {
                            Text("SEARCH RESULTS · MOST RELEVANT FIRST")
                                .font(FieldNotes.Typography.metadata(10, weight: .semibold))
                                .foregroundStyle(FieldNotes.ColorToken.mutedAmber)
                            Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)
                        }
                        .padding(.top, FieldNotes.Spacing.l)
                        .padding(.bottom, FieldNotes.Spacing.xs)

                        ForEach(Array(visibleSearchResults.enumerated()), id: \.element.stem) { index, result in
                            FieldNotesSearchResultRow(result: result, rank: index + 1) {
                                if let entry = appState.allEntries.first(where: { $0.stem == result.stem }) {
                                    onSelect(entry)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, FieldNotes.Spacing.xl)
                    .padding(.bottom, 120)
                }
            }
        case .error(let message):
            VStack(spacing: FieldNotes.Spacing.m) {
                searchStatusContent(
                    icon: "exclamationmark.triangle",
                    title: "Smart search stopped",
                    detail: message,
                    showProgress: false
                )
                FieldNotesButton(title: "Try again", kind: .primary) {
                    appState.search.retry(dataDir: appState.dataDir)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 90)
        }
    }

    private func searchStatus(
        icon: String, title: String, detail: String, showProgress: Bool = true
    ) -> some View {
        searchStatusContent(
            icon: icon, title: title, detail: detail, showProgress: showProgress
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, FieldNotes.Spacing.xl)
        .padding(.bottom, 90)
    }

    private func searchStatusContent(
        icon: String, title: String, detail: String, showProgress: Bool
    ) -> some View {
        VStack(spacing: FieldNotes.Spacing.s) {
            ZStack {
                Circle()
                    .stroke(FieldNotes.ColorToken.stroke, lineWidth: 1)
                    .frame(width: 48, height: 48)
                if showProgress {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(FieldNotes.ColorToken.amber)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(FieldNotes.ColorToken.mutedAmber)
                }
            }
            Text(title)
                .font(FieldNotes.Typography.title(19))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            Text(detail)
                .font(FieldNotes.Typography.body(13))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: 420)
        }
    }

    private var queueStrip: some View {
        let behavior = QueueStripBehavior(
            isProcessing: appState.isProcessing,
            statusMessage: appState.statusMessage,
            pendingCount: appState.pendingEntries.count,
            hasScheduledWork: appState.lifecycle.hasScheduledWork,
            hasActivity: appState.lifecycle.hasActivity || appState.errorMessage != nil,
            isRecording: appState.isRecording,
            modelSetup: queueModelSetup,
            failedCount: appState.pendingEntries.count { appState.processing.failureMessage(for: $0.stem) != nil }
        )
        return HStack(spacing: FieldNotes.Spacing.s) {
            if appState.lifecycle.showsProgress {
                ProgressView().controlSize(.small)
            }
            FieldNotesStatus(state: notificationState,
                             label: behavior.statusLabel)
                .textSelection(.enabled)
            Spacer()
            if case .downloading(_, let progress) = appState.modelState, progress > 0 {
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .font(FieldNotes.Typography.metadata(12))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .fixedSize()
            }
            if let action = behavior.action {
                FieldNotesButton(title: action.title, kind: action.isPrimary ? .primary : .secondary) {
                    switch action {
                    case .pause: appState.pauseProcessing()
                    case .processPending, .resume, .retryFailed: appState.batchResumePending()
                    case .retryDownload: appState.ensureModelsDownloaded()
                    }
                }
            }
        }
        .padding(.horizontal, FieldNotes.Spacing.xl)
        .padding(.vertical, FieldNotes.Spacing.s)
        .background(FieldNotes.ColorToken.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1) }
    }

    private var queueModelSetup: QueueStripModelSetup {
        switch appState.modelState {
        case .ready: .ready
        case .error: .failed
        default: .preparing
        }
    }

    private var notificationState: FieldNotesStatus.State {
        if case .error = appState.modelState { return .failed }
        if appState.errorMessage != nil { return .failed }
        return appState.lifecycle.hasActivity ? .active : .paused
    }

    private var emptyState: some View {
        VStack(spacing: FieldNotes.Spacing.s) {
            Image(systemName: "waveform")
                .font(.system(size: 30))
                .foregroundStyle(FieldNotes.ColorToken.mutedAmber)
            Text("Capture your first thought")
                .font(FieldNotes.Typography.title(20))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            Text("Record a thought below. CaptainsLog turns it into a note, without uploading your recording.")
                .font(FieldNotes.Typography.body())
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(.horizontal, FieldNotes.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 90)
    }

    private func dateHeader(_ title: String) -> some View {
        HStack(spacing: FieldNotes.Spacing.s) {
            Text(title)
                .font(FieldNotes.Typography.body(13, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)
        }
        .padding(.top, FieldNotes.Spacing.l)
        .padding(.bottom, FieldNotes.Spacing.xs)
    }

    private func label(for date: Date?) -> String {
        guard let date else { return "Unknown date" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate(
            calendar.isDate(date, equalTo: .now, toGranularity: .year) ? "EEEEdMMMM" : "EEEEdMMMMy"
        )
        return formatter.string(from: date)
    }
}

private struct FieldNotesSearchField: View {
    @Binding var text: String
    let isWorking: Bool
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: FieldNotes.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(focused || !text.isEmpty
                    ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.tertiaryText)
                .frame(width: 18)
            TextField(
                "Search ideas, decisions, people, or projects",
                text: $text
            )
            .textFieldStyle(.plain)
            .font(FieldNotes.Typography.body(13))
            .foregroundStyle(FieldNotes.ColorToken.primaryText)
            .focused($focused)
        .accessibilityLabel("Search logs by meaning")

            ProgressView()
                .controlSize(.small)
                .tint(FieldNotes.ColorToken.amber)
                .opacity(isWorking ? 1 : 0)
                .frame(width: 20, height: 20)

            Button {
                text = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(text.isEmpty ? 0 : 1)
            .allowsHitTesting(!text.isEmpty)
            .accessibilityLabel("Clear search")
        }
        .padding(.horizontal, FieldNotes.Spacing.m)
        .frame(height: 40)
        .background(FieldNotes.ColorToken.surface)
        .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous)
                .stroke(focused ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.stroke,
                        lineWidth: focused ? 1.5 : 1)
        }
        .animation(.easeOut(duration: 0.12), value: focused)
    }
}

private struct FieldNotesSearchResultRow: View {
    let result: SearchResult
    let rank: Int
    let onSelect: () -> Void
    @CLState private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: FieldNotes.Spacing.m) {
                VStack(alignment: .leading, spacing: FieldNotes.Spacing.xs) {
                    HStack(spacing: FieldNotes.Spacing.s) {
                        Text(result.matchKind == .keyword ? "KEYWORD MATCH" : "RELATED PASSAGE")
                            .font(FieldNotes.Typography.metadata(9, weight: .semibold))
                            .foregroundStyle(result.matchKind == .keyword
                                ? FieldNotes.ColorToken.mutedAmber
                                : FieldNotes.ColorToken.tertiaryText)
                        Text(String(format: "%02d", rank))
                            .font(FieldNotes.Typography.metadata(9))
                            .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                    }
                    Text(highlighted(
                        LogTitle.make(from: result.displayName),
                        baseFont: FieldNotes.Typography.body(16, weight: .semibold),
                        highlightFont: FieldNotes.Typography.body(16, weight: .bold),
                        baseColor: FieldNotes.ColorToken.primaryText
                    ))
                    .lineLimit(1)
                    Text(highlighted(
                        result.excerpt.replacingOccurrences(of: "\n", with: " "),
                        baseFont: FieldNotes.Typography.body(13),
                        highlightFont: FieldNotes.Typography.body(13, weight: .bold),
                        baseColor: FieldNotes.ColorToken.secondaryText
                    ))
                    .lineLimit(3)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                    .padding(.top, 4)
            }
            .padding(.vertical, FieldNotes.Spacing.m)
            .padding(.horizontal, FieldNotes.Spacing.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(isHovered ? FieldNotes.ColorToken.raisedSurface.opacity(0.65) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous))
        .overlay(alignment: .bottom) {
            Rectangle().fill(FieldNotes.ColorToken.stroke.opacity(0.7)).frame(height: 1)
        }
        .onHover { isHovered = $0 }
        .accessibilityLabel("Search result \(rank), \(LogTitle.make(from: result.displayName))")
        .accessibilityHint("Opens this log")
    }

    private func highlighted(
        _ text: String,
        baseFont: Font,
        highlightFont: Font,
        baseColor: Color
    ) -> AttributedString {
        var attributed = AttributedString(text)
        attributed.font = baseFont
        attributed.foregroundColor = baseColor
        for term in result.matchedTerms {
            let escaped = NSRegularExpression.escapedPattern(for: term)
            guard let expression = try? NSRegularExpression(
                pattern: "(?i)(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])")
            else { continue }
            let fullRange = NSRange(location: 0, length: (text as NSString).length)
            for match in expression.matches(in: text, range: fullRange) {
                guard let stringRange = Range(match.range, in: text),
                      let range = Range(stringRange, in: attributed)
                else { continue }
                attributed[range].font = highlightFont
                attributed[range].foregroundColor = FieldNotes.ColorToken.amber
            }
        }
        return attributed
    }
}

private struct FieldNotesEntryRow: View {
    let entry: LogEntry
    @Environment(AppState.self) private var appState
    @Binding var deleteTarget: LogEntry?
    let onSelect: () -> Void
    @CLState private var isHovered = false
    @CLState private var showsErrorDetails = false
    @CLState private var reprocessStart: Pipeline.Stage?

    private var behavior: EntryRowBehavior { EntryRowBehavior(entry: entry) }

    var body: some View {
        HStack(alignment: .top, spacing: FieldNotes.Spacing.m) {
            Text(entry.recordingTime ?? "—")
                .font(FieldNotes.Typography.metadata(11, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                .frame(width: 56, alignment: .trailing)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: FieldNotes.Spacing.s) {
                    Text(entry.title)
                        .font(FieldNotes.Typography.body(16, weight: .semibold))
                        .foregroundStyle(FieldNotes.ColorToken.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    status
                }

                ZStack(alignment: .topLeading) {
                    if let error = entry.processingError {
                        Text(error)
                            .font(FieldNotes.Typography.metadata(11))
                            .foregroundStyle(FieldNotes.ColorToken.danger)
                            .lineLimit(2)
                            .help(error)
                    } else if let note = behavior.waitingNote {
                        Text(note)
                            .font(FieldNotes.Typography.body(13))
                            .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                            .lineLimit(1)
                    } else if let summary = entry.summary, !summary.isEmpty {
                        Text(summary)
                            .font(FieldNotes.Typography.body(13))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 34, alignment: .topLeading)

                HStack(spacing: FieldNotes.Spacing.s) {
                    if behavior.canOpen {
                        FieldNotesCategoryMarker(category: entry.category)
                    }
                    if behavior.canResume, let title = behavior.resumeTitle {
                        Button {
                            appState.resumeProcessing(stem: entry.stem)
                        } label: {
                            Label(title, systemImage: "arrow.clockwise")
                                .font(FieldNotes.Typography.body(12, weight: .semibold))
                                .foregroundStyle(FieldNotes.ColorToken.amber)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(title) for \(entry.title)")
                    }
                    if let error = entry.processingError {
                        Button("Details") { showsErrorDetails = true }
                            .buttonStyle(.plain)
                            .font(FieldNotes.Typography.body(12))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                            .popover(isPresented: $showsErrorDetails, arrowEdge: .bottom) {
                                Text(error)
                                    .font(FieldNotes.Typography.metadata(12))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: 420, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(FieldNotes.Spacing.m)
                            }
                    }
                    if !entry.tags.isEmpty {
                        Text(entry.tags.prefix(3).map { "#\($0)" }.joined(separator: "   "))
                            .font(FieldNotes.Typography.metadata(11))
                            .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    Menu {
                        if behavior.canRevealInFinder {
                            Button("Reveal in Finder") { NSWorkspace.shared.selectFile(entry.path, inFileViewerRootedAtPath: "") }
                        }
                        if behavior.canResume, let title = behavior.resumeTitle {
                            Button(title) {
                                appState.resumeProcessing(stem: entry.stem)
                            }
                        }
                        if behavior.canReprocess {
                            Menu("Reprocess") {
                                ForEach(Pipeline.reprocessStarts, id: \.self) { stage in
                                    Button(reprocessTitle(stage) + "…") { reprocessStart = stage }
                                }
                            }
                            .disabled(!appState.canReprocessEntry(stem: entry.stem))
                        }
                        Divider()
                        Button("Move to Trash", role: .destructive) { deleteTarget = entry }
                            .disabled(!appState.canDeleteEntry(stem: entry.stem))
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                            .frame(width: 24, height: 24)
                    }
                    .menuStyle(.borderlessButton)
                    .opacity(isHovered ? 1 : 0.7)
                    .accessibilityLabel("Actions for \(entry.title)")
                }
            }
            .frame(height: 92, alignment: .top)
        }
        .padding(.vertical, FieldNotes.Spacing.s)
        .padding(.horizontal, FieldNotes.Spacing.s)
        .contentShape(Rectangle())
        .background(isHovered && behavior.canOpen ? FieldNotes.ColorToken.raisedSurface.opacity(0.65) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous))
        .overlay(alignment: .bottom) { Rectangle().fill(FieldNotes.ColorToken.stroke.opacity(0.7)).frame(height: 1) }
        .onTapGesture {
            if behavior.canOpen { onSelect() }
        }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(behavior.canOpen ? .isButton : [])
        .accessibilityAction(named: "Open enriched entry") {
            if behavior.canOpen { onSelect() }
        }
        .confirmationDialog(
            "Reprocess ‘\(entry.title)’?",
            isPresented: Binding(get: { reprocessStart != nil }, set: { if !$0 { reprocessStart = nil } }),
            presenting: reprocessStart
        ) { stage in
            Button("Reprocess") { appState.reprocessEntry(stem: entry.stem, from: stage) }
            Button("Cancel", role: .cancel) {}
        } message: { stage in
            let summary = reprocessSummary(stage, oneLog: true)
            Text("Keeps the \(summary.kept). Deletes the \(summary.deleted) for this log right away; the note returns when processing finishes.")
        }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    @ViewBuilder
    private var status: some View {
        switch behavior.status {
        case .processed:
            FieldNotesStatus(state: .processed, label: "Processed")
        case .failed:
            FieldNotesStatus(state: .failed, label: "Needs attention")
        case .queued:
            FieldNotesStatus(state: .paused, label: "Queued")
        case .paused:
            FieldNotesStatus(state: .paused, label: "Paused")
        case .active(let label):
            FieldNotesStatus(state: .active, label: label)
        }
    }
}

private struct FieldNotesEntryDetailView: View {
    let entry: LogEntry
    let onBack: () -> Void
    @Environment(AppState.self) private var appState
    @CLState private var markdown = AttributedString()
    @CLState private var loadError: String?
    @CLState private var transcription = ""
    @CLState private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: FieldNotes.Spacing.l) {
                    titleBlock

                    if let summary = entry.summary, !summary.isEmpty {
                        Text(summary)
                            .font(FieldNotes.Typography.logSummary)
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .padding(FieldNotes.Spacing.m)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fieldNotesSurface(.flat)
                    }

                    if let loadError {
                        ContentUnavailableView(
                            "Entry unavailable",
                            systemImage: "doc.badge.exclamationmark",
                            description: Text(loadError)
                        )
                        .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 280)
                    } else {
                        Text(markdown)
                            .font(FieldNotes.Typography.logContent)
                            .foregroundStyle(FieldNotes.ColorToken.primaryText)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(FieldNotes.Spacing.xl)
                .padding(.bottom, FieldNotes.Spacing.xxl)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SavedAudioPlayerView(stem: entry.stem, dataDir: appState.config.dataDir)
        }
        .task(id: entry.path) { loadEntry() }
        .onExitCommand(perform: onBack)
    }

    private var toolbar: some View {
        HStack(spacing: FieldNotes.Spacing.s) {
            Button(action: onBack) {
                Label("All entries", systemImage: "chevron.left")
                    .font(FieldNotes.Typography.body(13, weight: .medium))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .padding(.horizontal, FieldNotes.Spacing.s)
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("[", modifiers: .command)
            .accessibilityHint("Returns to the list of entries")

            Spacer()

            Button {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(transcription, forType: .string)
            } label: {
                Label(copied ? "Copied" : "Copy transcription", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .padding(.horizontal, FieldNotes.Spacing.s)
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .font(FieldNotes.Typography.body(12, weight: .medium))
            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            .disabled(transcription.isEmpty)
            .accessibilityHint("Copies the complete cleaned transcription without summary or metadata")

            if !entry.path.isEmpty {
                Button {
                    NSWorkspace.shared.selectFile(entry.path, inFileViewerRootedAtPath: "")
                } label: {
                    Text("Reveal in Finder")
                        .padding(.horizontal, FieldNotes.Spacing.s)
                        .frame(minHeight: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(FieldNotes.Typography.body(12, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
            }
        }
        .padding(.horizontal, FieldNotes.Spacing.xl)
        .padding(.vertical, FieldNotes.Spacing.s)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.m) {
            Text(entry.title)
                .font(FieldNotes.Typography.title(28))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
                .textSelection(.enabled)

            FieldNotesMetadataFlowLayout(spacing: FieldNotes.Spacing.xs) {
                if let date = entry.sortDate ?? entry.recordingDate {
                    FieldNotesMetadataPill(
                        title: date.formatted(date: .long, time: .omitted),
                        icon: "calendar",
                        kind: .temporal
                    )
                }
                if let time = entry.recordingTime {
                    FieldNotesMetadataPill(title: time, icon: "clock", kind: .temporal)
                }
                if let language = entry.metadata.text("language") {
                    FieldNotesMetadataPill(title: language, icon: "globe", kind: .temporal)
                }
                ForEach(entryCategories, id: \.self) { category in
                    FieldNotesMetadataPill(title: CategoryFilter.title(for: category), icon: "circle.fill",
                                           kind: .category(FieldNotes.ColorToken.category(category)))
                }
            }

            FieldNotesMetadataSection(metadata: entry.metadata)
                .id(entry.path)
        }
    }

    /// Categories the model assigned, falling back to the folder the log is filed in.
    private var entryCategories: [String] {
        let assigned = entry.metadata.list("categories")
        return assigned.isEmpty ? [entry.category] : assigned
    }

    private func loadEntry() {
        transcription = ""
        copied = false
        do {
            let body = try entry.readableBody()
            switch entry.stage {
            case .categorizing, .naming, .enriching, .done:
                transcription = body
            case .recording, .transcribing, .cleaning:
                break
            }
            guard !body.isEmpty else {
                markdown = AttributedString("This entry has no readable content.")
                loadError = nil
                return
            }
            markdown = try AttributedString(
                markdown: body,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            loadError = nil
        } catch {
            transcription = ""
            markdown = AttributedString()
            loadError = error.localizedDescription
        }
    }
}

/// One line for folded log details, e.g.
/// "Geordi La Forge, Jean-Luc Picard +3 · Metaphor Notebook · #language #translation +2".
/// Tag values arrive already prefixed with "#".
func logDetailsPreview(_ groups: [(values: [String], isTag: Bool)], perGroup: Int = 2) -> String {
    groups.filter { !$0.values.isEmpty }.map { group in
        let shown = group.values.prefix(perGroup).joined(separator: group.isTag ? " " : ", ")
        let hidden = group.values.count - perGroup
        return hidden > 0 ? "\(shown) +\(hidden)" : shown
    }.joined(separator: " · ")
}

/// Every frontmatter list or value not already shown in the header, with a label per field.
private struct FieldNotesMetadataSection: View {
    let metadata: Frontmatter

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @CLState private var isExpanded = false
    @CLState private var isHovered = false

    private struct Row: Identifiable {
        let key: String
        let label: String
        let icon: String?
        let kind: FieldNotesMetadataPill.Kind
        let values: [String]
        var id: String { key }
    }

    /// Shown in the header pills or the summary block.
    private static let shownElsewhere: Set<String> = ["summary", "date", "recording_time", "language", "categories"]
    private static let known: [(key: String, label: String, icon: String?, kind: FieldNotesMetadataPill.Kind)] = [
        ("persons", "People", "person", .project),
        ("projects", "Projects", "folder", .project),
        ("companies", "Companies", "building.2", .project),
        ("entities", "Other names", "sparkle", .project),
        ("tags", "Tags", nil, .tag),
    ]

    private var rows: [Row] {
        let known = Dictionary(uniqueKeysWithValues: Self.known.map { ($0.key, $0) })
        let order = Self.known.map(\.key) + metadata.fields.map(\.key).filter {
            known[$0] == nil && !Self.shownElsewhere.contains($0)
        }
        return order.compactMap { key in
            let values = metadata.list(key)
            guard !values.isEmpty else { return nil }
            let field = known[key] ?? (key, key.replacingOccurrences(of: "_", with: " ").capitalized, nil, .temporal)
            return Row(key: key, label: field.label, icon: field.icon, kind: field.kind,
                       values: field.kind == .tag ? values.map { "#\($0)" } : values)
        }
    }

    var body: some View {
        let rows = self.rows
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: FieldNotes.Spacing.xs) {
                disclosure(preview: logDetailsPreview(rows.map { (values: $0.values, isTag: $0.kind == .tag) }))
                if isExpanded {
                    grid(rows).transition(.opacity)
                }
            }
        }
    }

    private func disclosure(preview: String) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { isExpanded.toggle() }
        } label: {
            HStack(spacing: FieldNotes.Spacing.xs) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                Text("DETAILS")
                    .font(FieldNotes.Typography.metadata(10, weight: .semibold))
                Text(preview)
                    .font(FieldNotes.Typography.metadata(11))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .opacity(isExpanded ? 0 : 1)
                    .accessibilityHidden(isExpanded)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isHovered ? FieldNotes.ColorToken.secondaryText : FieldNotes.ColorToken.tertiaryText)
            .frame(minHeight: 27)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Log details")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed. \(preview)")
        .accessibilityHint(isExpanded ? "Hides log metadata" : "Shows all log metadata")
    }

    private func grid(_ rows: [Row]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: FieldNotes.Spacing.m,
             verticalSpacing: FieldNotes.Spacing.xs) {
            ForEach(rows) { row in
                GridRow {
                    Text(row.label.uppercased())
                        .font(FieldNotes.Typography.metadata(10, weight: .semibold))
                        .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                        .frame(height: 27)
                        .gridColumnAlignment(.trailing)
                    FieldNotesMetadataFlowLayout(spacing: FieldNotes.Spacing.xs) {
                        ForEach(Array(row.values.enumerated()), id: \.offset) { _, value in
                            FieldNotesMetadataPill(title: value, icon: row.icon, kind: row.kind)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Log metadata")
    }
}

private struct FieldNotesMetadataPill: View {
    enum Kind: Equatable { case temporal, project, tag, category(Color) }

    let title: String
    let icon: String?
    let kind: Kind

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(iconColor)
            }
            Text(title)
                .font(FieldNotes.Typography.metadata(10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .frame(height: 27)
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(stroke, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var foreground: Color {
        switch kind {
        case .temporal: return FieldNotes.ColorToken.secondaryText
        case .project: return FieldNotes.ColorToken.primaryText
        case .tag: return FieldNotes.ColorToken.amber
        case .category(let tint): return tint
        }
    }

    private var iconColor: Color {
        switch kind {
        case .project: return FieldNotes.ColorToken.mutedAmber
        case .category(let tint): return tint
        case .temporal, .tag: return FieldNotes.ColorToken.tertiaryText
        }
    }

    private var fill: Color {
        switch kind {
        case .temporal: return FieldNotes.ColorToken.raisedSurface
        case .project: return FieldNotes.ColorToken.mutedAmber.opacity(0.08)
        case .tag: return FieldNotes.ColorToken.amber.opacity(0.09)
        case .category(let tint): return tint.opacity(0.09)
        }
    }

    private var stroke: Color {
        switch kind {
        case .temporal: return FieldNotes.ColorToken.stroke
        case .project: return FieldNotes.ColorToken.mutedAmber.opacity(0.28)
        case .tag: return FieldNotes.ColorToken.amber.opacity(0.24)
        case .category(let tint): return tint.opacity(0.3)
        }
    }
}

private struct FieldNotesMetadataFlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        layout(in: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layout(in: bounds.width, subviews: subviews)
        for item in result.items {
            item.subview.place(
                at: CGPoint(x: bounds.minX + item.origin.x, y: bounds.minY + item.origin.y),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }

    private func layout(in maxWidth: CGFloat, subviews: Subviews) -> LayoutResult {
        var items: [LayoutItem] = []
        var cursor = CGPoint.zero
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if cursor.x > 0, cursor.x + size.width > maxWidth {
                cursor.x = 0
                cursor.y += rowHeight + spacing
                rowHeight = 0
            }

            items.append(LayoutItem(subview: subview, origin: cursor))
            contentWidth = max(contentWidth, cursor.x + size.width)
            cursor.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        let width = maxWidth.isFinite ? min(maxWidth, contentWidth) : contentWidth
        return LayoutResult(size: CGSize(width: width, height: cursor.y + rowHeight), items: items)
    }

    private struct LayoutItem {
        let subview: LayoutSubview
        let origin: CGPoint
    }

    private struct LayoutResult {
        let size: CGSize
        let items: [LayoutItem]
    }
}

private struct FieldNotesRecordDock: View {
    @Environment(AppState.self) private var appState

    private var behavior: RecordDockBehavior {
        RecordDockBehavior(
            isRecording: appState.isRecording,
            isPaused: appState.isRecordingPaused,
            inputDeviceCount: appState.inputDevices.count,
            isFinishing: appState.lifecycle.recording == .finishing
        )
    }

    var body: some View {
        HStack(spacing: FieldNotes.Spacing.m) {
            Button {
                if behavior.primaryAction == .stop {
                    appState.stopRecording()
                } else {
                    appState.startRecording()
                }
            } label: {
                ZStack {
                    // Never red: red is reserved for failures and deletion. While paused,
                    // Stop steps back so Resume carries the accent.
                    let isPaused = behavior.pauseAction == .resume
                    Circle().fill(isPaused ? FieldNotes.ColorToken.raisedSurface : FieldNotes.ColorToken.amber)
                    if behavior.primaryAction == .stop {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(isPaused ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.canvas)
                            .frame(width: 17, height: 17)
                    } else {
                        Circle().fill(FieldNotes.ColorToken.canvas).frame(width: 21, height: 21)
                    }
                }
                .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(behavior.primaryAction == .stop ? "Stop recording" : "Start recording")
            .accessibilityHint(behavior.primaryAction == .stop ? "Saves this note and begins processing it." : "Starts a new voice note.")
            .disabled(appState.lifecycle.recording == .finishing ||
                (!appState.isRecording && !appState.canStartRecording))

            if let pauseAction = behavior.pauseAction {
                Button {
                    if pauseAction == .resume {
                        appState.resumeRecording()
                    } else {
                        appState.pauseRecording()
                    }
                } label: {
                    // While paused, Resume is the likely next step, so it takes the accent.
                    Image(systemName: pauseAction == .resume ? "play.fill" : "pause.fill")
                        .foregroundStyle(pauseAction == .resume ? FieldNotes.ColorToken.canvas : FieldNotes.ColorToken.primaryText)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(pauseAction == .resume ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.raisedSurface))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pauseAction == .resume ? "Resume recording" : "Pause recording")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(dockLabel)
                    .font(FieldNotes.Typography.body(14, weight: .medium))
                    .foregroundStyle(appState.isRecording ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.primaryText)
                if behavior.showsAudioLevel {
                    FieldNotesAudioRuler(level: normalizedLevel, height: 22, count: 44)
                } else {
                    Text(appState.lifecycle.recording == .finishing ? "Saving your recording…"
                        : appState.isRecordingPaused ? "Recording is paused" : "Press ⌘R to start a new note")
                        .font(FieldNotes.Typography.body(12))
                        .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                        .frame(height: 22, alignment: .center)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                ForEach(appState.inputDevices) { device in
                    Button {
                        appState.selectedDeviceUID = device.uid
                    } label: {
                        Label(device.name, systemImage: device.uid == appState.selectedDeviceUID ? "checkmark" : "mic")
                    }
                }
            } label: {
                HStack(spacing: FieldNotes.Spacing.xs) {
                    Image(systemName: "mic")
                    Text(selectedDeviceName).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(FieldNotes.Typography.body(13, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
                .padding(.horizontal, FieldNotes.Spacing.s)
                .frame(height: 38)
                .fieldNotesSurface(.flat, radius: FieldNotes.Radius.control)
            }
            .menuStyle(.borderlessButton)
            .disabled(!behavior.canSelectInputDevice)
        }
        .padding(FieldNotes.Spacing.m)
        .fieldNotesSurface(.floating, radius: FieldNotes.Radius.dock)
    }

    private var dockLabel: String {
        if appState.lifecycle.recording == .finishing { return "Saving · \(duration)" }
        if appState.isRecordingPaused { return "Paused · \(duration)" }
        if appState.isRecording { return "Recording · \(duration)" }
        return "Ready to record"
    }

    private var selectedDeviceName: String {
        appState.inputDevices.first { $0.uid == appState.selectedDeviceUID }?.name ?? "No input device"
    }

    private var duration: String { String(format: "%02d:%02d", Int(appState.recordingDuration) / 60, Int(appState.recordingDuration) % 60) }
    private var normalizedLevel: Float { max(0, min(1, (20 * log10(max(appState.audioLevel, 0.0001)) + 60) / 60)) }
}

private struct FieldNotesContextView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Context")
                        .font(FieldNotes.Typography.title(30))
                        .foregroundStyle(FieldNotes.ColorToken.primaryText)
                    Text("Shape the notes created from your recordings.")
                        .font(FieldNotes.Typography.body(14))
                        .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                }
                .padding(.bottom, 8)

                if let error = appState.config.contextSaveError {
                    HStack(spacing: FieldNotes.Spacing.s) {
                        FieldNotesStatus(state: .failed, label: "Couldn’t save changes. Your text is kept here.")
                            .help(error)
                        Spacer()
                        FieldNotesButton(title: "Retry", kind: .primary) { appState.config.retryContextSave() }
                    }
                }

                section("Writing context") {
                    fieldLabel("Personal context")
                    FieldNotesTextEditor(text: $state.personalContext,
                        placeholder: "Your work, interests, and vocabulary.")
                        .accessibilityLabel("Personal context")
                    HStack(alignment: .top, spacing: 12) {
                        helper("Helps CaptainsLog understand your vocabulary during cleanup.")
                        Spacer(minLength: 0)
                        Text("\(appState.personalContext.count) characters")
                            .font(FieldNotes.Typography.metadata(11))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                            .fixedSize()
                    }
                    divider.padding(.vertical, 4)
                    fieldLabel("Name and term corrections")
                    FieldNotesCorrectionsEditor(text: $state.corrections)
                    helper("Help cleanup recognize names and terms.")
                }

                section("Categories") {
                    FieldNotesCategoriesEditor(showsDetails: true)
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .onAppear { appState.config.loadContextFilesIfNeeded() }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(FieldNotes.Typography.title(17))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fieldNotesSurface()
    }

    private var divider: some View {
        Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title).font(FieldNotes.Typography.body(13, weight: .medium))
            .foregroundStyle(FieldNotes.ColorToken.primaryText)
    }

    private func helper(_ text: String) -> some View {
        Text(text).font(FieldNotes.Typography.body(12))
            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FieldNotesSettingsView: View {
    @Environment(AppState.self) private var appState
    @CLState private var showThirdPartyNotices = false
    @CLState private var modelUsage: [ModelStorage.Usage] = []
    @CLState private var storageMessage = ""
    @CLState private var activeEngine: TranscriptionEngine?
    @CLState private var modelList: [ModelStorage.Model] = []
    @CLState private var activityMessage = ""
    @CLState private var confirmsClearActivityLog = false

    var body: some View {
        @Bindable var state = appState
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Settings")
                        .font(FieldNotes.Typography.title(30))
                        .foregroundStyle(FieldNotes.ColorToken.primaryText)
                    Text("Make CaptainsLog work your way.")
                        .font(FieldNotes.Typography.body(14))
                        .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                }
                .padding(.bottom, 8)

                section("Audio input") {
                    HStack(spacing: 12) {
                        Image(systemName: "mic")
                            .font(.system(size: 18))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                        Picker("Microphone", selection: $state.selectedDeviceUID) {
                            if appState.selectedDeviceUID == nil {
                                Text("No input device").tag(nil as String?)
                            }
                            ForEach(appState.inputDevices) { device in
                                Text(device.name).tag(Optional(device.uid))
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .font(FieldNotes.Typography.body(13))
                        .foregroundStyle(FieldNotes.ColorToken.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .disabled(appState.inputDevices.isEmpty)
                        .accessibilityLabel("Microphone")
                        FieldNotesButton(title: "Refresh devices", kind: .secondary) { appState.refreshDevices() }
                    }
                    helper("The microphone currently selected for recordings.")
                }

                section("Storage") {
                    HStack(spacing: 12) {
                        Image(systemName: "folder")
                            .font(.system(size: 19))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                        Text(shortenedPath(appState.dataDir))
                            .font(FieldNotes.Typography.metadata(12))
                            .foregroundStyle(FieldNotes.ColorToken.primaryText)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(FieldNotes.ColorToken.canvas, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(FieldNotes.ColorToken.stroke))
                    HStack(spacing: 8) {
                        FieldNotesButton(title: "Choose folder", kind: .secondary, isDisabled: isDemoMode || !appState.canChangeDataDirectory) {
                            appState.pickDataDirectory()
                        }
                        FieldNotesButton(title: "Reveal in Finder", kind: .secondary) {
                            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: appState.dataDir)
                        }
                    }
                    helper(isDemoMode ? "Demo data stays in this repository's temporary working copy."
                        : "Audio, transcripts, and Markdown notes are saved here.")
                }

                section("Models") {
                    ForEach(modelList) { model in
                        let usage = modelUsage.first { $0.model == model }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                fieldLabel(model.title)
                                helper(usage.map { $0.installed
                                    ? ByteCountFormatter.string(fromByteCount: $0.bytes, countStyle: .file) + " on disk"
                                    : "Not downloaded" } ?? "Checking disk usage…")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if let engine = model.engine {
                                speechModelControls(engine, installed: usage?.installed == true)
                            }
                        }
                        .frame(height: 52)
                    }
                    helper("Voxtral Small is the most accurate and needs 32 GB of memory; Voxtral Mini works on 16 GB Macs. Missing models download automatically. Smart search downloads its model on first use.")
                    helper(storageMessage)
                        .lineLimit(2)
                        .frame(height: 36, alignment: .topLeading)
                        .opacity(storageMessage.isEmpty ? 0 : 1)
                }
                section("Updates") { updatePreferences }
                section("Processing outputs") { FieldNotesProcessingOutputControls(appState: appState) }

                section("Diagnostics") { diagnosticsControls }

                section("About") {
                    HStack(spacing: 12) {
                        Text(appState.versionString)
                            .font(FieldNotes.Typography.metadata(11))
                            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                        Spacer()
                        FieldNotesButton(title: "Third-party notices", kind: .secondary) {
                            showThirdPartyNotices = true
                        }
                    }
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showThirdPartyNotices) { ThirdPartyNoticesView() }
        .task(id: appState.models.modelsReady) { await refreshModelUsage() }
    }

    @ViewBuilder
    private func speechModelControls(_ engine: TranscriptionEngine, installed: Bool) -> some View {
        if engine == activeEngine {
            helper("In use")
        } else {
            HStack(spacing: 8) {
                FieldNotesButton(title: installed ? "Use" : "Download and use", kind: .secondary) {
                    storageMessage = ""
                    do {
                        try appState.useTranscriptionEngine(engine)
                        activeEngine = engine
                    } catch { storageMessage = error.localizedDescription }
                    Task { await refreshModelUsage() }
                }
                if installed {
                    FieldNotesButton(title: "Delete", kind: .secondary) {
                        do {
                            try appState.deleteSpeechModel(engine)
                            storageMessage = "\(engine.spec.label) moved to the Trash."
                        } catch { storageMessage = error.localizedDescription }
                        Task { await refreshModelUsage() }
                    }
                }
            }
        }
    }

    /// Reads the config once off the main thread for the model list, the active engine and disk usage.
    private func refreshModelUsage() async {
        do {
            let snapshot = try await Task.detached(priority: .utility) { () -> ([ModelStorage.Model], TranscriptionEngine, [ModelStorage.Usage]) in
                let config = CaptainsLogConfig.load()
                return (ModelStorage.Model.allCases, TranscriptionEngine.current(config: config), try ModelStorage.usage(config: config))
            }.value
            (modelList, activeEngine, modelUsage) = snapshot
        } catch { storageMessage = error.localizedDescription }
    }

    private var updatePreferences: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { appState.updates.automaticChecks },
                set: { appState.updates.setAutomaticChecks($0) }
            )) {
                preferenceLabel("Automatic update checks", description: "Check once a day while the app is open.")
            }
            .toggleStyle(FieldNotesToggleStyle())
            .disabled(!appState.updates.supported)

            divider
            Toggle(isOn: Binding(
                get: { appState.updates.automaticUpdates },
                set: { appState.updates.setAutomaticUpdates($0) }
            )) {
                preferenceLabel("Install when idle",
                    description: "Wait for recording and processing to finish, then restart.")
            }
            .toggleStyle(FieldNotesToggleStyle(appearance: .checkbox))
            .padding(.leading, 16)
            .disabled(!appState.updates.supported || !appState.updates.automaticChecks)

            divider
            HStack(spacing: 8) {
                FieldNotesButton(title: "Check for updates", kind: .secondary,
                    isDisabled: !appState.updates.supported || appState.updates.isChecking
                        || appState.updates.isInstalling || appState.updates.needsRestart) {
                    Task { await appState.updates.check() }
                }
                FieldNotesButton(title: appState.updates.needsRestart ? "Restart app" : "Install update", kind: .primary,
                    isDisabled: appState.updates.needsRestart
                        ? !appState.lifecycle.canRestartForUpdate
                        : appState.updates.availableVersion == nil || appState.updates.isChecking
                            || appState.updates.isInstalling || !appState.canInstallUpdate) {
                    if appState.updates.needsRestart { appState.updates.restart() }
                    else { Task { await appState.installUpdate() } }
                }
            }
            if appState.updates.isInstalling {
                HStack(spacing: 10) {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .frame(width: 72)
                        .accessibilityLabel("Update progress")
                    helper("Downloading and installing update…")
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .help("Downloading and installing update…")
            } else {
                helper(appState.updates.supported ? appState.updates.message
                    : "Auto-updates are available in the installed app, outside demo mode.")
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 48, alignment: .topLeading)
                    .help(appState.updates.message)
            }
        }
    }

    private var diagnosticsControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            helper("CaptainsLog keeps an activity log of what it does and how each step ends: stages, timings, token counts and error types. It never contains your recordings, transcripts, notes, filenames or model output, so you can share it when reporting a problem.")
            HStack(spacing: 8) {
                FieldNotesButton(title: "Copy activity log", kind: .secondary) {
                    Task {
                        let text = await Task.detached(priority: .utility) { ActivityLog.contents() }.value
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        let lines = text.split(separator: "\n").count
                        activityMessage = lines == 0 ? "The activity log is empty."
                            : "Copied \(lines) line\(lines == 1 ? "" : "s") to the clipboard."
                    }
                }
                FieldNotesButton(title: "Clear activity log…", kind: .secondary) {
                    confirmsClearActivityLog = true
                }
                .confirmationDialog("Clear the activity log?", isPresented: $confirmsClearActivityLog) {
                    Button("Clear", role: .destructive) { clearActivityLog() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This removes every recorded step. It can’t be undone.")
                }
            }
            helper(activityMessage)
                .opacity(activityMessage.isEmpty ? 0 : 1)
        }
    }

    private func clearActivityLog() {
        Task {
            let result = await Task.detached(priority: .utility) { Result { try ActivityLog.clear() } }.value
            switch result {
            case .success: activityMessage = "Activity log cleared."
            case .failure(let error): activityMessage = error.localizedDescription
            }
        }
    }

    private var isDemoMode: Bool {
        ProcessInfo.processInfo.environment["CAPTAINSLOG_DEMO_MODE"] == "1"
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(FieldNotes.Typography.title(17))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fieldNotesSurface()
    }

    private var divider: some View {
        Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title).font(FieldNotes.Typography.body(13, weight: .medium))
            .foregroundStyle(FieldNotes.ColorToken.primaryText)
    }

    private func preferenceLabel(_ title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(FieldNotes.Typography.body(14, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            helper(description)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func helper(_ text: String) -> some View {
        Text(text).font(FieldNotes.Typography.body(12))
            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func shortenedPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

private struct ThirdPartyNoticesView: View {
    @Environment(\.dismiss) private var dismiss

    private let licenseFolderURL = Bundle.main.resourceURL?
        .appendingPathComponent("ThirdPartyLicenses", isDirectory: true)

    var body: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.l) {
            HStack {
                Text("Third-party notices")
                    .font(FieldNotes.Typography.title(24))
                    .foregroundStyle(FieldNotes.ColorToken.primaryText)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: FieldNotes.Spacing.l) {
                    notice("Open-source software", "CaptainsLog includes Swift packages, sqlite-vec, llama.cpp, and LLVM OpenMP. Their license texts are bundled with the app.", url: "https://github.com/ggml-org/llama.cpp")
                    notice("Voxtral Small 24B · Apache-2.0", "Downloaded separately; this MLX 4-bit build is a community conversion of Mistral's Voxtral model.", url: "https://huggingface.co/MarkusKaemmerer/Voxtral-Small-24B-2507-4bit-dense-encoder")
                    notice("Voxtral Mini 3B · Apache-2.0", "Downloaded separately; this MLX 8-bit build is a community conversion of Mistral's Voxtral model.", url: "https://huggingface.co/MarkusKaemmerer/Voxtral-Mini-3B-2507-8bit-dense-encoder")
                    notice("Qwen 3.5 9B GGUF · Apache-2.0", "Downloaded separately; this GGUF is a community conversion of the Qwen model.", url: "https://huggingface.co/bartowski/Qwen_Qwen3.5-9B-GGUF")
                    notice("multilingual-e5-small GGUF · MIT", "Downloaded separately; this Q8_0 GGUF is a community conversion of the E5 model.", url: "https://huggingface.co/TwinSunsLLC/multilingual-e5-small-gguf")
                    notice("Evaluation examples", "The test corpus includes unofficial Star Trek fan-created examples and readings from published literary works. The respective rights remain with their owners. CaptainsLog is unaffiliated with Star Trek rights holders.", url: "https://github.com/vnglst/CaptainsLog/blob/main/THIRD-PARTY-NOTICES.md")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                if let licenseFolderURL, FileManager.default.fileExists(atPath: licenseFolderURL.path) {
                    FieldNotesButton(title: "Open full license texts", kind: .secondary) {
                        NSWorkspace.shared.open(licenseFolderURL)
                    }
                }
                Spacer()
            }
        }
        .padding(FieldNotes.Spacing.xl)
        .frame(minWidth: 560, minHeight: 480)
        .background(FieldNotes.ColorToken.canvas)
        .preferredColorScheme(.dark)
    }

    private func notice(_ title: String, _ detail: String, url: String) -> some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.xs) {
            Text(title)
                .font(FieldNotes.Typography.title(16))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            Text(detail)
                .font(FieldNotes.Typography.body(13))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let destination = URL(string: url) {
                Link("Source and license details", destination: destination)
                    .font(FieldNotes.Typography.body(12))
                    .tint(FieldNotes.ColorToken.amber)
            }
        }
        .padding(FieldNotes.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fieldNotesSurface()
    }
}

private struct FieldNotesTextEditor: View {
    @Binding var text: String
    let placeholder: String
    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty { Text(placeholder).font(FieldNotes.Typography.body(13)).foregroundStyle(FieldNotes.ColorToken.tertiaryText).padding(FieldNotes.Spacing.s).allowsHitTesting(false) }
            TextEditor(text: $text).scrollContentBackground(.hidden).font(FieldNotes.Typography.body(13)).foregroundStyle(FieldNotes.ColorToken.primaryText).tint(FieldNotes.ColorToken.amber).frame(minHeight: 96).padding(4)
        }
        .fieldNotesSurface(.flat, radius: FieldNotes.Radius.control)
    }
}

private struct FieldNotesOnboardingView: View {
    @Environment(AppState.self) private var appState
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: FieldNotes.Spacing.l) {
                Image(systemName: "waveform").font(.system(size: 30)).foregroundStyle(FieldNotes.ColorToken.amber)
                Text("CaptainsLog").font(FieldNotes.Typography.title(23)).foregroundStyle(FieldNotes.ColorToken.primaryText)
                Spacer()
                Text("1  Storage").font(FieldNotes.Typography.metadata()).foregroundStyle(FieldNotes.ColorToken.amber)
                Text("2  Categories").font(FieldNotes.Typography.metadata()).foregroundStyle(FieldNotes.ColorToken.secondaryText)
            }
            .padding(FieldNotes.Spacing.xxl).frame(width: 230, alignment: .leading).background(FieldNotes.ColorToken.surface)
            ScrollView {
                VStack(alignment: .leading, spacing: FieldNotes.Spacing.xl) {
                    Text("Your thoughts. Kept private.").font(FieldNotes.Typography.title(32)).foregroundStyle(FieldNotes.ColorToken.primaryText)
                    Text("Turn your recordings into clear, organized notes. Choose where to save your recordings and notes.").font(FieldNotes.Typography.body(15)).foregroundStyle(FieldNotes.ColorToken.secondaryText).fixedSize(horizontal: false, vertical: true)
                    if appState.modelState != .ready {
                        HStack(spacing: FieldNotes.Spacing.s) {
                            if case .downloading = appState.modelState {
                                ProgressView().controlSize(.small)
                            }
                            Text(appState.lifecycle.modelStatusMessage)
                                .font(FieldNotes.Typography.body(13))
                                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                            if case .error = appState.modelState {
                                FieldNotesButton(title: "Retry download", kind: .secondary) {
                                    appState.ensureModelsDownloaded()
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: FieldNotes.Spacing.s) {
                        Text("Storage location").font(FieldNotes.Typography.title(18)).foregroundStyle(FieldNotes.ColorToken.primaryText)
                        Text(shortenedPath(appState.dataDir)).font(FieldNotes.Typography.metadata(12)).foregroundStyle(FieldNotes.ColorToken.primaryText)
                        FieldNotesButton(title: "Choose folder") { appState.pickDataDirectory() }
                    }.padding(FieldNotes.Spacing.m).fieldNotesSurface()
                    VStack(alignment: .leading, spacing: FieldNotes.Spacing.s) {
                        Text("Categories").font(FieldNotes.Typography.title(18))
                        FieldNotesCategoriesEditor()
                    }.padding(FieldNotes.Spacing.m).fieldNotesSurface()
                    Spacer()
                    HStack { Text("Your recordings and notes aren’t uploaded").font(FieldNotes.Typography.body(13)).foregroundStyle(FieldNotes.ColorToken.secondaryText); Spacer(); FieldNotesButton(title: "Set up CaptainsLog") { appState.completeFirstRun() } }
                }
                .padding(FieldNotes.Spacing.xxl)
            }
        }
        .frame(width: 720, height: 680)
        .background(FieldNotes.ColorToken.canvas)
        .preferredColorScheme(.dark)
    }
    private func shortenedPath(_ path: String) -> String { let home = FileManager.default.homeDirectoryForCurrentUser.path; return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path }
}

private struct FieldNotesDeleteDialog: View {
    let entry: LogEntry
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: FieldNotes.Spacing.l) {
            Image(systemName: "trash").font(.system(size: 28)).foregroundStyle(FieldNotes.ColorToken.danger)
            Text("Move to Trash?").font(FieldNotes.Typography.title(22)).foregroundStyle(FieldNotes.ColorToken.primaryText)
            Text("All files for ‘\(entry.title)’ will be moved to the Trash. You can recover them from there.").font(FieldNotes.Typography.body(13)).foregroundStyle(FieldNotes.ColorToken.secondaryText).multilineTextAlignment(.center)
            HStack { FieldNotesButton(title: "Cancel", kind: .secondary) { dismiss() }; FieldNotesButton(title: "Move to Trash", kind: .destructive) { onConfirm(); dismiss() } }
        }
        .padding(FieldNotes.Spacing.xxl).frame(width: 420).background(FieldNotes.ColorToken.surface).preferredColorScheme(.dark)
    }
}
