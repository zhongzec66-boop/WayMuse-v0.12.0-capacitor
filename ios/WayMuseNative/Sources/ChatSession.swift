import Foundation
import AVFoundation

struct ChatMessage: Identifiable, Codable {
    enum Role: String, Codable { case user, assistant }
    let id: UUID
    let role: Role
    var createdAt: Date?
    var voiceReply: Bool?
    var references: [StudySearch.Source]?
    var source: String?
    var text: String

    init(role: Role, text: String) {
        id = UUID()
        createdAt = Date()
        self.role = role
        self.text = text
    }
}

struct ChatThread: Identifiable, Codable {
    let id: UUID
    var title: String
    var updatedAt: Date
    var messages: [ChatMessage]
}

enum ChatFailure: LocalizedError {
    case invalidResponse
    case http(Int, String)
    case noContent
    /// 网络层中断（URLError）：与 HTTP 状态无关，单独归类，便于重试与提示。
    case network(String)
    /// 流结束但没收到 `[DONE]`：回复不完整，不能当成功。
    case interrupted

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "服务暂时没有返回有效响应。"
        case let .http(code, reason):
            if code == 429 { return "今天的使用额度已达到上限，请稍后再试。" }
            if code == 401 { return reason == "邮箱账号需要重新登录" ? reason : "会话未通过验证，请重新发送。" }
            return reason.isEmpty ? "请求失败（\(code)）。" : "请求失败（\(code)）：\(reason)"
        case .noContent: return "这次没有收到回复，请重试。"
        case let .network(detail):
            return detail.isEmpty
                ? "网络连接中断，回复未完成，请重试。"
                : "网络连接中断（\(detail)），回复未完成，请重试。"
        case .interrupted: return "回复中断，内容可能不完整，请重试。"
        }
    }
}

