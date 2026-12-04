import SwiftUI

struct MainTabView: View {
    @StateObject private var savedStore = SavedSongsStore()
    @StateObject private var webStore = YouTubeWebStore()
    @StateObject private var localPlayer = LocalAudioPlayerEngine()
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            YouTubeToneView(webStore: webStore)
                .tabItem {
                    Label("YouTube Tone", systemImage: "play.rectangle.fill")
                }
                .tag(0)

            LocalBeatPlayerView(player: localPlayer)
                .tabItem {
                    Label("Nhạc Beat", systemImage: "waveform")
                }
                .tag(1)

            SavedSongsView(store: savedStore) { song in
                webStore.openSong(song)
                selectedTab = 0
            }
            .tabItem {
                Label("Bài Tủ", systemImage: "bookmark.fill")
            }
            .tag(2)
        }
        .tint(Color(red: 0.96, green: 0.62, blue: 0.04))
        .onAppear {
            webStore.savedSongsStore = savedStore
            AudioSessionManager.shared.configurePlaybackSession()
        }
    }
}
