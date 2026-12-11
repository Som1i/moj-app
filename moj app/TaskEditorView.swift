import SwiftData
import SwiftUI

/// Sheet for creating a new task or editing an existing one.
struct TaskEditorView: View {
    /// The task being edited, or `nil` to create a new one.
    let task: TaskItem?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var notes: String
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var colorIndex: Int
    @State private var reminder: ReminderOption
    @State private var notificationsDenied = false
    @FocusState private var titleFocused: Bool

    /// - Parameter asReminder: start a new task with a time and a reminder at that time.
    init(task: TaskItem? = nil, defaultDate: Date, asReminder: Bool = false) {
        self.task = task
        _title = State(initialValue: task?.title ?? "")
        _notes = State(initialValue: task?.notes ?? "")
        _date = State(initialValue: task?.date ?? Self.suggestedTime(on: defaultDate))
        _hasTime = State(initialValue: task?.hasTime ?? asReminder)
        _colorIndex = State(initialValue: task?.colorIndex ?? 0)
        _reminder = State(initialValue: task == nil && asReminder ? .atStart : ReminderOption(minutes: task?.reminderMinutes))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Naslov", "Title"), text: $title)
                        .font(.title3.weight(.medium))
                        .focused($titleFocused)
                        .submitLabel(.done)
                    TextField(L("Opombe", "Notes"), text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    DatePicker(L("Datum", "Date"), selection: $date, displayedComponents: .date)
                    Toggle(L("Ura", "Time"), isOn: $hasTime.animation())
                    if hasTime {
                        DatePicker(L("Začetek", "Start"), selection: $date, displayedComponents: .hourAndMinute)
                    }
                }

                Section {
                    Picker(selection: $reminder) {
                        ForEach(ReminderOption.options(hasTime: hasTime), id: \.self) { option in
                            Text(option.label(hasTime: hasTime)).tag(option)
                        }
                    } label: {
                        Label(L("Opomnik", "Reminder"), systemImage: reminder == .none ? "bell.slash" : "bell")
                            .contentTransition(.symbolEffect(.replace))
                    }
                } footer: {
                    if reminder != .none && notificationsDenied {
                        Text(L("Obvestila so za to aplikacijo izklopljena. Vklopi jih v Nastavitvah, da boš dobival opomnike.", "Notifications are turned off for this app. Turn them on in Settings to get reminders."))
                    } else if reminder != .none, let fireDate = reminderFireDate, fireDate <= .now {
                        Text(L("Čas tega opomnika je že mimo", "This reminder time has already passed"))
                    }
                }

                Section(L("Barva", "Color")) {
                    colorPicker
                }

                if let task {
                    Section {
                        Button(L("Izbriši opravilo", "Delete task"), role: .destructive) {
                            TaskReminders.cancel(task)
                            modelContext.delete(task)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(task == nil ? L("Novo opravilo", "New task") : L("Uredi opravilo", "Edit task"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(trimmedTitle.isEmpty)
                }
            }
            .onAppear { if task == nil { titleFocused = true } }
            .onChange(of: hasTime) { _, hasTime in
                // All-day tasks only offer "on the day" and "day before".
                if !ReminderOption.options(hasTime: hasTime).contains(reminder) {
                    reminder = .atStart
                }
            }
            .task(id: reminder) {
                guard reminder != .none else { return }
                let allowed = await TaskReminders.requestAuthorization()
                let denied = await TaskReminders.isDenied()
                notificationsDenied = !allowed && denied
            }
        }
        .themed()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var colorPicker: some View {
        HStack {
            ForEach(TaskPalette.taskIndices, id: \.self) { index in
                let clear = index == TaskPalette.clearIndex
                Button {
                    withAnimation(Theme.animation) { colorIndex = index }
                } label: {
                    Group {
                        if clear {
                            // No colour: plain Liquid Glass.
                            Circle().fill(.clear).glassEffect(.regular, in: .circle)
                        } else {
                            Circle().fill(TaskPalette.color(at: index))
                        }
                    }
                    .frame(width: 28, height: 28)
                    .overlay {
                        if colorIndex == index {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(clear ? Theme.textPrimary : .white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clear ? L("Brez barve", "No colour") : L("Barva \(index + 1)", "Color \(index + 1)"))
                .accessibilityAddTraits(colorIndex == index ? .isSelected : [])
            }
        }
        .padding(.vertical, Theme.space1)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// When the reminder would fire with the current form values.
    private var reminderFireDate: Date? {
        guard let minutes = reminder.minutes else { return nil }
        let start = hasTime
            ? date
            : Calendar.current.date(bySettingHour: ReminderOption.allDayHour, minute: 0, second: 0, of: date) ?? date
        return start.addingTimeInterval(-Double(minutes) * 60)
    }

    private func save() {
        guard !trimmedTitle.isEmpty else { return }
        let saved: TaskItem
        if let task {
            task.title = trimmedTitle
            task.notes = notes
            task.date = date
            task.hasTime = hasTime
            task.colorIndex = colorIndex
            task.reminderMinutes = reminder.minutes
            saved = task
        } else {
            saved = TaskItem(
                title: trimmedTitle,
                notes: notes,
                date: date,
                hasTime: hasTime,
                colorIndex: colorIndex,
                reminderMinutes: reminder.minutes
            )
            modelContext.insert(saved)
        }
        TaskReminders.sync(saved)
        dismiss()
    }

    /// The given day at the next full hour from now, so turning on "Time" starts somewhere sensible.
    private static func suggestedTime(on day: Date) -> Date {
        let calendar = Calendar.current
        let nextHour = (calendar.component(.hour, from: .now) + 1) % 24
        return calendar.date(bySettingHour: nextHour, minute: 0, second: 0, of: day) ?? day
    }
}
