import AVFoundation
import Speech
import ChatKit

/// Live dictation. Callbacks arrive on the main thread.
/// Not actor-isolated: audio and recognition callbacks run on their own queues.
final class Dictation: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silence: Timer?

    static func authorize() async -> String? {
        let speech = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard speech == .authorized else {
            return "Allow Kambu under System Settings → Privacy & Security → Speech Recognition."
        }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            return "Allow Kambu under System Settings → Privacy & Security → Microphone."
        }
        return nil
    }

    static func transcribe(_ url: URL) async throws -> String {
        if let problem = await authorize() { throw APIError(problem) }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw APIError("Speech recognition isn't available right now.")
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        return try await withCheckedThrowingContinuation { continuation in
            var done = false
            recognizer.recognitionTask(with: request) { result, error in
                if done { return }
                if let error {
                    done = true
                    continuation.resume(throwing: error)
                } else if let result, result.isFinal {
                    done = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                }
            }
        }
    }

    /// `onText` gets the running transcript; `onPause` fires after speech stops.
    func start(onText: @escaping (String) -> Void, onPause: @escaping () -> Void) throws {
        stop()
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw APIError("Speech recognition isn't available for your language right now.")
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw APIError("No microphone found.") }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        // Keep audio on this Mac when the language supports it.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        try engine.start()

        task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            guard let text = result?.bestTranscription.formattedString, !text.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self, self.task != nil else { return }
                onText(text)
                self.silence?.invalidate()
                self.silence = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: false) { _ in onPause() }
            }
        }
    }

    func stop() {
        silence?.invalidate()
        silence = nil
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
    }
}

final class Speaker: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    var onFinish: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ markdown: String) {
        stop()
        // Code and URLs are noise when spoken.
        var text = markdown.replacingOccurrences(of: "(?s)```.*?```", with: " code block. ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "https?://\\S+", with: "link", options: .regularExpression)
        text = text.replacingOccurrences(of: "[*_`#>|]", with: "", options: .regularExpression)
        synthesizer.speak(AVSpeechUtterance(string: text))
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onFinish?() }
    }
}
