import Foundation
import SwiftData
import UserNotifications

// Compile with CareTask.swift, CalendarMonth.swift, and CareReminderService.swift.
@main
@MainActor
struct CareTaskChecks {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("flowy-check-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appendingPathComponent("tasks.store"), cloudKitDatabase: .none)
        let calendar = CalendarMonth(timeZone: TimeZone(secondsFromGMT: 0)!).calendar
        let day = calendar.date(from: DateComponents(year: 2030, month: 1, day: 10))!
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day)!
        let fireDate = calendar.date(bySettingHour: 10, minute: 30, second: 0, of: day)!
        var wateringID = UUID()
        var showerID = UUID()

        do {
            let container = try ModelContainer(for: CareTask.self, configurations: configuration)
            let context = ModelContext(container)
            let watering = CareTask(title: "Полить монстеру", plantName: "Монстера", notes: "Проверить грунт",
                                    day: day, kind: .watering, reminderAt: fireDate)
            let shower = CareTask(title: "Душ", day: day, kind: .shower)
            wateringID = watering.id
            showerID = shower.id
            context.insert(watering)
            context.insert(shower)
            context.insert(CareTask(title: "Подкормка", day: nextDay, kind: .feeding))
            try context.save()
        }

        do {
            let container = try ModelContainer(for: CareTask.self, configurations: configuration)
            let context = ModelContext(container)
            let tasks = try context.fetch(FetchDescriptor<CareTask>())
            precondition(tasks.count == 3, "Дела должны переживать повторное открытие хранилища")
            let selected = tasks.filter { calendar.isDate($0.day, inSameDayAs: day) }
            precondition(selected.count == 2, "На выбранном дне должны быть только его дела")
            precondition(Set(selected.map(\.kindRawValue)) == Set([CareKind.watering.rawValue, CareKind.shower.rawValue]))
            let watering = tasks.first { $0.id == wateringID }!
            precondition(watering.notes == "Проверить грунт" && watering.reminderAt == fireDate)

            let request = CareReminderService.makeRequest(for: watering.reminderPlan, now: day)!
            precondition(request.content.title == "Полить монстеру")
            precondition(request.content.body.contains("Монстера"))
            precondition(request.content.userInfo["taskID"] as? String == wateringID.uuidString)
            let trigger = request.trigger as! UNCalendarNotificationTrigger
            precondition(!trigger.repeats && abs(trigger.nextTriggerDate()!.timeIntervalSince(fireDate)) < 1)

            watering.reminderAt = fireDate.addingTimeInterval(3600)
            let changed = CareReminderService.makeRequest(for: watering.reminderPlan, now: day)!
            precondition(changed.identifier == request.identifier, "Изменение времени должно заменять прежнее уведомление")
            watering.isCompleted = true
            precondition(CareReminderService.makeRequest(for: watering.reminderPlan, now: day) == nil)
            watering.isCompleted = false
            precondition(CareReminderService.makeRequest(for: watering.reminderPlan, now: fireDate.addingTimeInterval(7200)) == nil)
            watering.isCompleted = true

            let shower = tasks.first { $0.id == showerID }!
            precondition(CareReminderService.makeRequest(for: shower.reminderPlan, now: day) == nil)
            shower.day = nextDay
            shower.kindRawValue = CareKind.repotting.rawValue
            try context.save()
        }

        do {
            let container = try ModelContainer(for: CareTask.self, configurations: configuration)
            let context = ModelContext(container)
            let tasks = try context.fetch(FetchDescriptor<CareTask>())
            precondition(tasks.count == 3, "Редактирование не должно создавать дубликаты")
            precondition(tasks.first { $0.id == wateringID }!.isCompleted)
            let shower = tasks.first { $0.id == showerID }!
            precondition(shower.kind == .repotting && calendar.isDate(shower.day, inSameDayAs: nextDay))
            context.delete(shower)
            try context.save()
        }

        do {
            let container = try ModelContainer(for: CareTask.self, configurations: configuration)
            let tasks = try ModelContext(container).fetch(FetchDescriptor<CareTask>())
            precondition(tasks.count == 2 && !tasks.contains { $0.id == showerID })
        }

        let month = CalendarMonth(timeZone: TimeZone(secondsFromGMT: 0)!)
        let february = calendar.date(from: DateComponents(year: 2024, month: 2, day: 1))!
        let grid = month.days(inMonth: february)
        precondition(grid.count == 42 && Set(grid).count == 42)
        precondition(calendar.component(.weekday, from: grid[0]) == 2)
        precondition(grid.filter { calendar.isDate($0, equalTo: february, toGranularity: .month) }.count == 29)
        print("OK: сохранение и повторное открытие, привязка к дню, редактирование, выполнение, удаление, уведомления, високосный месяц")
    }
}
