import SwiftUI
import UIKit

// Turning the phone with Cover Flow (Android: turning a phone to landscape on Library opens it, like the iPod; opened
// that way, turning back to portrait closes it). The app is portrait only, except while Cover Flow is up: then it may
// turn either way. Library watches the device's own orientation (it never turns itself) and opens Cover Flow on the
// turn to landscape.

/// Which orientations the app allows right now (read by `PixlAppDelegate`). Portrait, except under Cover Flow.
enum InterfaceOrientationLock {
    private(set) static var mask: UIInterfaceOrientationMask = .portrait

    /// Cover Flow appeared: allow landscape, and turn there when it was opened by turning the phone.
    static func coverFlowAppeared(rotated: Bool) {
        apply(.allButUpsideDown, prefer: rotated ? landscapeOfDevice() : nil)
    }

    /// Cover Flow went away: back to portrait.
    static func coverFlowDisappeared() {
        apply(.portrait, prefer: .portrait)
    }

    private static func apply(_ newMask: UIInterfaceOrientationMask, prefer: UIInterfaceOrientationMask?) {
        mask = newMask
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        for window in scene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            var presented = window.rootViewController?.presentedViewController
            while let controller = presented {
                controller.setNeedsUpdateOfSupportedInterfaceOrientations()
                presented = controller.presentedViewController
            }
        }
        if let prefer {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: prefer)) { _ in }
        }
    }

    /// The landscape side the phone is held on (the interface turns the opposite way to the device).
    private static func landscapeOfDevice() -> UIInterfaceOrientationMask {
        UIDevice.current.orientation == .landscapeRight ? .landscapeLeft : .landscapeRight
    }
}

/// The app delegate, for one thing only: the orientations of the moment (`InterfaceOrientationLock`).
final class PixlAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        InterfaceOrientationLock.mask
    }
}

/// Library's side: the device turning to landscape (Android `LibraryScreen`'s `LaunchedEffect(libraryLandscape)`).
/// Only the turn itself counts (not a phone that is already on its side when Library appears).
private struct CoverFlowRotationWatcher: ViewModifier {
    let isEligible: () -> Bool
    let open: () -> Void

    @State private var lastLandscape = UIDevice.current.orientation.isLandscape

    func body(content: Content) -> some View {
        content
            .onAppear {
                UIDevice.current.beginGeneratingDeviceOrientationNotifications()
                lastLandscape = UIDevice.current.orientation.isLandscape
            }
            .onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                let orientation = UIDevice.current.orientation
                // Face up / down and unknown keep the last answer.
                guard orientation.isLandscape || orientation.isPortrait else { return }
                let landscape = orientation.isLandscape
                let turned = landscape && !lastLandscape
                lastLandscape = landscape
                if turned && UIDevice.current.userInterfaceIdiom == .phone && isEligible() { open() }
            }
    }
}

extension View {
    /// Opens Cover Flow when the phone turns to landscape while `isEligible()` (Library on screen, nothing over it).
    func opensCoverFlowOnRotation(isEligible: @escaping () -> Bool, open: @escaping () -> Void) -> some View {
        modifier(CoverFlowRotationWatcher(isEligible: isEligible, open: open))
    }
}

/// A finger on the inline Cover Flow (Library > Albums): Library's pager stays still until it lifts, so a drag moves the
/// covers and not the tabs (Android: the carousel consumes the drag after touch slop). Swipes on the title, the
/// scrubber row or the tab pill still change tabs.
@Observable
final class CoverFlowPagerHold {
    var held = false
}

/// Reads `CoverFlowPagerHold` here only, so a touch re-runs this modifier and not Library's body.
struct CoverFlowPagerHoldModifier: ViewModifier {
    let hold: CoverFlowPagerHold

    func body(content: Content) -> some View {
        content.scrollDisabled(hold.held)
    }
}
