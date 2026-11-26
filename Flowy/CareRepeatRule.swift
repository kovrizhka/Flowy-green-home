import Foundation

enum CareRepeatRule: String, CaseIterable, Identifiable {
    case none, daily, weekly, monthly, customDays

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Не повторять"
        case .daily: "Каждый день"
        case .weekly: "Каждую неделю"
        case .monthly: "Каждый месяц"
        case .customDays: "Свой интервал"
        }
    }

    func summary(interval: Int) -> String {
        guard self == .customDays else { return title }
        let days = max(1, min(interval, 365))
        if days == 1 { return CareRepeatRule.daily.title }
        let ending: String
        switch (days % 100, days % 10) {
        case (11...14, _): ending = "дней"
        case (_, 1): ending = "день"
        case (_, 2...4): ending = "дня"
        default: ending = "дней"
        }
        return "\(ending == "день" ? "Каждый" : "Каждые") \(days) \(ending)"
    }

    /// Always calculate from the original day, so January 31 repeats on
    /// February's last day and returns to March 31 without drifting.
    func nextDate(onOrAfter date: Date, startingOn start: Date, interval: Int,
                  calendar: Calendar) -> Date? {
        let first = calendar.startOfDay(for: start)
        let lowerBound = max(first, calendar.startOfDay(for: date))

        if self == .none { return first >= lowerBound ? first : nil }

        if self == .monthly {
            guard let firstMonth = calendar.dateInterval(of: .month, for: first)?.start,
                  let targetMonth = calendar.dateInterval(of: .month, for: lowerBound)?.start,
                  let distance = calendar.dateComponents([.month], from: firstMonth, to: targetMonth).month
            else { return nil }
            let originalDay = calendar.component(.day, from: first)
            for offset in distance...(distance + 1) {
                guard let month = calendar.date(byAdding: .month, value: offset, to: firstMonth),
                      let days = calendar.range(of: .day, in: .month, for: month),
                      let candidate = calendar.date(byAdding: .day, value: min(originalDay, days.count) - 1, to: month)
                else { return nil }
                if candidate >= lowerBound { return candidate }
            }
            return nil
        }

        let stride = self == .weekly ? 7 : (self == .customDays ? max(1, min(interval, 365)) : 1)
        guard let distance = calendar.dateComponents([.day], from: first, to: lowerBound).day else { return nil }
        let steps = (distance + stride - 1) / stride
        return calendar.date(byAdding: .day, value: steps * stride, to: first)
    }
}
