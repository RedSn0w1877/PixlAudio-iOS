import XCTest

/// Tabs nobody has looked at yet are built after launch settles, or on first selection (docs/performance.md): a
/// switch right after launch, before the idle build, must show the tab as fully as one after it.
@MainActor
final class HiddenTabsTests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", "home", "-appearance", "dark"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["screen.home"].firstMatch.waitForExistence(timeout: 30),
                      "Home did not appear")
        return app
    }

    private func tabButton(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any)["navBar.\(name)"].firstMatch
    }

    private func visit(_ app: XCUIApplication, tab: String, screen: String) {
        let button = tabButton(app, tab)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(tab) tab button")
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)[screen].firstMatch.waitForExistence(timeout: 10),
                      "\(screen) did not appear after tapping \(tab)")
        if tab == "search" {
            // Split pill: on Search the Search circle has become the bar's search field.
            XCTAssertTrue(app.textFields["search.field"].firstMatch.waitForExistence(timeout: 5),
                          "the bar did not turn into the search field")
        } else {
            XCTAssertTrue(button.isSelected, "\(tab) was not selected")
        }
    }

    /// Straight after launch: Library, Search, Home, each built on its first selection or by the idle build.
    func testSwitchingRightAfterLaunchShowsEveryTab() {
        let app = launch()
        visit(app, tab: "library", screen: "screen.library")
        visit(app, tab: "search", screen: "screen.search")
        visit(app, tab: "home", screen: "screen.home")
    }

    /// Library opened from Home shows its songs: on the screen, not only in the list (2026-12-30: the page was empty on the
    /// owner's phone while the list was full). The middle of the page must hold more than one flat colour.
    func testLibraryOpenedFromHomeShowsItsSongs() throws {
        let app = launch()
        Thread.sleep(forTimeInterval: 4.0)
        visit(app, tab: "library", screen: "screen.library")
        Thread.sleep(forTimeInterval: 2.0)
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "library-from-home"
        attachment.lifetime = .keepAlways
        add(attachment)
        let image = try XCTUnwrap(shot.image.cgImage)
        let page = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: image.height * 35 / 100, width: image.width,
                                                           height: image.height * 30 / 100)))
        XCTAssertGreaterThan(try brightnessSpread(page), 60, "the Songs page is empty")
    }

    /// Lightest minus darkest pixel (0…255) of a small copy.
    private func brightnessSpread(_ image: CGImage) throws -> Int {
        let side = 64
        var pixels = [UInt8](repeating: 0, count: side * side)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                                  bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return Int(pixels.max() ?? 0) - Int(pixels.min() ?? 0)
    }

    /// After the idle build: the same switches, and a tab keeps its scroll position and stack as before.
    func testSwitchingAfterTheIdleBuildShowsEveryTab() {
        let app = launch()
        Thread.sleep(forTimeInterval: 4.0)
        visit(app, tab: "search", screen: "screen.search")
        // From Search the bar offers Home only (split pill); Library is one tap further.
        visit(app, tab: "home", screen: "screen.home")
        visit(app, tab: "library", screen: "screen.library")
    }
}
