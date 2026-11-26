import SwiftData
import SwiftUI
import UIKit

struct CareTaskEditorRoute: Identifiable {
    let id = UUID()
    let date: Date
    var task: CareTask?
}

struct CareTaskEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var title: String
    @State private var plantName: String
    @State private var notes: String
    @State private var date: Date
    @State private var kind: CareKind
    @State private var reminderEnabled: Bool
    @State private var reminderTime: Date
    @State private var isSaving = false
    @State private var errorMessage = ""
    @State private var showsError = false
    @State private var savedDespiteReminderError = false
    @State private var permissionDenied = false

    private let task: CareTask?
    private let onSave: (Date) -> Void
    private let calendar = CalendarMonth().calendar

    init(date: Date, task: CareTask? = nil, onSave: @escaping (Date) -> Void) {
        self.task = task
        self.onSave = onSave
        let calendar = CalendarMonth().calendar
        let day = task?.day ?? date
        let nineAM = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        let defaultTime = nineAM > .now ? nineAM : Date.now.addingTimeInterval(5 * 60)
        _title = State(initialValue: task?.title ?? CareKind.watering.title)
        _plantName = State(initialValue: task?.plantName ?? "")
        _notes = State(initialValue: task?.notes ?? "")
        _date = State(initialValue: day)
        _kind = State(initialValue: task?.kind ?? .watering)
        _reminderEnabled = State(initialValue: task?.reminderAt != nil)
        _reminderTime = State(initialValue: task?.reminderAt ?? defaultTime)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Что сделать") {
                    Picker("Вид ухода", selection: $kind) {
                        ForEach(CareKind.allCases) { kind in
                            Label {
                                Text(kind.title)
                            } icon: {
                                kind.image
                            }
                            .tag(kind)
                        }
                    }
                    .accessibilityIdentifier("task.kind")

                    TextField("Название дела", text: $title)
                        .textInputAutocapitalization(.sentences)
                        .accessibilityIdentifier("task.title")
                }

                Section {
                    TextField("Например, монстера", text: $plantName)
                        .textInputAutocapitalization(.sentences)
                        .accessibilityLabel("Название растения")
                        .accessibilityIdentifier("task.plant")
                } header: {
                    optionalSectionHeader("Растение")
                }

                Section("Когда") {
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                        .accessibilityIdentifier("task.date")
                }

                Section {
                    Toggle("Напомнить о деле", isOn: $reminderEnabled)
                        .accessibilityIdentifier("task.reminderEnabled")

                    if reminderEnabled {
                        DatePicker("Время", selection: $reminderTime, displayedComponents: .hourAndMinute)
                            .accessibilityIdentifier("task.reminderTime")
                    }
                } header: {
                    Text("Уведомление")
                } footer: {
                    Text(task?.isCompleted == true
                         ? "Дело выполнено — уведомление отправляться не будет."
                         : "Напоминание придёт в выбранное время в день дела.")
                }

                Section {
                    TextField("Что важно помнить", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                        .accessibilityIdentifier("task.notes")
                } header: {
                    optionalSectionHeader("Заметка")
                }
            }
            .disabled(isSaving)
            .navigationTitle(task == nil ? "Новое дело" : "Изменить дело")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        Task { await save() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                    .accessibilityIdentifier("task.save")
                }
            }
            .onChange(of: kind) { oldKind, newKind in
                if title == oldKind.title || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = newKind.title
                }
            }
            .alert(savedDespiteReminderError ? "Дело сохранено" : "Не удалось сохранить", isPresented: $showsError) {
                if permissionDenied {
                    Button("Настройки") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                Button("Понятно", role: .cancel) {
                    if savedDespiteReminderError { dismiss() }
                }
            } message: {
                Text(errorMessage)
            }
        }
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
    }

    private func optionalSectionHeader(_ title: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(title)
            Text("· необязательно")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
    }

    @MainActor
    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        permissionDenied = false
        savedDespiteReminderError = false

        let day = calendar.startOfDay(for: date)
        var reminderAt: Date?
        if reminderEnabled {
            let clock = calendar.dateComponents([.hour, .minute], from: reminderTime)
            reminderAt = calendar.date(bySettingHour: clock.hour ?? 9, minute: clock.minute ?? 0, second: 0, of: day)
            if task?.isCompleted != true {
                guard let reminderAt, reminderAt > .now else {
                    showError(CareReminderError.dateInPast.localizedDescription)
                    return
                }
                do {
                    try await CareReminderService.shared.requestPermissionIfNeeded()
                } catch {
                    permissionDenied = (error as? CareReminderError) == .permissionDenied
                    showError(error.localizedDescription)
                    return
                }
            }
        }

        if task?.isCompleted != true, let reminderAt, reminderAt <= .now {
            showError(CareReminderError.dateInPast.localizedDescription)
            return
        }

        let savedTask = task ?? CareTask(title: title, day: day, kind: kind)
        savedTask.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        savedTask.plantName = plantName.trimmingCharacters(in: .whitespacesAndNewlines)
        savedTask.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        savedTask.day = day
        savedTask.kindRawValue = kind.rawValue
        savedTask.reminderAt = reminderAt
        if task == nil { modelContext.insert(savedTask) }

        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            showError("Не получилось сохранить дело на iPhone. Попробуй ещё раз.")
            return
        }

        onSave(day)
        do {
            try await CareReminderService.shared.update(savedTask.reminderPlan)
        } catch {
            CareReminderService.shared.cancel(savedTask.id)
            savedDespiteReminderError = true
            showError("Дело сохранено, но уведомление запланировать не удалось. Открой дело и сохрани его ещё раз.")
            return
        }
        dismiss()
    }

    private func showError(_ message: String) {
        errorMessage = message
        showsError = true
    }
}
