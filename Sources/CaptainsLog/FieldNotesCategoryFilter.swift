import SwiftUI

/// A coloured dot and name identifying a log's category.
struct FieldNotesCategoryMarker: View {
    let category: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(FieldNotes.ColorToken.category(category))
                .frame(width: 7, height: 7)
            Text(CategoryFilter.title(for: category).uppercased())
                .font(FieldNotes.Typography.metadata(10, weight: .medium))
                .foregroundStyle(FieldNotes.ColorToken.category(category))
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Category \(CategoryFilter.title(for: category))")
    }
}

/// The filter control beside search, shaped like the search field. Its panel stays open
/// while categories are switched on and off; one click per category, one link to reset.
struct FieldNotesCategoryFilterButton: View {
    let categories: [String]
    @Binding var filter: CategoryFilter
    @CLState private var isPresented = false

    private var shown: [String] { categories.filter { filter.includes($0) } }
    private var isFiltered: Bool { shown.count < categories.count }

    private var title: String {
        switch shown.count {
        case categories.count: "All categories"
        case 0: "No categories"
        case 1: CategoryFilter.title(for: shown[0])
        default: "\(shown.count) categories"
        }
    }

    var body: some View {
        Button { isPresented.toggle() } label: {
            HStack(spacing: FieldNotes.Spacing.xs) {
                Text(title)
                    .font(FieldNotes.Typography.body(13))
                    .foregroundStyle(FieldNotes.ColorToken.primaryText)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(FieldNotes.ColorToken.tertiaryText)
            }
            .padding(.horizontal, FieldNotes.Spacing.m)
            .frame(height: 40)
            .background(FieldNotes.ColorToken.surface)
            .clipShape(RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: FieldNotes.Radius.control, style: .continuous)
                    .stroke(isFiltered ? FieldNotes.ColorToken.amber : FieldNotes.ColorToken.stroke,
                            lineWidth: isFiltered ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Filter logs by category, \(title)")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) { panel }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(categories, id: \.self) { category in
                CategoryRow(category: category, isOn: filter.includes(category)) {
                    filter.select(category, selected: !filter.includes(category))
                }
            }
            if isFiltered {
                Rectangle().fill(FieldNotes.ColorToken.stroke).frame(height: 1)
                    .padding(.vertical, FieldNotes.Spacing.xxs)
                Button("Show all categories") { filter.selectAll() }
                    .buttonStyle(.plain)
                    .font(FieldNotes.Typography.body(13))
                    .foregroundStyle(FieldNotes.ColorToken.amber)
                    .padding(.horizontal, FieldNotes.Spacing.s)
                    .frame(height: 32)
            }
        }
        .padding(FieldNotes.Spacing.xxs)
        .frame(width: 220)
        .background(FieldNotes.ColorToken.surface)
        .presentationBackground(FieldNotes.ColorToken.surface)
    }

    private struct CategoryRow: View {
        let category: String
        let isOn: Bool
        let toggle: () -> Void
        @CLState private var isHovered = false

        var body: some View {
            Button(action: toggle) {
                HStack(spacing: FieldNotes.Spacing.s) {
                    Circle()
                        .fill(isOn ? FieldNotes.ColorToken.category(category) : .clear)
                        .strokeBorder(FieldNotes.ColorToken.category(category), lineWidth: 1.5)
                        .frame(width: 10, height: 10)
                    Text(CategoryFilter.title(for: category))
                        .font(FieldNotes.Typography.body(13))
                        .foregroundStyle(isOn ? FieldNotes.ColorToken.primaryText : FieldNotes.ColorToken.tertiaryText)
                    Spacer(minLength: FieldNotes.Spacing.s)
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(FieldNotes.ColorToken.amber)
                        .opacity(isOn ? 1 : 0)
                }
                .padding(.horizontal, FieldNotes.Spacing.s)
                .frame(height: 32)
                .background(isHovered ? FieldNotes.ColorToken.raisedSurface : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
}
