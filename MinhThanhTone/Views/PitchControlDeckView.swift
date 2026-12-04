import SwiftUI

struct PitchControlDeckView: View {
    let semitones: Double
    let tempo: Double
    let onSetSemitones: (Double) -> Void
    let onStepSemitones: (Double) -> Void
    let onResetPitch: () -> Void
    let onSetTempo: (Double) -> Void
    let onResetTempo: () -> Void

    @State private var showTempoRow: Bool = false

    private var toneColor: Color {
        if abs(semitones) < 0.001 {
            return Color(red: 0.20, green: 0.85, blue: 0.68)
        }
        return semitones > 0
            ? Color(red: 0.96, green: 0.62, blue: 0.04)
            : Color(red: 0.22, green: 0.78, blue: 0.98)
    }

    var body: some View {
        VStack(spacing: 10) {
            // Top Tone Display + Tempo Toggle
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TONE NHẠC HIỆN TẠI")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.6))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(SavedSongsStore.formatSemitones(semitones))
                            .font(.title3.weight(.bold))
                            .foregroundColor(toneColor)
                        Text("bán cung (\(Int((semitones * 100).rounded())) cents)")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.65))
                    }
                }

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showTempoRow.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "metronome")
                            .font(.caption)
                        Text(String(format: "%.2fx", tempo))
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(showTempoRow ? Color.cyan.opacity(0.22) : Color.white.opacity(0.08))
                    )
                    .foregroundColor(showTempoRow ? .cyan : .white.opacity(0.9))
                }
                .buttonStyle(.plain)
            }

            // 5 Quick Step Buttons: -1 | -0.5 | Gốc (0) | +0.5 | +1
            HStack(spacing: 8) {
                stepButton(title: "-1", delta: -1.0)
                stepButton(title: "-0.5", delta: -0.5)

                Button(action: onResetPitch) {
                    Text("Gốc (0)")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(abs(semitones) < 0.001 ? Color.white.opacity(0.22) : Color.white.opacity(0.10))
                        )
                        .foregroundColor(.white)
                }
                .buttonStyle(.plain)

                stepButton(title: "+0.5", delta: 0.5)
                stepButton(title: "+1", delta: 1.0)
            }

            // Smooth Slider (-12 to +12, step 0.5)
            HStack(spacing: 8) {
                Text("-12")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.white.opacity(0.55))

                Slider(
                    value: Binding(
                        get: { semitones },
                        set: { onSetSemitones($0) }
                    ),
                    in: -12.0...12.0,
                    step: 0.5
                )
                .tint(toneColor)

                Text("+12")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.white.opacity(0.55))
            }

            // Optional Tempo Row (0.50x to 1.50x)
            if showTempoRow {
                VStack(spacing: 6) {
                    Divider().background(Color.white.opacity(0.12))
                    HStack {
                        Text(String(format: "Tốc độ (Tempo): %.2fx", tempo))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.cyan)
                        Spacer()
                        Button("Mặc định 1.0x", action: onResetTempo)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.10))
                            .cornerRadius(6)
                            .buttonStyle(.plain)
                    }
                    HStack(spacing: 8) {
                        Text("0.5x")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.55))
                        Slider(
                            value: Binding(
                                get: { tempo },
                                set: { onSetTempo($0) }
                            ),
                            in: 0.50...1.50,
                            step: 0.05
                        )
                        .tint(.cyan)
                        Text("1.5x")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(red: 0.11, green: 0.13, blue: 0.19))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func stepButton(title: String, delta: Double) -> some View {
        let isPositive = delta > 0
        let accent = isPositive
            ? Color(red: 0.96, green: 0.62, blue: 0.04)
            : Color(red: 0.22, green: 0.78, blue: 0.98)

        return Button {
            onStepSemitones(delta)
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(accent.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(accent.opacity(0.45), lineWidth: 1)
                        )
                )
                .foregroundColor(accent)
        }
        .buttonStyle(.plain)
    }
}
