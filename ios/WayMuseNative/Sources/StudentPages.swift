import SwiftUI
import WayMuseContracts

let wayPaper = Color(red: 1, green: 0.995, blue: 0.98)

struct ReplyActions: View {
    let source: String
    let messageID: UUID
    @ObservedObject var store: StudentStore
    var showChoices: Bool = true
    let choose: (String) -> Void

    var body: some View {
        let reply = ReplyParser.parse(source, today: TodayLogic.todayKey())
        VStack(alignment: .leading, spacing: 10) {
            if let plot = LearningPlot.extract(source) { LearningPlotView(plot: plot) }
            ForEach(Array(reply.plans.enumerated()), id: \.offset) { index, plan in
                let id = "\(messageID)-plan-\(index)"
                Button("加入计划 · " + plan.title) {
                    store.addTask(TaskItem(id: id, text: plan.title, deadline: plan.deadline, detail: ([plan.summary] + plan.steps).joined(separator: "\n"), time: plan.time))
                }.disabled(store.tasks.contains { $0.id == id })
            }
            ForEach(Array(reply.deadlines.enumerated()), id: \.offset) { index, item in
                let id = "\(messageID)-deadline-\(index)"
                Button("记录截止日期 · " + item.title) {
                    store.addTask(TaskItem(id: id, text: item.title, deadline: item.date, category: item.kind.rawValue, detail: item.scope, time: item.time, courseName: item.course, weight: item.weight))
                }.disabled(store.tasks.contains { $0.id == id })
            }
            ForEach(Array(reply.memories.enumerated()), id: \.offset) { index, entry in
                let id = "\(messageID)-memory-\(index)"
                Button("记住 · " + entry.text) {
                    store.addMemory(MemoryItem(id: id, text: entry.text, kind: entry.kind?.rawValue ?? "normal"))
                }.disabled(store.memories.contains { $0.id == id })
            }
            ForEach(Array(reply.courses.enumerated()), id: \.offset) { _, parsed in
                let course = Course(name: parsed.name, weekday: parsed.weekday == 0 ? 7 : parsed.weekday, start: parsed.start, end: parsed.end, place: parsed.place, weeks: parsed.weeks ?? [])
                Button("加入课表 · \(course.name) \(course.start)–\(course.end)") { store.importCourses([course]) }
                    .disabled(store.contains(course))
            }
            if showChoices && !reply.choices.isEmpty {
                ChoiceChips(choices: reply.choices, onPick: choose)
            }
        }
    }
}

extension StudentStore {
    func contains(_ course: Course) -> Bool {
        courses.contains { $0.name == course.name && $0.weekday == course.weekday && $0.start == course.start && $0.end == course.end && Set($0.weeks) == Set(course.weeks) }
    }
}

