import SwiftUI

extension CareKind {
    var image: Image {
        self == .feeding ? Image(symbol) : Image(systemName: symbol)
    }

    var color: Color {
        switch self {
        case .watering: .blue
        case .shower: .cyan
        case .feeding: .orange
        case .repotting: .brown
        case .other: .purple
        }
    }
}

struct CareTaskRow: View {
    let occurrence: CareTaskOccurrence
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onDeleteSeries: () -> Void
    @State private var confirmsDeletion = false

    private var task: CareTask { occurrence.task }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: occurrence.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 25))
                    .foregroundStyle(occurrence.isCompleted ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(occurrence.isCompleted ? "Отметить невыполненным: \(task.title)" : "Выполнить: \(task.title)")

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 7) {
                    Label {
                        Text(task.title)
                    } icon: {
                        task.kind.image
                    }
                        .font(.headline)
                        .foregroundStyle(task.kind.color)
                        .strikethrough(occurrence.isCompleted)

                    if !task.plantName.isEmpty {
                        Text(task.plantName)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    if !task.notes.isEmpty {
                        Text(task.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                    if task.repeats {
                        Label(task.repeatSummary, systemImage: "repeat")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let time = task.reminderDate(on: occurrence.day) {
                        Label(time.formatted(.dateTime.hour().minute()), systemImage: "bell")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .opacity(occurrence.isCompleted ? 0.5 : 1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(task.repeats ? "Открыть и изменить все повторения дела" : "Открыть и изменить дело")

            Menu {
                Button("Изменить", systemImage: "pencil", action: onEdit)
                Button("Удалить", systemImage: "trash", role: .destructive) { confirmsDeletion = true }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 44)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel("Действия с делом \(task.title)")
        }
        .padding(12)
        .background(Color("CardBackground"), in: RoundedRectangle(cornerRadius: 22))
        .confirmationDialog("Удалить «\(task.title)»?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
            if task.repeats {
                Button("Только в этот день", role: .destructive, action: onDelete)
                Button("Все повторения", role: .destructive, action: onDeleteSeries)
            } else {
                Button("Удалить", role: .destructive, action: onDelete)
            }
            Button("Отмена", role: .cancel) { }
        }
    }
}
