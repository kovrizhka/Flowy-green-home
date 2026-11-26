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
    let task: CareTask
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var confirmsDeletion = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 25))
                    .foregroundStyle(task.isCompleted ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "Отметить невыполненным: \(task.title)" : "Выполнить: \(task.title)")

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 7) {
                    Label {
                        Text(task.title)
                    } icon: {
                        task.kind.image
                    }
                        .font(.headline)
                        .foregroundStyle(task.kind.color)
                        .strikethrough(task.isCompleted)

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
                    if let time = task.reminderAt {
                        Label(time.formatted(.dateTime.hour().minute()), systemImage: "bell")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .opacity(task.isCompleted ? 0.5 : 1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Открыть и изменить дело")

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
            Button("Удалить", role: .destructive, action: onDelete)
            Button("Отмена", role: .cancel) { }
        }
    }
}
