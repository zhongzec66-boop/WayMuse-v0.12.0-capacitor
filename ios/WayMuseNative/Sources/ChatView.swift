import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatView: View {
    let duoInset: CGFloat
    @EnvironmentObject private var store: StudentStore
    @EnvironmentObject private var session: ChatSession
    @State private var attaching = false
    @State private var pickingPhoto = false
    @State private var pickedDoc: DocAttachment?
    @State private var pickedImage: UIImage?
    @State private var search = false
    @State private var login = false
    @State private var calling = false
    @State private var draft = ""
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
                    let text = try StudyFile.read(url)
                    pickedDoc = DocAttachment(name: url.lastPathComponent, text: text)
                } catch { session.errorMessage = error.localizedDescription }
            }
            // 通话页用全屏覆盖，避免 sheet 顶部露出灰色底。
            .sheet(isPresented: $pickingPhoto) {
                PhotoInput { image in
                    pickingPhoto = false
                    if let image { pickedImage = image }
                }
            }
            .sheet(isPresented: $login) {
                NavigationStack { Form { AccountLogin(expanded: true) }.navigationTitle("重新登录").toolbar { Button("完成") { login = false } } }
            }
            .fullScreenCover(isPresented: $calling) {
                VoiceCall()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(paper.ignoresSafeArea())
            }
    }

    private var header: some View {
        VStack(spacing: -6) {
            CompanionAvatar(size: 36).zIndex(1)
            Text("WayMuse")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .modifier(ComposerGlass())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
    }

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if session.messages.isEmpty && !composerFocused { Text("今天想聊些什么？").frame(maxWidth: .infinity).padding(.top, 40) }
                    ForEach(session.messages) { message in
                        if !message.text.isEmpty || message.source != nil {
                            VStack(alignment: .leading, spacing: 8) {
                                if message.role == .assistant, let hits = message.references {
                                    Label(hits.isEmpty ? "没有找到相关资料" : "已搜索到 \(hits.count) 条相关资料", systemImage: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if message.role == .user, let doc = message.doc {
                                    HStack {
                                        Spacer(minLength: 48)
                                        docCard(doc)
                                    }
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
                                    } else {
                                        Text(message.text)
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
                                if message.role == .assistant, let count = message.kbCount, count > 0 {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Label("参考了 \(count) 条学长经验", systemImage: "person.2.wave.2")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(brand)
                                        if let tags = message.kbTags, !tags.isEmpty {
                                            Text(tags.prefix(5).joined(separator: " · "))
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(brand.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                    if session.isSending {
                        ProgressView(session.isSearching ? "正在搜索资料" : "正在回复")
                            .font(.footnote)
                            .id("progress")
                    }
                }
                .padding(.bottom, 10)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .padding(.trailing, duoInset)
            }
            .modifier(SoftScrollEdges())
            .background(paper)
            .onChange(of: session.messages.last?.text) { _ in
                if let last = session.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private func docCard(_ doc: DocAttachment) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 18))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.name)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.white)
                Text(doc.segments > 1 ? "\(doc.charCount) 字 · \(doc.segmentLabel)" : "\(doc.charCount) 字")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 260)
        .background(brand.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

            if pickedImage != nil || pickedDoc != nil {
                HStack(spacing: 8) {
                    if let image = pickedImage {
                        Image(uiImage: image)
                            .resizable().scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if let doc = pickedDoc {
                        Label(doc.name, systemImage: "doc.text").font(.caption).lineLimit(1)
                    }
                    Spacer()
                    Button("移除") { pickedImage = nil; pickedDoc = nil }.font(.caption)
                }
                .padding(.horizontal)
            }
            HStack(alignment: .center, spacing: 10) {
                Menu {
                    Toggle("本轮查询维基百科", isOn: $search)
                    Button { pickingPhoto = true } label: { Label("发图片", systemImage: "photo") }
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
                TextField("点击输入", text: $draft)
                    .padding(.vertical, 10)
                    .focused($composerFocused)
                Button {
                    let query = search && !draft.isEmpty ? draft : nil
                    search = false
                    let outgoing = draft
                    guard outgoing.utf16.count <= 40_000 else {
                        session.errorMessage = "消息太长，请删减后再发送。"
                        return
                    }
                    let imageData = pickedImage.flatMap { ImagePress.jpeg($0) }
                    let doc = pickedDoc
                    pickedImage = nil
                    pickedDoc = nil
                    draft = ""
                    Task { await session.send(outgoing, context: store.context, searchQuery: query, image: imageData, doc: doc) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                }
                .disabled((draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pickedImage == nil && pickedDoc == nil) || session.isSending)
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
