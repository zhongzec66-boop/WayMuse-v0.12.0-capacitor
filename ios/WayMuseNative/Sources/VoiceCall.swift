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

    var body: some View {
        VStack(spacing: 24) {
            Text("与 WayMuse 通话").font(.title2.bold())
            Text(input.listening ? "正在听" : session.isSending ? "正在回复" : session.speakingID != nil ? "正在说话" : "轮到你说").foregroundStyle(.secondary)
            Text(input.transcript).padding()
            if let problem = input.problem ?? session.errorMessage { Text(problem).foregroundStyle(.red) }
            Button(input.listening ? "停止录音" : "开始说话") {
                if input.listening { input.stop() }
                else {
                    session.stopSpeaking()
                    preparing = true
                    Task { await input.start(); preparing = false }
                }
            }.disabled(preparing || session.isSending)
            Button("发送并听回复") {
                input.stop()
                let spoken = input.transcript
                input.transcript = ""
                Task {
                    await session.send(spoken, context: store.context)
                    guard !ended, session.errorMessage == nil, let reply = session.messages.last, reply.role == .assistant else { return }
                    session.speak(reply)
                }
            }.disabled(input.transcript.isEmpty || session.isSending || preparing)
            Button("挂断", role: .destructive) { ended = true; dismiss() }
        }.padding().onDisappear {
            ended = true
            input.stop()
            session.stopSpeaking()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
