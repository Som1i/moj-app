import SwiftData
import SwiftUI

/// Sheet for creating a habit (blank or from a preset) or editing one.
struct HabitEditorView: View {
    let habit: Habit?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    @State private var name: String
    @State private var icon: String
    @State private var colorIndex: Int
    @State private var startDate: Date
    /// Whether the user picked a start date themselves (to backdate a habit).
    @State private var startDateEdited = false
    @State private var costPerDay: Double?
    @State private var unitsPerDay: Double?
    @State private var unitName: String
    @State private var milestoneAlerts: Bool
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    init(habit: Habit) {
        self.habit = habit
        _name = State(initialValue: habit.name)
        _icon = State(initialValue: habit.icon)
        _colorIndex = State(initialValue: habit.colorIndex)
        _startDate = State(initialValue: habit.startDate)
        _costPerDay = State(initialValue: habit.costPerDay > 0 ? habit.costPerDay : nil)
        _unitsPerDay = State(initialValue: habit.unitsPerDay > 0 ? habit.unitsPerDay : nil)
        _unitName = State(initialValue: habit.unitName)
        _milestoneAlerts = State(initialValue: habit.milestoneAlerts)
    }

    init(preset: HabitPreset?) {
        self.habit = nil
        _name = State(initialValue: preset?.name ?? "")
        _icon = State(initialValue: preset?.icon ?? "nosign")
        _colorIndex = State(initialValue: preset?.colorIndex ?? 0)
        _startDate = State(initialValue: .now)
        _costPerDay = State(initialValue: preset.flatMap { $0.costPerDay > 0 ? $0.costPerDay : nil })
        _unitsPerDay = State(initialValue: preset.flatMap { $0.unitsPerDay > 0 ? $0.unitsPerDay : nil })
        _unitName = State(initialValue: preset?.unitName ?? "")
        _milestoneAlerts = State(initialValue: true)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: Theme.space3) {
                        Image(systemName: icon)
                            .font(.system(size: 20))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 28)
                            .contentTransition(.symbolEffect(.replace))
                        TextField(L("Ime navade, npr. Kajenje", "Habit name, e.g. Smoking"), text: $name)
                            .font(.title3.weight(.medium))
                            .focused($nameFocused)
                            .submitLabel(.done)
                    }
                }

                Section(L("Ikona", "Icon")) {
                    iconGrid
                }

                Section(L("Barva", "Color")) {
                    colorPicker
                }

                Section {
                    DatePicker(L("Brez navade od", "Free since"), selection: Binding(
                        get: { startDate },
                        set: { startDate = $0; startDateEdited = true }
                    ), in: ...Date.now)
                } footer: {
                    Text(L("Če si nehal že prej, nastavi datum in uro, ko si nehal", "If you quit earlier, set the date and time you stopped"))
                }

                Section {
                    HStack {
                        Text(L("Strošek na dan", "Cost per day"))
                        Spacer()
                        TextField("0", value: $costPerDay, format: .number.precision(.fractionLength(0...2)))
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 88)
                        Text(Money.symbol(for: currency))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    HStack {
                        Text(L("Količina na dan", "Amount per day"))
                        Spacer()
                        TextField("0", value: $unitsPerDay, format: .number.precision(.fractionLength(0...1)))
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 64)
                        TextField(L("enota", "unit"), text: $unitName)
                            .frame(maxWidth: 96)
                            .foregroundStyle(Theme.textSecondary)
                    }
                } header: {
                    Text(L("Prihranki", "Savings"))
                } footer: {
                    Text(L("Neobvezno. Iz tega se izračuna, koliko si prihranil in čemu si se izognil.", "Optional. Used to work out what you've saved and avoided."))
                }

                Section {
                    Toggle(L("Obvestila ob mejnikih", "Milestone notifications"), isOn: $milestoneAlerts)
                } footer: {
                    Text(L("1 dan, 3 dni, 1 teden, 2 tedna, 1 mesec, 3 in 6 mesecev, nato vsako leto",
                           "1 day, 3 days, 1 week, 2 weeks, 1 month, 3 and 6 months, then every year"))
                }

                if habit != nil {
                    Section {
                        Button(L("Izbriši navado", "Delete habit"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(habit == nil ? L("Nova navada", "New habit") : L("Uredi navado", "Edit habit"))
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
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear { if habit == nil && name.isEmpty { nameFocused = true } }
            .task(id: milestoneAlerts) {
                if milestoneAlerts { await TaskReminders.requestAuthorization() }
            }
            .confirmationDialog(L("Izbrišem to navado?", "Delete this habit?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Izbriši", "Delete"), role: .destructive) {
                    if let habit {
                        HabitReminders.cancel(habit)
                        modelContext.delete(habit)
                    }
                    dismiss()
                }
            } message: {
                Text(L("Števec in zgodovina te navade bosta izbrisana", "This habit's counter and history will be deleted"))
            }
        }
        .themed()
        .presentationDetents([.large])
    }

    private var iconGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: Theme.space3) {
            ForEach(HabitPreset.icons, id: \.self) { symbol in
                let selected = icon == symbol
                Button {
                    withAnimation(Theme.quick) { icon = symbol }
                } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 18))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(selected ? Theme.accent : Color.primary.opacity(0.06),
                                    in: .rect(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(symbol)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, Theme.space1)
        .haptic(trigger: icon)
    }

    private var colorPicker: some View {
        HStack {
            ForEach(TaskPalette.colors.indices, id: \.self) { index in
                Button {
                    withAnimation(Theme.quick) { colorIndex = index }
                } label: {
                    Circle()
                        .fill(TaskPalette.color(at: index))
                        .frame(width: 28, height: 28)
                        .overlay {
                            if colorIndex == index {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Barva \(index + 1)", "Color \(index + 1)"))
                .accessibilityAddTraits(colorIndex == index ? .isSelected : [])
            }
        }
        .padding(.vertical, Theme.space1)
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let target: Habit
        if let habit {
            target = habit
        } else {
            target = Habit(name: trimmedName)
            modelContext.insert(target)
        }
        target.name = trimmedName
        target.icon = icon
        target.colorIndex = colorIndex
        // A new habit starts counting when it's saved, unless the user backdated it.
        if habit == nil && !startDateEdited {
            target.startDate = .now
        } else {
            target.startDate = min(startDate, .now)
        }
        target.costPerDay = max(costPerDay ?? 0, 0)
        target.unitsPerDay = max(unitsPerDay ?? 0, 0)
        target.unitName = unitName.trimmingCharacters(in: .whitespaces)
        target.milestoneAlerts = milestoneAlerts
        HabitReminders.sync(target)
        dismiss()
    }
}
