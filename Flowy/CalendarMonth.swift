import Foundation

struct CalendarMonth {
    static let locale = Locale(identifier: "ru_RU")

    let calendar: Calendar

    init(timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Self.locale
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        self.calendar = calendar
    }

    var weekdaySymbols: [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }

    func start(ofMonth date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    func addingMonths(_ count: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: count, to: date) ?? date
    }

    func days(inMonth date: Date) -> [Date] {
        let start = start(ofMonth: date)
        let weekday = calendar.component(.weekday, from: start)
        let leadingDays = (weekday - calendar.firstWeekday + 7) % 7

        // Six complete weeks keep the calendar's height stable between months.
        return (0..<42).compactMap {
            calendar.date(byAdding: .day, value: $0 - leadingDays, to: start)
        }
    }

    func title(for date: Date) -> String {
        let month = date.formatted(.dateTime.month(.wide).locale(Self.locale))
        let year = calendar.component(.year, from: date)
        return "\(month.capitalized(with: Self.locale)) \(year)"
    }

    func dayTitle(for date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(Self.locale))
    }

    func weekdayTitle(for date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).locale(Self.locale))
            .capitalized(with: Self.locale)
    }
}
