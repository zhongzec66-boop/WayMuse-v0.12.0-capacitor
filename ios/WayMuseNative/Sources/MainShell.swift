import SwiftUI

import UIKit

enum WayPage: String, CaseIterable, Identifiable {
    case chat = "聊天"
    case today = "Today"
    case courses = "计划"
    case memories = "记忆"
    case settings = "助理"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .chat: return "bubble.left.and.bubble.right"
        case .today: return "calendar"
        case .courses: return "checklist"
        case .memories: return "sparkles"
        case .settings: return "person.crop.circle"
        }
    }
}

struct MainShell: View {
    private var duoStatusClearance: CGFloat {
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let statusBottom = activeScene?.statusBarManager?.statusBarFrame.maxY ?? 0
        return max(128, statusBottom + 16)
    }
    @State private var page: WayPage = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--preview-page"), args.indices.contains(i + 1) { return WayPage.allCases.first { String(describing: $0) == args[i + 1] } ?? .chat }
        return .chat
    }()
    @State private var historyQuery = ""
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var showingSettings = false
    @State private var isKeyboardVisible = false
    /// 长按 Tab 拖动时高亮的页签下标；nil 表示没有在拖动。
    @State private var tabDragIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 首次进入的引导：只出现一次，完成后写 onboardingDone。
    /// CI 用 `--preview-page` 截图时跳过，否则引导页会盖住所有页面。
    @AppStorage("onboardingDone") private var onboardingDone = false
    private var isPreviewRun: Bool {
        ProcessInfo.processInfo.arguments.contains("--preview-page")
    }
    @EnvironmentObject private var store: StudentStore
    @EnvironmentObject private var session: ChatSession

    var body: some View {
        GeometryReader { geometry in
            let fullWidth = geometry.size.width
                + geometry.safeAreaInsets.leading
                + geometry.safeAreaInsets.trailing
            let expanded = fullWidth >= 900
            Group {
                if expanded {
                    HStack(spacing: 0) {
                        expandedSidebar
                            .frame(width: min(330, fullWidth * 0.32))
                        content(for: page, duoInset: 84)
                            .overlay(alignment: .topLeading) {
                                Button { showingSettings = true } label: {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 20))
                                        .frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("设置")
                                .padding(16)
                            }
                            .overlay(alignment: .trailing) { duoRail }
                    }
                } else {
                    content
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if !isKeyboardVisible { bottomTabs }
                        }
                }
            }
            .ignoresSafeArea(.container, edges: .horizontal)
            .background(wayPaper.ignoresSafeArea())
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .alert("保存提示", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("知道了") { store.error = nil } } message: { Text(store.error ?? "") }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(session)
        }
        .fullScreenCover(isPresented: Binding(get: { !onboardingDone && !isPreviewRun }, set: { onboardingDone = !$0 })) {
            OnboardingView()
                .environmentObject(session)
        }
    }

    private var content: some View {
        content(for: page)
    }

    private func content(for selectedPage: WayPage, duoInset: CGFloat = 0) -> some View {
        VStack(spacing: 0) {
            if selectedPage != .chat && selectedPage != .memories && selectedPage != .today {
              HStack {
                Text(selectedPage.rawValue)
                    .font(.title2.weight(.semibold))
                Spacer()
              }
              .padding(.horizontal, 18)
              .frame(height: 52)
            }

            Group {
                switch selectedPage {
                case .chat: ChatView(duoInset: duoInset)
                case .today: TodayView(store: store, duoInset: duoInset) { page = .courses }
                case .courses: PlansNativeView()
                case .memories: JournalPage()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(wayPaper)
    }

    private var bottomTabs: some View {
        // 自定义按钮（不是系统 TabView）：轻点立即切换，长按进入拖动选择。
        // 只在这里放一个容器玻璃；选中态用内置胶囊，不再给每个按钮各套一层玻璃。
        GeometryReader { geo in
            let pages = WayPage.allCases
            let itemWidth = geo.size.width / CGFloat(max(1, pages.count))
            ZStack(alignment: .leading) {
                if let index = tabDragIndex {
                    // 长按拖动时的「浮起」玻璃层：与外层胶囊同心，四周留 8pt
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().strokeBorder(wayGreen.opacity(0.28), lineWidth: 1))
                        .frame(width: max(40, itemWidth - 16), height: 44)
                        .offset(x: CGFloat(index) * itemWidth + 8)
                        .scaleEffect(reduceMotion ? 1 : 1.05)
                        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                        .allowsHitTesting(false)
                }
                HStack(spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.element) { index, item in
                        Button {
                            // 拖动中不响应轻点，避免与长按冲突
                            guard tabDragIndex == nil else { return }
                            page = item
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Image(systemName: item.symbol)
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(page == item ? wayGreen : Color.secondary)
                                // 图标铺满整格并居中；点击区域 = 整格（比可见背景大）
                                .frame(width: itemWidth)
                                .frame(maxHeight: .infinity)
                                .background {
                                    if page == item && tabDragIndex == nil {
                                        // 可见选中块：四周内缩，与外层胶囊和图标同心
                                        Capsule()
                                            .fill(wayGreen.opacity(0.13))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 6)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.rawValue)
                        .accessibilityAddTraits(page == item ? .isSelected : [])
                        .accessibilityValue(tabDragIndex == index ? "拖动中" : "")
                    }
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.22)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { value in
                        switch value {
                        case .first(true):
                            if tabDragIndex == nil {
                                tabDragIndex = pages.firstIndex(of: page) ?? 0
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                        case .second(true, let drag):
                            guard let drag else { return }
                            let index = min(pages.count - 1, max(0, Int(drag.location.x / itemWidth)))
                            if tabDragIndex != index {
                                tabDragIndex = index
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        default:
                            break
                        }
                    }
                    .onEnded { value in
                        let start = tabDragIndex
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                            tabDragIndex = nil
                        }
                        guard let start else { return }
                        guard case .second(true, let drag?) = value else {
                            page = pages[min(pages.count - 1, max(0, start))]
                            return
                        }
                        // 拖出栏外视为取消，自然复原
                        if drag.location.y < -40 || drag.location.y > 96 { return }
                        let target = min(pages.count - 1, max(0, Int(drag.location.x / itemWidth)))
                        page = pages[target]
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
            )
        }
        .frame(height: 56)
        .modifier(TabGlass())
        .padding(.horizontal, 12)
        // 底部留白放在胶囊外：安全区由系统补，不把胶囊撑高
        .padding(.bottom, 8)
    }

    private var expandedSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    if editingName {
                        TextField("你的称呼", text: $nameDraft)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { saveDisplayName() }
                    } else {
                        Text(session.displayName).font(.headline)
                    }
                    Text(session.quotaSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Button {
                    if editingName { saveDisplayName() }
                    else {
                        nameDraft = session.displayName == "访客" ? "" : session.displayName
                        editingName = true
                    }
                } label: {
                    Image(systemName: editingName ? "checkmark" : "pencil")
                }
                .accessibilityLabel(editingName ? "保存称呼" : "修改称呼")
            }
            .padding(16)

            Divider()

            Button { page = .courses } label: {
                HStack {
                    Label("计划", systemImage: "checklist").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }
                .padding(16)
            }
            .buttonStyle(.plain)
            Text(store.todayTasks().prefix(3).map(\.text).joined(separator: " · ").isEmpty ? "今天暂无待办，点计划添加" : store.todayTasks().prefix(3).map(\.text).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)

            Divider()

            HStack {
                Text("聊天记录").font(.headline)
                Spacer()
                Button {
                    session.startNewConversation()
                    page = .chat
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("新对话")
            }
            .padding(16)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(filteredThreads) { thread in
                        Button {
                            session.selectConversation(thread.id)
                            page = .chat
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "bubble.left")
                                Text(thread.title).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(session.selectedThreadID == thread.id ? wayGreen.opacity(0.12) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    if filteredThreads.isEmpty {
                        Text(historyQuery.isEmpty ? "还没有聊天记录" : "没有匹配的记录")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 22)
                    }
                }
                .padding(.horizontal, 10)
            }

            HStack {
                Image(systemName: "magnifyingglass")
                TextField("搜索聊天记录", text: $historyQuery)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(14)
        }
        .background(Color(.secondarySystemBackground).opacity(0.55))
        .overlay(alignment: .trailing) { Divider() }
    }

    private var filteredThreads: [ChatThread] {
        let query = historyQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return session.threads }
        return session.threads.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.messages.contains { $0.text.localizedCaseInsensitiveContains(query) }
        }
    }

    private func saveDisplayName() {
        let value = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        session.displayName = value.isEmpty ? "访客" : String(value.prefix(40))
        editingName = false
    }

    private var duoRail: some View {
        VStack(spacing: 0) {
            Button {
                session.startNewConversation()
                page = .chat
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 20))
                    .frame(width: 56, height: 48)
            }
            .accessibilityLabel("新对话")
            .modifier(RailGlass())
            .padding(.top, duoStatusClearance)

            Spacer(minLength: 16)

            VStack(spacing: 2) {
                ForEach(WayPage.allCases) { item in
                    tabButton(item, vertical: true)
                }
            }
            .padding(6)
            .modifier(RailGlass())
            .padding(.bottom, 16)
        }
        .frame(width: 84)
        .frame(maxHeight: .infinity)
    }

    private func tabButton(_ item: WayPage, vertical: Bool) -> some View {
        Button {
            page = item
        } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol)
                    .font(.system(size: vertical ? 19 : 22, weight: .medium))
            }
            .foregroundStyle(page == item ? wayGreen : Color.secondary)
            .frame(width: vertical ? 56 : nil, height: vertical ? 48 : 44)
            .frame(maxWidth: vertical ? nil : .infinity)
            .background(page == item ? wayGreen.opacity(0.13) : Color.clear)
            .clipShape(Capsule())
        }
        .buttonStyle(TabPressStyle())
        .accessibilityLabel(item.rawValue)
        .accessibilityAddTraits(page == item ? .isSelected : [])
    }
}

