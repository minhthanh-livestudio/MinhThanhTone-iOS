import SwiftUI
import UniformTypeIdentifiers

struct LocalBeatPlayerView: View {
    @ObservedObject var player: LocalAudioPlayerEngine
    @State private var isImporterPresented: Bool = false
    @State private var isScrubbing: Bool = false
    @State private var scrubTime: TimeInterval = 0.0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Header card
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("PHÒNG THU NHẠC BEAT GỐC")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(.cyan)
                            Text(player.fileName)
                                .font(.headline.weight(.bold))
                                .foregroundColor(.white)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 36))
                            .foregroundColor(Color(red: 0.96, green: 0.62, blue: 0.04))
                    }

                    Button {
                        isImporterPresented = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                            Text("Chọn file Beat / Nhạc từ iPhone (.mp3, .m4a, .wav)")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(red: 0.96, green: 0.62, blue: 0.04))
                        )
                        .foregroundColor(.black)
                    }
                    .buttonStyle(.plain)

                    if let err = player.errorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(red: 0.11, green: 0.13, blue: 0.19))
                )

                // Seek & Transport Controls
                VStack(spacing: 14) {
                    Slider(
                        value: Binding(
                            get: { isScrubbing ? scrubTime : player.currentTime },
                            set: { newVal in
                                scrubTime = newVal
                            }
                        ),
                        in: 0...max(player.duration, 1.0),
                        onEditingChanged: { editing in
                            if editing {
                                scrubTime = player.currentTime
                                isScrubbing = true
                            } else {
                                isScrubbing = false
                                player.seek(to: scrubTime)
                            }
                        }
                    )
                    .disabled(!player.hasFile)
                    .tint(Color(red: 0.96, green: 0.62, blue: 0.04))

                    HStack {
                        Text(formatTime(isScrubbing ? scrubTime : player.currentTime))
                        Spacer()
                        Text(formatTime(player.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.white.opacity(0.7))

                    HStack(spacing: 28) {
                        Button {
                            player.skip(by: -10)
                        } label: {
                            Image(systemName: "gobackward.10")
                                .font(.title2)
                                .foregroundColor(player.hasFile ? .white : .white.opacity(0.3))
                        }
                        .disabled(!player.hasFile)

                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 56))
                                .foregroundColor(player.hasFile ? Color(red: 0.96, green: 0.62, blue: 0.04) : .gray)
                        }
                        .disabled(!player.hasFile)

                        Button {
                            player.skip(by: 10)
                        } label: {
                            Image(systemName: "goforward.10")
                                .font(.title2)
                                .foregroundColor(player.hasFile ? .white : .white.opacity(0.3))
                        }
                        .disabled(!player.hasFile)
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(red: 0.11, green: 0.13, blue: 0.19))
                )

                // Pitch & Tempo Deck powered by AVAudioUnitTimePitch
                PitchControlDeckView(
                    semitones: player.semitones,
                    tempo: player.tempo,
                    onSetSemitones: player.setSemitones,
                    onStepSemitones: player.stepSemitones,
                    onResetPitch: player.resetPitch,
                    onSetTempo: player.setTempo,
                    onResetTempo: player.resetTempo
                )

                Text("Dùng bộ xử lý âm thanh gốc Apple AVAudioUnitTimePitch — giữ nguyên tốc độ, chạy nền khi tắt màn hình.")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(14)
        }
        .background(Color(red: 0.06, green: 0.07, blue: 0.11).ignoresSafeArea())
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                player.loadFile(from: first)
            }
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
