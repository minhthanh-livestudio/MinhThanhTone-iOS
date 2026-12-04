import AVFoundation
import Foundation

final class AudioSessionManager {
    static let shared = AudioSessionManager()

    private var interruptionObserver: NSObjectProtocol?

    private init() {
        registerInterruptionObserver()
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func configurePlaybackSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // Keep options empty: .playback inherently supports background audio, Silent switch override,
            // AirPlay, and Bluetooth A2DP speakers/headphones without extra category options (avoiding OSStatus -50).
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("[AudioSessionManager] Failed to configure audio session: \(error.localizedDescription)")
        }
    }

    private func registerInterruptionObserver() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard
                let userInfo = notification.userInfo,
                let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: typeValue)
            else {
                return
            }

            if type == .ended {
                self?.configurePlaybackSession()
            }
        }
    }
}
