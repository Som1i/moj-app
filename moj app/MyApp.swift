import SwiftData
import SwiftUI
import UserNotifications

@main struct MyApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [TaskItem.self, WorkSession.self, Habit.self, MindSpace.self, MindItem.self, Workout.self, WorkoutEntry.self, Routine.self])
    }
}
