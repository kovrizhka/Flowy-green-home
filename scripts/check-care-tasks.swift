import Foundation
import SwiftData
import UserNotifications

// Compile with CareTask.swift, CareRepeatRule.swift, CalendarMonth.swift, and CareReminderService.swift.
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
        checkRecurrences(calendar: calendar)
        try checkRecurringPersistence(directory: directory, calendar: calendar)
        print("OK: сохранение, редактирование, выполнение, удаление, уведомления, повторения, конец месяца, переход времени")
    }

    private static func checkRecurrences(calendar: Calendar) {
        func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day))!
        }
        let start = date(2030, 1, 10)
        let single = CareTask(title: "Однократное дело", day: start)
        precondition(single.repeatRule == .none && single.repeatInterval == 7)
        precondition(single.occurs(on: start, calendar: calendar))
        precondition(!single.occurs(on: date(2030, 1, 11), calendar: calendar))

        let daily = CareTask(title: "Полив", day: start, repeatRule: .daily)
        precondition(!daily.occurs(on: date(2030, 1, 9), calendar: calendar))
        precondition(daily.occurs(on: date(2030, 1, 11), calendar: calendar))
        precondition(daily.occurs(on: date(2040, 1, 10), calendar: calendar), "Повторения не ограничены заранее созданными копиями")
        daily.toggleCompletion(on: start, calendar: calendar)
        precondition(daily.isCompleted(on: start, calendar: calendar))
        precondition(!daily.isCompleted(on: date(2030, 1, 11), calendar: calendar), "Выполнение относится к отдельному дню")
        daily.toggleCompletion(on: date(2030, 1, 11), calendar: calendar)
        daily.toggleCompletion(on: date(2030, 1, 11), calendar: calendar)
        precondition(!daily.isCompleted(on: date(2030, 1, 11), calendar: calendar))
        daily.excludeOccurrence(on: date(2030, 1, 12), calendar: calendar)
        precondition(!daily.occurs(on: date(2030, 1, 12), calendar: calendar))
        precondition(daily.occurs(on: date(2030, 1, 13), calendar: calendar), "Удаление одного дня не удаляет следующие")

        let weekly = CareTask(title: "Душ", day: start, repeatRule: .weekly)
        precondition(weekly.occurs(on: date(2030, 1, 17), calendar: calendar))
        precondition(!weekly.occurs(on: date(2030, 1, 16), calendar: calendar))
        let custom = CareTask(title: "Подкормка", day: date(2029, 12, 30), repeatRule: .customDays, repeatInterval: 3)
        precondition(custom.occurs(on: date(2030, 1, 2), calendar: calendar))
        precondition(!custom.occurs(on: date(2030, 1, 3), calendar: calendar))
        precondition(CareRepeatRule.customDays.summary(interval: 1) == "Каждый день")
        precondition(CareRepeatRule.customDays.summary(interval: 3) == "Каждые 3 дня")
        precondition(CareRepeatRule.customDays.summary(interval: 11) == "Каждые 11 дней")
        precondition(CareRepeatRule.customDays.summary(interval: 21) == "Каждый 21 день")

        let monthly = CareTask(title: "Подкормка", day: date(2030, 1, 31), repeatRule: .monthly)
        precondition(monthly.occurs(on: date(2030, 2, 28), calendar: calendar))
        precondition(monthly.occurs(on: date(2030, 3, 31), calendar: calendar))
        precondition(!monthly.occurs(on: date(2030, 3, 28), calendar: calendar), "Короткий месяц не смещает расписание")
        precondition(monthly.occurs(on: date(2032, 2, 29), calendar: calendar))

        daily.reminderAt = calendar.date(bySettingHour: 9, minute: 30, second: 0, of: start)!
        let plans = daily.upcomingReminderPlans(limit: 3, now: start, calendar: calendar)
        precondition(plans.map(\.occurrenceDay) == [date(2030, 1, 11), date(2030, 1, 13), date(2030, 1, 14)])
        precondition(Set(plans.map(\.identifier)).count == 3)
        precondition(plans.allSatisfy { calendar.component(.hour, from: $0.fireDate!) == 9 })
        let request = CareReminderService.makeRequest(for: plans[0], now: start)!
        precondition(request.content.userInfo["taskDay"] as? Double == date(2030, 1, 11).timeIntervalSince1970)
        let oneOff = CareTask(title: "Пересадка", day: date(2030, 1, 11),
                              reminderAt: calendar.date(bySettingHour: 8, minute: 0, second: 0, of: date(2030, 1, 11)))
        let queue = CareReminderService.upcomingPlans(for: [daily, oneOff], now: start, calendar: calendar)
        precondition(queue.count == 64 && queue.first?.id == oneOff.id, "Планируются ближайшие уведомления всех дел, а не одной серии")
        precondition(queue.map { $0.fireDate! } == queue.map { $0.fireDate! }.sorted())
        let afterToday = daily.upcomingReminderPlans(limit: 1, now: date(2030, 1, 11).addingTimeInterval(20 * 3600), calendar: calendar)
        precondition(afterToday.first?.occurrenceDay == date(2030, 1, 13), "Прошедшее время и удалённый день пропускаются")

        daily.setSchedule(day: date(2030, 1, 11), repeatRule: .weekly, interval: 7, calendar: calendar)
        precondition(!daily.isCompleted(on: date(2030, 1, 11), calendar: calendar), "Изменение начала не переносит отметку на другой день")
        daily.setSchedule(day: start, repeatRule: .none, interval: 7, calendar: calendar)
        precondition(daily.isCompleted && !daily.occurs(on: date(2030, 1, 11), calendar: calendar))

        let dstCalendar = CalendarMonth(timeZone: TimeZone(identifier: "Europe/Berlin")!).calendar
        let dstStart = dstCalendar.date(from: DateComponents(year: 2030, month: 3, day: 30))!
        let dstTask = CareTask(title: "Полив", day: dstStart,
                               reminderAt: dstCalendar.date(bySettingHour: 9, minute: 0, second: 0, of: dstStart), repeatRule: .daily)
        let dstPlans = dstTask.upcomingReminderPlans(limit: 4, now: dstStart, calendar: dstCalendar)
        precondition(dstPlans.count == 4)
        precondition(dstPlans.allSatisfy { dstCalendar.component(.hour, from: $0.fireDate!) == 9 }, "Переход часов не меняет время напоминания")
        precondition(dstPlans[1].fireDate!.timeIntervalSince(dstPlans[0].fireDate!) == 23 * 3600)
    }

    private static func checkRecurringPersistence(directory: URL, calendar: Calendar) throws {
        let config = ModelConfiguration(url: directory.appendingPathComponent("repeating.store"), cloudKitDatabase: .none)
        let start = calendar.date(from: DateComponents(year: 2030, month: 1, day: 10))!
        let second = calendar.date(byAdding: .day, value: 3, to: start)!
        let third = calendar.date(byAdding: .day, value: 6, to: start)!
        var id = UUID()
        do {
            let container = try ModelContainer(for: CareTask.self, configurations: config)
            let context = ModelContext(container)
            let task = CareTask(title: "Регулярный полив", day: start, repeatRule: .customDays, repeatInterval: 3)
            context.insert(task)
            task.toggleCompletion(on: start, calendar: calendar)
            task.toggleCompletion(on: second, calendar: calendar)
            task.excludeOccurrence(on: third, calendar: calendar)
            id = task.id
            try context.save()
        }
        do {
            let container = try ModelContainer(for: CareTask.self, configurations: config)
            let context = ModelContext(container)
            let tasks = try context.fetch(FetchDescriptor<CareTask>())
            precondition(tasks.count == 1 && tasks[0].id == id, "Серия хранится без дубликатов дел")
            let task = tasks[0]
            precondition(task.repeatRule == .customDays && task.repeatInterval == 3)
            precondition(task.isCompleted(on: start, calendar: calendar) && task.isCompleted(on: second, calendar: calendar))
            precondition(!task.occurs(on: third, calendar: calendar), "Отдельные удаления сохраняются после перезапуска")
            task.setSchedule(day: start, repeatRule: .weekly, interval: 7, calendar: calendar)
            try context.save()
        }
        do {
            let container = try ModelContainer(for: CareTask.self, configurations: config)
            let context = ModelContext(container)
            let task = try context.fetch(FetchDescriptor<CareTask>()).first!
            precondition(task.repeatRule == .weekly && !task.occurs(on: second, calendar: calendar))
            context.delete(task)
            try context.save()
        }
        do {
            let container = try ModelContainer(for: CareTask.self, configurations: config)
            let tasks = try ModelContext(container).fetch(FetchDescriptor<CareTask>())
            precondition(tasks.isEmpty, "Удаление серии удаляет все повторения")
        }
    }
}
