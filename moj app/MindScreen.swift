import PhotosUI
import SwiftData
import SwiftUI

/// The Mind tab: spaces of saved screenshots, links and notes, with search at the bottom.
struct MindScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \MindSpace.createdAt) private var spaces: [MindSpace]
    @Query(sort: \MindItem.createdAt, order: .reverse) private var items: [MindItem]

    @State private var selectedSpaceID: PersistentIdentifier?
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var showingPhotoPicker = false
    @State private var showingLinkSheet = false
    @State private var spaceEditor: SpaceRoute?
    @State private var openItem: MindItem?
    @State private var showingSettings = false

    private var selectedSpace: MindSpace? {
        spaces.first { $0.persistentModelID == selectedSpaceID }
    }

    private var visibleItems: [MindItem] {
        items.filter { item in
            (selectedSpaceID == nil || item.space?.persistentModelID == selectedSpaceID)
                && item.matches(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .mind, spacing: Theme.space4, sections: [
                    ArrangeSection("header", L("Iskanje", "Search")) { header },
                    ArrangeSection("spaces", L("Prostori", "Spaces")) { spaceChips },
                    ArrangeSection("items", L("Shranjeno", "Saved")) {
                        if visibleItems.isEmpty {
                            emptyState
                        } else {
                            MasonryGrid(items: visibleItems) { item in
                                Button { openItem = item } label: { MindCard(item: item) }
                                    .buttonStyle(PressableStyle())
                                    .contextMenu { itemMenu(item) }
                            }
                        }
                    },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
                .animation(Theme.animation, value: visibleItems.map(\.persistentModelID))
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background { ScreenBackground() }
            .arrangeable(.mind)
            .navigationTitle("Mind")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            // Search sits at the bottom, just above the tab bar.
            .safeAreaInset(edge: .bottom) { searchBar }
            .photosPicker(isPresented: $showingPhotoPicker, selection: $pickedPhotos, maxSelectionCount: 20, matching: .images)
            .onChange(of: pickedPhotos) { _, newValue in
                guard !newValue.isEmpty else { return }
                let space = selectedSpace
                Task {
                    await MindImport.addImages(newValue, to: space, in: modelContext)
                    pickedPhotos = []
                }
            }
            .sheet(isPresented: $showingLinkSheet) { MindLinkSheet(defaultSpace: selectedSpace) }
            .sheet(item: $openItem) { item in MindItemView(item: item) }
            .sheet(item: $spaceEditor) { route in
                switch route {
                case .new: MindSpaceEditor(space: nil) { selectedSpaceID = $0.persistentModelID }
                case .edit(let space): MindSpaceEditor(space: space) { _ in }
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                .tint(Theme.textPrimary)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button(L("Posnetki zaslona", "Screenshots"), systemImage: "photo.on.rectangle") { showingPhotoPicker = true }
                Button(L("Povezava", "Link"), systemImage: "link") { showingLinkSheet = true }
                Divider()
                Button(L("Nov prostor", "New space"), systemImage: "square.stack.badge.plus") { spaceEditor = .new }
            } label: {
                Image(systemName: "plus").foregroundStyle(Theme.onButton)
            }
            .accessibilityLabel(L("Dodaj", "Add"))
            .menuStyle(.button)
            .appButton(.primary)
        }
    }

    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: Theme.space2) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            TextField(L("Išči po vsem, #oznaka", "Search everything, #tag"), text: $query)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Počisti iskanje", "Clear search"))
            }
        }
        .padding(.horizontal, Theme.space4)
        .frame(height: 48)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, Theme.space4)
        .padding(.bottom, Theme.space2)
        .animation(Theme.quick, value: query.isEmpty)
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.space1) {
            Text(L("Shranjeno: \(items.count)", "Saved: \(items.count)"))
                .font(.stamp(13))
                .foregroundStyle(Theme.textSecondary)
            Text(selectedSpace?.name ?? L("Vse", "Everything"))
                .font(.figure(32))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
    }

    private var spaceChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.space2) {
                chip(title: L("Vse", "All"), icon: "square.grid.2x2", count: items.count, selected: selectedSpaceID == nil) {
                    selectedSpaceID = nil
                }
                ForEach(spaces) { space in
                    chip(title: space.name, icon: space.icon, count: space.items.count,
                         selected: selectedSpaceID == space.persistentModelID) {
                        selectedSpaceID = space.persistentModelID
                    }
                    .contextMenu {
                        Button(L("Uredi prostor", "Edit space"), systemImage: "pencil") { spaceEditor = .edit(space) }
                        Button(L("Izbriši prostor", "Delete space"), systemImage: "trash", role: .destructive) {
                            if selectedSpaceID == space.persistentModelID { selectedSpaceID = nil }
                            withAnimation(Theme.animation) { modelContext.delete(space) }
                        }
                    }
                }
                Button { spaceEditor = .new } label: {
                    Label(L("Prostor", "Space"), systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, Theme.space3)
                        .frame(height: 36)
                        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, Theme.space1)
        }
        .scrollIndicators(.hidden)
        .haptic(trigger: selectedSpaceID)
    }

    private func chip(title: String, icon: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Theme.animation) { action() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .medium))
                Text(title).font(.subheadline.weight(.medium))
                Text("\(count)")
                    .font(.stamp(12))
                    .foregroundStyle(selected ? Theme.onAccent.opacity(0.7) : Theme.textMuted)
            }
            .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, Theme.space3)
            .frame(height: 36)
            .background(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.06)), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            Text(query.isEmpty ? L("Tukaj še ni ničesar", "Nothing here yet") : L("Ni zadetkov", "No results"))
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
            Text(query.isEmpty
                 ? L("Shrani posnetke zaslona in povezave, dodaj oznake in opombe, nato vse najdeš z iskanjem spodaj",
                     "Save screenshots and links, add tags and notes, then find anything with search below")
                 : L("Poskusi z drugo besedo ali #oznako", "Try another word or a #tag"))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            if query.isEmpty {
                HStack(spacing: Theme.space2) {
                    Button { showingPhotoPicker = true } label: {
                        Label(L("Posnetki", "Screenshots"), systemImage: "photo.on.rectangle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.onButton)
                    }
                    .appButton(.primary)
                    Button { showingLinkSheet = true } label: {
                        Label(L("Povezava", "Link"), systemImage: "link")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .appButton(.secondary)
                }
                .padding(.top, Theme.space1)
            }
        }
        .card()
    }

    @ViewBuilder
    private func itemMenu(_ item: MindItem) -> some View {
        Button(L("Odpri", "Open"), systemImage: "arrow.up.left.and.arrow.down.right") { openItem = item }
        if item.kind == .link, let url = URL(string: item.url) {
            Link(destination: url) { Label(L("Odpri povezavo", "Open link"), systemImage: "safari") }
        }
        if !spaces.isEmpty {
            Menu(L("Premakni v prostor", "Move to space")) {
                Button(L("Brez prostora", "No space")) { item.space = nil }
                ForEach(spaces) { space in
                    Button(space.name) { item.space = space }
                }
            }
        }
        Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
            withAnimation(Theme.animation) { modelContext.delete(item) }
        }
    }
}

