import XCTest

/// Stage 7d screenshots: the main settings list and every category in light and dark (compare with
/// docs/design-refs/pp_set.png), plus the settings sub-screens. Each test launches straight into its screen
/// (`-uiTest -screen <id> -appearance <mode>`), waits for `screen.<id>`, and attaches `<id>-<mode>`.
@MainActor
final class SettingsScreenshotTests: XCTestCase {
    // MARK: Main list + categories (light and dark)

    func testSettingsDark() throws { try capture("settings", "dark") }
    func testLibraryCategoryLight() throws { try capture("settingsCategory.library", "light") }
    func testLibraryCategoryDark() throws { try capture("settingsCategory.library", "dark") }
    func testAppearanceCategoryLight() throws { try capture("settingsCategory.appearance", "light") }
    func testAppearanceCategoryDark() throws { try capture("settingsCategory.appearance", "dark") }
    func testPlaybackCategoryLight() throws { try capture("settingsCategory.playback", "light") }
    func testPlaybackCategoryDark() throws { try capture("settingsCategory.playback", "dark") }
    func testEqualizerCategoryLight() throws { try capture("settingsCategory.equalizer", "light") }
    func testEqualizerCategoryDark() throws { try capture("settingsCategory.equalizer", "dark") }
    func testBehaviorCategoryLight() throws { try capture("settingsCategory.behavior", "light") }
    func testBehaviorCategoryDark() throws { try capture("settingsCategory.behavior", "dark") }
    /// The Lyrics and Sing categories (2026-10-22 settings reorganisation).
    func testLyricsCategoryLight() throws { try capture("settingsCategory.lyrics", "light") }
    func testLyricsCategoryDark() throws { try capture("settingsCategory.lyrics", "dark") }
    func testSingCategoryLight() throws { try capture("settingsCategory.sing", "light") }
    func testSingCategoryDark() throws { try capture("settingsCategory.sing", "dark") }
    /// "Prepare songs ahead in the cloud" switched on: the monthly budget with its "About N songs a month" caption (and,
    /// in developer mode, which the UI tests start with, the daily cap and "Why these songs" in Advanced).
    func testSingCategoryPrepareAheadLight() throws {
        try capture("settingsCategory.sing", "light", suffix: "-prepareAhead", interact: Self.switchOnPrepareAhead)
    }
    func testSingCategoryPrepareAheadDark() throws {
        try capture("settingsCategory.sing", "dark", suffix: "-prepareAhead", interact: Self.switchOnPrepareAhead)
    }
    func testAICategoryLight() throws { try capture("settingsCategory.ai", "light") }
    func testAICategoryDark() throws { try capture("settingsCategory.ai", "dark") }
    /// AI features with the optional cloud assistant switched on (Gemini, the demo key): the on-device row, then the
    /// cloud switch, provider picker and sign-in. Scrolled to them: they sit in the Advanced block, below the two
    /// cards, so the unscrolled shot looked the same as the on-device one.
    func testAICategoryCloudLight() throws {
        try capture("settingsCategory.ai.cloud", "light", ready: "screen.settingsCategory.ai", suffix: "",
                    interact: Self.scrollToAssistant)
    }
    func testAICategoryCloudDark() throws {
        try capture("settingsCategory.ai.cloud", "dark", ready: "screen.settingsCategory.ai", suffix: "",
                    interact: Self.scrollToAssistant)
    }
    /// "Use downloaded AI model" on, the model downloading (42 %): the switch, the progress bar and Cancel.
    func testAICategoryLocalModelDownloadingLight() throws {
        try capture("settingsCategory.ai.localModel", "light", ready: "screen.settingsCategory.ai",
                    suffix: "", interact: Self.scrollToLocalModel)
    }
    func testAICategoryLocalModelDownloadingDark() throws {
        try capture("settingsCategory.ai.localModel", "dark", ready: "screen.settingsCategory.ai",
                    suffix: "", interact: Self.scrollToLocalModel)
    }
    /// The model downloaded: its size on the phone and Delete; the system model's row says it isn't in use.
    func testAICategoryLocalModelReadyLight() throws {
        try capture("settingsCategory.ai.localModelReady", "light", ready: "screen.settingsCategory.ai",
                    suffix: "", interact: Self.scrollToLocalModel)
    }
    func testAICategoryLocalModelReadyDark() throws {
        try capture("settingsCategory.ai.localModelReady", "dark", ready: "screen.settingsCategory.ai",
                    suffix: "", interact: Self.scrollToLocalModel)
    }