@MainActor
final class ChatSession: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var threads: [ChatThread] = []
    @Published private(set) var isSending = false
    @Published private(set) var isSearching = false
    /// 显示阶段：只影响渲染，不影响网络、解析与保存。
    @Published private(set) var phase: ChatPhase = .idle
    /// 正在流式显示的助手消息 id。
    @Published private(set) var streamingMessageID: UUID?
    /// 已经显示到第几个字符（按 Character 计，emoji 不会被拆开）。
    @Published private(set) var revealedCount: Int = 0
    private var revealTask: Task<Void, Never>?
    @Published var errorMessage: String?
    @Published var displayName: String {
        didSet { UserDefaults.standard.set(displayName, forKey: "waymuseDisplayName") }
    }
    @Published private(set) var quotaSummary = "额度加载中"

    @Published private(set) var speakingID: UUID?
    private var speechTask: Task<Void, Never>?
    private var player: AVAudioPlayer?

    func stopSpeaking() {
        speechTask?.cancel()
        player?.stop()
        player = nil
        speakingID = nil
    }

    func speak(_ message: ChatMessage) {
        let alreadyPlaying = speakingID == message.id
        stopSpeaking()
        guard !alreadyPlaying, !message.text.isEmpty else { return }
        speakingID = message.id
        speechTask = Task {
            defer {
                if !Task.isCancelled { player = nil; speakingID = nil }
            }
            do {
                var remaining = message.text[...]
                var segment = 0
                let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("WayMuseVoice", isDirectory: true)
                try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
                while !remaining.isEmpty {
                    try Task.checkCancellation()
                    let prefix = remaining.prefix(240)
                    let end = prefix.lastIndex(where: { "。！？.!?\n".contains($0) }).map { remaining.index(after: $0) } ?? prefix.endIndex
                    let text = String(remaining[..<end])
                    remaining = remaining[end...]
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                    let url = cache.appendingPathComponent("\(message.id.uuidString)-\(segment).mp3")
                    segment += 1
                    let data: Data
                    if let saved = try? Data(contentsOf: url), !saved.isEmpty { data = saved }
                    else {
                        data = try await voiceData(text, retry: true)
                        try Task.checkCancellation()
                        try? data.write(to: url, options: .atomic)
                    }
                    try Task.checkCancellation()
                    let audio = try AVAudioPlayer(data: data)
                    try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                    try AVAudioSession.sharedInstance().setActive(true)
                    player = audio
                    guard audio.play() else { throw ChatFailure.invalidResponse }
                    while audio.isPlaying { try await Task.sleep(nanoseconds: 100_000_000) }
                }
            } catch {
                if !Task.isCancelled { errorMessage = "语音播放失败：" + error.localizedDescription }
            }
        }
    }

    func parseSchedulePhoto(_ data: Data, retry: Bool = true) async throws -> [Course] {
        if accessToken == nil { try await ensureSession() }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/course/parse-image"))
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        let usedToken = accessToken ?? ""
        request.setValue("Bearer " + usedToken, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["imageDataUrl":"data:image/jpeg;base64," + data.base64EncodedString()])
        let (body, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ChatFailure.invalidResponse }
        if http.statusCode == 401 && retry {
            invalidateIfCurrent(usedToken)
            return try await parseSchedulePhoto(data, retry: false)
        }
        guard http.statusCode == 200 else { throw Self.httpFailure(status: http.statusCode, body: String(decoding: body, as: UTF8.self)) }
        struct Row: Decodable {
            let name: String; let weekday: Int; let start: String; let end: String; let place: String?; let weeks: [Int]?
        }
        struct Result: Decodable { let courses: [Row] }
        return try JSONDecoder().decode(Result.self, from: body).courses.map {
            Course(name: $0.name, weekday: $0.weekday, start: $0.start, end: $0.end, place: $0.place ?? "", weeks: $0.weeks ?? [])
        }
    }

    private func voiceData(_ text: String, retry: Bool) async throws -> Data {
        if accessToken == nil { try await ensureSession() }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/voice/tts"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let usedToken = accessToken ?? ""
        request.setValue("Bearer " + usedToken, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(["text": text])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ChatFailure.invalidResponse }
        if http.statusCode == 401 && retry {
            invalidateIfCurrent(usedToken)
            return try await voiceData(text, retry: false)
        }
        guard http.statusCode == 200 else { throw Self.httpFailure(status: http.statusCode, body: String(decoding: data, as: UTF8.self)) }
        return data
    }

    private let baseURL = URL(string: "https://waymuse.duckdns.org")!
    private var accessToken: String?
    private let deviceId: String
    private var currentThreadID = UUID()
    private let threadsKey = "waymuseNativeThreads"

    init() {
        if let saved = try? SecureAccount.read() { accessToken = saved.accessToken; accountEmail = saved.email }
        displayName = UserDefaults.standard.string(forKey: "waymuseDisplayName") ?? "访客"
        if let existing = UserDefaults.standard.string(forKey: "waymuseDeviceId") {
            deviceId = existing
        } else {
            let created = UUID().uuidString
            UserDefaults.standard.set(created, forKey: "waymuseDeviceId")
            deviceId = created
        }
        if let data = UserDefaults.standard.data(forKey: threadsKey),
           let saved = try? JSONDecoder().decode([ChatThread].self, from: data) {
            threads = saved.sorted { $0.updatedAt > $1.updatedAt }
            if let first = threads.first {
                currentThreadID = first.id
                messages = first.messages
            }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-student-data") { return }
        #endif
        Task { await refreshQuota() }
    }

    func startNewConversation() {
        finishRevealImmediately()
        guard !isSending else { return }
        stopSpeaking()
        saveCurrentConversation()
        currentThreadID = UUID()
        messages = []
        errorMessage = nil
        phase = .idle
    }

    func selectConversation(_ id: UUID) {
        finishRevealImmediately()
        guard !isSending, id != currentThreadID,
              let thread = threads.first(where: { $0.id == id }) else { return }
        stopSpeaking()
        saveCurrentConversation()
        currentThreadID = id
        messages = thread.messages
        errorMessage = nil
        phase = .idle
    }

    var selectedThreadID: UUID { currentThreadID }

    private func saveCurrentConversation() {
        guard !messages.isEmpty else { return }
        let title = messages.first(where: { $0.role == .user })?.text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(28).description ?? "新对话"
        let thread = ChatThread(id: currentThreadID, title: title, updatedAt: Date(), messages: messages)
        if let index = threads.firstIndex(where: { $0.id == currentThreadID }) {
            threads[index] = thread
        } else {
            threads.append(thread)
        }
        threads.sort { $0.updatedAt > $1.updatedAt }
        if let data = try? JSONEncoder().encode(threads) {
            UserDefaults.standard.set(data, forKey: threadsKey)
        }
    }

    private struct UnsentReply {
        let messageID: UUID
        let voice: Bool
        let search: String?
    }
    private var failedReply: UnsentReply?
    var canRetryReply: Bool {
        guard failedReply != nil, !isSending, let last = messages.last else { return false }
        // 失败可能留下半截助手消息，这也算可重试。
        return last.role == .assistant || last.id == failedReply?.messageID
    }
    func retryReply(context: String) async {
        guard canRetryReply, let failedReply else { return }
        if let last = messages.last, last.role == .assistant { messages.removeLast() }
        guard let lastUser = messages.last else { return }
        await send(lastUser.text, context: context, voiceReply: failedReply.voice, searchQuery: failedReply.search)
    }

    // MARK: - 逐字显示（只影响渲染）

    /// 还没显示出来的字数；0 表示已全部显示。
    var unrevealedCount: Int {
        guard let id = streamingMessageID,
              let message = messages.first(where: { $0.id == id }) else { return 0 }
        return max(0, message.text.count - min(revealedCount, message.text.count))
    }

    var canJumpToFullText: Bool { unrevealedCount > RevealConfig.showJumpButtonAt }

    /// 用户点「立即显示全部」。
    func revealAllNow() {
        guard streamingMessageID != nil else { return }
        revealedCount = Int.max
        if phase == .draining || phase == .receiving || phase == .waiting { finishReveal() }
    }

    private func beginReveal(for id: UUID) {
        revealTask?.cancel()
        streamingMessageID = id
        revealedCount = 0
        revealTask = Task { [weak self] in
            var previous = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(RevealConfig.tickMilliseconds) * 1_000_000)
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                let delta = now.timeIntervalSince(previous)
                previous = now
                self.advanceReveal(delta: delta)
            }
        }
    }

    private func advanceReveal(delta: TimeInterval) {
        guard phase == .waiting || phase == .receiving || phase == .draining else { return }
        guard let id = streamingMessageID,
              let index = messages.firstIndex(where: { $0.id == id }) else { return }

        // 只显示到「不会把 <plans> 这类标签露一半」的位置
        let target = ChatSession.stablePrefixCount(of: messages[index].text)
        if revealedCount < target {
            let backlog = target - revealedCount
            let rate = backlog > RevealConfig.burstThreshold
                ? RevealConfig.burstCharsPerSecond
                : RevealConfig.charsPerSecond
            revealedCount = min(target, revealedCount + max(1, Int(rate * delta)))
        }
        if phase == .draining && revealedCount >= target {
            finishReveal()
        }
    }

    /// 显示完毕才算这一轮结束：置 isSending=false、存会话、刷额度都在这里。
    private func finishReveal() {
        revealTask?.cancel()
        revealTask = nil
        revealedCount = Int.max
        streamingMessageID = nil
        phase = .done
        isSending = false
        saveCurrentConversation()
        Task { await refreshQuota() }
    }

    /// 切换会话或离开页面时调用：把当前这条一次性显示完，避免文字串到别的会话。
    func finishRevealImmediately() {
        guard streamingMessageID != nil else { return }
        revealTask?.cancel()
        revealTask = nil
        revealedCount = Int.max
        streamingMessageID = nil
        if phase == .draining { phase = .done }
    }

    /// 只取不会把协议标签露一半的前缀长度。
    static func stablePrefixCount(of text: String) -> Int {
        guard let lt = text.lastIndex(of: "<"),
              !text[text.index(after: lt)...].contains(">") else {
            return text.count
        }
        return text.distance(from: text.startIndex, to: lt)
    }

    func send(_ rawText: String, context: String = "", voiceReply: Bool = false, searchQuery: String? = nil) async {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending else { return }
        guard text.utf16.count <= 40_000 else { errorMessage = "消息太长，请删减后再发送。"; return }
        failedReply = nil
        errorMessage = nil
        isSending = true
        phase = .waiting

        messages.append(ChatMessage(role: .user, text: text))
        let responseIndex = messages.count
        messages.append(ChatMessage(role: .assistant, text: ""))
        beginReveal(for: messages[responseIndex].id)

        do {
            if let searchQuery {
                isSearching = true
                defer { isSearching = false }
                let hits = try await StudySearch.search(searchQuery)
                messages[responseIndex].references = hits
            }
            try await streamReply(at: responseIndex, retryAuth: true, context: context)
            messages[responseIndex].voiceReply = voiceReply || UserDefaults.standard.bool(forKey: "agentVoiceReplies")
            if messages[responseIndex].source == nil && messages[responseIndex].text.isEmpty { throw ChatFailure.noContent }
            // 网络已结束：剩余文字继续逐字显示，显示完才算这一轮结束。
            phase = .draining
            if unrevealedCount == 0 { finishReveal() }
        } catch {
            revealTask?.cancel()
            revealTask = nil
            streamingMessageID = nil
            revealedCount = Int.max
            phase = .failed
            isSending = false
            // 没拿到任何内容才移除占位气泡；有部分内容则保留，并给出重试入口。
            if messages.indices.contains(responseIndex), messages[responseIndex].text.isEmpty {
                messages.remove(at: responseIndex)
            }
            if let lastUser = messages.last(where: { $0.role == .user }) {
                failedReply = UnsentReply(messageID: lastUser.id, voice: voiceReply, search: searchQuery)
            }
            if let urlError = error as? URLError {
                errorMessage = ChatFailure.network(urlError.localizedDescription).localizedDescription
            } else {
                errorMessage = error.localizedDescription
            }
            saveCurrentConversation()
            Task { await refreshQuota() }
        }
    }

    private func streamReply(at index: Int, retryAuth: Bool, context: String) async throws {
        if accessToken == nil { try await ensureSession() }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/ai/chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let usedToken = accessToken ?? ""
        request.setValue("Bearer " + usedToken, forHTTPHeaderField: "Authorization")
        let history = messages.prefix(index).suffix(38).compactMap { message -> [String:String]? in
            let text = message.source ?? message.text
            return text.isEmpty ? nil : ["role":message.role.rawValue, "content":text]
        }
        let web = (messages[index].references ?? []).map { $0.title + " " + $0.url.absoluteString + "\n" + $0.excerpt }.joined(separator: "\n")

        let prefs = UserDefaults.standard
        let profile = (prefs.object(forKey: "allowStudentContext") as? Bool ?? true) ? ["studentSchool", "studentMajor", "studentYear"].compactMap { prefs.string(forKey: $0) }.filter { !$0.isEmpty }.joined(separator: " · ") : ""
        let payload: [String: Any] = [
            "messages": history,
            "useServerPrompt": true,
            "variables": ["web": web, "identity": context.isEmpty ? "" : String((prefs.string(forKey: "identityDoc") ?? "").prefix(3500)), "soul": context.isEmpty ? "" : String((prefs.string(forKey: "soulDoc") ?? "").prefix(3500)), "memory": String((context + (context.isEmpty ? "" : ("\n" + (prefs.string(forKey: "memoryDoc") ?? "")))).prefix(3500)), "today": TodayLogic.todayKey(), "profile": String(profile.prefix(500)), "companion": "遇到需要画图的几何或高数题，可在解释后附 <plot> JSON </plot>。JSON 含 title 和 lines，lines 是多条折线，每条是按连接顺序排列的点数组，每点含数值 x、y 和可选 label。使用题目条件计算点，条件不足先询问。"],
            "model": "deepseek-flash",
            "maxTokens": 8192
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw ChatFailure.invalidResponse }

            if http.statusCode == 401 && retryAuth {
                invalidateIfCurrent(usedToken)
                try await ensureSession()
                try await streamReply(at: index, retryAuth: false, context: context)
                return
            }

            guard http.statusCode == 200 else {
                // 非 200 也要把响应体读出来，否则服务端的 {error, reason} 会被丢掉。
                var body = ""
                for try await line in bytes.lines { body += line }
                throw Self.httpFailure(status: http.statusCode, body: body)
            }

            var accumulated = ""
            var sawDone = false

            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let dataLine = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if dataLine == "[DONE]" {
                    sawDone = true
                    break
                }
                guard let data = dataLine.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = json["choices"] as? [[String: Any]],
                      let delta = choices.first?["delta"] as? [String: Any],
                      let content = delta["content"] as? String else { continue }
                accumulated += content
                messages[index].text = Self.visibleText(accumulated)
                if phase == .waiting { phase = .receiving }
            }

            // 没收到 [DONE] 说明流被打断，内容可能只有半句：不能当成功。
            if sawDone {
                messages[index].createdAt = Date()
                if accumulated.contains("<") { messages[index].source = accumulated }
            }
            if !sawDone { throw ChatFailure.interrupted }
        } catch let failure as ChatFailure {
            throw failure
        } catch let urlError as URLError {
            throw ChatFailure.network(urlError.localizedDescription)
        }
    }

    /// 从错误响应体里取出 `{ "error": ..., "reason": ... }`，拼成可读原因。
    private static func httpFailure(status: Int, body: String) -> ChatFailure {
        var reason = ""
        if let data = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let error = (json["error"] as? String) ?? ""
            let detail = (json["reason"] as? String) ?? ""
            if detail.isEmpty {
                reason = error
            } else {
                reason = error.isEmpty ? detail : "\(error)（\(detail)）"
            }
        }
        return .http(status, reason)
    }

    @Published private(set) var accountEmail: String?
    @Published var needsEmailLogin = false
    private var authentication: Task<Void, Error>?

    private func accountRequest(_ path: String, _ fields: [String:String]) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(fields)
        let (data,response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ChatFailure.invalidResponse }
        guard http.statusCode == 200 else { throw Self.httpFailure(status: http.statusCode, body: String(decoding: data, as: UTF8.self)) }
        return data
    }

    private func acceptAccount(_ data: Data, email: String?) throws {
        var credentials = try JSONDecoder().decode(AccountCredentials.self, from: data)
        credentials.email = email
        try SecureAccount.write(credentials)
        needsEmailLogin = false
        accessToken = credentials.accessToken
        accountEmail = email
    }

    func requestCode(_ email: String) async throws {
        _ = try await accountRequest("api/auth/request-code", ["deviceId":deviceId,"email":email])
    }

    func verifyCode(_ code: String, email: String) async throws {
        if let authentication { _ = try? await authentication.value }
        let data = try await accountRequest("api/auth/verify", ["email":email,"code":code,"deviceId":deviceId,"deviceName":"WayMuse iPhone"])
        try acceptAccount(data,email:email)
        await refreshQuota()
    }

    private func invalidateIfCurrent(_ rejected: String) {
        if accessToken == rejected { accessToken = nil }
    }

    private func ensureSession() async throws {
        if accessToken != nil { return }
        if let authentication { return try await authentication.value }
        let operation = Task {
            do {
                let saved = try SecureAccount.read()
                let (data, email) = try await SessionRenewal.renew(
                    saved: saved,
                    refresh: { token in
                        try await self.accountRequest("api/auth/refresh", ["deviceId": self.deviceId, "refreshToken": token])
                    },
                    guest: {
                        try await self.accountRequest("api/auth/guest", ["deviceId": self.deviceId, "deviceName": "WayMuse iPhone"])
                    }
                )
                try acceptAccount(data, email: email)
            } catch SessionRenewal.EmailLoginRequired.rejected {
                needsEmailLogin = true
                throw ChatFailure.http(401, "邮箱账号需要重新登录")
            }
        }
        authentication = operation
        defer { authentication = nil }
        try await operation.value
    }
    func refreshQuota(retry: Bool = true) async {
        do {
            if accessToken == nil { try await ensureSession() }
            var request = URLRequest(url: baseURL.appendingPathComponent("api/me/quota"))
            let usedToken = accessToken ?? ""
            request.setValue("Bearer " + usedToken, forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 401 && retry {
                invalidateIfCurrent(usedToken)
                await refreshQuota(retry: false)
                return
            }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let limit = json["dailyLimit"] as? Int,
                  let used = json["dailyUsed"] as? Int else {
                quotaSummary = "额度暂不可用"
                return
            }
            quotaSummary = "DeepSeek 今日剩余 \(max(0, limit - used)) / \(limit)"
        } catch {
            quotaSummary = "额度暂不可用"
        }
    }

    private static func visibleText(_ raw: String) -> String {
        let tags = ["plans", "memories", "courses", "choices", "deadlines", "plot"]
        var text = raw
        for tag in tags {
            let pattern = "<\(tag)>(?:[\\s\\S]*?</\(tag)>|[\\s\\S]*)"
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}









