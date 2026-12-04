import AVFoundation
import Combine
import Foundation

final class LocalAudioPlayerEngine: ObservableObject {
    @Published var fileName: String = "Chưa chọn file nhạc Beat"
    @Published var hasFile: Bool = false
    @Published var isPlaying: Bool = false
    @Published var semitones: Double = 0.0
    @Published var tempo: Double = 1.0
    @Published var currentTime: TimeInterval = 0.0
    @Published var duration: TimeInterval = 0.0
    @Published var errorMessage: String?

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()

    private var audioFile: AVAudioFile?
    private var sampleRate: Double = 44100.0
    private var totalFrames: AVAudioFramePosition = 0
    private var seekOffsetFrames: AVAudioFramePosition = 0
    private var progressTimer: Timer?
    private var activeSecurityURL: URL?

    init() {
        engine.attach(playerNode)
        engine.attach(timePitch)
        engine.connect(playerNode, to: timePitch, format: nil)
        engine.connect(timePitch, to: engine.mainMixerNode, format: nil)
        timePitch.pitch = 0
        timePitch.rate = 1.0
    }

    deinit {
        stopProgressTimer()
        releaseSecurityScopedResource()
        engine.stop()
    }

    func loadFile(from pickedURL: URL) {
        stopPlaybackInternal()
        releaseSecurityScopedResource()

        let hasAccess = pickedURL.startAccessingSecurityScopedResource()
        if hasAccess {
            activeSecurityURL = pickedURL
        }

        do {
            // Copy into app temporary folder so playback survives file-provider access resets
            let tempDir = FileManager.default.temporaryDirectory
            let localCopyURL = tempDir.appendingPathComponent("mt_beat_\(UUID().uuidString)_\(pickedURL.lastPathComponent)")
            try? FileManager.default.removeItem(at: localCopyURL)
            try FileManager.default.copyItem(at: pickedURL, to: localCopyURL)

            releaseSecurityScopedResource()

            let file = try AVAudioFile(forReading: localCopyURL)
            audioFile = file
            sampleRate = file.processingFormat.sampleRate
            totalFrames = file.length
            seekOffsetFrames = 0
            currentTime = 0.0
            duration = sampleRate > 0 ? Double(totalFrames) / sampleRate : 0.0
            fileName = pickedURL.deletingPathExtension().lastPathComponent
            hasFile = true
            errorMessage = nil

            AudioSessionManager.shared.configurePlaybackSession()
            if !engine.isRunning {
                engine.disconnectNodeInput(timePitch)
                engine.disconnectNodeOutput(playerNode)
                engine.connect(playerNode, to: timePitch, format: file.processingFormat)
                engine.connect(timePitch, to: engine.mainMixerNode, format: file.processingFormat)
                try engine.start()
            }

            playFromFrame(0)
        } catch {
            hasFile = false
            errorMessage = "Không mở được file âm thanh: \(error.localizedDescription)"
        }
    }

    func togglePlayPause() {
        guard let _ = audioFile else { return }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        guard isPlaying else { return }
        updateCurrentTimeFromNode()
        seekOffsetFrames = min(max(AVAudioFramePosition(currentTime * sampleRate), 0), totalFrames)
        playerNode.stop()
        isPlaying = false
        stopProgressTimer()
    }

    func resume() {
        guard audioFile != nil else { return }
        AudioSessionManager.shared.configurePlaybackSession()
        if !engine.isRunning {
            try? engine.start()
        }
        if currentTime >= max(0.0, duration - 0.15) {
            seekOffsetFrames = 0
            currentTime = 0.0
        }
        playFromFrame(seekOffsetFrames)
    }

    func seek(to time: TimeInterval) {
        guard audioFile != nil, sampleRate > 0 else { return }
        let clamped = min(max(time, 0.0), duration)
        let targetFrame = AVAudioFramePosition(clamped * sampleRate)
        let wasPlaying = isPlaying

        playerNode.stop()
        isPlaying = false
        stopProgressTimer()

        seekOffsetFrames = min(max(targetFrame, 0), totalFrames)
        currentTime = clamped

        if wasPlaying {
            playFromFrame(seekOffsetFrames)
        }
    }

    func skip(by seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    func setSemitones(_ value: Double) {
        let snapped = SavedSongsStore.snapSemitones(value)
        semitones = snapped
        timePitch.pitch = Float(snapped * 100.0) // 1 semitone = 100 cents
    }

    func stepSemitones(_ delta: Double) {
        setSemitones(semitones + delta)
    }

    func resetPitch() {
        setSemitones(0.0)
    }

    func setTempo(_ value: Double) {
        let clamped = SavedSongsStore.clampTempo(value)
        tempo = clamped
        timePitch.rate = Float(clamped)
    }

    func resetTempo() {
        setTempo(1.0)
    }

    // MARK: - Private

    private func playFromFrame(_ startFrame: AVAudioFramePosition) {
        guard let file = audioFile else { return }
        let remaining = totalFrames - startFrame
        guard remaining > 0 else {
            isPlaying = false
            seekOffsetFrames = 0
            currentTime = 0
            return
        }

        seekOffsetFrames = startFrame
        playerNode.stop()

        let frameCount = AVAudioFrameCount(remaining)
        playerNode.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: frameCount,
            at: nil
        ) { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if self.isPlaying && self.currentTime >= max(0.0, self.duration - 0.35) {
                    self.isPlaying = false
                    self.stopProgressTimer()
                    self.seekOffsetFrames = 0
                    self.currentTime = 0.0
                }
            }
        }

        if !engine.isRunning {
            try? engine.start()
        }
        playerNode.play()
        isPlaying = true
        startProgressTimer()
    }

    private func stopPlaybackInternal() {
        playerNode.stop()
        isPlaying = false
        stopProgressTimer()
    }

    private func startProgressTimer() {
        stopProgressTimer()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.updateCurrentTimeFromNode()
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func updateCurrentTimeFromNode() {
        guard
            isPlaying,
            sampleRate > 0,
            let nodeTime = playerNode.lastRenderTime,
            let playerTime = playerNode.playerTime(forNodeTime: nodeTime)
        else {
            return
        }
        let elapsedFrames = playerTime.sampleTime
        let totalPlayed = seekOffsetFrames + elapsedFrames
        let t = Double(totalPlayed) / sampleRate
        currentTime = min(max(t, 0.0), duration)
    }

    private func releaseSecurityScopedResource() {
        if let url = activeSecurityURL {
            url.stopAccessingSecurityScopedResource()
            activeSecurityURL = nil
        }
    }
}
