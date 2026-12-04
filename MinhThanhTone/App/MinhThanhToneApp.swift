import SwiftUI

@main
struct MinhThanhToneApp: App {
    init() {
        AudioSessionManager.shared.configurePlaybackSession()
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .preferredColorScheme(.dark)
        }
    }
}
