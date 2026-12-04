import Combine
import Foundation
import WebKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

final class YouTubeWebStore: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    @Published var semitones: Double = 0.0
    @Published var tempo: Double = 1.0
    @Published var currentURLString: String = "https://m.youtube.com"
    @Published var currentVideoId: String = ""
    @Published var currentVideoTitle: String = "YouTube Karaoke"
    @Published var rmsLevel: Double = 0.0
    @Published var isHooked: Bool = false
    @Published var isPaused: Bool = true
    @Published var isDesktopMode: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var statusBanner: String?

    let webView: WKWebView
    weak var savedSongsStore: SavedSongsStore?

    private var lastAutoAppliedVideoId: String = ""
    private var bannerResetWorkItem: DispatchWorkItem?
    private let mobileHomeURL = URL(string: "https://m.youtube.com")!
    private let desktopHomeURL = URL(string: "https://www.youtube.com")!
    private let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true

        let contentController = WKUserContentController()
        let scriptSource = Self.loadPitchEngineScript()
        if !scriptSource.isEmpty {
            let startScript = WKUserScript(
                source: scriptSource,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            let endScript = WKUserScript(
                source: scriptSource,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: false
            )
            contentController.addUserScript(startScript)
            contentController.addUserScript(endScript)
        }
        config.userContentController = contentController

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        self.webView = wv

        super.init()

        contentController.add(WeakScriptMessageHandler(self), name: "mtBridge")
        wv.navigationDelegate = self
        wv.load(URLRequest(url: mobileHomeURL))
    }

    func setSemitones(_ value: Double) {
        let snapped = SavedSongsStore.snapSemitones(value)
        semitones = snapped
        AudioSessionManager.shared.configurePlaybackSession()
        evaluatePitchJS()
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
        evaluateTempoJS()
    }

    func resetTempo() {
        setTempo(1.0)
    }

    func unlockAudio() {
        AudioSessionManager.shared.configurePlaybackSession()
        webView.evaluateJavaScript("window.MTKaraokePitch && window.MTKaraokePitch.unlockAudio();", completionHandler: nil)
    }

    func loadSearchOrURL(_ input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let directURL = parseYouTubeOrWebURL(from: trimmed) {
            webView.load(URLRequest(url: directURL))
            return
        }

        let queryWithKaraoke = trimmed.lowercased().contains("karaoke") ? trimmed : "\(trimmed) karaoke"
        let encoded = queryWithKaraoke.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let host = isDesktopMode ? "https://www.youtube.com" : "https://m.youtube.com"
        if let searchURL = URL(string: "\(host)/results?search_query=\(encoded)") {
            webView.load(URLRequest(url: searchURL))
        }
    }

    func loadHome() {
        let target = isDesktopMode ? desktopHomeURL : mobileHomeURL
        webView.load(URLRequest(url: target))
    }

    func openSong(_ song: SavedSong) {
        lastAutoAppliedVideoId = song.id
        setSemitones(song.semitones)
        setTempo(song.tempo)
        if let url = URL(string: song.url) {
            webView.load(URLRequest(url: url))
        } else if let fallback = URL(string: "https://m.youtube.com/watch?v=\(song.id)") {
            webView.load(URLRequest(url: fallback))
        }
        showBanner("Đã mở \(song.title) (\(SavedSongsStore.formatSemitones(song.semitones)) tone)")
    }

    func saveCurrentSongTone() {
        guard !currentVideoId.isEmpty else {
            showBanner("Hãy mở một video YouTube trước khi lưu tone")
            return
        }
        savedSongsStore?.saveOrUpdate(
            videoId: currentVideoId,
            title: currentVideoTitle,
            url: currentURLString,
            semitones: semitones,
            tempo: tempo
        )
        showBanner("Đã lưu tone \(SavedSongsStore.formatSemitones(semitones)) cho bài này")
    }

    func toggleCompatibilityMode() {
        isDesktopMode.toggle()
        webView.customUserAgent = isDesktopMode ? desktopUserAgent : nil
        if !currentVideoId.isEmpty {
            let host = isDesktopMode ? "https://www.youtube.com" : "https://m.youtube.com"
            if let url = URL(string: "\(host)/watch?v=\(currentVideoId)") {
                webView.load(URLRequest(url: url))
            }
        } else {
            loadHome()
        }
        showBanner(isDesktopMode ? "Đã bật chế độ YouTube Desktop (MSE)" : "Đã chuyển về YouTube Mobile")
    }

    func goBack() {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward() {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func reload() {
        webView.reload()
    }

    func showBanner(_ text: String) {
        bannerResetWorkItem?.cancel()
        statusBanner = text
        let item = DispatchWorkItem { [weak self] in
            self?.statusBanner = nil
        }
        bannerResetWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: item)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        updateNavState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        updateNavState()
        evaluatePitchJS()
        evaluateTempoJS()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        updateNavState()
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == "mtBridge", let body = message.body as? [String: Any] else {
            return
        }

        let videoId = (body["videoId"] as? String) ?? ""
        let title = (body["title"] as? String) ?? ""
        let url = (body["url"] as? String) ?? ""
        let rms = (body["rms"] as? Double) ?? 0.0
        let hooked = (body["hooked"] as? Bool) ?? false
        let paused = (body["paused"] as? Bool) ?? true

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if !url.isEmpty { self.currentURLString = url }
            if !title.isEmpty { self.currentVideoTitle = title }
            self.rmsLevel = rms
            self.isHooked = hooked
            self.isPaused = paused
            self.updateNavState()

            if videoId != self.currentVideoId {
                self.currentVideoId = videoId
                if !videoId.isEmpty && videoId != self.lastAutoAppliedVideoId {
                    self.lastAutoAppliedVideoId = videoId
                    if let saved = self.savedSongsStore?.song(forVideoId: videoId) {
                        self.setSemitones(saved.semitones)
                        self.setTempo(saved.tempo)
                        self.showBanner("Đã tự nạp tone \(SavedSongsStore.formatSemitones(saved.semitones)) đã lưu")
                    } else {
                        self.evaluatePitchJS()
                        self.evaluateTempoJS()
                    }
                }
            }
        }
    }

    // MARK: - Private helpers

    private func evaluatePitchJS() {
        let js = String(format: "window.MTKaraokePitch && window.MTKaraokePitch.setSemitones(%.2f);", semitones)
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func evaluateTempoJS() {
        let js = String(format: "window.MTKaraokePitch && window.MTKaraokePitch.setTempo(%.2f);", tempo)
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func updateNavState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    private func parseYouTubeOrWebURL(from raw: String) -> URL? {
        if raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") {
            return URL(string: raw)
        }
        if raw.contains("youtube.com/") || raw.contains("youtu.be/") {
            return URL(string: "https://\(raw)")
        }
        return nil
    }

    private static func loadPitchEngineScript() -> String {
        guard let url = Bundle.main.url(forResource: "PitchEngine", withExtension: "js") else {
            return ""
        }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
