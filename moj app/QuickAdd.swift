import SwiftUI

/// Everything the + button can do.
enum QuickAction: Hashable {
    case task, reminder
    case workEntry, toggleWork
    case toggleFocus
    case habit
    case workout
    case screenshots, link, space
    case open(AppTab)
}

/// The sheet behind the + button: one tap to add anything in the app.
struct QuickAddSheet: View {
    let hiddenTabs: [AppTab]
    let onSelect: (QuickAction) -> Void

    @AppStorage(WorkTimer.startKey) private var workTimerStart: Double = 0
    private var focus: FocusTimer { FocusTimer.shared }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.space3), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.space5) {
                    if !hiddenTabs.isEmpty {
                        group(L("Odpri", "Open")) {
                            ForEach(hiddenTabs) { tab in
                                tile(tab.title, tab.icon, .open(tab))
                            }
                        }
                    }
                    group(L("Dodaj", "Add")) {
                        tile(L("Opravilo", "Task"), "checklist", .task)
                        tile(L("Opomnik", "Reminder"), "bell", .reminder)
                        tile(focus.isRunning ? L("Pavza fokusa", "Pause focus") : L("Začni fokus", "Start focus"),
                             focus.isRunning ? "pause.circle" : "timer", .toggleFocus,
                             active: focus.isRunning)
                        tile(L("Vnos dela", "Work entry"), "square.and.pencil", .workEntry)
                        tile(workTimerStart > 0 ? L("Ustavi delo", "Stop work") : L("Začni delo", "Start work"),
                             workTimerStart > 0 ? "stop.circle" : "play.circle", .toggleWork,
                             active: workTimerStart > 0)
                        tile(L("Nova navada", "New habit"), "hourglass", .habit)
                        tile(L("Začni trening", "Start workout"), "dumbbell", .workout)
                        tile(L("Posnetki", "Screenshots"), "photo.on.rectangle", .screenshots)
                        tile(L("Povezava", "Link"), "link", .link)
                        tile(L("Prostor v Mind", "Mind space"), "square.stack", .space)
                    }
                }
                .padding(.top, Theme.space2)
                .padding(.horizontal, Theme.space4)
                .padding(.bottom, Theme.space6)
            }
            .scrollIndicators(.hidden)
            .background(Theme.base)
            .navigationTitle(L("Dodaj", "Add"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .themed()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            MetaLabel(title)
                .padding(.horizontal, Theme.space1)
            LazyVGrid(columns: columns, spacing: Theme.space3) {
                content()
            }
        }
    }

    private func tile(_ title: String, _ icon: String, _ action: QuickAction, active: Bool = false) -> some View {
        Button { onSelect(action) } label: {
            VStack(spacing: Theme.space2) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(active ? Theme.onAccent : Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(active ? Theme.accent : Theme.accent.opacity(0.14), in: .circle)
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 100)
            .surface(cornerRadius: Theme.rowRadius)
            .contentShape(.rect(cornerRadius: Theme.rowRadius))
        }
        .buttonStyle(PressableStyle())
    }
}
