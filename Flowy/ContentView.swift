import SwiftUI
import SwiftData
import UIKit

private enum FlowyStyle {
    static let background = Color("PageBackground")
    static let card = Color("CardBackground")
}

private enum CalendarLayout {
    static let dayHeight: CGFloat = 52
    static let rowSpacing: CGFloat = 4
    static let gridHeight = 6 * dayHeight + 5 * rowSpacing
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \CareTask.createdAt) private var tasks: [CareTask]
    @State private var selectedDate = Date.now
    @State private var displayedMonth = Date.now
    @State private var today = Date.now
    @State private var editor: CareTaskEditorRoute?
    @State private var reminderRoute = ReminderRoute.shared
    @State private var updatingTaskIDs: Set<UUID> = []
    @State private var taskError = ""
    @State private var showsTaskError = false
    @State private var showsSupportInfo = false

    private let month = CalendarMonth()
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    private var tasksByDay: [Date: [CareTask]] {
        Dictionary(grouping: tasks) { month.calendar.startOfDay(for: $0.day) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                calendarCard
                selectedDay
                supportButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .background(FlowyStyle.background.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                today = .now
                openRequestedTask()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = .now
        }
        .onChange(of: reminderRoute.taskID) { _, _ in openRequestedTask() }
        .task { openRequestedTask() }
        .sheet(item: $editor, onDismiss: openRequestedTask) { route in
            CareTaskEditor(date: route.date, task: route.task) { day in
                selectedDate = day
                showMonth(containing: day)
            }
        }
        .alert("Проверь дело", isPresented: $showsTaskError) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text(taskError)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Flowy:")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("green home")
                        .font(.system(.subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Flowy: green home")
                .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 12)

                Button(action: showToday) {
                    Text("Сегодня")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Color.accentColor.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("Перейти к сегодняшнему дню")
                .accessibilityIdentifier("calendar.today")
            }

            Text("Календарь заботы о растениях")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var calendarCard: some View {
        let groupedTasks = tasksByDay
        return VStack(spacing: 18) {
            HStack(spacing: 4) {
                Text(month.title(for: displayedMonth))
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.monthTitle")

                Spacer(minLength: 0)

                monthButton("chevron.left", label: "Предыдущий месяц", offset: -1)
                monthButton("chevron.right", label: "Следующий месяц", offset: 1)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 8) {
                LazyVGrid(columns: columns, spacing: 0) {
                    ForEach(Array(month.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol.uppercased(with: CalendarMonth.locale))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .accessibilityHidden(true)
                    }
                }

                CalendarMonthPager(selection: $displayedMonth, calendar: month.calendar, reduceMotion: reduceMotion) { date in
                    monthGrid(for: date, groupedTasks: groupedTasks)
                }
                .frame(height: CalendarLayout.gridHeight)
                .clipped()
                .accessibilityIdentifier("calendar.days")
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 85), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(CareKind.allCases) { kind in
                    HStack(spacing: 4) {
                        kind.image
                            .foregroundStyle(kind.color)
                            .frame(width: 16)
                        Text(kind.title)
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
        .padding(.vertical, 6)
        .background(FlowyStyle.card, in: RoundedRectangle(cornerRadius: 26))
        .shadow(color: .black.opacity(0.035), radius: 18, y: 6)
    }

    private var selectedDay: some View {
        let dayTasks = (tasksByDay[month.calendar.startOfDay(for: selectedDate)] ?? []).sorted {
            if $0.isCompleted != $1.isCompleted { return !$0.isCompleted }
            return $0.createdAt < $1.createdAt
        }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(month.weekdayTitle(for: selectedDate))
                            .foregroundStyle(.secondary)
                        if month.calendar.isDate(selectedDate, inSameDayAs: today) {
                            Text("Сегодня").foregroundStyle(Color.accentColor)
                        }
                    }
                    .font(.caption)

                    Text(month.dayTitle(for: selectedDate))
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .accessibilityIdentifier("calendar.selectedDate")
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                Spacer()

                Button {
                    editor = CareTaskEditorRoute(date: selectedDate)
                } label: {
                    Label("Добавить", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Color.accentColor.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("task.add")
            }

            if dayTasks.isEmpty {
                emptyDay
            } else {
                VStack(spacing: 10) {
                    ForEach(dayTasks) { task in
                        CareTaskRow(task: task, onToggle: { toggle(task) }, onEdit: {
                            editor = CareTaskEditorRoute(date: task.day, task: task)
                        }, onDelete: { delete(task) })
                        .disabled(updatingTaskIDs.contains(task.id))
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private var emptyDay: some View {
        HStack(alignment: .top, spacing: 14) {
                Image(systemName: "leaf")
                    .font(.system(size: 23))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Пока нет дел")
                        .font(.headline)

                    Text("Запланируй полив, душ или подкормку — нажми\n«Добавить».")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FlowyStyle.card, in: RoundedRectangle(cornerRadius: 24))
    }

    private var supportButton: some View {
        Button {
            showsSupportInfo = true
        } label: {
            Label("Поддержать", systemImage: "heart")
                .font(.caption.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.07), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel("Поддержать развитие Flowy")
        .accessibilityIdentifier("app.support")
        .alert("Поддержать Flowy", isPresented: $showsSupportInfo) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text("Спасибо за желание поддержать Flowy! Приём донатов пока недоступен.")
        }
        .frame(maxWidth: .infinity)
    }

    private func monthButton(_ symbol: String, label: String, offset: Int) -> some View {
        Button {
            shiftMonth(by: offset)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel(label)
        .accessibilityIdentifier(offset < 0 ? "calendar.previousMonth" : "calendar.nextMonth")
    }

    private func shiftMonth(by offset: Int) {
        showMonth(containing: month.addingMonths(offset, to: month.start(ofMonth: displayedMonth)))
    }

    private func showMonth(containing date: Date) {
        let targetMonth = month.start(ofMonth: date)
        let currentMonth = month.start(ofMonth: displayedMonth)
        guard targetMonth != currentMonth else { return }
        withAnimation(.easeOut(duration: reduceMotion ? 0.10 : 0.16)) {
            displayedMonth = targetMonth
        }
    }

    private func monthGrid(for monthDate: Date, groupedTasks: [Date: [CareTask]]) -> some View {
        let days = month.days(inMonth: monthDate)
        return VStack(spacing: CalendarLayout.rowSpacing) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { column in
                        let date = days[row * 7 + column]
                        dayButton(for: date, inMonth: monthDate,
                                  tasks: groupedTasks[month.calendar.startOfDay(for: date)] ?? [])
                    }
                }
            }
        }
    }

    private func dayButton(for date: Date, inMonth monthDate: Date, tasks: [CareTask]) -> some View {
        let isSelected = month.calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = month.calendar.isDate(date, inSameDayAs: today)
        let isInMonth = month.calendar.isDate(date, equalTo: monthDate, toGranularity: .month)
        let kinds = CareKind.allCases.filter { kind in tasks.contains { $0.kind == kind } }
        let hasPendingTasks = tasks.contains { !$0.isCompleted }
        let busyColor = kinds.count == 1 ? kinds[0].color : Color.accentColor
        let selectedInk = Color(uiColor: .systemBackground)

        return Button {
            selectedDate = date
            if !isInMonth {
                showMonth(containing: date)
            }
        } label: {
            VStack(spacing: 2) {
                Text("\(month.calendar.component(.day, from: date))")
                .font(.body.weight(isSelected ? .semibold : .regular))
                .monospacedDigit()
                .minimumScaleFactor(0.65)
                .foregroundStyle(isSelected ? selectedInk : .primary)
                .frame(height: 24)

                HStack(spacing: 2) {
                    ForEach(Array(kinds.prefix(kinds.count > 3 ? 2 : 3))) { kind in
                        kind.image
                            .foregroundStyle(isSelected ? selectedInk : kind.color)
                    }
                    if kinds.count > 3 {
                        Text("+\(kinds.count - 2)")
                            .foregroundStyle(isSelected ? selectedInk : .secondary)
                    }
                }
                .font(.system(size: 9, weight: .semibold))
                .opacity(hasPendingTasks ? 1 : 0.45)
                .frame(height: 12)
            }
            .frame(maxWidth: .infinity, minHeight: CalendarLayout.dayHeight)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .fill(isSelected ? Color.accentColor : busyColor.opacity(tasks.isEmpty ? 0 : (hasPendingTasks ? 0.12 : 0.05)))
            }
            .overlay {
                if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                }
            }
            .opacity(isInMonth || isSelected ? 1 : 0.3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(CalendarMonth.locale)))
        .accessibilityValue([isToday ? "Сегодня" : "", tasks.isEmpty ? "" : "Дел: \(tasks.count). \(kinds.map(\.title).joined(separator: ", "))"].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func toggle(_ task: CareTask) {
        guard !updatingTaskIDs.contains(task.id) else { return }
        task.isCompleted.toggle()
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            showTaskError("Не получилось сохранить изменения. Попробуй ещё раз.")
            return
        }
        let id = task.id
        let plan = task.reminderPlan
        updatingTaskIDs.insert(id)
        Task {
            defer { updatingTaskIDs.remove(id) }
            do {
                try await CareReminderService.shared.update(plan)
            } catch {
                CareReminderService.shared.cancel(id)
                showTaskError("Дело сохранено, но напоминание включить не удалось. \(error.localizedDescription)")
            }
        }
    }

    private func delete(_ task: CareTask) {
        let id = task.id
        modelContext.delete(task)
        do {
            try modelContext.save()
            CareReminderService.shared.cancel(id)
        } catch {
            modelContext.rollback()
            showTaskError("Не получилось удалить дело. Попробуй ещё раз.")
        }
    }

    private func showTaskError(_ message: String) {
        taskError = message
        showsTaskError = true
    }

    private func openRequestedTask() {
        guard editor == nil, let taskID = reminderRoute.taskID else { return }
        reminderRoute.taskID = nil
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        selectedDate = task.day
        showMonth(containing: task.day)
        editor = CareTaskEditorRoute(date: task.day, task: task)
    }

    private func showToday() {
        today = .now
        selectedDate = today
        showMonth(containing: today)
    }
}

#Preview {
    ContentView()
        .environment(\.locale, CalendarMonth.locale)
        .modelContainer(for: CareTask.self, inMemory: true)
}
