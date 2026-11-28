import SwiftUI
import UIKit

struct ChatView: View {
    let duoInset: CGFloat
    @EnvironmentObject private var store: StudentStore
    @EnvironmentObject private var session: ChatSession
    @State private var calling = false
    @State private var draft = ""
    @FocusState private var composerFocused: Bool
    private let brand = Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255)
    private let paper = wayPaper

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: -6) {
                wayFace(size: 36).zIndex(1)
                Text("WayMuse")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .modifier(ComposerGlass())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if session.messages.isEmpty && !composerFocused { Text("今天想聊些什么？").frame(maxWidth: .infinity).padding(.top, 40) }
                        ForEach(session.messages) { message in
                            if !message.text.isEmpty || message.source != nil {
                                VStack(alignment: .leading, spacing: 8) {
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
                                        Label(session.speakingID == message.id ? "停止播放" : "听语音", systemImage: session.speakingID == message.id ? "stop.fill" : "waveform")
                                    }.font(.caption).buttonStyle(.bordered)
                                }
                                if let source = message.source { ReplyActions(source: source, messageID: message.id, store: store) { choice in Task { await session.send(choice, context: store.context) } } }
                                }
                                .id(message.id)
                            }
                        }
                        if session.isSending {
                            ProgressView("正在回复")
                                .font(.footnote)
                                .id("progress")
                        }
                    }
                    .padding(.bottom, 10)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .padding(.trailing, duoInset)
                }
                .background(paper)
                .onChange(of: session.messages.last?.text) { _ in
                    if let last = session.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }

            if let error = session.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            HStack(alignment: .center, spacing: 10) {
                Menu {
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
                    let outgoing = draft
                    draft = ""
                    Task { await session.send(outgoing, context: store.context) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || session.isSending)
                .accessibilityLabel("发送")
            }
            .foregroundStyle(brand)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .modifier(ComposerGlass())
            .padding(.horizontal, 12)
            .padding(.trailing, duoInset)
            .padding(.vertical, 8)
            .background {
                Rectangle().fill(.ultraThinMaterial)
                    .mask(LinearGradient(colors: [.clear, .white.opacity(0.5)], startPoint: .top, endPoint: .bottom))
            }
        }
        .background(paper)
        .sheet(isPresented: $calling) { VoiceCall() }
    }

    private func wayFace(size: CGFloat) -> some View {
        Text("●  ●")
            .font(.system(size: size * 0.34, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(brand, in: Circle())
            .accessibilityLabel("WayMuse 头像")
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


