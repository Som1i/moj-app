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

    @State private var selectedTab: AppTab = .home
    @State private var showingQuickAdd = false
    @State private var pendingAction: QuickAction?
    @State private var route: QuickRoute?
    @State private var showingPhotoPicker = false
    @State private var pickedPhotos: [PhotosPickerItem] = []

    private var dock: [AppTab] { AppTab.dock(from: dockRaw) }

    init() {
        // Once, before the tab bar is built: start from the new default dock (Home, Calendar, Tasks).
        // Doing it later lets the tab bar select a tab that is still hidden, which crashes UIKit.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "dock.homeMigrated") {
            defaults.set(AppTab.defaultDock, forKey: AppTab.dockKey)
            defaults.set(true, forKey: "dock.homeMigrated")
        }
        let dock = AppTab.dock(from: defaults.string(forKey: AppTab.dockKey) ?? AppTab.defaultDock)
        _selectedTab = State(initialValue: dock.first ?? .calendar)
    }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab(AppTab.home.title, systemImage: AppTab.home.icon, value: AppTab.home) {
                HomeScreen(open: { select($0) }).tabStyled(.home)
            }
            .hidden(!dock.contains(.home))
            Tab(AppTab.calendar.title, systemImage: AppTab.calendar.icon, value: AppTab.calendar) {
                CalendarScreen().tabStyled(.calendar)
            }
            .hidden(!dock.contains(.calendar))
            Tab(AppTab.tasks.title, systemImage: AppTab.tasks.icon, value: AppTab.tasks) {
                TasksScreen().tabStyled(.tasks)
            }
            .hidden(!dock.contains(.tasks))
            Tab(AppTab.earnings.title, systemImage: AppTab.earnings.icon, value: AppTab.earnings) {
                EarningsScreen().tabStyled(.earnings)
            }
            .hidden(!dock.contains(.earnings))
            Tab(AppTab.focus.title, systemImage: AppTab.focus.icon, value: AppTab.focus) {
                FocusScreen().tabStyled(.focus)
            }
            .hidden(!dock.contains(.focus))
            Tab(AppTab.habits.title, systemImage: AppTab.habits.icon, value: AppTab.habits) {
                HabitsScreen().tabStyled(.habits)
            }
            .hidden(!dock.contains(.habits))
            Tab(AppTab.mind.title, systemImage: AppTab.mind.icon, value: AppTab.mind) {
                MindScreen().tabStyled(.mind)
            }
            .hidden(!dock.contains(.mind))
            Tab(AppTab.training.title, systemImage: AppTab.training.icon, value: AppTab.training) {
                TrainingScreen().tabStyled(.training)
            }
            .hidden(!dock.contains(.training))
            // The separate + circle next to the tabs; it also opens every tab that isn't in the dock.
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
            case .workout(let workout): WorkoutView(workout: workout)
            case .link: MindLinkSheet(defaultSpace: nil)
            case .space: MindSpaceEditor(space: nil) { _ in }
            case .section(let tab): tab.screen.tabStyled(tab).themed()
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
        // Theme values (accent, cards, buttons) follow the tab on screen.
        .onChange(of: selectedTab, initial: true) { _, tab in
            let appearance = Appearance.shared
            // Only tabs with their own look need it; setting it otherwise redraws every tab at once.
            let styled = appearance.tabStyles[tab.rawValue] == nil ? nil : tab.rawValue
            if appearance.activeTab != styled { appearance.activeTab = styled }
            if appearance.arranging { appearance.arranging = false }
        }
        .onChange(of: dockRaw) { keepSelectionVisible() }
        .onAppear {
            keepSelectionVisible()
        }
        #if DEBUG
        .task { DemoData.seedIfNeeded(in: modelContext) }
        #endif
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
            dock.contains(selectedTab) ? selectedTab : (dock.first ?? .calendar)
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
        case .workout:
            let workout = Workout()
            modelContext.insert(workout)
            route = .workout(workout)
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
    case workout(Workout)
    case section(AppTab)

    var id: String {
        switch self {
        case .task: "task"
        case .reminder: "reminder"
        case .workEntry: "workEntry"
        case .habit: "habit"
        case .link: "link"
        case .space: "space"
        case .workout: "workout"
        case .section(let tab): "section-\(tab.rawValue)"
        }
    }
}

/// The app's sections. `add` is the + circle, not a real section.
enum AppTab: String, Hashable, Identifiable {
    case home, calendar, tasks, earnings, focus, habits, mind, training, add

    var id: String { rawValue }

    /// The sections that can go in the dock, in their standard order.
    static let sections: [AppTab] = [.home, .calendar, .tasks, .earnings, .focus, .habits, .mind, .training]
    static let dockKey = "dockTabs"
    static let defaultDock = "home,calendar,tasks"
    /// iPhone shows at most five items in the tab bar; one is the + circle.
    static let maxDock = 4

    static func dock(from raw: String) -> [AppTab] {
        let tabs = raw.split(separator: ",").compactMap { AppTab(rawValue: String($0)) }.filter { $0 != .add }
        return tabs.isEmpty ? [.calendar] : Array(tabs.prefix(maxDock))
    }

    var title: String {
        switch self {
        case .home: L("Domov", "Home")
        case .calendar: L("Koledar", "Calendar")
        case .tasks: L("Opomniki", "Reminders")
        case .earnings: L("Zaslužek", "Earnings")
        case .focus: L("Fokus", "Focus")
        case .habits: L("Navade", "Habits")
        case .mind: "Mind"
        case .training: L("Trening", "Training")
        case .add: L("Dodaj", "Add")
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .calendar: "calendar"
        case .tasks: "checklist"
        case .earnings: "chart.bar.xaxis"
        case .focus: "timer"
        case .habits: "hourglass"
        case .mind: "brain"
        case .training: "dumbbell"
        case .add: "plus"
        }
    }

    /// The section's screen, for opening a hidden section as a sheet.
    @ViewBuilder var screen: some View {
        switch self {
        case .home: HomeScreen(open: { _ in })
        case .calendar: CalendarScreen()
        case .tasks: TasksScreen()
        case .earnings: EarningsScreen()
        case .focus: FocusScreen()
        case .habits: HabitsScreen()
        case .mind: MindScreen()
        case .training: TrainingScreen()
        case .add: EmptyView()
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [TaskItem.self, WorkSession.self, Habit.self, MindSpace.self, MindItem.self, Workout.self, WorkoutEntry.self, Routine.self], inMemory: true)
}
