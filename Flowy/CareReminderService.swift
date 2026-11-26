import Foundation
import UserNotifications

enum CareReminderError: LocalizedError, Equatable {
    case permissionDenied
    case dateInPast

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Разреши уведомления для Flowy: green home в настройках iPhone или выключи напоминание в этом деле."
        case .dateInPast:
            "Выбери время напоминания в будущем или выключи напоминание."
        }
    }
}

@MainActor
final class CareReminderService {
    static let shared = CareReminderService()
    private let center = UNUserNotificationCenter.current()

    func requestPermissionIfNeeded() async throws {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return
        case .notDetermined:
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                throw CareReminderError.permissionDenied
            }
        default:
            throw CareReminderError.permissionDenied
        }
    }

    func update(_ plan: CareReminderPlan) async throws {
        guard plan.isUpcoming() else {
            cancel(plan.id)
            return
        }
        try await requestPermissionIfNeeded()
        guard let request = Self.makeRequest(for: plan) else { return }
        // Reusing the task's identifier replaces its previous reminder.
        try await center.add(request)
        center.removeDeliveredNotifications(withIdentifiers: [plan.identifier])
    }

    func cancel(_ taskID: UUID) {
        let identifier = "flowy.care.\(taskID.uuidString)"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    static func makeRequest(for plan: CareReminderPlan, now: Date = .now) -> UNNotificationRequest? {
        guard plan.isUpcoming(relativeTo: now), let date = plan.fireDate else { return nil }

        let content = UNMutableNotificationContent()
        content.title = plan.title
        content.body = [plan.plantName, plan.notes].filter { !$0.isEmpty }.joined(separator: "\n")
        if content.body.isEmpty {
            content.body = "Пора позаботиться о растениях."
        }
        content.sound = .default
        content.userInfo = ["taskID": plan.id.uuidString]

        let calendar = CalendarMonth().calendar
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
    }
}
