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

    init(title: String, plantName: String = "", notes: String = "", day: Date,
         kind: CareKind = .watering, reminderAt: Date? = nil) {
        self.id = UUID()
        self.title = title
        self.plantName = plantName
        self.notes = notes
        self.day = day
        self.kindRawValue = kind.rawValue
        self.reminderAt = reminderAt
        self.isCompleted = false
        self.createdAt = .now
    }

    var kind: CareKind { CareKind(rawValue: kindRawValue) ?? .other }

    var reminderPlan: CareReminderPlan {
        CareReminderPlan(id: id, title: title, plantName: plantName, notes: notes,
                         fireDate: reminderAt, isCompleted: isCompleted)
    }
}

struct CareReminderPlan: Sendable {
    let id: UUID
    let title: String
    let plantName: String
    let notes: String
    let fireDate: Date?
    let isCompleted: Bool

    var identifier: String { "flowy.care.\(id.uuidString)" }

    func isUpcoming(relativeTo now: Date = .now) -> Bool {
        !isCompleted && fireDate.map { $0 > now } == true
    }
}
