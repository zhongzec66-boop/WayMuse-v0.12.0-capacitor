import SwiftUI

struct TodayView: View {
    @ObservedObject var store: StudentStore
    var duoInset: CGFloat = 0
    let openPlans: () -> Void
    @State private var task: TaskItem?
    @State private var course: Course?
    @State private var completed: TaskItem?
    @State private var restoringTask = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            let date = clock.date
            let day = TodayLogic.todayKey(date)
            let weekday = (Calendar.current.component(.weekday, from: date) + 5) % 7 + 1
            let courses = store.todayCourses(weekday: weekday)
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    header(date)
                    priorities(day)
                    schedule(courses, date: date)
                    weeklyProgress(date)
                }
                .frame(maxWidth: 600)
                .padding(.horizontal, 20)
                .padding(.leading, duoInset > 0 ? 38 : 0)
                .padding(.trailing, duoInset)
                .padding(.top, 20)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
        }
        .background(wayPaper)
        .sheet(item: $task) { TaskForm(item: $0, store: store) }
        .sheet(item: $course) { CourseForm(course: $0, store: store) }
    }

    private func header(_ date: Date) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(date, format: .dateTime.month().day().weekday(.wide).locale(Locale(identifier: "zh_CN")))
                    .font(.subheadline.weight(.medium)).foregroundStyle(wayGreen)
                Text("今天").font(.largeTitle.bold())
            }
            Spacer()
            Button {
                task = TaskItem(text: "", deadline: TodayLogic.todayKey(date))
            } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 46, height: 46)
            }.buttonStyle(TodayAddStyle()).accessibilityLabel("新增今天的事项")
        }
    }

    private func priorities(_ day: String) -> some View {
        let open = TodayLogic.rankedTasks(store.tasks, today: day)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("优先处理", systemImage: "sparkle").font(.headline).foregroundStyle(wayGreen)
                Spacer()
                Button("全部计划", action: openPlans).font(.subheadline)
            }
            if open.isEmpty {
                Text("待办已清空").font(.title3.weight(.semibold))
            } else {
                ForEach(open.prefix(3)) { item in
                    HStack(spacing: 10) {
                        Button {
                            store.toggleTask(id: item.id)
                            if store.error == nil { completed = item }
                        } label: {
                            Image(systemName: "circle").font(.title3)
                                .frame(width: 36, height: 44)
                        }.buttonStyle(.plain).foregroundStyle(wayGreen)
                            .accessibilityLabel("完成 " + item.text)
                        Button { task = item } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.text).font(.body.weight(.medium)).foregroundStyle(.primary)
                                if let deadline = item.deadline {
                                    Text(TodayLogic.relativeDeadline(deadline, today: day))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }.buttonStyle(.plain)
                    }.background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            if let completed {
                HStack {
                    Label("已完成 " + completed.text, systemImage: "checkmark").lineLimit(1)
                    Spacer()
                    Button("撤销") { Task { await restore(completed) } }.disabled(restoringTask)
                }.font(.caption)
            }
        }
        .padding(16)
        .background(wayGreen.opacity(0.065), in: RoundedRectangle(cornerRadius: 22))
    }

    private func restore(_ item: TaskItem) async {
        restoringTask = true
        defer { restoringTask = false }
        var restored = item
        if let due = StudentReminder.date(day: item.deadline, time: item.time ?? "00:00"), due <= Date() {
            restored.reminderEnabled = false
        }
        do {
            try await StudentReminder.save(restored, in: store)
            completed = nil
        } catch { store.error = error.localizedDescription }
    }

    private func schedule(_ courses: [Course], date: Date) -> some View {
        let time = StudentReminder.clock(date)
        let next = courses.first { $0.start > time }?.id
        return VStack(alignment: .leading, spacing: 9) {
            Text("今日课程").font(.headline)
            if courses.isEmpty { Text("今天没有课").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(courses) { item in
                Button { course = item } label: {
                    HStack(spacing: 11) {
                        Text(item.start).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(width: 47, alignment: .leading)
                        RoundedRectangle(cornerRadius: 2).fill(courseTint(item.color)).frame(width: 3, height: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            if !item.place.isEmpty { Text(item.place).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if time >= item.start && time < item.end {
                            Text("上课中").font(.caption).foregroundStyle(wayGreen)
                        } else if item.id == next {
                            Text("下一节").font(.caption).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(.plain).accessibilityHint("打开课程详情")
            }
        }
    }

    private func weeklyProgress(_ date: Date) -> some View {
        let days = Set(TodayLogic.weekDates(containing: date).map { TodayLogic.todayKey($0) })
        let tasks = store.tasks.filter { days.contains($0.deadline ?? "") }
        let done = tasks.filter(\.done).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("本周进度").font(.headline)
                Spacer()
                Text("\(done) / \(tasks.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(done), total: Double(max(1, tasks.count))).tint(wayGreen)
        }
    }
}

private struct TodayAddStyle: ButtonStyle {
    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if #available(iOS 26.0, *) {
            configuration.label.foregroundStyle(wayGreen).glassEffect(.regular.interactive(), in: Circle())
        } else {
            configuration.label.foregroundStyle(wayGreen).background(.thinMaterial, in: Circle())
        }
    }
}
