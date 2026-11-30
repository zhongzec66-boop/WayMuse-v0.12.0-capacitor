import SwiftUI
import WayMuseContracts

let wayPaper = Color(red: 1, green: 0.995, blue: 0.98)
let wayGreen = Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255)

struct ReplyActions: View {
    let source: String
    let messageID: UUID
    let receivedAt: Date?
    @State private var taskToConfirm: TaskItem?
    @State private var courseToConfirm: Course?
    @ObservedObject var store: StudentStore
    var showChoices: Bool = true
    let choose: (String) -> Void

    var body: some View {
        let reply = ReplyParser.parse(source, today: receivedAt.map { TodayLogic.todayKey($0) } ?? TodayLogic.todayKey())
        VStack(alignment: .leading, spacing: 10) {
            if let plot = LearningPlot.extract(source) { LearningPlotView(plot: plot) }
            ForEach(Array(reply.plans.enumerated()), id: \.offset) { index, plan in
                let id = "\(messageID)-plan-\(index)"
                let saved = store.tasks.contains { $0.id == id }
                Button {
                    var task = TaskItem(id: id, text: plan.title, deadline: plan.deadline,
                                        detail: ([plan.summary] + plan.steps).joined(separator: "\n"),
                                        time: plan.time)
                    if let seconds = plan.remindIn, let receivedAt {
                        let due = receivedAt.addingTimeInterval(Double(seconds))
                        task.deadline = TodayLogic.todayKey(due)
                        task.time = StudentReminder.clock(due)
                    }
                    task.reminderEnabled = task.deadline != nil && task.time != nil
                    taskToConfirm = task
                } label: {
                    Label(saved ? "已加入 · " + plan.title : "检查计划 · " + plan.title,
                          systemImage: saved ? "checkmark.circle" : "checklist")
                }.disabled(saved)
            }
            ForEach(Array(reply.deadlines.enumerated()), id: \.offset) { index, item in
                let id = "\(messageID)-deadline-\(index)"
                let saved = store.tasks.contains { $0.id == id }
                Button(saved ? "已记录 · " + item.title : "检查截止日期 · " + item.title) {
                    taskToConfirm = TaskItem(id: id, text: item.title, deadline: item.date, category: item.kind.rawValue,
                                             detail: item.scope, time: item.time, courseName: item.course, weight: item.weight)
                }.disabled(saved)
            }
            ForEach(Array(reply.memories.enumerated()), id: \.offset) { index, entry in
                let id = "\(messageID)-memory-\(index)"
                Button("记住 · " + entry.text) {
                    store.addMemory(MemoryItem(id: id, text: entry.text, kind: entry.kind?.rawValue ?? "normal"))
                }.disabled(store.memories.contains { $0.id == id })
            }
            ForEach(Array(reply.courses.enumerated()), id: \.offset) { _, parsed in
                let course = Course(name: parsed.name, weekday: parsed.weekday == 0 ? 7 : parsed.weekday, start: parsed.start, end: parsed.end, place: parsed.place, weeks: parsed.weeks ?? [])
                Button("检查课程 · \(course.name) \(course.start)–\(course.end)") { courseToConfirm = course }
                    .disabled(store.contains(course))
            }
            if showChoices && !reply.choices.isEmpty {
                ChoiceChips(choices: reply.choices, onPick: choose)
            }
        }
        .sheet(item: $taskToConfirm) { TaskForm(item: $0, store: store) }
        .sheet(item: $courseToConfirm) { CourseForm(course: $0, store: store) }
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
    private var week: [Date] { TodayLogic.weekDates(containing: Date()) }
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
                    Section("一周课表") { CompactWeek(store: store) { course = $0 } }
                } else {
                    DeadlineSection()
                    let dates = Set(week.map { TodayLogic.todayKey($0) })
                    let due = store.tasks.filter { dates.contains($0.deadline ?? "") }
                    Section("本周进度") {
                        HStack { Text("已完成"); Spacer(); Text("\(due.filter(\.done).count) / \(due.count)") }
                        ProgressView(value: Double(due.filter(\.done).count), total: Double(max(1,due.count)))
                        HStack { ForEach(week,id:\.self) { day in
                            VStack { Text(day, format: .dateTime.weekday(.narrow).locale(Locale(identifier: "zh_CN"))); Text(day,format:.dateTime.day()) }.font(.caption).frame(maxWidth:.infinity).foregroundStyle(Calendar.current.isDateInToday(day) ? wayGreen : .secondary)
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
                                    Button { task = item } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.text).foregroundStyle(.primary)
                                            if let date = item.deadline {
                                                Text(TodayLogic.relativeDeadline(date, today: today) + (item.time.map { " · " + $0 } ?? ""))
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                    }.buttonStyle(.plain)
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

private let palette = ["#036F3B", "#2865AC", "#AF6125", "#7252A3"]
func courseTint(_ code: String?) -> Color {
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
    @State var item: TaskItem
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var deleting = false
    @State private var problem = ""

    private var existing: Bool { store.tasks.contains { $0.id == item.id } }
    private var date: Binding<Date> {
        Binding(
            get: { StudentReminder.date(day: item.deadline, time: item.time ?? "18:00") ?? Date() },
            set: { date in
                item.deadline = TodayLogic.todayKey(date)
                if item.time != nil { item.time = StudentReminder.clock(date) }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称", text: $item.text)
                    TextField("备注", text: Binding(get: { item.detail ?? "" }, set: { item.detail = $0 }), axis: .vertical)
                    if item.category == "assignment" || item.category == "exam" {
                        TextField("课程", text: Binding(get: { item.courseName ?? "" }, set: { item.courseName = $0 }))
                    }
                }
                Section("时间") {
                    Toggle("设截止日期", isOn: Binding(get: { item.deadline != nil }, set: { enabled in
                        item.deadline = enabled ? TodayLogic.todayKey() : nil
                        if !enabled { item.time = nil; item.reminderEnabled = false }
                    }))
                    if item.deadline != nil {
                        DatePicker("截止日期", selection: date, displayedComponents: .date)
                        Toggle("设具体时间", isOn: Binding(get: { item.time != nil }, set: { enabled in
                            item.time = enabled ? "18:00" : nil
                            if !enabled { item.reminderEnabled = false }
                        }))
                    }
                    if item.deadline != nil && item.time != nil {
                        DatePicker("时间", selection: date, displayedComponents: .hourAndMinute)
                        Toggle("到时提醒", isOn: Binding(get: { item.reminderEnabled == true }, set: { item.reminderEnabled = $0 }))
                            .disabled(item.done)
                    }
                }
                if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
                if existing { Button("删除事项", role: .destructive) { deleting = true } }
            }
            .disabled(saving)
            .navigationTitle(existing ? "编辑事项" : "确认事项")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(saving || item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("删除这个事项？", isPresented: $deleting) {
                Button("删除事项", role: .destructive) {
                    store.deleteTask(id: item.id)
                    if store.error == nil { dismiss() }
                }
            }
        }.interactiveDismissDisabled(saving)
    }

    private func save() async {
        saving = true
        defer { saving = false }
        problem = ""
        do {
            try await StudentReminder.save(item, in: store)
            dismiss()
        } catch { problem = error.localizedDescription }
    }
}

struct CourseForm: View {
    @State var course: Course
    @ObservedObject var store: StudentStore
    var onSave: ((Course) -> Void)? = nil
    @State private var deleting = false

    private var existing: Bool { store.courses.contains { $0.id == course.id } }

    private func clock(_ value: Binding<String>) -> Binding<Date> {
        Binding(get: { StudentReminder.date(day: TodayLogic.todayKey(), time: value.wrappedValue) ?? Date() },
                set: { value.wrappedValue = StudentReminder.clock($0) })
    }
    @Environment(\.dismiss) var dismiss
    private var valid: Bool {
        let pattern = #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#
        return !course.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && course.start.range(of: pattern, options: .regularExpression) != nil && course.end.range(of: pattern, options: .regularExpression) != nil && course.end > course.start
    }
    var body: some View {
        NavigationView {
            Form {
                TextField("课程", text: $course.name)
                Picker("星期", selection: $course.weekday) {
                    ForEach(Array(["一","二","三","四","五","六","日"].enumerated()), id: \.offset) { index, day in
                        Text("周" + day).tag(index + 1)
                    }
                }
                DatePicker("开始", selection: clock($course.start), displayedComponents: .hourAndMinute)
                DatePicker("结束", selection: clock($course.end), displayedComponents: .hourAndMinute)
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
                if onSave == nil && existing { Button("删除课程", role: .destructive) { deleting = true } }
            }.confirmationDialog("删除这节课？", isPresented: $deleting) {
                Button("删除课程", role: .destructive) {
                    store.deleteCourse(id: course.id)
                    if store.error == nil { dismiss() }
                }
            }.navigationTitle("课程详情").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") {
                    if let onSave { onSave(course) }
                    else if existing { store.updateCourse(course) }
                    else { store.importCourses([course]) }
                    if onSave != nil || store.error == nil { dismiss() }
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
                if !errors.isEmpty { Section("未能识别") { Text(errors.joined(separator: "\n")) } }
                Section("点击课程可修正") {
                    ForEach(rows) { c in Button("\(c.name)  \(c.start)–\(c.end)") { editing = c } }
                }
                Button(errors.isEmpty ? "确认导入 \(rows.count) 节" : "仅导入已识别的 \(rows.count) 节") {
                    store.importCourses(rows)
                    if store.error == nil { dismiss() }
                }.disabled(rows.isEmpty || recognizing)
            }.navigationTitle("导入课表").toolbar { Button("关闭") { dismiss() } }
        }.navigationViewStyle(.stack).sheet(isPresented: $selectingImage) {
            PhotoInput { image in
                selectingImage = false
                guard let image else { return }
                recognizing = true
                rows = []
                errors = []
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
    let files: Bool
    @State private var editing: MemoryItem?
    var body: some View {
        List {
            if files { MemoryDocuments() }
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
        }.scrollContentBackground(.hidden).background(wayPaper).sheet(item: $editing) { m in MemoryForm(memory: m, store: store) }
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
                    Button("删除记忆", role: .destructive) { store.deleteMemory(id: memory.id); if store.error == nil { dismiss() } }
                }
            }.navigationTitle("记忆").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") {
                    if store.memories.contains(where: { $0.id == memory.id }) { store.updateMemory(memory) } else { store.addMemory(memory) }
                    if store.error == nil { dismiss() }
                }.disabled(memory.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }.navigationViewStyle(.stack)
    }
}