struct PlansNativeView: View {
    @EnvironmentObject var store: StudentStore
    @State private var task: TaskItem?
    @State private var course: Course?
    @State private var importing = false
    @State private var expanded = false
    @State private var timetable = false
    private var today: String { TodayLogic.todayKey() }
    private func group(_ item: TaskItem) -> String {
        if item.done { return "已完成" }
        if item.category == "assignment" { return "作业" }
        if item.category == "exam" { return "考试" }
        guard let day = item.deadline, !day.isEmpty else { return "没定时间" }
        if day < today { return "已逾期" }
        return day == today ? "今天" : "接下来"
    }
    private var week: [Date] {
        let calendar = Calendar.current
        let offset = (calendar.component(.weekday, from: Date()) + 5) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0-offset, to: Date()) }
    }
    var body: some View {
        VStack(spacing: 0) {
            Picker("计划视图", selection: $timetable) { Text("任务").tag(false); Text("课表").tag(true) }
                .pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8)
            List {
                if timetable {
                    Section("本周课程") {
                        HStack {
                            Button("录入一节课") { course = Course(name: "", weekday: 1,start:"08:00",end:"09:40") }.buttonStyle(.borderless)
                            Spacer()
                            Button("批量导入") { importing = true }.buttonStyle(.borderless)
                        }
                        Button("展开周课表") { expanded = true }
                    }
                    ScheduleRows(store: store) { course = $0 }
                } else {
                    let dates = Set(week.map { TodayLogic.todayKey($0) })
                    let due = store.tasks.filter { dates.contains($0.deadline ?? "") }
                    Section("本周进度") {
                        HStack { Text("已完成"); Spacer(); Text("\(due.filter(\.done).count) / \(due.count)") }
                        ProgressView(value: Double(due.filter(\.done).count), total: Double(max(1,due.count)))
                        HStack { ForEach(week,id:\.self) { day in
                            VStack { Text(day,format:.dateTime.weekday(.narrow)); Text(day,format:.dateTime.day()) }.font(.caption).frame(maxWidth:.infinity).foregroundStyle(Calendar.current.isDateInToday(day) ? Color.accentColor : .secondary)
                        } }
                    }
                    Menu("添加事项") {
                        ForEach(["待办","作业","考试"],id:\.self) { name in
                            Button(name) { task = TaskItem(text:"", category: ["作业":"assignment","考试":"exam"][name] ?? "task") }
                        }
                    }
                    ForEach(["作业","考试","已逾期","今天","接下来","没定时间","已完成"],id:\.self) { title in
                        let items = store.tasks.filter { group($0) == title }.sorted { ($0.deadline ?? "", $0.time ?? "") < ($1.deadline ?? "", $1.time ?? "") }
                        if !items.isEmpty {
                            Section(title) { ForEach(items) { item in
                                HStack {
                                    Button { store.toggleTask(id:item.id) } label: { Image(systemName:item.done ? "checkmark.circle.fill":"circle") }.buttonStyle(.borderless).accessibilityLabel(item.done ? "恢复待办":"标为完成")
                                    Button { task = item } label: { VStack(alignment:.leading) { Text(item.text); if let date = item.deadline { Text(date + " " + (item.time ?? "")).font(.caption) } } }
                                }
                            } }
                        }
                    }
                    FocusSession()
                }
            }.scrollContentBackground(.hidden)
        }
        .sheet(item: $task) { TaskForm(item: $0, store: store) }
        .sheet(item: $course) { CourseForm(course: $0, store: store) }
        .sheet(isPresented: $importing) { ScheduleImport(store: store) }
        .sheet(isPresented: $expanded) { ExpandedSchedule(store: store) }
    }
}

struct ScheduleRows: View {
    @ObservedObject var store: StudentStore
    let edit: (Course) -> Void
    var body: some View {
        ForEach(1...7, id: \.self) { day in
            let items = store.todayCourses(weekday: day)
            if !items.isEmpty {
                Text("星期" + ["一","二","三","四","五","六","日"][day-1]).font(.headline)
                ForEach(items) { course in
                    Button { edit(course) } label: {
                        VStack(alignment: .leading) {
                            Text((course.starred ? "★ " : "") + course.name).foregroundStyle(courseTint(course.color))
                            Text("\(course.start)–\(course.end)  \(course.place)").font(.caption)
                            if !course.note.isEmpty { Text(course.note).font(.caption) }
                        }
                    }
                }
            }
        }
    }
}

