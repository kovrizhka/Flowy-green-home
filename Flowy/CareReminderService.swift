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
    private var pendingSynchronization: Task<Void, Error>?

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

    /// Keep the nearest reminders across all tasks within iOS's pending limit.
    static func upcomingPlans(for tasks: [CareTask], now: Date = .now, limit: Int = 64,
                              calendar: Calendar? = nil) -> [CareReminderPlan] {
        guard limit > 0 else { return [] }
        let calendar = calendar ?? CalendarMonth().calendar
        return Array(tasks.flatMap { $0.upcomingReminderPlans(limit: limit, now: now, calendar: calendar) }
            .sorted {
                if $0.fireDate != $1.fireDate { return ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
                return $0.identifier < $1.identifier
            }
            .prefix(limit))
    }

    func synchronize(_ tasks: [CareTask]) async throws {
        let plans = Self.upcomingPlans(for: tasks)
        let previous = pendingSynchronization
        // Serialize changes so a slower, earlier save cannot restore stale reminders.
        let operation = Task { @MainActor in
            if let previous { _ = await previous.result }
            try await self.apply(plans)
        }
        pendingSynchronization = operation
        try await operation.value
    }

    private func apply(_ plans: [CareReminderPlan]) async throws {
        let identifiers = Set(plans.map(\.identifier))
        let pending = await center.pendingNotificationRequests()
        let obsolete = pending.map(\.identifier).filter {
            $0.hasPrefix("flowy.care.") && !identifiers.contains($0)
        }
        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        let delivered = await center.deliveredNotifications()
        center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter {
            $0.hasPrefix("flowy.care.") && !identifiers.contains($0)
        })

        guard !plans.isEmpty else { return }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            throw CareReminderError.permissionDenied
        }

        var schedulingError: Error?
        for plan in plans {
            guard let request = Self.makeRequest(for: plan) else { continue }
            do {
                try await center.add(request)
            } catch {
                center.removePendingNotificationRequests(withIdentifiers: [plan.identifier])
                schedulingError = error
            }
        }
        if let schedulingError { throw schedulingError }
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
        if let day = plan.occurrenceDay {
            content.userInfo["taskDay"] = day.timeIntervalSince1970
        }

        let calendar = CalendarMonth().calendar
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
    }
}