private enum SpaceRoute: Identifiable {
    case new
    case edit(MindSpace)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let space): "edit-\(space.persistentModelID.hashValue)"
        }
    }
}

// MARK: - Grid and cards

/// Two columns, each item placed in the shorter one, like a pinboard.
private struct MasonryGrid<Content: View>: View {
    let items: [MindItem]
    @ViewBuilder let content: (MindItem) -> Content

    var body: some View {
        let columns = split(items)
        HStack(alignment: .top, spacing: Theme.space3) {
            ForEach(0..<2, id: \.self) { column in
                LazyVStack(spacing: Theme.space3) {
                    ForEach(columns[column]) { item in content(item) }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    /// Rough heights: a screenshot is tall, a link has a preview, a note is short.
    private func split(_ items: [MindItem]) -> [[MindItem]] {
        var columns: [[MindItem]] = [[], []]
        var heights: [Double] = [0, 0]
        for item in items {
            let height: Double
            switch item.kind {
            case .image: height = 2.0
            case .link: height = item.imageData == nil ? 0.9 : 1.6
            case .note: height = 0.8
            }
            let column = heights[0] <= heights[1] ? 0 : 1
            columns[column].append(item)
            heights[column] += height + (item.tags.isEmpty ? 0 : 0.2)
        }
        return columns
    }
}

struct MindCard: View {
    let item: MindItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.imageData != nil || item.kind == .image {
                MindImage(data: item.imageData)
                    .frame(maxWidth: .infinity)
                    .clipped()
            }

            let hasText = !item.title.isEmpty || !item.notes.isEmpty || item.kind == .link || !item.tags.isEmpty
            if hasText {
                VStack(alignment: .leading, spacing: Theme.space1) {
                    if item.kind == .link {
                        Label(item.host, systemImage: "link")
                            .font(.caption)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(1)
                    }
                    if !item.title.isEmpty {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                    if !item.notes.isEmpty {
                        Text(item.notes)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                    if !item.tags.isEmpty {
                        TagRow(tags: Array(item.tags.prefix(3)))
                            .padding(.top, 2)
                    }
                }
                .padding(Theme.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(.rect(cornerRadius: Theme.rowRadius, style: .continuous))
        .surface(cornerRadius: Theme.rowRadius)
    }
}

/// Small tag chips.
struct TagRow: View {
    let tags: [String]
    var onRemove: ((String) -> Void)? = nil

    var body: some View {
        FlowLayout(spacing: 4) {
            ForEach(tags, id: \.self) { tag in
                HStack(spacing: 3) {
                    Text("#\(tag)")
                        .font(.caption.weight(.medium))
                    if let onRemove {
                        Button { onRemove(tag) } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Odstrani \(tag)", "Remove \(tag)"))
                    }
                }
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Color.primary.opacity(0.07), in: .capsule)
            }
        }
    }
}

/// Wraps its children onto new lines when they don't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
