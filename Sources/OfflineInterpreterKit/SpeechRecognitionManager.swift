import AVFoundation
import Foundation
import Speech

public final class SpeechRecognitionManager: @unchecked Sendable {
    public var onUpdate: ((SpeechPipelineUpdate) -> Void)?
    public var onError: ((Error) -> Void)?

    private let lexiconOverlay: LexiconOverlay
    private let scorer = LanguageScorer()
    private let lock = NSLock()

    private var mode: LanguageSelectionMode = .auto
    private var streams: [SupportedLanguage: SpeechRecognizerStream] = [:]
    private var hypotheses: [SupportedLanguage: RecognitionHypothesis] = [:]
    private var currentLanguage: SupportedLanguage?
    private var lastAudioInputAt: Date?
    private var lastRecognitionUpdateAt: Date?
    private var lastRecoveryAt: Date?

    public init(lexiconOverlay: LexiconOverlay) {
        self.lexiconOverlay = lexiconOverlay
    }

    public func healthSnapshot(now: Date = .now) -> RecognitionHealthSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return RecognitionHealthSnapshot(
            audioInputAge: lastAudioInputAt.map { now.timeIntervalSince($0) },
            recognitionUpdateAge: lastRecognitionUpdateAt.map { now.timeIntervalSince($0) },
            recoveryAge: lastRecoveryAt.map { now.timeIntervalSince($0) }
        )
    }

    public func start(mode: LanguageSelectionMode) throws {
        stop()
        self.mode = mode

        for language in candidateLanguages(for: mode) {
            let stream = try SpeechRecognizerStream(
                language: language,
                contextualStrings: lexiconOverlay.contextualStrings(for: language),
                onHypothesis: { [weak self] hypothesis in
                    self?.handle(hypothesis: hypothesis)
                },
                onError: { [weak self] error in
                    self?.onError?(error)
                }
            )
            stream.start()
            streams[language] = stream
        }
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        streams.values.forEach { $0.stop() }
        streams.removeAll()
        hypotheses.removeAll()
        currentLanguage = nil
        lastAudioInputAt = nil
        lastRecognitionUpdateAt = nil
        lastRecoveryAt = nil
    }

    public func appendPCMBuffer(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let activeStreams = Array(streams.values)
        if Self.containsAudibleAudio(buffer) {
            lastAudioInputAt = .now
        }
        lock.unlock()
        activeStreams.forEach { $0.append(buffer) }
    }

    public func appendSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        lock.lock()
        let activeStreams = Array(streams.values)
        lastAudioInputAt = .now
        lock.unlock()
        activeStreams.forEach { $0.append(sampleBuffer) }
    }

    public func reconfigure(mode: LanguageSelectionMode) throws {
        try start(mode: mode)
    }

    public func recoverIfStalled(mode: LanguageSelectionMode, now: Date = .now) throws -> Bool {
        lock.lock()
        let recentAudio = lastAudioInputAt.map { now.timeIntervalSince($0) <= 2.0 } ?? false
        let recognitionStale = lastRecognitionUpdateAt.map { now.timeIntervalSince($0) >= 4.0 } ?? true
        let cooldownElapsed = lastRecoveryAt.map { now.timeIntervalSince($0) >= 3.0 } ?? true
        let shouldRecover = recentAudio && recognitionStale && cooldownElapsed
        if shouldRecover {
            lastRecoveryAt = now
        }
        lock.unlock()

        guard shouldRecover else { return false }
        try start(mode: mode)
        return true
    }

    private func candidateLanguages(for mode: LanguageSelectionMode) -> [SupportedLanguage] {
        if case .manual(let language) = mode {
            return [language]
        }
        return SupportedLanguage.allCases
    }

    private func handle(hypothesis: RecognitionHypothesis) {
        let update: SpeechPipelineUpdate?
        lock.lock()
        hypotheses[hypothesis.language] = hypothesis

        let selectedHypothesis: RecognitionHypothesis?
        switch mode {
        case .manual(let language):
            selectedHypothesis = hypotheses[language]
        case .auto:
            selectedHypothesis = scorer.chooseBest(from: hypotheses, current: currentLanguage)
        }

        if let selectedHypothesis {
            currentLanguage = selectedHypothesis.language
            lastRecognitionUpdateAt = .now
            update = SpeechPipelineUpdate(
                sourceLanguage: selectedHypothesis.language,
                text: selectedHypothesis.text,
                confidence: selectedHypothesis.confidence,
                isStable: selectedHypothesis.isFinal,
                receivedAt: selectedHypothesis.receivedAt
            )
        } else {
            update = nil
        }

        if hypothesis.isFinal {
            hypotheses.removeAll()
        }
        lock.unlock()

        if let update, !update.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onUpdate?(update)
        }
    }

    private static func containsAudibleAudio(_ buffer: AVAudioPCMBuffer) -> Bool {
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return false }

        if let floatData = buffer.floatChannelData {
            let channelCount = Int(buffer.format.channelCount)
            var peak: Float = 0
            var sumSquares: Float = 0
            var sampleCount = 0

            for channel in 0..<max(channelCount, 1) {
                let samples = floatData[channel]
                for frame in 0..<frameLength {
                    let value = samples[frame]
                    peak = max(peak, abs(value))
                    sumSquares += value * value
                    sampleCount += 1
                }
            }

            guard sampleCount > 0 else { return false }
            let rms = sqrt(sumSquares / Float(sampleCount))
            return peak >= 0.015 || rms >= 0.004
        }

        if let int16Data = buffer.int16ChannelData {
            let channelCount = Int(buffer.format.channelCount)
            var peak = 0
            var sumSquares: Double = 0
            var sampleCount = 0

            for channel in 0..<max(channelCount, 1) {
                let samples = int16Data[channel]
                for frame in 0..<frameLength {
                    let value = samples[frame]
                    peak = max(peak, abs(Int(value)))
                    let normalized = Double(value) / Double(Int16.max)
                    sumSquares += normalized * normalized
                    sampleCount += 1
                }
            }

            guard sampleCount > 0 else { return false }
            let rms = sqrt(sumSquares / Double(sampleCount))
            return peak >= 492 || rms >= 0.004
        }

        return true
    }
}

