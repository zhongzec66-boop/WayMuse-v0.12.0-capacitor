import SwiftUI
import Speech
import AVFoundation

@MainActor
final class SpeechInput: ObservableObject {
    @Published var transcript = ""
    @Published var listening = false
    @Published var problem: String?
    private let engine = AVAudioEngine()
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var generation = UUID()
    private var tapped = false

    func start() async {
        stop()
        let id = generation
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let mic = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard generation == id else { return }
        guard authorization == .authorized && mic else { problem = "请在系统设置中允许麦克风和语音识别。"; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")), recognizer.isAvailable else { problem = "语音识别暂时不可用。"; return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
            try audio.setActive(true)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0 && format.sampleRate > 0 else { throw ChatFailure.invalidResponse }
            let buffer = SFSpeechAudioBufferRecognitionRequest()
            buffer.shouldReportPartialResults = true
            request = buffer
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { data, _ in buffer.append(data) }
            tapped = true
            transcript = ""
            problem = nil
            engine.prepare()
            try engine.start()
            listening = true
            recognition = recognizer.recognitionTask(with: buffer) { [weak self] result, error in
                Task { @MainActor in
                    guard let self, self.generation == id else { return }
                    if let result { self.transcript = result.bestTranscription.formattedString }
                    if result?.isFinal == true || error != nil {
                        self.stop()
                        if let error, self.transcript.isEmpty { self.problem = error.localizedDescription }
                    }
                }
            }
        } catch { stop(); problem = error.localizedDescription }
    }
    func stop() {
        generation = UUID()
        if engine.isRunning { engine.stop() }
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        request?.endAudio()
        recognition?.cancel()
        request = nil
        recognition = nil
        listening = false
    }
}

struct VoiceCall: View {
    @EnvironmentObject var session: ChatSession
    @EnvironmentObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    @StateObject private var input = SpeechInput()
    @State private var ended = false
    @State private var preparing = false
    @State private var muted = false
    @State private var pendingTurn: Task<Void, Never>?
    @State private var submitting = false

    private func listen() async {
        guard !ended, !muted, !preparing, !session.isSending else { return }
        preparing = true
        defer { preparing = false }
        await input.start()
    }

    private func scheduleTurn(_ text: String) {
        pendingTurn?.cancel()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !muted else { return }
        pendingTurn = Task {
            do { try await Task.sleep(nanoseconds: 1_500_000_000) } catch { return }
            guard !ended, !muted, text == input.transcript else { return }
            await submit()
        }
    }

    private func submit() async {
        guard !ended, !muted, !submitting, !session.isSending, !input.transcript.isEmpty else { return }
        submitting = true
        defer { submitting = false }
        input.stop()
        let spoken = input.transcript
        input.transcript = ""
        await session.send(spoken, context: store.context, voiceReply: true)
        guard !ended, session.errorMessage == nil, let reply = session.messages.last, reply.role == .assistant else { return }
        session.speak(reply)
    }

    var body: some View {
        VStack(spacing: 24) {
            CompanionAvatar(size: 88)
            Text("与 WayMuse 通话").font(.title2.bold())
            Text(muted ? "已静音" : input.listening ? "正在听" : session.isSending ? "正在回复" : session.speakingID != nil ? "正在说话" : "等待输入").foregroundStyle(.secondary)
            Text(input.transcript).padding()
            if let problem = input.problem ?? session.errorMessage { Text(problem).foregroundStyle(.red) }
            Button(muted ? "取消静音" : "静音") {
                muted.toggle()
                if muted { pendingTurn?.cancel(); input.stop(); input.transcript = "" }
                else if session.speakingID == nil { Task { await listen() } }
            }
            if session.speakingID != nil {
                Button("打断回复") { session.stopSpeaking() }
            } else if !muted && !input.listening && !preparing && !session.isSending {
                Button("继续通话") { Task { await listen() } }
            }
            Button("挂断", role: .destructive) { ended = true; dismiss() }
        }.padding().task {
            session.stopSpeaking()
            await listen()
        }.onChange(of: input.transcript) { text in
            if !text.isEmpty { scheduleTurn(text) }
        }.onChange(of: session.speakingID) { id in
            if id == nil && session.errorMessage == nil && !input.listening { Task { await listen() } }
        }.onDisappear {
            ended = true
            pendingTurn?.cancel()
            input.stop()
            session.stopSpeaking()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

