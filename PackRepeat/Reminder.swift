import Foundation
import UIKit
import UserNotifications

final class NotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

enum Reminder {
    static func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    static func cancel(_ tripID: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [tripID.uuidString])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [tripID.uuidString])
    }

    static func schedule(_ trip: Trip, requestPermission: Bool) async throws {
        guard let date = trip.reminderDate, date > .now else { throw PackError.reminder }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let status = settings.authorizationStatus
        let allowed: Bool
        switch status {
        case .authorized, .provisional, .ephemeral: allowed = true
        case .notDetermined where requestPermission:
            allowed = try await center.requestAuthorization(options: [.alert, .sound])
        default: allowed = false
        }
        guard allowed else { throw PackError.reminder }
        var time = trip.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        time.timeZone = trip.timeZone
        time.calendar = trip.calendar
        let content = UNMutableNotificationContent()
        content.title = L.t("reminder.title")
        content.body = L.t("reminder.body")
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
        try await center.add(UNNotificationRequest(identifier: trip.id.uuidString, content: content, trigger: trigger))
    }
}