private struct TabGlass: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}

private struct RailGlass: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}

private struct PlaceholderPage: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}

private struct SettingsView: View {
    @State private var termStart = UserDefaults.standard.object(forKey: "termStart") as? Date ?? Date()
    @State private var choosingAvatar = false
    @State private var showingPrivacy = false
    @AppStorage("companionAvatar") private var avatar = Data()
    @AppStorage("studentMajor") private var major = ""
    @AppStorage("studentSchool") private var school = ""
    @AppStorage("studentYear") private var year = ""
    @AppStorage("agentVoiceReplies") private var agentVoiceReplies = false
    @AppStorage("allowStudentContext") private var allowContext = true
    @EnvironmentObject private var session: ChatSession

    var body: some View {
        Form {
            Section("助理头像") {
                HStack { CompanionAvatar(size: 54); Button("选择照片") { choosingAvatar = true } }
            }
            Section("学期") {
                DatePicker("第一周起始日", selection: $termStart, displayedComponents: .date)
                Button("设为本学期起始日") { UserDefaults.standard.set(termStart, forKey: "termStart") }
            }
            StudentBackupSettings()
            Section("学生资料（选填）") {
                TextField("学校", text: $school)
                TextField("专业", text: $major)
                TextField("年级", text: $year)
            }
            Section("聊天与记忆") {
                Toggle("接收助理语音条", isOn: $agentVoiceReplies)
                Toggle("允许聊天参考课表、待办和记忆", isOn: $allowContext) }
            Section("账户") {
                AccountLogin()
                TextField("称呼", text: $session.displayName)
                Text(session.quotaSummary)
                Button("刷新额度") { Task { await session.refreshQuota() } }
            }
            Section("关于") {
                Button("隐私与数据") { showingPrivacy = true }
                Text("版本 " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"))
                    .foregroundStyle(.secondary)
            }
        }.sheet(isPresented: $showingPrivacy) {
            PrivacyPage()
        }.sheet(isPresented: $choosingAvatar) {
            PhotoInput { image in
                choosingAvatar = false
                if let image, let result = CompanionAvatar.crop(image) { avatar = result }
            }
        }
    }
}
private struct TabPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.92 : 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.7), value: configuration.isPressed)
    }
}








