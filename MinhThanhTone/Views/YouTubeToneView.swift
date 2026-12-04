import SwiftUI
import WebKit

private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct YouTubeToneView: View {
    @ObservedObject var webStore: YouTubeWebStore
    @State private var searchText: String = ""
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            // Top Navigation & Search Bar
            HStack(spacing: 8) {
                Button(action: webStore.goBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 34)
                }
                .disabled(!webStore.canGoBack)
                .foregroundColor(webStore.canGoBack ? .white : .white.opacity(0.3))

                Button(action: webStore.goForward) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 28, height: 34)
                }
                .disabled(!webStore.canGoForward)
                .foregroundColor(webStore.canGoForward ? .white : .white.opacity(0.3))

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.5))

                    TextField("Tìm bài hát karaoke hoặc dán link...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .focused($isSearchFocused)
                        .onSubmit {
                            submitSearch()
                        }

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.5))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.10))
                )

                Button(action: webStore.reload) {
                    Image(systemName: webStore.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 30, height: 34)
                        .foregroundColor(.white.opacity(0.9))
                }

                Menu {
                    Button {
                        webStore.loadHome()
                    } label: {
                        Label("Trang chủ YouTube", systemImage: "house")
                    }

                    Button {
                        webStore.toggleCompatibilityMode()
                    } label: {
                        Label(
                            webStore.isDesktopMode ? "Tắt chế độ MSE Desktop" : "Bật chế độ MSE Tương thích",
                            systemImage: "waveform.badge.magnifyingglass"
                        )
                    }

                    Button {
                        webStore.unlockAudio()
                    } label: {
                        Label("Kích hoạt lại bộ xử lý âm thanh", systemImage: "speaker.wave.3")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18))
                        .frame(width: 32, height: 34)
                        .foregroundColor(Color(red: 0.96, green: 0.62, blue: 0.04))
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)

            // Embedded YouTube Player
            ZStack(alignment: .top) {
                WebViewContainer(webView: webStore.webView)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                if let banner = webStore.statusBanner {
                    Text(banner)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.96, green: 0.62, blue: 0.04))
                        )
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 8)

            // Live Signal Status + Save Key Button
            HStack(spacing: 8) {
                Circle()
                    .fill(signalColor)
                    .frame(width: 9, height: 9)

                Text(webStore.currentVideoTitle)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)

                Spacer()

                Button(action: webStore.saveCurrentSongTone) {
                    HStack(spacing: 4) {
                        Image(systemName: "bookmark.fill")
                            .font(.caption2)
                        Text("Lưu Tone")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.20))
                    )
                    .foregroundColor(Color(red: 0.96, green: 0.62, blue: 0.04))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)

            // Real-time Pitch & Tempo Deck
            PitchControlDeckView(
                semitones: webStore.semitones,
                tempo: webStore.tempo,
                onSetSemitones: webStore.setSemitones,
                onStepSemitones: webStore.stepSemitones,
                onResetPitch: webStore.resetPitch,
                onSetTempo: webStore.setTempo,
                onResetTempo: webStore.resetTempo
            )
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
        .background(Color(red: 0.06, green: 0.07, blue: 0.11).ignoresSafeArea())
    }

    private var signalColor: Color {
        if !webStore.isHooked {
            return .gray
        }
        if webStore.isPaused {
            return .yellow
        }
        return webStore.rmsLevel > 0.002 ? .green : .orange
    }

    private func submitSearch() {
        isSearchFocused = false
        webStore.loadSearchOrURL(searchText)
    }
}
