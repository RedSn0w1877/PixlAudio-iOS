import XCTest

/// Listen Party (2026-12-27) on made-up phones: nothing open, a party that just ended, hosting (someone asking, the code),
/// a guest with the timing slider, and its settings page. Tag the commit message with `[shots:ListenPartyScreenshotTests]`.
@MainActor
final class ListenPartyScreenshotTests: XCTestCase {
    func testIdleLight() throws { try capture("listenParty", "light", shows: "listenParty.start") }
    func testIdleDark() throws { try capture("listenParty", "dark", shows: "listenParty.start") }
    func testEndedLight() throws { try capture("listenParty.ended", "light", shows: "listenParty.note") }
    func testHostLight() throws { try capture("listenParty.host", "light", shows: "listenParty.letIn", scrolled: true) }
    func testHostDark() throws { try capture("listenParty.host", "dark", shows: "listenParty.letIn", scrolled: true) }
    func testInvitedLight() throws { try capture("listenParty.invited", "light", shows: "listenParty.invited.join") }
    func testGuestLight() throws { try capture("listenParty.guest", "light", shows: "listenParty.echo", opens: "listenParty.timing", scrolled: true) }
    func testGuestDark() throws { try capture("listenParty.guest", "dark", shows: "listenParty.echo", opens: "listenParty.timing", scrolled: true) }

    /// The ways in (2026-12-30): Home's card and the player's button both open the screen with one tap.
    func testHomeCardOpensTheScreen() { opensWithOneTap(from: "home", button: "home.listenParty") }
    func testPlayerButtonOpensTheScreen() { opensWithOneTap(from: "nowPlaying", button: "player.listenParty") }

    private func opensWithOneTap(from screen: String, button: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", screen, "-appearance", "light"]
        app.launch()
        let entry = element(app, button)
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "\(button) is missing on \(screen)")
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "\(screen)-with-party-entry")
        entry.tap()
        XCTAssertTrue(element(app, "listenParty.start").waitForExistence(timeout: 10), "\(button) did not open Listen Party")
        app.terminate()
    }

    func testSettingsLight() throws {
        try capture("settingsCategory.listen_party", "light", ready: "screen.settingsCategory.listen_party", shows: "settings.listenParty.open")
    }

    func testSettingsDark() throws {
        try capture("settingsCategory.listen_party", "dark", ready: "screen.settingsCategory.listen_party", shows: "settings.listenParty.open")
    }

    /// `opens`: what a tap on `shows` brings up.
    private func capture(_ screen: String, _ appearance: String, ready: String = "screen.listenParty", shows: String,
                         opens: String? = nil, scrolled: Bool = false) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", screen, "-appearance", appearance]
        app.launch()
        XCTAssertTrue(element(app, ready).waitForExistence(timeout: 20), "\(ready) did not appear")
        XCTAssertTrue(element(app, shows).waitForExistence(timeout: 10), "\(shows) is missing")
        Thread.sleep(forTimeInterval: 2.0)
        let window = app.windows.firstMatch.frame
        for control in app.buttons.allElementsBoundByIndex where control.identifier.hasPrefix("listenParty.") && !control.frame.isEmpty {
            XCTAssertGreaterThanOrEqual(control.frame.minX, window.minX, "\(control.identifier) sticks out on the left")
            XCTAssertLessThanOrEqual(control.frame.maxX, window.maxX, "\(control.identifier) sticks out on the right")
            XCTAssertGreaterThanOrEqual(control.frame.height, 34, "\(control.identifier) is squeezed")
        }
        attach(app, "\(screen)-\(appearance)")
        if let opens {
            element(app, shows).tap()
            XCTAssertTrue(element(app, opens).waitForExistence(timeout: 5), "\(shows) did not open \(opens)")
        }
        if scrolled {
            app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 1.0)
            attach(app, "\(screen)-bottom-\(appearance)")
        }
        app.terminate()
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
