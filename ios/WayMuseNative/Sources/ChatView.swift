import SwiftUI
import UniformTypeIdentifiers

struct ChatView: View {
    let duoInset: CGFloat
    @EnvironmentObject private var session: ChatSession
    @State private var draft = ""
    @State private var pickingPhoto = false
    @State private var pickingDoc = false
    @State private var pickedImage: UIImage?
    @State private var pickedDoc: DocAttachment?
    @FocusState private var composerFocused: Bool
    private let brand = Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255)
    private let paper = Color(red: 248.0 / 255, green: 243.0 / 255, blue: 232.0 / 255)

    var body: some View {
        VStack(spacing: 0) {
            if !session.messages.isEmpty || composerFocused || session.isSending {
                VStack(spacing: 0) {
                    wayFace(size: 40)
                        .zIndex(1)
                    statusPill
                        .padding(.top, -8)
                }
                .frame(maxWidth: .infinity)
                .padding(.trailing, duoInset)
                .padding(.vertical, 8)
                .background { Rectangle().fill(.ultraThinMaterial).opacity(0.4) }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if session.messages.isEmpty && !composerFocused { welcome }
                        ForEach(session.messages) { message in
                            messageRow(message)
                                .id(message.id)
                        }
                        if session.isSending {
                            ProgressView("正在回复")
                                .font(.footnote)
                                .id("progress")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .padding(.trailing, duoInset)
                }
                .background(paper)
                .onChange(of: session.messages.count) { _ in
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

            composer
        }
        .background(paper)
        .sheet(isPresented: $pickingPhoto) {
            PhotoInput { image in
                pickingPhoto = false
                if let image { pickedImage = image }
            }
        }
        .fileImporter(isPresented: $pickingDoc, allowedContentTypes: [.plainText, .pdf, .text]) { result in
            if case let .success(url) = result {
                do {
                    pickedDoc = try StudyFile.read(url).first
                } catch {
                    session.errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - 气泡

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 40)
                VStack(alignment: .trailing, spacing: 6) {
                    if let doc = message.doc { docCard(doc) }
                    if !message.text.isEmpty {
                        Text(message.text)
                            .font(.system(size: 15.5))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(brand, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            }
        } else if !message.text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(message.text)
                    .font(.system(size: 16.5))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let count = message.kbCount, count > 0 {
                    kbChip(count: count, tags: message.kbTags ?? [])
                }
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

    private func kbChip(count: Int, tags: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("参考了 \(count) 条学长经验", systemImage: "person.2.wave.2")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(brand)
            if !tags.isEmpty {
                Text(tags.prefix(5).joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(brand.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 输入区

    private var composer: some View {
        VStack(spacing: 6) {
            if pickedImage != nil || pickedDoc != nil {
                HStack(spacing: 8) {
                    if let image = pickedImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if let doc = pickedDoc {
                        Label(doc.name, systemImage: "doc.text")
                            .font(.caption)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("移除") {
                        pickedImage = nil
                        pickedDoc = nil
                    }
                    .font(.caption)
                }
                .padding(.horizontal, 18)
            }
            HStack(alignment: .center, spacing: 10) {
                Menu {
                    Button {
                        session.startNewConversation()
                    } label: {
                        Label("新对话", systemImage: "square.and.pencil")
                    }
                    Button {
                        pickingPhoto = true
                    } label: {
                        Label("发图片", systemImage: "photo")
                    }
                    Button {
                        pickingDoc = true
                    } label: {
                        Label("发文档", systemImage: "doc")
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
                    let image = pickedImage.flatMap { ImagePress.jpeg($0) }
                    let doc = pickedDoc
                    draft = ""
                    pickedImage = nil
                    pickedDoc = nil
                    Task { await session.send(outgoing, image: image, doc: doc) }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                }
                .disabled(
                    (draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && pickedImage == nil && pickedDoc == nil) || session.isSending
                )
                .accessibilityLabel("发送")
            }
            .foregroundStyle(brand)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .modifier(ComposerGlass())
            .padding(.horizontal, 12)
            .padding(.trailing, duoInset)
        }
        .padding(.vertical, 8)
        .background { Rectangle().fill(.ultraThinMaterial).opacity(0.4) }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            wayFace(size: 56)
                .zIndex(1)
            statusPill
                .padding(.top, -12)
            Text("今天想聊些什么？")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 92)
    }

    private func wayFace(size: CGFloat) -> some View {
        Text("●  ●")
            .font(.system(size: size * 0.34, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(brand, in: Circle())
            .accessibilityLabel("WayMuse 头像")
    }

    private var statusPill: some View {
        VStack(spacing: 2) {
            Text("WayMuse")
                .font(.system(size: 15, weight: .semibold))
            HStack(spacing: 5) {
                if session.isSending {
                    ProgressView()
                        .controlSize(.mini)
                }
                Text(session.isSending ? "梳理中" : (draft.isEmpty ? "随时陪你聊聊" : "输入中"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 9)
        .modifier(ComposerGlass())
        .accessibilityLabel(session.isSending ? "WayMuse 正在梳理" : "WayMuse")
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