    /// Turns "Prepare songs ahead in the cloud" on (its switch sits at the row's trailing end; the row is one combined
    /// element) and waits for the monthly budget that comes with it.
    private static func switchOnPrepareAhead(_ app: XCUIApplication) {
        let toggle = app.descendants(matching: .any)["settings.switch.Prepare songs ahead in the cloud"].firstMatch
        // The page's ready id appears as the push starts; a tap during the push (or while a swipe still glides) is
        // dropped, so let it settle first, as the Developer mode test does. The row sits mid-page on every phone.
        Thread.sleep(forTimeInterval: 1.5)
        for _ in 0..<5 where !(toggle.exists && toggle.isHittable) {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1.0)
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the Prepare songs ahead switch is missing")
        let before = "\(toggle.value ?? "nil") at \(toggle.frame)"
        // The row is one combined element, but its system switch is still a child element: tap that, at its centre
        // (a tap at 93 % of the row's width left it off on CI, run 47322377841).
        let control = toggle.switches.firstMatch
        let target = control.exists ? control : toggle
        if control.exists { control.tap() } else { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        // A quick synthesized tap (0.05 s) left the Liquid Glass switch off on CI (runs 47322377841, 47335872650);
        // a finger also turns it on by sliding its knob, and by a longer press.
        Thread.sleep(forTimeInterval: 1.5)
        if (target.value as? String) == "0" {
            let knob = control.exists ? control.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
                : toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.5))
            knob.press(forDuration: 0.15, thenDragTo: knob.withOffset(CGVector(dx: 40, dy: 0)))
            Thread.sleep(forTimeInterval: 1.5)
        }
        if (target.value as? String) == "0" {
            (control.exists ? control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                : toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))).press(forDuration: 0.4)
        }
        let predicate = NSPredicate(format: "identifier == %@ OR label CONTAINS[c] %@",
                                    "settings.slider.Monthly budget", "Monthly budget")
        let budget = app.descendants(matching: .any).matching(predicate).firstMatch
        let shown = budget.waitForExistence(timeout: 8)
        if !shown {
            // What CI can't show otherwise: the page and its accessibility tree at the failure.
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "singPrepareAhead-failed"
            shot.lifetime = .keepAlways
            XCTContext.runActivity(named: "diagnostics") { $0.add(shot) }
            let tree = XCTAttachment(string: "switch before the tap: \(before), after: \(toggle.value ?? "nil")\n\n"
                                     + app.debugDescription)
            tree.name = "singPrepareAhead-tree"
            tree.lifetime = .keepAlways
            XCTContext.runActivity(named: "diagnostics tree") { $0.add(tree) }
        }
        XCTAssertTrue(shown, "the Monthly budget did not appear after turning the switch on (switch \(before) -> "
                      + "\(toggle.value ?? "nil"))")
    }

    /// Scrolls until the whole downloaded model's row is above the mini player (it sits in the Advanced block, under
    /// the music intelligence card and the personality): short drags along the leading margin, so a drag never starts
    /// on a switch or the discovery slider.
    private static func scrollToLocalModel(_ app: XCUIApplication) {
        let row = app.descendants(matching: .any)["settings.ai.localModel"].firstMatch
        let limit = app.windows.firstMatch.frame.maxY - 130
        for _ in 0..<12 {
            if row.exists && row.frame.maxY <= limit { break }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(row.exists, "the downloaded model's row is missing")
        XCTAssertLessThanOrEqual(row.frame.maxY, limit, "the downloaded model's row is under the mini player")
    }

    /// On-device: Advanced shows only Temperature.
    func testAICategoryAdvancedOnDeviceLight() throws {
        try capture("settingsCategory.ai", "light") { app in
            let advanced = app.descendants(matching: .any)["settings.ai.advanced"].firstMatch
            for _ in 0..<6 {
                if advanced.exists && advanced.isHittable { break }
                app.swipeUp()
            }
            if advanced.exists && advanced.isHittable { advanced.tap() }
            app.swipeUp()
        }
    }
    func testBackupCategoryLight() throws { try capture("settingsCategory.backup_restore", "light") }
    func testBackupCategoryDark() throws { try capture("settingsCategory.backup_restore", "dark") }
    func testDeveloperCategoryLight() throws { try capture("settingsCategory.developer", "light") }
    func testDeveloperCategoryDark() throws { try capture("settingsCategory.developer", "dark") }
    func testDeviceCapabilitiesCategoryLight() throws { try capture("settingsCategory.device_capabilities", "light") }
    func testDeviceCapabilitiesCategoryDark() throws { try capture("settingsCategory.device_capabilities", "dark") }
    func testAboutCategoryLight() throws { try capture("settingsCategory.about", "light") }
    func testAboutCategoryDark() throws { try capture("settingsCategory.about", "dark") }

    // MARK: Developer mode (2026-10-22)

    /// The UI tests start with developer mode on: the Developer and Device capabilities rows sit under its switch. Off,
    /// they are gone (the everyday list stays); on again, they come back.
    func testDeveloperModeSwitchShowsAndHidesTheDeveloperRows() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", "settings", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["screen.settings"].firstMatch.waitForExistence(timeout: 20))
        let toggle = app.descendants(matching: .any)["settings.switch.Developer mode"].firstMatch
        let developer = app.descendants(matching: .any)["settings.developer"].firstMatch
        let capabilities = app.descendants(matching: .any)["settings.device_capabilities"].firstMatch
        for _ in 0..<5 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the Developer mode switch is missing")
        XCTAssertTrue(developer.waitForExistence(timeout: 5), "developer mode starts on in the UI tests")
        Thread.sleep(forTimeInterval: 1.0)
        attach(app, "settings-developerModeOn-light")
        // The switch sits at the row's trailing end (the row is one combined element).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(developer.waitForNonExistence(timeout: 10), "the Developer row stayed after turning it off")
        XCTAssertTrue(capabilities.waitForNonExistence(timeout: 10), "the Device capabilities row stayed")
        XCTAssertTrue(app.descendants(matching: .any)["settings.about"].firstMatch.exists, "the everyday rows go on")
        Thread.sleep(forTimeInterval: 1.0)
        attach(app, "settings-developerModeOff-light")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(developer.waitForExistence(timeout: 10), "the Developer row did not come back")
        app.terminate()
    }

    // MARK: Accent colour (iOS-only, owner request 2026-10-07)

    /// Appearance with a picked accent (`-accent`): the swatch grid's ring on Red, and the page's captions, switches
    /// and value capsules in the red scheme (vivid in light, pastel in dark); icons and row glass take its hue.
    func testAppearanceAccentRedLight() throws {
        try capture("settingsCategory.appearance", "light", extra: ["-accent", "FF453A"], suffix: "-accentRed")
    }
    func testAppearanceAccentRedDark() throws {
        try capture("settingsCategory.appearance", "dark", extra: ["-accent", "FF453A"], suffix: "-accentRed")
    }
    /// Graphite: a grey scheme (pure greys at the scheme's tones).
    func testAppearanceAccentGraphiteDark() throws {
        try capture("settingsCategory.appearance", "dark", extra: ["-accent", "8E8E93"], suffix: "-accentGraphite")
    }
    /// A custom colour (not a preset): the ring moves to the Custom well.
    func testAppearanceAccentCustomLight() throws {
        try capture("settingsCategory.appearance", "light", extra: ["-accent", "B4502D"], suffix: "-accentCustom")
    }
    /// Tapping a preset re-themes the page live and moves the ring (the default violet → Green).
    func testAppearanceAccentTapGreenLight() throws {
        try capture("settingsCategory.appearance", "light", suffix: "-accentTapGreen") { app in
            let green = app.buttons["settings.accent.green"].firstMatch
            XCTAssertTrue(green.waitForExistence(timeout: 5), "the Green swatch is not on screen")
            XCTAssertTrue(app.buttons["settings.accent.default"].firstMatch.isSelected, "the default is selected")
            green.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: green)
            XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, "Green did not become selected")
        }
    }

    // MARK: Sub-screens

    func testExperimentalLight() throws { try capture("experimental", "light") }
    func testArtistSettingsLight() throws { try capture("artistSettings", "light") }
    func testDelimiterConfigDark() throws { try capture("delimiterConfig", "dark") }
    func testWordDelimiterConfigLight() throws { try capture("wordDelimiterConfig", "light") }
    func testEditTransitionLight() throws { try capture("editTransition", "light") }
    func testEditTransitionDark() throws { try capture("editTransition", "dark") }
    func testOpenSourceLicensesLight() throws { try capture("openSourceLicenses", "light") }
    /// The third-party notices sheet (laid out by paragraph; spacing as one text).
    func testThirdPartyNoticesLight() throws {
        try capture("openSourceLicenses", "light") { app in
            let predicate = NSPredicate(format: "identifier == %@ OR label CONTAINS[c] %@", "licenses.notices", "notices")
            let button = app.buttons.matching(predicate).firstMatch
            if button.waitForExistence(timeout: 5) { button.tap() }
            _ = app.descendants(matching: .any)["licenses.noticesSheet"].firstMatch.waitForExistence(timeout: 5)
        }
    }
    func testEasterEggDark() throws { try capture("easterEgg", "dark") }

    /// The equalizer in its other view modes and the brick game in play.
    func testEqualizerGraphModeLight() throws {
        try capture("equalizer", "light") { app in
            let graph = app.segmentedControls["eq.viewMode"].buttons["Graph"]
            XCTAssertTrue(graph.waitForExistence(timeout: 5))
            graph.tap()
            XCTAssertTrue(graph.isSelected)
        }
    }

    /// While a Spotify Connect device plays, the volume card shows the device's volume (scrolled into view; the drag
    /// runs along the left edge, clear of the band sliders).
    func testEqualizerSpotifyConnectLight() throws {
        try capture("equalizer.spotifyConnect", "light", ready: "screen.equalizer") { app in self.revealConnectVolume(app) }
    }

    func testEqualizerSpotifyConnectDark() throws {
        try capture("equalizer.spotifyConnect", "dark", ready: "screen.equalizer") { app in self.revealConnectVolume(app) }
    }

    private func revealConnectVolume(_ app: XCUIApplication) {
        let slider = app.descendants(matching: .any)["eq.volume.connect"].firstMatch
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.85))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3))
        for _ in 0..<4 where !(slider.exists && slider.isHittable) {
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(slider.waitForExistence(timeout: 5), "the Connect device's volume is missing from the volume card")
    }

    func testEasterEggPlayingLight() throws {
        try capture("easterEgg", "light") { app in
            let play = app.descendants(matching: .any)["brick.play"].firstMatch
            if play.waitForExistence(timeout: 5) { play.tap() }
        }
    }

    // MARK: - Helper

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Drags AI features up until the on-device model row (`settings.ai.onDevice`, first row of the assistant section,
    /// in the Advanced block) can be tapped, so the section and the cloud rows under it fill the screen: short drags
    /// along the leading margin, so a drag never starts on a switch or the discovery slider.
    private static func scrollToAssistant(_ app: XCUIApplication) {
        let row = app.descendants(matching: .any)["settings.ai.onDevice"].firstMatch
        for _ in 0..<12 {
            if row.exists && row.isHittable { break }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            Thread.sleep(forTimeInterval: 0.4)
        }
    }

    /// `ready`: the element that marks the screen as loaded (default `screen.<screen>`). `extra`: more launch
    /// arguments (e.g. `-accent RRGGBB`); `suffix` tells such a shot apart from the plain one
    /// (`<screen>-<appearance><suffix>`), so the exported PNGs don't collide.
    private func capture(_ screen: String, _ appearance: String, ready: String? = nil, extra: [String] = [],
                         suffix: String? = nil,
                         interact: ((XCUIApplication) -> Void)? = nil) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", screen, "-appearance", appearance] + extra
        app.launch()

        let identifier = ready ?? "screen.\(screen)"
        let element = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(identifier) did not appear")
        interact?(app)

        // Let glass, transitions and the first measurements settle.
        Thread.sleep(forTimeInterval: 2.0)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(screen)-\(appearance)" + (suffix ?? (interact == nil ? "" : "-interacted"))
        attachment.lifetime = .keepAlways
        add(attachment)

        app.terminate()
    }
}
