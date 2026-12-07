import PhotosUI
import SwiftData
import SwiftUI

/// Root view: a Liquid Glass tab bar with the sections the user chose for the
/// dock, plus a separate + circle that adds anything from anywhere.
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(WorkTimer.startKey) private var timerStart: Double = 0
    @AppStorage(AppTab.dockKey) private var dockRaw: String = AppTab.defaultDock

    @State private var selectedTab: AppTab = .calendar
    @State private var showingQuickAdd = false
    @State private var pendingAction: QuickAction?
    @State private var route: QuickRoute?
    @State private var showingPhotoPicker = false
    @State private var pickedPhotos: [PhotosPickerItem] = []

    private var dock: [AppTab] { AppTab.dock(from: dockRaw) }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab(AppTab.calendar.title, systemImage: AppTab.calendar.icon, value: AppTab.calendar) {
                CalendarScreen()
            }
            .hidden(!dock.contains(.calendar))
            Tab(AppTab.earnings.title, systemImage: AppTab.earnings.icon, value: AppTab.earnings) {
                EarningsScreen()
            }
            .hidden(!dock.contains(.earnings))
            Tab(AppTab.focus.title, systemImage: AppTab.focus.icon, value: AppTab.focus) {
                FocusScreen()
            }
            .hidden(!dock.contains(.focus))
            Tab(AppTab.habits.title, systemImage: AppTab.habits.icon, value: AppTab.habits) {
                HabitsScreen()
            }
            .hidden(!dock.contains(.habits))
            Tab(AppTab.mind.title, systemImage: AppTab.mind.icon, value: AppTab.mind) {
                MindScreen()
            }
            .hidden(!dock.contains(.mind))
            // The separate + circle next to the tabs.
            Tab(L("Dodaj", "Add"), systemImage: "plus", value: AppTab.add, role: .prominent) {
                Color.clear
            }
        }
        .themed()
        .tabBarMinimizeBehavior(.onScrollDown)
        // While a work timer runs, a live counter floats above the tab bar on every tab.
        .tabViewBottomAccessory(isEnabled: timerStart > 0) {
            LiveTimerAccessory { select(.earnings) }
        }
        .sheet(isPresented: $showingQuickAdd, onDismiss: runPendingAction) {
            QuickAddSheet(hiddenTabs: AppTab.sections.filter { !dock.contains($0) }) { action in
                pendingAction = action
                showingQuickAdd = false
            }
        }
        .sheet(item: $route) { route in
            switch route {
            case .task: TaskEditorView(defaultDate: .now)
            case .reminder: TaskEditorView(defaultDate: .now, asReminder: true)
            case .workEntry: SessionEditorView()
            case .habit: HabitEditorView(preset: nil)
            case .link: MindLinkSheet(defaultSpace: nil)
            case .space: MindSpaceEditor(space: nil) { _ in }
            case .section(let tab): tab.screen.themed()
            }
        }
        .photosPicker(isPresented: $showingPhotoPicker, selection: $pickedPhotos, maxSelectionCount: 20, matching: .images)
        .onChange(of: pickedPhotos) { _, newValue in
            guard !newValue.isEmpty else { return }
            Task {
                await MindImport.addImages(newValue, to: nil, in: modelContext)
                pickedPhotos = []
                select(.mind)
            }
        }
        .onChange(of: dockRaw) { keepSelectionVisible() }
        .onAppear { keepSelectionVisible() }
        // Keep the focus timer in step with the clock on every tab, so phase
        // changes, notifications and the Live Activity stay current.
        .task {
            FocusLiveActivity.cleanUpAtLaunch(FocusTimer.shared)
            while !Task.isCancelled {
                FocusTimer.shared.advance()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                FocusTimer.shared.advance()
                FocusLiveActivity.sync(FocusTimer.shared)
            }
        }
    }

    // MARK: - Tabs

    /// Tapping + opens the quick-add sheet instead of switching tabs.
    private var tabSelection: Binding<AppTab> {
        Binding {
            selectedTab
        } set: { tab in
            if tab == .add {
                showingQuickAdd = true
            } else {
                selectedTab = tab
            }
        }
    }

    /// Goes to a section: its tab if it's in the dock, otherwise a sheet.
    private func select(_ tab: AppTab) {
        if dock.contains(tab) {
            selectedTab = tab
        } else {
            route = .section(tab)
        }
    }

    private func keepSelectionVisible() {
        if !dock.contains(selectedTab), let first = dock.first {
            selectedTab = first
        }
    }

    // MARK: - Quick actions

    private func runPendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        switch action {
        case .task: route = .task
        case .reminder: route = .reminder
        case .workEntry: route = .workEntry
        case .toggleWork:
            if timerStart > 0 {
                WorkTimer.stop(startedAt: timerStart, rate: UserDefaults.standard.object(forKey: WorkTimer.rateKey) as? Double ?? WorkTimer.defaultRate, in: modelContext)
                timerStart = 0
            } else {
                timerStart = Date.now.timeIntervalSince1970
            }
        case .toggleFocus:
            let focus = FocusTimer.shared
            if focus.isRunning {
                focus.pause()
            } else {
                if focus.notificationsOn { Task { await TaskReminders.requestAuthorization() } }
                focus.start()
            }
            select(.focus)
        case .habit: route = .habit
        case .screenshots: showingPhotoPicker = true
        case .link: route = .link
        case .space: route = .space
        case .open(let tab): select(tab)
        }
    }
}

