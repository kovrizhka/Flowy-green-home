import Foundation
import SwiftData

enum CareKind: String, CaseIterable, Identifiable {
    case watering, shower, feeding, repotting, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .watering: "Полив"
        case .shower: "Душ"
        case .feeding: "Подкормка"
        case .repotting: "Пересадка"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .watering: "drop.fill"
        case .shower: "shower.fill"
        case .feeding: "Feeding"
        case .repotting: "arrow.triangle.2.circlepath"
        case .other: "star.fill"
        }
    }
}

@Model
final class CareTask {
    @Attribute(.unique) var id: UUID
    var title: String
    var plantName: String
    var notes: String
    var day: Date
    var kindRawValue: String
    var reminderAt: Date?
    var isCompleted: Bool
    var createdAt: Date
    var repeatRuleRawValue: String = "none"
    var repeatInterval: Int = 7
    var completedRepeatDays: [Date]?
    var excludedRepeatDays: [Date]?

    init(title: String, plantName: String = "", notes: String = "", day: Date,
         kind: CareKind = .watering, reminderAt: Date? = nil,
         repeatRule: CareRepeatRule = .none, repeatInterval: Int = 7) {
        self.id = UUID()
        self.title = title
        self.plantName = plantName
        self.notes = notes
        self.day = day
        self.kindRawValue = kind.rawValue
        self.reminderAt = reminderAt
        self.isCompleted = false
        self.createdAt = .now
        self.repeatRuleRawValue = repeatRule.rawValue
        self.repeatInterval = max(1, min(repeatInterval, 365))
    }

    var kind: CareKind { CareKind(rawValue: kindRawValue) ?? .other }
    var repeatRule: CareRepeatRule { CareRepeatRule(rawValue: repeatRuleRawValue) ?? .none }
    var repeats: Bool { repeatRule != .none }
    var repeatSummary: String { repeatRule.summary(interval: repeatInterval) }

    func occurs(on date: Date, calendar: Calendar = CalendarMonth().calendar) -> Bool {
        let date = calendar.startOfDay(for: date)
        guard !(excludedRepeatDays ?? []).contains(where: { calendar.isDate($0, inSameDayAs: date) }) else { return false }
        return repeatRule.nextDate(onOrAfter: date, startingOn: day, interval: repeatInterval, calendar: calendar) == date
    }

    func isCompleted(on date: Date, calendar: Calendar = CalendarMonth().calendar) -> Bool {
        if calendar.isDate(date, inSameDayAs: day) { return isCompleted }
        return (completedRepeatDays ?? []).contains { calendar.isDate($0, inSameDayAs: date) }
    }

    func toggleCompletion(on date: Date, calendar: Calendar = CalendarMonth().calendar) {
        guard occurs(on: date, calendar: calendar) else { return }
        if calendar.isDate(date, inSameDayAs: day) {
            isCompleted.toggle()
        } else if isCompleted(on: date, calendar: calendar) {
            completedRepeatDays = (completedRepeatDays ?? []).filter { !calendar.isDate($0, inSameDayAs: date) }
        } else {
            completedRepeatDays = (completedRepeatDays ?? []) + [calendar.startOfDay(for: date)]
        }
    }

    func excludeOccurrence(on date: Date, calendar: Calendar = CalendarMonth().calendar) {
        guard occurs(on: date, calendar: calendar) else { return }
        excludedRepeatDays = (excludedRepeatDays ?? []) + [calendar.startOfDay(for: date)]
    }

    func setSchedule(day newDay: Date, repeatRule newRule: CareRepeatRule, interval: Int,
                     calendar: Calendar = CalendarMonth().calendar) {
        var completedDays = completedRepeatDays ?? []
        if isCompleted { completedDays.append(day) }
        let keepSingleCompletion = !repeats && newRule == .none && isCompleted
        day = calendar.startOfDay(for: newDay)
        repeatRuleRawValue = newRule.rawValue
        repeatInterval = max(1, min(interval, 365))
        isCompleted = keepSingleCompletion || completedDays.contains { calendar.isDate($0, inSameDayAs: day) }
        completedRepeatDays = completedDays.filter { !calendar.isDate($0, inSameDayAs: day) }
        if newRule == .none { excludedRepeatDays = nil }
    }

    func reminderDate(on date: Date, calendar: Calendar = CalendarMonth().calendar) -> Date? {
        guard let reminderAt else { return nil }
        let clock = calendar.dateComponents([.hour, .minute], from: reminderAt)
        return calendar.date(bySettingHour: clock.hour ?? 9, minute: clock.minute ?? 0, second: 0, of: date)
    }

    var reminderPlan: CareReminderPlan {
        reminderPlan(on: day)
    }

    func reminderPlan(on date: Date, calendar: Calendar = CalendarMonth().calendar) -> CareReminderPlan {
        CareReminderPlan(id: id, title: title, plantName: plantName, notes: notes,
                         fireDate: reminderDate(on: date, calendar: calendar),
                         isCompleted: isCompleted(on: date, calendar: calendar),
                         occurrenceDay: repeats ? calendar.startOfDay(for: date) : nil)
    }

    func upcomingReminderPlans(limit: Int, now: Date = .now,
                               calendar: Calendar = CalendarMonth().calendar) -> [CareReminderPlan] {
        guard reminderAt != nil, limit > 0 else { return [] }
        var plans: [CareReminderPlan] = []
        var cursor = calendar.startOfDay(for: now)
        while plans.count < limit,
              let date = repeatRule.nextDate(onOrAfter: cursor, startingOn: day, interval: repeatInterval, calendar: calendar) {
            if occurs(on: date, calendar: calendar) {
                let plan = reminderPlan(on: date, calendar: calendar)
                if plan.isUpcoming(relativeTo: now) { plans.append(plan) }
            }
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            cursor = nextDay
        }
        return plans
    }
}

struct CareTaskOccurrence: Identifiable {
    struct ID: Hashable {
        let taskID: UUID
        let day: Date
    }

    let task: CareTask
    let day: Date

    var id: ID { ID(taskID: task.id, day: day) }
    var isCompleted: Bool { task.isCompleted(on: day) }
}

struct CareReminderPlan: Sendable {
    let id: UUID
    let title: String
    let plantName: String
    let notes: String
    let fireDate: Date?
    let isCompleted: Bool
    var occurrenceDay: Date? = nil

    var identifier: String {
        let base = "flowy.care.\(id.uuidString)"
        return occurrenceDay.map { "\(base).\(Int($0.timeIntervalSince1970))" } ?? base
    }

    func isUpcoming(relativeTo now: Date = .now) -> Bool {
        !isCompleted && fireDate.map { $0 > now } == true
    }
}