private let palette = ["#036F3B", "#2865AC", "#AF6125", "#7252A3"]
private func courseTint(_ code: String?) -> Color {
    let rgb = UInt64((code ?? palette[0]).trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x036F3B
    return Color(red: Double((rgb >> 16) & 255)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
}

struct ExpandedSchedule: View {
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    @State private var selection: Course?
    @State private var week = 1
    @State private var zoom: CGFloat = 1
    var body: some View {
        NavigationView {
            VStack {
                Stepper("第 \(week) 周", value: $week, in: 1...30).padding(.horizontal)
            ScrollView([.horizontal,.vertical]) {
                HStack(alignment: .top) {
                    ForEach(1...7,id: \.self) { day in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("周" + ["一","二","三","四","五","六","日"][day-1]).bold()
                            ForEach(store.coursesFor(day: day, week: week)) { c in
                                Button { selection = c } label: {
                                    VStack(alignment: .leading) {
                                        Text(c.start + "–" + c.end).font(.caption)
                                        Text((c.starred ? "★ " : "") + c.name)
                                        Text(c.place).font(.caption)
                                        if !c.note.isEmpty { Text(c.note).font(.caption) }
                                    }.padding(8).background(courseTint(c.color).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }.frame(width: 125 * zoom, alignment: .leading)
                    }
                }.padding()
            }
            }.onAppear { week = min(30,max(1,store.currentWeek ?? 1)) }.navigationTitle("周课表").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("缩小") { zoom = max(0.8, zoom - 0.2) }
                    Button("放大") { zoom = min(2, zoom + 0.2) }
                }
            }
        }.navigationViewStyle(.stack).sheet(item: $selection) { CourseForm(course: $0, store: store) }
    }
}

struct TaskForm: View {
    @State private var reminderProblem = ""
    @State private var saving = false
    @State var item: TaskItem
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationView {
            Form {
                TextField("名称", text: $item.text)
                TextField("截止日期 YYYY-MM-DD", text: Binding(get: { item.deadline ?? "" }, set: { item.deadline = $0.isEmpty ? nil : $0 }))
                TextField("时间 HH:mm", text: Binding(get: { item.time ?? "" }, set: { item.time = $0.isEmpty ? nil : $0 }))
                TextField("备注", text: Binding(get: { item.detail ?? "" }, set: { item.detail = $0 }))
                Toggle("到时提醒", isOn: Binding(get: { item.reminderEnabled == true }, set: { item.reminderEnabled = $0 }))
                if !reminderProblem.isEmpty { Text(reminderProblem).foregroundStyle(.red) }
                if store.tasks.contains(where: { $0.id == item.id }) {
                    Button("删除", role: .destructive) { store.deleteTask(id: item.id); dismiss() }
                }
            }.navigationTitle("编辑事项").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") {
                    saving = true
                    Task {
                        defer { saving = false }
                        do {
                            if item.reminderEnabled == true { try await StudentReminder.schedule(item) }
                            else { StudentReminder.cancel(item.id) }
                            store.saveTask(item)
                            if store.error == nil { dismiss() }
                        } catch { reminderProblem = error.localizedDescription }
                    }
                }.disabled(saving || item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }.navigationViewStyle(.stack)
    }
}

struct CourseForm: View {
    @State var course: Course
    @ObservedObject var store: StudentStore
    var onSave: ((Course) -> Void)? = nil
    @Environment(\.dismiss) var dismiss
    private var valid: Bool {
        let pattern = #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#
        return !course.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && course.start.range(of: pattern, options: .regularExpression) != nil && course.end.range(of: pattern, options: .regularExpression) != nil && course.end > course.start
    }
    var body: some View {
        NavigationView {
            Form {
                TextField("课程", text: $course.name)
                Stepper("星期 \(course.weekday)", value: $course.weekday, in: 1...7)
                TextField("开始 HH:mm", text: $course.start)
                TextField("结束 HH:mm", text: $course.end)
                TextField("教室", text: $course.place)
                DisclosureGroup(course.weeks.isEmpty ? "上课周次 · 每周" : "上课周次 · " + course.weeks.sorted().map(String.init).joined(separator: ",")) {
                    Button("每周上课") { course.weeks = [] }
                    ForEach(1...30, id: \.self) { week in
                        Toggle("第 \(week) 周", isOn: Binding(get: { course.weeks.contains(week) }, set: { enabled in
                            course.weeks.removeAll { $0 == week }
                            if enabled { course.weeks.append(week) }
                        }))
                    }
                }
                Toggle("重点课程", isOn: $course.starred)
                TextField("备注", text: $course.note)
                Picker("颜色", selection: $course.color) {
                    Text("默认").tag(nil as String?)
                    ForEach(Array(palette.enumerated()), id: \.offset) { i, code in
                        Text(["绿色","蓝色","橙色","紫色"][i]).tag(Optional(code))
                    }
                }
            }.navigationTitle("课程详情").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") {
                    if let onSave { onSave(course) }
                    else if store.courses.contains(where: { $0.id == course.id }) { store.updateCourse(course) }
                    else { store.addCourse(course) }
                    dismiss()
                }.disabled(!valid) }
            }
        }.navigationViewStyle(.stack)
    }
}

