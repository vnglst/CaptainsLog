import CaptainsLogCore
import SwiftUI

/// Shared by Context and the initial setup, without touching stored entries.
struct FieldNotesCategoriesEditor: View {
    @Environment(AppState.self) private var appState
    @CLState private var newCategory = ""
    @GestureState private var drag: (category: String, location: CGPoint)?
    @CLState private var categoryFrames: [String: CGRect] = [:]
    @CLState private var editingDetails: String?
    @Namespace private var categorySpace

    var showsDetails = false

    private var dropTarget: String? { drag.flatMap { category(at: $0.location) } }

    private var candidate: Categorize.Category? { Categorize.Category(name: newCategory) }
    private var canAdd: Bool {
        guard let candidate else { return false }
        return !appState.config.categories.contains(candidate.rawValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 6) {
                ForEach(appState.config.categories, id: \.self) { raw in
                    let name = Categorize.Category(rawValue: raw)?.displayName ?? raw
                    let details = description(for: raw)
                    VStack(alignment: .leading, spacing: FieldNotes.Spacing.xs) {
                        HStack {
                            HStack {
                                Image(systemName: "line.3.horizontal")
                                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name)
                                        .font(FieldNotes.Typography.body(13))
                                    if showsDetails {
                                        // One line shows what the model is told about this category.
                                        Text(details.isEmpty ? "Add details for the AI model" : details)
                                            .font(FieldNotes.Typography.body(12))
                                            .foregroundStyle(details.isEmpty ? FieldNotes.ColorToken.tertiaryText : FieldNotes.ColorToken.secondaryText)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 3, coordinateSpace: .named(categorySpace))
                                    .updating($drag) { value, drag, _ in
                                        drag = (raw, value.location)
                                    }
                                    .onEnded { value in
                                        moveCategory(raw, to: category(at: value.location))
                                    }
                            )
                            .help("Drag to reorder categories")
                            if showsDetails {
                                Button {
                                    editingDetails = raw
                                } label: {
                                    Image(systemName: "info.circle")
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Edit details for \(name)")
                                .accessibilityLabel("Edit \(name) category details")
                                .popover(isPresented: Binding(
                                    get: { editingDetails == raw },
                                    set: { if !$0, editingDetails == raw { editingDetails = nil } }
                                ), arrowEdge: .bottom) {
                                    CategoryDetailsEditor(
                                        name: name,
                                        text: details,
                                        onEdit: { appState.config.categoryDescriptions[raw] = Categorize.descriptionOverride($0, for: raw) }
                                    )
                                }
                            }
                            Button {
                                appState.config.categories.removeAll { $0 == raw }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(name) category")
                        }
                    }
                    .padding(8)
                    .background(FieldNotes.ColorToken.canvas, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(RoundedRectangle(cornerRadius: 6))
                    .opacity(drag?.category == raw ? 0.65 : 1)
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(dropTarget == raw ? FieldNotes.ColorToken.secondaryText : .clear, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(
                                key: CategoryFramesKey.self,
                                value: [raw: geometry.frame(in: .named(categorySpace))]
                            )
                        }
                    }
                }
            }
            .coordinateSpace(name: categorySpace)
            .onPreferenceChange(CategoryFramesKey.self) { categoryFrames = $0 }
            HStack {
                TextField("New category", text: $newCategory)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addCategory)
                    .accessibilityLabel("New category")
                FieldNotesButton(title: "Add", kind: .secondary, isDisabled: !canAdd, action: addCategory)
            }
            if appState.config.categories.isEmpty {
                Text("Add a category before processing recordings.")
                    .font(FieldNotes.Typography.body(12))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(FieldNotes.ColorToken.primaryText)
    }

    private func description(for raw: String) -> String {
        Categorize.effectiveDescription(for: raw, in: appState.config.categoryDescriptions) ?? ""
    }

    private func category(at location: CGPoint) -> String? {
        let frames = categoryFrames.filter { appState.config.categories.contains($0.key) }
        guard let left = frames.values.map(\.minX).min(),
              let right = frames.values.map(\.maxX).max(),
              let top = frames.values.map(\.minY).min(),
              let bottom = frames.values.map(\.maxY).max(),
              location.x >= left, location.x <= right,
              location.y >= top, location.y <= bottom else { return nil }
        // Signed distance: negative inside a row, so the row under the pointer wins.
        return frames.min {
            let firstDistance = max($0.value.minY - location.y, location.y - $0.value.maxY)
            let secondDistance = max($1.value.minY - location.y, location.y - $1.value.maxY)
            return firstDistance < secondDistance
        }?.key
    }

    private func moveCategory(_ category: String, to target: String?) {
        guard let target,
              let source = appState.config.categories.firstIndex(of: category),
              let destination = appState.config.categories.firstIndex(of: target),
              source != destination else { return }
        appState.config.categories.move(
            fromOffsets: IndexSet(integer: source),
            toOffset: destination > source ? destination + 1 : destination
        )
    }

    private func addCategory() {
        guard canAdd, let candidate else { return }
        appState.config.categories.append(candidate.rawValue)
        newCategory = ""
    }
}

private struct CategoryDetailsEditor: View {
    let name: String
    let onEdit: (String) -> Void
    @CLState private var draft: String

    /// The counter appears only near the limit, so it does not compete with the text.
    private static let counterThreshold = Categorize.descriptionLimit - 50

    /// A popover is rebuilt each time it opens, so the draft always starts from the
    /// text the prompt will use (the built-in default after clearing).
    init(name: String, text: String, onEdit: @escaping (String) -> Void) {
        self.name = name
        self.onEdit = onEdit
        _draft = CLState(initialValue: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.s) {
            Text(name)
                .font(FieldNotes.Typography.body(13, weight: .semibold))
            TextField("Topics, people or projects that belong here", text: Binding(
                get: { draft },
                set: { text in
                    draft = String(text.prefix(Categorize.descriptionLimit))
                    onEdit(draft)
                }
            ), axis: .vertical)
            .lineLimit(3...6)
            .textFieldStyle(.plain)
            .font(FieldNotes.Typography.body(13))
            .tint(FieldNotes.ColorToken.amber)
            .padding(FieldNotes.Spacing.s)
            .fieldNotesSurface(.flat, radius: FieldNotes.Radius.control)
            .accessibilityLabel("\(name) category details")
            HStack(alignment: .firstTextBaseline) {
                Text("Helps the AI model decide which logs belong in this category.")
                    .font(FieldNotes.Typography.body(12))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: FieldNotes.Spacing.s)
                if draft.count >= Self.counterThreshold {
                    Text("\(draft.count)/\(Categorize.descriptionLimit)")
                        .font(FieldNotes.Typography.metadata(11))
                        .foregroundStyle(draft.count >= Categorize.descriptionLimit ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.secondaryText)
                        .accessibilityLabel("\(draft.count) of \(Categorize.descriptionLimit) characters")
                }
            }
        }
        .padding(FieldNotes.Spacing.m)
        .frame(width: 340)
        .foregroundStyle(FieldNotes.ColorToken.primaryText)
    }
}

private struct CategoryFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, newest in newest })
    }
}
