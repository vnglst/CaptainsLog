import CaptainsLogCore
import SwiftUI

/// Shared by Context and the initial setup, without touching stored entries.
/// Follows the macOS list editor pattern: a bordered list with +/− below it, and the
/// selected category's fields underneath.
struct FieldNotesCategoriesEditor: View {
    @Environment(AppState.self) private var appState
    @CLState private var selection: String?
    /// Set to a category to focus its name field (after adding or choosing Rename).
    @CLState private var nameFocusRequest: String?
    /// Identity of the details form: new for another category, kept through a rename so
    /// Tab from Name to Description does not land in a replaced field.
    @CLState private var formID = UUID()
    @CLState private var renamedTo: String?

    var showsDetails = false

    private static let rowHeight: CGFloat = 40
    private var categories: [String] { appState.config.categories }

    var body: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.m) {
            VStack(spacing: 0) {
                list
                Divider().overlay(FieldNotes.ColorToken.stroke)
                toolbar
            }
            .background(FieldNotes.ColorToken.canvas, in: RoundedRectangle(cornerRadius: FieldNotes.Radius.control))
            .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control))
            .overlay {
                RoundedRectangle(cornerRadius: FieldNotes.Radius.control)
                    .stroke(FieldNotes.ColorToken.stroke, lineWidth: 1)
                    .allowsHitTesting(false)
            }

            if let selection, categories.contains(selection) {
                CategoryDetailsForm(
                    raw: selection,
                    details: description(for: selection),
                    showsDetails: showsDetails,
                    nameFocusRequest: $nameFocusRequest,
                    onRename: { rename(selection, to: $0) },
                    onEditDetails: { appState.config.categoryDescriptions[selection] = Categorize.descriptionOverride($0, for: selection) }
                )
                .id(formID)
            } else if categories.isEmpty {
                Text("Add a category before processing recordings.")
                    .font(FieldNotes.Typography.body(12))
                    .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(FieldNotes.ColorToken.primaryText)
        .onAppear { if selection == nil { selection = categories.first } }
        .onChange(of: selection) { _, new in
            if new != nil, new == renamedTo { renamedTo = nil } else { formID = UUID() }
        }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(categories, id: \.self) { raw in
                CategoryRow(raw: raw, details: showsDetails ? description(for: raw) : nil)
                    .tag(raw)
                    .contextMenu {
                        Button("Rename") {
                            selection = raw
                            nameFocusRequest = raw
                        }
                        Divider()
                        Button("Delete", role: .destructive) { remove(raw) }
                    }
            }
            .onMove { appState.config.categories.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, Self.rowHeight)
        .frame(height: CGFloat(max(categories.count, 1)) * Self.rowHeight + 8)
        .onDeleteCommand { if let selection { remove(selection) } }
        .overlay {
            if categories.isEmpty {
                Text("No categories")
                    .font(FieldNotes.Typography.body(13))
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
            }
        }
        .accessibilityLabel("Categories")
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            toolbarButton("plus", help: "Add a category", action: addCategory)
            Divider().frame(height: 14)
            toolbarButton("minus", help: "Remove the selected category", isDisabled: selection == nil) {
                if let selection { remove(selection) }
            }
            Spacer()
            if categories.count > 1 {
                Text("Drag to reorder")
                    .font(FieldNotes.Typography.body(11))
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                    .padding(.trailing, FieldNotes.Spacing.xs)
            }
        }
        .frame(height: 24)
    }

    private func toolbarButton(_ symbol: String, help: String, isDisabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(isDisabled ? FieldNotes.ColorToken.tertiaryText : FieldNotes.ColorToken.primaryText)
        .disabled(isDisabled)
        .help(help)
        .accessibilityLabel(help)
    }

    private func description(for raw: String) -> String {
        Categorize.effectiveDescription(for: raw, in: appState.config.categoryDescriptions) ?? ""
    }

    private func addCategory() {
        let existing = Set(categories)
        let raw = (1...).lazy
            .compactMap { Categorize.Category(name: $0 == 1 ? "New Category" : "New Category \($0)")?.rawValue }
            .first { !existing.contains($0) }!
        appState.config.categories.append(raw)
        selection = raw
        nameFocusRequest = raw
    }

    private func remove(_ raw: String) {
        guard let index = categories.firstIndex(of: raw) else { return }
        appState.config.categories.remove(at: index)
        if selection == raw {
            selection = categories.indices.contains(index) ? categories[index] : categories.last
        }
    }

    /// Returns the stored raw value, or nil when the name is invalid or taken.
    private func rename(_ raw: String, to name: String) -> String? {
        guard let renamed = appState.config.renameCategory(raw, to: name) else { return nil }
        if selection == raw, renamed != raw {
            renamedTo = renamed
            selection = renamed
        }
        return renamed
    }
}

