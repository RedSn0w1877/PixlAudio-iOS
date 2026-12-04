import SwiftUI

/// App entry point. Builds the `AppEnvironment` once and hands its stores to the view tree.
@main
struct PixlAudioApp: App {
    /// Only for the orientations of the moment: portrait, landscape too while Cover Flow is up (`InterfaceOrientationLock`).
    @UIApplicationDelegateAdaptor(PixlAppDelegate.self) private var appDelegate
    @State private var environment = AppEnvironment(launch: .current)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        let spotify = environment.spotify
        let cloud = environment.cloud
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(environment.router)
                .environment(environment.library)
                .environment(environment.playback)
                .environment(environment.settings)
                .environment(environment.settings.blocked)
                .environment(environment.accounts)
                .environment(environment.lyrics)
                .environment(environment.theme)
                .environment(environment.youtube.downloads.badges)
                .preferredColorScheme(environment.preferredColorScheme)
                .task { await environment.start() }
                .onOpenURL { url in environment.open(url) }
                // Cloud Studio: catch up and poll while active; ask for a background refresh when leaving.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    // First: heavy work yields the moment the app stops being the one in front, and the clean-exit
                    // marker follows (docs/handoff/2026-10-10-crash-diagnostics.md).
                    environment.health.scenePhaseChanged(phase)
                    switch phase {
                    case .active:
                        cloud.resume()
                        // The brain's once-a-day search for new music, when iOS has not granted its own task.
                        environment.brain.sceneBecameActive()
                    case .background:
                        environment.brain.sceneLeft()
                        cloud.didEnterBackground()
                        environment.home.history.flush()
                        // Partly cached songs keep no file open while the app is away (reopened on the next read).
                        if let cache = environment.youtube.cache { Task { await cache.closeAllHandles() } }
                    default: break
                    }
                }
        }
        // Stage 12: Spotify library refresh in the background (BGAppRefreshTask, scheduled after sign-in / each run).
        .backgroundTask(.appRefresh(SpotifyService.backgroundTaskIdentifier)) {
            await spotify.backgroundRefresh()
        }
        // Cloud Studio: results while jobs are in flight (BGAppRefresh, scheduled only then), and the wake iOS gives
        // when the background transfer session finishes uploads or downloads (design §7.4).
        .backgroundTask(.appRefresh(CloudBackground.refreshIdentifier)) {
            await cloud.backgroundRefresh()
        }
        .backgroundTask(.urlSession(CloudTransfers.sessionIdentifier)) {
            await cloud.transferSessionWake()
        }
    }
}
