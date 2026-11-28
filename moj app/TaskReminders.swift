import Foundation
import UserNotifications

/// Schedules and cancels the local notification behind each task's reminder.
enum TaskReminders {
    /// Ask for permission to show notifications. Returns whether they're allowed.
    @discardableResult
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Make the scheduled notification match the task: replace it if the task has a
    /// future reminder and isn't done, otherwise remove it.
    static func sync(_ task: TaskItem) {
        cancel(task)
        guard !task.isDone, let fireDate = task.reminderDate, fireDate > .now else { return }

        let id = task.reminderID ?? UUID().uuidString
        task.reminderID = id

        let content = UNMutableNotificationContent()
        content.title = task.title
        content.body = task.hasTime
            ? task.date.formatted(.dateTime.weekday(.wide).hour().minute().locale(Loc.locale))
            : task.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Loc.locale))
        if !task.notes.isEmpty { content.subtitle = task.notes }
        content.sound = .default

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: fireDate)
        let request = UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    static func cancel(_ task: TaskItem) {
        guard let id = task.reminderID else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Lets reminders show as banners while the app is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
