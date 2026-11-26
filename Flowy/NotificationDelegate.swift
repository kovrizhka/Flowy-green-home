import Observation
import UIKit
import UserNotifications

@Observable
@MainActor
final class ReminderRoute {
    static let shared = ReminderRoute()
    var taskID: UUID?
}

final class NotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                           willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                           didReceive response: UNNotificationResponse) async {
        guard let value = response.notification.request.content.userInfo["taskID"] as? String,
              let taskID = UUID(uuidString: value) else { return }
        await MainActor.run {
            ReminderRoute.shared.taskID = taskID
        }
    }
}
