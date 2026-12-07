import SwiftData
import SwiftUI

/// One saved item: the screenshot or link large, with its title, space, tags and notes.
struct MindItemView: View {
    @Bindable var item: MindItem
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MindSpace.createdAt) private var spaces: [MindSpace]
    @State private var newTag = ""
    @State private var confirmDelete = false
    @FocusState private var tagFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if item.imageData != nil || item.kind == .image {
                    Section {
                        MindImage(data: item.imageData)
                            .frame(maxWidth: .infinity)
                            .clipShape(.rect(cornerRadius: Theme.rowRadius, style: .continuous))
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                if item.kind == .link, let url = URL(string: item.url) {
                    Section {
                        Link(destination: url) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.host).foregroundStyle(Theme.textPrimary)
                                    Text(item.url)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textMuted)
                                        .lineLimit(1)
                                }
                            } icon: {
                                Image(systemName: "safari")
                            }
                        }
                    }
                }

                Section {
                    TextField(L("Naslov", "Title"), text: $item.title, axis: .vertical)
                        .font(.body.weight(.medium))
                    Picker(L("Prostor", "Space"), selection: $item.space) {
                        Text(L("Brez prostora", "No space")).tag(MindSpace?.none)
                        ForEach(spaces) { space in
                            Label(space.name, systemImage: space.icon).tag(MindSpace?.some(space))
                        }
                    }
                }

                Section(L("Oznake", "Tags")) {
                    // Tags and the field share one row, so adding a tag doesn't
                    // rebuild the field and take the keyboard away.
                    VStack(alignment: .leading, spacing: Theme.space3) {
                        if !item.tags.isEmpty {
                            TagRow(tags: item.tags) { tag in
                                withAnimation(Theme.quick) { item.tags.removeAll { $0 == tag } }
                            }
                        }
                        HStack {
                            Image(systemName: "number").foregroundStyle(Theme.textMuted)
                            // Return or a comma adds the tag and the keyboard stays up for
                            // the next one. Return on an empty field closes the keyboard.
                            TextField(L("Dodaj oznako", "Add a tag"), text: $newTag, axis: .vertical)
                                .focused($tagFocused)
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                #endif
                                .autocorrectionDisabled()
                                .onSubmit(addTag)
                                .onChange(of: newTag) { _, value in
                                    if value.contains("\n") || value.contains(",") { addTag() }
                                }
                            if !newTag.isEmpty {
                                Button(L("Dodaj", "Add"), action: addTag)
                                    .tint(Theme.accent)
                            }
                        }
                    }
                    .padding(.vertical, Theme.space1)
                }

                Section(L("Opombe", "Notes")) {
                    TextField(L("Zapiši, zakaj je to pomembno", "Write why this matters"), text: $item.notes, axis: .vertical)
                        .lineLimit(3...12)
                }

                Section {
                    Text(L("Shranjeno \(item.createdAt.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Loc.locale)))",
                           "Saved \(item.createdAt.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Loc.locale)))"))
                        .font(.footnote)
                        .foregroundStyle(Theme.textMuted)
                    Button(L("Izbriši", "Delete"), role: .destructive) { confirmDelete = true }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(item.kind == .link ? L("Povezava", "Link") : L("Posnetek", "Screenshot"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        addTag()
                        dismiss()
                    }
                    .tint(Theme.accent)
                }
            }
            .confirmationDialog(L("Izbrišem ta zapis?", "Delete this item?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Izbriši", "Delete"), role: .destructive) {
                    modelContext.delete(item)
                    dismiss()
                }
            }
        }
        .themed()
        .presentationDetents([.large])
    }

    private func addTag() {
        let tag = newTag
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .lowercased()
        newTag = ""
        guard !tag.isEmpty, !item.tags.contains(tag) else { return }
        withAnimation(Theme.quick) { item.tags.append(tag) }
        Task { @MainActor in tagFocused = true }
    }
}

// MARK: - Add a link

struct MindLinkSheet: View {
    let defaultSpace: MindSpace?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MindSpace.createdAt) private var spaces: [MindSpace]

    @State private var url = ""
    @State private var title = ""
    @State private var notes = ""
    @State private var tagText = ""
    @State private var space: MindSpace?
    @FocusState private var urlFocused: Bool

    init(defaultSpace: MindSpace?) {
        self.defaultSpace = defaultSpace
        _space = State(initialValue: defaultSpace)
    }

    private var isValid: Bool { MindImport.normalizedURL(url) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…", text: $url)
                        .focused($urlFocused)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    TextField(L("Naslov (neobvezno, prenese se sam)", "Title (optional, fetched automatically)"), text: $title)
                } footer: {
                    Text(L("Naslov in predogled se naložita sama", "The title and preview load on their own"))
                }

                Section {
                    Picker(L("Prostor", "Space"), selection: $space) {
                        Text(L("Brez prostora", "No space")).tag(MindSpace?.none)
                        ForEach(spaces) { space in
                            Label(space.name, systemImage: space.icon).tag(MindSpace?.some(space))
                        }
                    }
                    TextField(L("Oznake, ločene z vejico", "Tags, separated by commas"), text: $tagText)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    TextField(L("Opombe", "Notes"), text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(L("Nova povezava", "New link"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .tint(Theme.accent)
                        .disabled(!isValid)
                }
            }
            .onAppear { urlFocused = true }
        }
        .themed()
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let tags = tagText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#")).lowercased() }
            .filter { !$0.isEmpty }
        MindImport.addLink(url, title: title, notes: notes, tags: tags, to: space, in: modelContext)
        dismiss()
    }
}

// MARK: - Spaces

struct MindSpaceEditor: View {
    let space: MindSpace?
    let onCreate: (MindSpace) -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String
    @FocusState private var nameFocused: Bool

    static let icons = ["square.stack", "lightbulb", "book", "fork.knife", "airplane", "cart", "music.note",
                        "paintbrush", "camera", "briefcase", "graduationcap", "heart", "dumbbell", "house", "gamecontroller", "sparkle.magnifyingglass"]

    init(space: MindSpace?, onCreate: @escaping (MindSpace) -> Void) {
        self.space = space
        self.onCreate = onCreate
        _name = State(initialValue: space?.name ?? "")
        _icon = State(initialValue: space?.icon ?? "square.stack")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Ime prostora, npr. Ideje", "Space name, e.g. Ideas"), text: $name)
                        .font(.title3.weight(.medium))
                        .focused($nameFocused)
                }
                Section(L("Ikona", "Icon")) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: Theme.space3) {
                        ForEach(Self.icons, id: \.self) { symbol in
                            let selected = icon == symbol
                            Button { icon = symbol } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 18))
                                    .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                    .frame(width: 40, height: 40)
                                    .background(selected ? Theme.accent : Color.primary.opacity(0.06),
                                                in: .rect(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(symbol)
                        }
                    }
                    .padding(.vertical, Theme.space1)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(space == nil ? L("Nov prostor", "New space") : L("Uredi prostor", "Edit space"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .tint(Theme.accent)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { if space == nil { nameFocused = true } }
        }
        .themed()
        .presentationDetents([.medium])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if let space {
            space.name = trimmed
            space.icon = icon
        } else {
            let created = MindSpace(name: trimmed, icon: icon)
            modelContext.insert(created)
            onCreate(created)
        }
        dismiss()
    }
}