public struct RecognitionHealthSnapshot: Sendable {
    public let audioInputAge: TimeInterval?
    public let recognitionUpdateAge: TimeInterval?
    public let recoveryAge: TimeInterval?

    public var hasRecentAudioInput: Bool {
        guard let audioInputAge else { return false }
        return audioInputAge <= 2.0
    }

    public var recognitionIsStale: Bool {
        guard let recognitionUpdateAge else { return true }
        return recognitionUpdateAge >= 4.0
    }
}

private final class SpeechRecognizerStream: @unchecked Sendable {
    private let language: SupportedLanguage
    private let recognizer: SFSpeechRecognizer
    private let prefersOnDeviceRecognition: Bool
    private let contextualStrings: [String]
    private let onHypothesis: (RecognitionHypothesis) -> Void
    private let onError: (Error) -> Void

    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var isStopped = false
    private var lastDeliveredText = ""
    private var lastDeliveredWasFinal = false
    private var recoveryAttemptCount = 0

    init(
        language: SupportedLanguage,
        contextualStrings: [String],
        onHypothesis: @escaping (RecognitionHypothesis) -> Void,
        onError: @escaping (Error) -> Void
    ) throws {
        self.language = language
        self.contextualStrings = contextualStrings
        self.onHypothesis = onHypothesis
        self.onError = onError

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.localeIdentifier)) else {
            throw NSError(domain: "OfflineInterpreter.SpeechRecognizerStream", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法创建 \(language.displayName) 识别器。"])
        }
        guard recognizer.isAvailable else {
            throw NSError(domain: "OfflineInterpreter.SpeechRecognizerStream", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(language.displayName) 语音识别服务当前不可用。请确认系统语音识别/听写服务可用，或稍后重试。"])
        }
        recognizer.defaultTaskHint = .dictation
        recognizer.queue = OperationQueue()
        recognizer.queue.qualityOfService = .userInitiated
        self.recognizer = recognizer
        self.prefersOnDeviceRecognition = false
    }

    func start() {
        isStopped = false
        createTask()
    }

    func stop() {
        isStopped = true
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        lastDeliveredText = ""
        lastDeliveredWasFinal = false
        recoveryAttemptCount = 0
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }

    func append(_ sampleBuffer: CMSampleBuffer) {
        request?.appendAudioSampleBuffer(sampleBuffer)
    }

    private func createTask() {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.requiresOnDeviceRecognition = prefersOnDeviceRecognition
        request.addsPunctuation = language.addsPunctuationDuringRecognition
        request.contextualStrings = contextualStrings
        self.request = request

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            if let error {
                self.logRecognitionError(error)
                if !self.isStopped {
                    if self.shouldAutoRecover(from: error) {
                        self.restartAfterTransientFailure()
                    } else {
                        self.onError(self.userFacingRecognitionError(from: error))
                    }
                }
                return
            }

            guard let result else { return }
            let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            if text == self.lastDeliveredText && result.isFinal == self.lastDeliveredWasFinal {
                return
            }

            let segments = result.bestTranscription.segments
            let averageConfidence: Double
            if segments.isEmpty {
                averageConfidence = 0.5
            } else {
                averageConfidence = segments.reduce(0) { partialResult, segment in
                    partialResult + Double(segment.confidence)
                } / Double(segments.count)
            }

            let hypothesis = RecognitionHypothesis(
                language: self.language,
                text: text,
                confidence: max(averageConfidence, result.isFinal ? 0.9 : 0.55),
                isFinal: result.isFinal,
                receivedAt: .now,
                averageSegmentConfidence: averageConfidence
            )
            self.recoveryAttemptCount = 0
            self.lastDeliveredText = text
            self.lastDeliveredWasFinal = result.isFinal
            self.onHypothesis(hypothesis)

            if result.isFinal && !self.isStopped {
                self.task?.cancel()
                self.task = nil
                self.request = nil
                self.createTask()
            }
        }
    }

    private func restartAfterTransientFailure() {
        guard !isStopped else { return }

        task?.cancel()
        task = nil
        request = nil
        recoveryAttemptCount = min(recoveryAttemptCount + 1, 4)

        let delay = min(0.2 * Double(recoveryAttemptCount), 0.8)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.isStopped else { return }
            self.createTask()
        }
    }

    private func shouldAutoRecover(from error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == "kAFAssistantErrorDomain" {
            switch nsError.code {
            case 1101, 1107, 1110:
                return true
            default:
                return false
            }
        }

        let lowered = [
            nsError.domain,
            nsError.localizedDescription,
            nsError.localizedFailureReason ?? "",
            nsError.localizedRecoverySuggestion ?? ""
        ]
        .joined(separator: " ")
        .lowercased()

        if lowered.contains("permission")
            || lowered.contains("not authorized")
            || lowered.contains("denied")
            || lowered.contains("unsupported locale")
            || lowered.contains("not available") {
            return false
        }

        return true
    }

    private func logRecognitionError(_ error: Error) {
        let nsError = error as NSError
        NSLog(
            "Speech recognition error. language=%@ domain=%@ code=%ld description=%@ reason=%@ suggestion=%@",
            language.displayName,
            nsError.domain,
            nsError.code,
            nsError.localizedDescription,
            nsError.localizedFailureReason ?? "",
            nsError.localizedRecoverySuggestion ?? ""
        )
    }

    private func userFacingRecognitionError(from error: Error) -> Error {
        let nsError = error as NSError
        guard nsError.domain == "kAFAssistantErrorDomain" else {
            return error
        }

        let message: String
        switch nsError.code {
        case 102:
            message = "\(language.displayName) 语音识别资源不可用。请在系统设置中确认听写/语音识别资源可用，或联网后重试。"
        case 201:
            message = "系统听写服务当前不可用。请在系统设置中确认听写已开启后再试。"
        case 1100:
            message = "系统语音识别已有任务占用。请停止后重新开始，或完全退出应用再打开。"
        case 1700:
            message = "语音识别权限未授权。请在系统设置中重新允许本应用使用语音识别。"
        default:
            message = "\(language.displayName) 语音识别启动失败：\(nsError.localizedDescription) [\(nsError.domain):\(nsError.code)]"
        }

        return NSError(
            domain: "OfflineInterpreter.SpeechRecognizerStream",
            code: nsError.code,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }
}
