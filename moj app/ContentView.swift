import SwiftData
import SwiftUI

/// Root view: a Liquid Glass tab bar with the calendar and the earnings tracker.
struct ContentView: View {
    @AppStorage(WorkTimer.startKey) private var timerStart: Double = 0
    @State private var selectedTab: AppTab = .calendar

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(L("Koledar", "Calendar"), systemImage: "calendar", value: AppTab.calendar) {
                CalendarScreen()
            }
            Tab(L("Zaslužek", "Earnings"), systemImage: "chart.bar.xaxis", value: AppTab.earnings) {
                EarningsScreen()
            }
            Tab(L("Navade", "Habits"), systemImage: "hourglass", value: AppTab.habits) {
                HabitsScreen()
            }
        }
        .themed()
        .tabBarMinimizeBehavior(.onScrollDown)
        // While a work timer runs, a live counter floats above the tab bar on every tab.
        .tabViewBottomAccessory(isEnabled: timerStart > 0) {
            LiveTimerAccessory { selectedTab = .earnings }
        }
    }
}

enum AppTab: Hashable {
    case calendar, earnings, habits
}

#Preview {
    ContentView()
        .modelContainer(for: [TaskItem.self, WorkSession.self, Habit.self], inMemory: true)
}