private struct CategoryRow: View {
    let raw: String
    /// Nil hides the second line (initial setup).
    let details: String?

    private var name: String { CategoryFilter.title(for: raw) }

    var body: some View {
        HStack(spacing: FieldNotes.Spacing.xs) {
            Circle()
                .fill(FieldNotes.ColorToken.category(Categorize.Category(rawValue: raw)?.folderName ?? raw))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                // Single lines keep every row within the list's fixed row height.
                Text(name)
                    .font(FieldNotes.Typography.body(13))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let details {
                    Text(details.isEmpty ? "No description" : details)
                        .font(FieldNotes.Typography.body(11))
                        .foregroundStyle(details.isEmpty ? FieldNotes.ColorToken.tertiaryText : FieldNotes.ColorToken.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, FieldNotes.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Name and description of the selected category. Rebuilt per category (`.id`), so the
/// drafts always start from what the prompt will use.
private struct CategoryDetailsForm: View {
    let raw: String
    let showsDetails: Bool
    @Binding var nameFocusRequest: String?
    /// Returns the stored raw value, or nil to revert the name field.
    let onRename: (String) -> String?
    let onEditDetails: (String) -> Void

    @CLState private var nameDraft: String
    @CLState private var detailsDraft: String
    @FocusState private var nameFocused: Bool

    /// The counter appears only near the limit, so it does not compete with the text.
    private static let counterThreshold = Categorize.descriptionLimit - 50
    private static let labelWidth: CGFloat = 84

    init(raw: String, details: String, showsDetails: Bool, nameFocusRequest: Binding<String?>,
         onRename: @escaping (String) -> String?, onEditDetails: @escaping (String) -> Void) {
        self.raw = raw
        self.showsDetails = showsDetails
        _nameFocusRequest = nameFocusRequest
        self.onRename = onRename
        self.onEditDetails = onEditDetails
        _nameDraft = CLState(initialValue: Self.displayName(raw))
        _detailsDraft = CLState(initialValue: details)
    }

    private static func displayName(_ raw: String) -> String { CategoryFilter.title(for: raw) }

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: FieldNotes.Spacing.s, verticalSpacing: FieldNotes.Spacing.s) {
            GridRow {
                label("Name")
                TextField("Category name", text: $nameDraft)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .onSubmit(commitName)
                    .accessibilityLabel("Category name")
            }
            if showsDetails {
                GridRow {
                    label("Description")
                    VStack(alignment: .leading, spacing: FieldNotes.Spacing.xxs) {
                        TextField("Topics, people or projects that belong here", text: Binding(
                            get: { detailsDraft },
                            set: { text in
                                detailsDraft = String(text.prefix(Categorize.descriptionLimit))
                                onEditDetails(detailsDraft)
                            }
                        ), axis: .vertical)
                        .lineLimit(2...5)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("\(Self.displayName(raw)) category description")
                        HStack(alignment: .firstTextBaseline) {
                            Text("Helps the AI model decide which logs belong here.")
                                .font(FieldNotes.Typography.body(11))
                                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: FieldNotes.Spacing.s)
                            if detailsDraft.count >= Self.counterThreshold {
                                Text("\(detailsDraft.count)/\(Categorize.descriptionLimit)")
                                    .font(FieldNotes.Typography.metadata(11))
                                    .foregroundStyle(detailsDraft.count >= Categorize.descriptionLimit ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.secondaryText)
                                    .accessibilityLabel("\(detailsDraft.count) of \(Categorize.descriptionLimit) characters")
                            }
                        }
                    }
                }
                GridRow {
                    Color.clear.frame(width: 1, height: 1).gridCellUnsizedAxes([.horizontal, .vertical])
                    Text("Renaming applies to new logs. Filed logs keep their folder.")
                        .font(FieldNotes.Typography.body(11))
                        .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear(perform: focusIfRequested)
        .onChange(of: nameFocusRequest) { _, _ in focusIfRequested() }
        .onChange(of: nameFocused) { wasFocused, isFocused in
            if wasFocused, !isFocused { commitName() }
        }
        .onDisappear(perform: commitName)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(FieldNotes.Typography.body(13))
            .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            .frame(width: Self.labelWidth, alignment: .trailing)
            .gridColumnAlignment(.trailing)
    }

    private func focusIfRequested() {
        guard nameFocusRequest == raw else { return }
        nameFocusRequest = nil
        nameFocused = true
    }

    private func commitName() {
        let current = Self.displayName(raw)
        guard nameDraft != current else { return }
        // Show the stored spelling ("side project" is saved as "Side Project").
        nameDraft = onRename(nameDraft).map(Self.displayName) ?? current
    }
}