struct ScheduleImport: View {
    @EnvironmentObject var session: ChatSession
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    @State private var selectingImage = false
    @State private var recognizing = false
    @State private var input = ""
    @State private var rows: [Course] = []
    @State private var editing: Course?
    @State private var errors: [String] = []
    private func preview() {
        rows = []; errors = []
        for line in input.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 3, let day = ["周一","周二","周三","周四","周五","周六","周日"].firstIndex(of: String(fields[0])) else { errors.append(String(line)); continue }
            let times = fields[1].split(separator: "-")
            guard times.count == 2, let parsed = CourseRecordParser.parse(["name": String(fields[2]), "weekday":day+1, "start":String(times[0]), "end":String(times[1])]), parsed.start < parsed.end, TodayLogic.minutes(parsed.end) < 1440, Int(parsed.start.suffix(2)) ?? 99 < 60, Int(parsed.end.suffix(2)) ?? 99 < 60 else { errors.append(String(line)); continue }
            rows.append(Course(name: parsed.name, weekday: day+1, start: parsed.start, end: parsed.end, place: fields.dropFirst(3).joined(separator: " ")))
        }
    }
    var body: some View {
        NavigationView {
            Form {
                Section("每周课程，每行一节") {
                    Button(recognizing ? "识别中…" : "上传课表照片并识别") { selectingImage = true }.disabled(recognizing)
                    Text("周一 08:00-09:40 高等数学 教学楼301").font(.caption)
                    TextEditor(text: $input).frame(minHeight: 100).onChange(of: input) { _ in rows = []; errors = [] }
                    Button("预览") { preview() }
                }
                if !errors.isEmpty { Section("请修正这些行") { Text(errors.joined(separator: "\n")) } }
                Section("点击课程可修正") {
                    ForEach(rows) { c in Button("\(c.name)  \(c.start)–\(c.end)") { editing = c } }
                }
                Button("确认导入") { store.importCourses(rows); dismiss() }.disabled(rows.isEmpty || !errors.isEmpty)
            }.navigationTitle("导入课表").toolbar { Button("关闭") { dismiss() } }
        }.navigationViewStyle(.stack).sheet(isPresented: $selectingImage) {
            PhotoInput { image in
                selectingImage = false
                guard let image else { return }
                recognizing = true
                Task {
                    defer { recognizing = false }
                    do {
                        guard let jpeg = image.jpegData(compressionQuality: 0.75), jpeg.count <= 8_000_000 else { throw CocoaError(.fileReadTooLarge) }
                        rows = try await session.parseSchedulePhoto(jpeg)
                        errors = rows.isEmpty ? ["未识别到课程，请检查照片或输入课程文字。"] : []
                    } catch {
                        let reason = error.localizedDescription
                        if let text = try? await ScheduleOCR.recognize(image), !text.isEmpty { input = text }
                        errors = ["课表识别失败：" + reason + "。可编辑文字后重新预览。"]
                    }
                }
            }
        }.sheet(item: $editing) { c in CourseForm(course: c, store: store) { updated in
            if let i = rows.firstIndex(where: { $0.id == updated.id }) { rows[i] = updated }
        } }
    }
}

struct MemoriesNativeView: View {
    @EnvironmentObject var store: StudentStore
    @State private var files = false
    @State private var editing: MemoryItem?
    var body: some View {
        List {
            Picker("记忆视图", selection: $files) { Text("记忆").tag(false); Text("文件").tag(true) }.pickerStyle(.segmented)
            if files { MemoryDocuments(); HealthSummary() }
            else {
                Button("新增记忆") { editing = MemoryItem(text: "") }
                ForEach(["normal","emotion","habit"], id: \.self) { kind in
                    let entries = store.memories.filter { $0.kind == kind }
                    if !entries.isEmpty {
                        Section(["normal":"事实与目标","emotion":"情绪","habit":"习惯"][kind] ?? kind) {
                            ForEach(entries) { m in Button(m.text) { editing = m } }
                        }
                    }
                }
            }
        }.sheet(item: $editing) { m in MemoryForm(memory: m, store: store) }
    }
}

struct MemoryForm: View {
    @State var memory: MemoryItem
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationView {
            Form {
                TextEditor(text: $memory.text).frame(minHeight: 130)
                if store.memories.contains(where: { $0.id == memory.id }) {
                    Button("删除记忆", role: .destructive) { store.deleteMemory(id: memory.id); dismiss() }
                }
            }.navigationTitle("记忆").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") {
                    if store.memories.contains(where: { $0.id == memory.id }) { store.updateMemory(memory) } else { store.addMemory(memory) }
                    dismiss()
                }.disabled(memory.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }.navigationViewStyle(.stack)
    }
}