/// What the + button opens after its sheet closes.
private enum QuickRoute: Identifiable {
    case task, reminder, workEntry, habit, link, space
    case section(AppTab)

    var id: String {
        switch self {
        case .task: "task"
        case .reminder: "reminder"
        case .workEntry: "workEntry"
        case .habit: "habit"
        case .link: "link"
        case .space: "space"
        case .section(let tab): "section-\(tab.rawValue)"
        }
    }
}

/// The app's sections. `add` is the + circle, not a real section.
enum AppTab: String, Hashable, Identifiable {
    case calendar, earnings, focus, habits, mind, add

    var id: String { rawValue }

    /// The sections that can go in the dock, in their standard order.
    static let sections: [AppTab] = [.calendar, .earnings, .focus, .habits, .mind]
    static let dockKey = "dockTabs"
    static let defaultDock = "calendar,earnings,focus,mind"
    /// iPhone shows at most five items in the tab bar; one is the + circle.
    static let maxDock = 4

    static func dock(from raw: String) -> [AppTab] {
        let tabs = raw.split(separator: ",").compactMap { AppTab(rawValue: String($0)) }.filter { $0 != .add }
        return tabs.isEmpty ? [.calendar] : Array(tabs.prefix(maxDock))
    }

    var title: String {
        switch self {
        case .calendar: L("Koledar", "Calendar")
        case .earnings: L("Zaslužek", "Earnings")
        case .focus: L("Fokus", "Focus")
        case .habits: L("Navade", "Habits")
        case .mind: "Mind"
        case .add: L("Dodaj", "Add")
        }
    }

    var icon: String {
        switch self {
        case .calendar: "calendar"
        case .earnings: "chart.bar.xaxis"
        case .focus: "timer"
        case .habits: "hourglass"
        case .mind: "brain"
        case .add: "plus"
        }
    }

    /// The section's screen, for opening a hidden section as a sheet.
    @ViewBuilder var screen: some View {
        switch self {
        case .calendar: CalendarScreen()
        case .earnings: EarningsScreen()
        case .focus: FocusScreen()
        case .habits: HabitsScreen()
        case .mind: MindScreen()
        case .add: EmptyView()
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [TaskItem.self, WorkSession.self, Habit.self, MindSpace.self, MindItem.self], inMemory: true)
}
