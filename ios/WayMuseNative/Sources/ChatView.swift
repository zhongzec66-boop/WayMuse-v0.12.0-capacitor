import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatView: View {
    let duoInset: CGFloat
    @EnvironmentObject private var store: StudentStore
    @EnvironmentObject private var session: ChatSession
    @State private var attaching = false
    @State private var attachment: String?
    @State private var attachmentName = ""
    @State private var search = false
    @State private var login = false
    @State private var calling = false
    @State private var draft = ""
    /// 用户是否停在底部：向上翻阅后停止自动滚动，回到底部再恢复。
    @State private var isAtBottom = true
    /// 内容高度与可视区高度：内容不超一屏时不滚动，保持顶部排布。
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    /// 滚动限频：多次状态变化合并成一次。
    @State private var lastScrollAt = Date.distantPast

    private var contentOverflows: Bool { contentHeight > viewportHeight + 1 }

    /// 合并并限频的滚动请求：仅在「贴底 + 内容确实超出一屏」时执行。
    private func requestScrollToBottom(_ proxy: ScrollViewProxy, force: Bool = false) {
        guard isAtBottom, contentOverflows else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastScrollAt) > 0.1 else { return }
        lastScrollAt = now
        proxy.scrollTo("bottom", anchor: .bottom)
    }
    @FocusState private var composerFocused: Bool
    private let brand = Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255)
    private let paper = wayPaper

    var body: some View {
        // 消息列表铺满整个区域，顶栏和输入框作为“叠在上面”的浮层（safeAreaInset），
        // 这样内容会滚到玻璃下面，玻璃才有东西可以透出来。
        messagesArea
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .safeAreaInset(edge: .bottom, spacing: 0) { composerArea }
            .background(paper)
            .fileImporter(isPresented: $attaching, allowedContentTypes: [.plainText,.pdf,UTType(filenameExtension: "md") ?? .plainText]) { result in
                do {
                    let url = try result.get()
                    attachment = try StudyFile.read(url)
                    attachmentName = url.lastPathComponent
                } catch { session.errorMessage = error.localizedDescription }
            }
            // 通话页用全屏覆盖，避免 sheet 顶部露出灰色底。
            .sheet(isPresented: $login) {
                NavigationStack { Form { AccountLogin(expanded: true) }.navigationTitle("重新登录").toolbar { Button("完成") { login = false } } }
            }
            .fullScreenCover(isPresented: $calling) {
                VoiceCall()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(paper.ignoresSafeArea())
            }
            // 离开页面：把当前这条一次性显示完，避免后台任务把文字串到别的会话。
            .onDisappear { session.finishRevealImmediately() }
    }

    private var header: some View {
        // Denise 的口径（seq 194）：头像 56pt 压入胶囊顶部 12pt；胶囊两行 =
        // 名字 15pt semibold + 状态行 12pt；左右内边距 16pt；原生玻璃。
        // 状态行随会话变化；chez 已撤掉头像动效，所以这里只换文字与状态点，不做动画。
        VStack(spacing: -12) {
            CompanionAvatar(size: 56).zIndex(1)
            VStack(spacing: 1) {
                Text("WayMuse")
                    .font(.system(size: 15, weight: .semibold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusTint)
                        .frame(width: 6, height: 6)
                    Text(statusLine)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .modifier(ComposerGlass())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    /// 胶囊状态行：空闲 / 输入中 / 梳理中 / 上次未收完整。
    private var statusLine: String {
        if session.isSending { return session.isSearching ? "正在搜索资料…" : "梳理中…" }
        if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "输入中…" }
        if let message = session.errorMessage, !message.isEmpty { return "上次没收完整，可以重发" }
        return "随时陪你聊聊"
    }

    /// 状态点颜色：只做轻微区分，不抢正文注意力。
    private var statusTint: Color {
        if session.isSending { return brand }
        if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return brand.opacity(0.55) }
        if let message = session.errorMessage, !message.isEmpty { return Color.orange }
        return Color.secondary.opacity(0.45)
    }

    /// 逐字显示：流式中只渲染已显示的前缀；其余情况渲染完整正文。
    /// 完整正文始终在 session.messages 里，解析与保存都以它为准。
    private func shownText(_ message: ChatMessage) -> String {
        guard session.streamingMessageID == message.id,
              session.phase != .done,
              session.phase != .failed else { return message.text }
        let limit = max(0, min(session.revealedCount, message.text.count))
        return String(message.text.prefix(limit))
    }

    /// 顶部/底部的轻磨砂过渡：让滚到边界下的文字保持可读。
    private func frictionFade(_ edge: Edge) -> some View {
        LinearGradient(
            colors: [paper, paper.opacity(0)],
            startPoint: edge == .top ? .top : .bottom,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: 16)
        .allowsHitTesting(false)
    }

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if session.messages.isEmpty && !composerFocused { Text("今天想聊些什么？").frame(maxWidth: .infinity).padding(.top, 40) }
                    ForEach(session.messages) { message in
                        if !message.text.isEmpty || message.source != nil
                            || (message.role == .assistant && session.streamingMessageID == message.id) {
                            VStack(alignment: .leading, spacing: 8) {
                                if message.role == .assistant, let hits = message.references {
                                    Label(hits.isEmpty ? "没有找到相关资料" : "已搜索到 \(hits.count) 条相关资料", systemImage: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Group {
                                    if message.role == .user {
                                        HStack {
                                            Spacer(minLength: 48)
                                            Text(message.text)
                                                .font(.system(size: 15.5))
                                                .lineSpacing(3)
                                                .textSelection(.enabled)
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 9)
                                                .background(brand, in: RoundedRectangle(cornerRadius: 18))
                                        }
                                    } else if session.phase == .waiting && session.streamingMessageID == message.id {
                                        // 与正文同一条消息、同一个 id：只换内部内容，不删了重插
                                        WaitingBubble(text: session.isSearching ? "正在查找资料…" : "正在思考…")
                                            .padding(.vertical, 2)
                                    } else {
                                        Text(shownText(message))
                                            .contextMenu {
                                                Button("保存为记忆") { store.addMemory(MemoryItem(text: message.text)) }
                                                Button("复制") { UIPasteboard.general.string = message.text }
                                            }
                                            .font(.system(size: 16.5))
                                            .lineSpacing(4)
                                            .textSelection(.enabled)
                                            .foregroundStyle(.primary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.vertical, 4)
                                    }
                                }
                                if message.role == .assistant && !message.text.isEmpty && (!session.isSending || session.messages.last?.id != message.id) {
                                    Button { session.speak(message) } label: {
                                        Label(session.speakingID == message.id ? "停止播放" : (message.voiceReply == true ? "播放语音消息" : "听语音"), systemImage: session.speakingID == message.id ? "stop.fill" : "waveform")
                                    }.font(.caption).buttonStyle(.bordered)
                                }
                                if let hits = message.references {
                                    ForEach(hits) { hit in Link(hit.title, destination: hit.url).font(.caption) }
                                }
                                if let source = message.source {
                                    ReplyActions(
                                        source: source,
                                        messageID: message.id,
                                        receivedAt: message.createdAt,
                                        store: store,
                                        showChoices: message.id == session.messages.last?.id && !session.isSending
                                    ) { choice in Task { await session.send(choice, context: store.context) } }
                                }
                            }
                            .id(message.id)
                        }
                    }
                    // 底部哨兵：贴在底部时 onAppear，向上翻阅后 onDisappear。
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                        .onAppear { isAtBottom = true }
                        .onDisappear { isAtBottom = false }
                }
                .background(GeometryReader { geo in
                    Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
                })
                // 逐字显示只更新正文：不给整个列表挂隐式位置动画
                .transaction { transaction in transaction.animation = nil }
                .padding(.bottom, 10)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .padding(.trailing, duoInset)
            }
            .background(GeometryReader { geo in
                Color.clear.preference(key: ViewportHeightKey.self, value: geo.size.height)
            })
            .modifier(SoftScrollEdges())
            .scrollDismissesKeyboard(.interactively)
            .background(paper)
            .simultaneousGesture(
                TapGesture().onEnded {
                    // 点空白收键盘：用 simultaneous，不抢文字选择与按钮的点击
                    if composerFocused { composerFocused = false }
                }
            )
            .overlay(alignment: .top) { frictionFade(.top) }
            .overlay(alignment: .bottom) { frictionFade(.bottom) }
            .overlay(alignment: .bottomTrailing) {
                if session.canJumpToFullText {
                    Button {
                        session.revealAllNow()
                        proxy.scrollTo("bottom", anchor: .bottom)
                    } label: {
                        Text("立即显示全部")
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 10)
                }
            }
            // 逐字显示只更新正文；滚动请求合并限频，且只在贴底 + 内容超一屏时执行。
            .onChange(of: session.revealedCount) { _ in
                requestScrollToBottom(proxy)
            }
            .onChange(of: session.phase) { newPhase in
                if newPhase == .waiting { isAtBottom = true }
                // 回复结束（语音按钮出现、占位切换）时只补一次，避免多处同时滚
                if newPhase == .done { requestScrollToBottom(proxy, force: true) }
            }
            .onChange(of: composerFocused) { focused in
                guard focused else { return }
                // 等键盘高度动画落定再决定是否贴底，避免和键盘变化互相拉扯
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    requestScrollToBottom(proxy, force: true)
                }
            }
            .onChange(of: viewportHeight) { _ in
                // 键盘/安全区变化后，只在原本贴底时校正一次
                requestScrollToBottom(proxy, force: true)
            }
            .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }
            .onPreferenceChange(ViewportHeightKey.self) { viewportHeight = $0 }
        }
    }

    private var composerArea: some View {
        VStack(spacing: 0) {
            if let error = session.errorMessage {
                if session.needsEmailLogin { Button("重新登录邮箱账号") { login = true } }
                else if session.canRetryReply { Button("重新发送这条消息") { Task { await session.retryReply(context: store.context) } } }
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            if attachment != nil {
                HStack { Label(attachmentName, systemImage: "doc.text"); Spacer(); Button("移除") { attachment = nil } }.font(.caption).padding(.horizontal)
            }
            HStack(alignment: .center, spacing: 10) {
                Menu {
                    Toggle("本轮查询维基百科", isOn: $search)
                    Button { attaching = true } label: { Label("添加学习文档", systemImage: "doc") }
                    Button { calling = true } label: { Label("语音通话", systemImage: "phone") }
                    Button {
                        session.startNewConversation()
                    } label: {
                        Label("新对话", systemImage: "square.and.pencil")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .light))
                        .frame(width: 30, height: 34)
                }
                .accessibilityLabel("更多操作")
                TextField("点击输入", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .padding(.vertical, 10)
                    .focused($composerFocused)
                    .submitLabel(.return)
                if composerFocused {
                    Button { composerFocused = false } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 22))
                    }
                    .accessibilityLabel("收起键盘")
                }
                Button {
                    let query = search && !draft.isEmpty ? draft : nil
                    search = false
                    let outgoing = draft + (attachment.map { "\n【附件：" + attachmentName + "】\n" + $0 } ?? "")
                    guard outgoing.utf16.count <= 40_000 else {
                        session.errorMessage = "消息太长，请删减后再发送。"
                        return
                    }
                    attachment = nil
                    draft = ""
                    composerFocused = false
                    Task { await session.send(outgoing, context: store.context, searchQuery: query) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                }
                .disabled((draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachment == nil) || session.isSending)
                .accessibilityLabel("发送")
            }
            .foregroundStyle(brand)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .modifier(ComposerGlass())
            .padding(.horizontal, 12)
            .padding(.trailing, duoInset)
            .padding(.vertical, 8)
        }
    }
}

private struct ComposerGlass: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}

/// iOS 26：内容滚到顶栏/输入框下面时用系统的柔和渐隐，而不是一刀切。
private struct SoftScrollEdges: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            content
        }
    }
}

// MARK: - 高度测量（内容高度 / 可视区高度）

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct ViewportHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
