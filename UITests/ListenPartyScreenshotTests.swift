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
    func testGuestLight() throws { try capture("listenParty.guest", "light", shows: "listenParty.timing", scrolled: true) }
    func testGuestDark() throws { try capture("listenParty.guest", "dark", shows: "listenParty.timing", scrolled: true) }

    func testSettingsLight() throws {
        try capture("settingsCategory.listen_party", "light", ready: "screen.settingsCategory.listen_party", shows: "settings.listenParty.open")
    }

    func testSettingsDark() throws {
        try capture("settingsCategory.listen_party", "dark", ready: "screen.settingsCategory.listen_party", shows: "settings.listenParty.open")
    }

    private func capture(_ screen: String, _ appearance: String, ready: String = "screen.listenParty", shows: String,
                         scrolled: Bool = false) throws {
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
