import XCTest

/// Stage 9 screenshots: the karaoke lyrics screen with the demo lyrics frozen at chosen song positions
/// (`-lyricsFreezeMs`, `-lyricsDemo`; see App/Features/Lyrics/LyricsDemoContent.swift), plus its sheets and states.
/// Compare with docs/design-refs/pp_lyr.png (the screen's chrome) and docs/research/spec-lyricsView.md (the lines).
@MainActor
final class LyricsScreenshotTests: XCTestCase {
    // Demo timeline (LyricsDemoContent): mid-line 42 300, emphasis peak 47 600, instrumental gap 61 000.

    func testMidLineWordFill() throws { try capture("lyricsWordFill", demo: "words", freezeMs: 42_300) }
    func testEmphasisPeak() throws { try capture("lyricsEmphasis", demo: "words", freezeMs: 47_600) }
    func testInterludeDots() throws { try capture("lyricsInterlude", demo: "words", freezeMs: 61_000) }
    func testDuetBackgroundVocals() throws { try capture("lyricsDuet", demo: "duet", freezeMs: 42_300) }
    /// "(let it go)" answers the duet line "Follow the river…": it sits on the duet (end) side with it.
    func testDuetBackgroundFollowsItsLine() throws { try capture("lyricsDuetEcho", demo: "duet", freezeMs: 39_000) }
    /// The emphasis on "higher" at the end of a duet (end-aligned) line: its scale and glow are not cut at the edge.
    func testDuetEmphasisPeak() throws { try capture("lyricsDuetEmphasis", demo: "duet", freezeMs: 47_600) }
    // MARK: Look audit (2026-12-03): long lines and words, other scripts, a smaller phone, opened from the player.
    // The same songs and times as Android's LyricsRenderShotsTest (LyricsDemoContent on both), for side-by-side checks.
    // "Small" lays the lines out 360 pt wide (Android's small phone; `-lyricsWidth`), centred on the CI simulator.

    func testStressLongLine() throws { try capture("lyricsStressLongLine", demo: "stress", freezeMs: 8_000) }
    func testStressLongLineSmall() throws {
        try capture("lyricsStressLongLine.small", demo: "stress", freezeMs: 8_000, extra: ["-lyricsWidth", "360"])
    }
    func testStressLongWord() throws { try capture("lyricsStressLongWord", demo: "stress", freezeMs: 14_200) }
    func testStressLongWordSmall() throws {
        try capture("lyricsStressLongWord.small", demo: "stress", freezeMs: 14_200, extra: ["-lyricsWidth", "360"])
    }
    func testStressPlaceName() throws { try capture("lyricsStressPlaceName", demo: "stress", freezeMs: 17_000) }
    func testStressVietnamese() throws { try capture("lyricsStressVietnamese", demo: "stress", freezeMs: 21_000) }
    func testStressCaps() throws { try capture("lyricsStressCaps", demo: "stress", freezeMs: 29_000) }
    func testStressEmphasis() throws { try capture("lyricsStressEmphasis", demo: "stress", freezeMs: 34_600) }
    func testScriptsJapanese() throws { try capture("lyricsScriptsJapanese", demo: "scripts", freezeMs: 2_500) }
    func testScriptsKorean() throws { try capture("lyricsScriptsKorean", demo: "scripts", freezeMs: 7_000) }
    func testScriptsArabic() throws { try capture("lyricsScriptsArabic", demo: "scripts", freezeMs: 12_000) }
    func testScriptsChinese() throws { try capture("lyricsScriptsChinese", demo: "scripts", freezeMs: 19_000) }
    func testScriptsChineseSmall() throws {
        try capture("lyricsScriptsChinese.small", demo: "scripts", freezeMs: 19_000, extra: ["-lyricsWidth", "360"])
    }
    func testScriptsEmphasis() throws { try capture("lyricsScriptsEmphasis", demo: "scripts", freezeMs: 29_600) }
    func testScriptsInLightApp() throws {
        try capture("lyricsScriptsChinese", demo: "scripts", freezeMs: 19_000, appearance: "light")
    }
    func testWordsSmall() throws {
        try capture("lyricsWordFill.small", demo: "words", freezeMs: 42_300, extra: ["-lyricsWidth", "360"])
    }
    func testDuetSmall() throws {
        try capture("lyricsDuet.small", demo: "duet", freezeMs: 42_300, extra: ["-lyricsWidth", "360"])
    }
    func testDuetEmphasisSmall() throws {
        try capture("lyricsDuetEmphasis.small", demo: "duet", freezeMs: 47_600, extra: ["-lyricsWidth", "360"])
    }
    func testDuetInterlude() throws { try capture("lyricsDuetInterlude", demo: "duet", freezeMs: 61_000) }

    /// The lyrics screen opened the way people open it: the full player's Lyrics button (the title row's circle since
    /// 2026-12-09, when Lyrics and Queue swapped places).
    func testOpenedFromPlayer() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", "nowPlaying", "-appearance", "dark", "-lyricsDemo", "words",
                               "-lyricsFreezeMs", "42300"]
        app.launch()
        let lyricsButton = app.buttons["player.lyrics"].firstMatch
        XCTAssertTrue(lyricsButton.waitForExistence(timeout: 20), "the player's Lyrics button is missing")
        lyricsButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.lyrics"].firstMatch.waitForExistence(timeout: 20),
                      "the lyrics screen did not open from the player")
        Thread.sleep(forTimeInterval: 3.0)
        attach(app, name: "lyricsFromPlayer-dark")
    }

    func testBrightArt() throws { try capture("lyricsBrightArt", demo: "words", freezeMs: 42_300, extra: ["-lyricsBrightArt"]) }
    func testIncreasedContrast() throws {
        try capture("lyricsHighContrast", demo: "words", freezeMs: 42_300, extra: ["-lyricsHighContrast"])
    }
    func testLineSynced() throws { try capture("lyricsLineSynced", demo: "lines", freezeMs: 42_300) }
    // The screen's "screen.lyrics" identifier is inherited by the scroll views inside it, so the plain list and the
    // status card are recognised by their content (the first plain line; the "Find or import lyrics" button).
    func testPlainLyrics() throws { try capture("lyricsPlain", demo: "plain", readyText: "Under the glow of a paper moon") }
    func testNoLyrics() throws { try capture("lyricsNone", demo: "none", ready: "lyrics.findLyrics") }
    func testImmersive() throws {
        try capture("lyricsImmersive", demo: "words", freezeMs: 42_300, extra: ["-lyricsImmersive"])
    }
    func testLightAppearanceStaysDark() throws {
        try capture("lyricsLight", demo: "words", freezeMs: 42_300, appearance: "light")
    }

    /// The More sheet opens at half height, where iOS draws it as floating Liquid Glass over the lyrics (Hoa,
    /// 2026-10-07: "that page has 0 liquid glass"; at full height the sheet turns opaque).
    func testMoreSheet() throws {
        try capture("lyricsMoreSheet", demo: "words", freezeMs: 42_300, tap: "Lyrics options", settle: 2.5)
    }

    /// The lyrics screen is always dark, and so is its More sheet — also when the app is light. Until 2026-10-03 the
    /// sheet kept the light palette there (near-black rows on the dark sheet); these shots guard the fix.
    func testMoreSheetInLightApp() throws {
        try capture("lyricsMoreSheet.lightApp", demo: "words", freezeMs: 42_300, appearance: "light", tap: "Lyrics options",
                    settle: 2.5)
    }

    /// The end of the sheet: Controls and the shuffle / repeat / favourite row (part of the sheet, Android
    /// `BottomToggleRow`; the full player's liquid segments since 2026-10-07), light app. Swipes on the sheet (the first
    /// grows it from half height) until its heart is on screen.
    func testMoreSheetBottomInLightApp() throws {
        try capture("lyricsMoreSheet.lightAppBottom", demo: "words", freezeMs: 42_300, appearance: "light",
                    tap: "Lyrics options", settle: 2.0) { app in
            let sheet = app.descendants(matching: .any)["screen.lyricsOptions"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 10), "the More sheet did not open")
            // Inside the sheet: the full player under the lyrics has the same heart.
            let heart = sheet.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Add to favorites",
                                                           "Remove from favorites")).firstMatch
            XCTAssertTrue(heart.waitForExistence(timeout: 10), "the sheet has no shuffle / repeat / favourite row")
            self.reveal(heart, in: sheet, app: app, clearOfBottom: 0)
            XCTAssertTrue(heart.isHittable, "the sheet's bottom row can't be reached")
        }
    }

    // MARK: Translate · Sing (owner, 2026-10-07: they replace Synced · Static)

    /// Sing while the instrumental plays: the segment reads "Vocals off" in the accent (demo render, active).
    func testSingActive() throws {
        try capture("lyricsSingActive", screen: "tais.instrumentalActive", demo: "words", freezeMs: 42_300) { app in
            let sing = app.buttons.matching(NSPredicate(format: "label == %@", "Sing")).firstMatch
            XCTAssertTrue(sing.waitForExistence(timeout: 10), "Sing is missing")
            XCTAssertEqual(sing.value as? String, "Vocals off", "Sing is not showing the instrumental")
        }
    }

    /// Sing while the vocals are being removed: "Removing vocals 48 %" with the progress filling the segment.
    func testSingRendering() throws {
        try capture("lyricsSingRendering", screen: "tais.instrumentalRendering", demo: "words", freezeMs: 42_300) { app in
            let sing = app.buttons.matching(NSPredicate(format: "label == %@", "Sing")).firstMatch
            XCTAssertTrue(sing.waitForExistence(timeout: 10), "Sing is missing")
            XCTAssertTrue((sing.value as? String ?? "").hasPrefix("Removing vocals"),
                          "Sing is not showing the render's progress")
        }
    }

    /// A tap on Translate hides the lyrics' translations and the next shows them again (the menu's primary action).
    /// Touch and hold: Translate via AI, and Show romanization when the lyrics need it. The hold must open the menu,
    /// not run the tap (until 2026-10-07 it hid the demo's translations instead).
    func testTranslateMenu() throws {
        try capture("lyricsTranslateMenu", demo: "words", freezeMs: 42_300, settle: 2.0) { app in
            let translate = app.buttons.matching(NSPredicate(format: "label == %@", "Translate")).firstMatch
            XCTAssertTrue(translate.waitForExistence(timeout: 10), "Translate is missing")
            XCTAssertEqual(translate.value as? String, "Showing translations", "the demo lyrics show a translation")
            for expected in ["Translations hidden", "Showing translations"] {
                translate.tap()
                let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected),
                                                      object: translate)
                XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 5), .completed,
                               "a tap on Translate should leave it \"\(expected)\" (it reads \(translate.value ?? "nil"))")
            }
            translate.press(forDuration: 1.2)
            let viaAI = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "Translate via AI")).firstMatch
            XCTAssertTrue(viaAI.waitForExistence(timeout: 5), "the long-press menu has no Translate via AI")
            Thread.sleep(forTimeInterval: 1.0)
        }
    }

    func testAdjustSyncShowsUsableTimingControls() throws {
        try capture("lyricsAdjustSync", demo: "words", freezeMs: 42_300, tap: "Lyrics options", settle: 1.5) { app in
            let sheet = app.descendants(matching: .any)["screen.lyricsOptions"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 10), "the More sheet did not open")
            let adjustSync = sheet.buttons["lyricsMore.adjustSync"].firstMatch
            XCTAssertTrue(adjustSync.waitForExistence(timeout: 10))
            for gone in ["Show as plain text", "Translate on device"] {
                let row = sheet.descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS %@", gone)).firstMatch
                XCTAssertFalse(row.exists, "\(gone) should be gone from the More sheet")
            }
            self.reveal(adjustSync, in: sheet, app: app, clearOfBottom: 12)
            adjustSync.tap()
            // By label: identifiers don't survive the glass capsule (the toolbar tests find their segments the same way).
            func control(_ label: String) -> XCUIElement {
                app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            }
            let steps: [Int: String] = [
                -500: "Decrease offset by half a second", -100: "Decrease offset by a tenth of a second",
                100: "Increase offset by a tenth of a second", 500: "Increase offset by half a second",
            ]
            let reset = control("Reset lyric timing")
            XCTAssertTrue(reset.waitForExistence(timeout: 5))
            if reset.isEnabled { reset.tap() }
            for (step, expected) in [(500, "+0.5 s"), (-100, "+0.4 s"), (-500, "\u{2212}0.1 s"), (100, "0 s")] {
                let button = control(steps[step]!)
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                button.tap()
                XCTAssertEqual(reset.value as? String, expected)
            }
            control(steps[100]!).tap()
            reset.tap()
            XCTAssertEqual(reset.value as? String, "0 s")
        }
    }

    func testFetchDialogInLightApp() throws {
        try capture("lyricsFetchDialog.lightApp", demo: "none", ready: "lyrics.findLyrics", appearance: "light",
                    tap: "lyrics.findLyrics", settle: 1.5)
    }

    func testFetchDialog() throws {
        try capture("lyricsFetchDialog", demo: "none", ready: "lyrics.findLyrics", tap: "lyrics.findLyrics", settle: 1.5)
    }

    func testOptionsSheetRoute() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", "lyricsOptions", "-appearance", "dark"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["screen.lyricsOptions"].firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2.0)
        attach(app, name: "lyricsOptions-dark")
    }

    /// The first-show cascade as a frame sequence (the lines rise from below, staggered): live clock from 0.
    func testCascadeFrames() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", "lyrics", "-appearance", "dark", "-lyricsDemo", "words"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["screen.lyrics"].firstMatch.waitForExistence(timeout: 20))
        for frame in 0..<8 {
            attach(app, name: "lyricsCascade.f\(frame)-dark")
        }
    }

    // MARK: - Helper

    /// `screen`: the lyrics cover's demo screen (`lyrics`, or a `tais.instrumental*` state). `swipes`: swipes up after
    /// settling (a half-height sheet grows on the first). `then` runs before the shot.
    private func capture(_ name: String, screen: String = "lyrics", demo: String, freezeMs: Int? = nil,
                         ready: String = "screen.lyrics", readyText: String? = nil, appearance: String = "dark",
                         extra: [String] = [], tap: String? = nil, settle: TimeInterval = 3.0, swipes: Int = 0,
                         then: ((XCUIApplication) -> Void)? = nil) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        var arguments = ["-uiTest", "-screen", screen, "-appearance", appearance, "-lyricsDemo", demo]
        if let freezeMs { arguments += ["-lyricsFreezeMs", String(freezeMs)] }
        app.launchArguments = arguments + extra
        app.launch()

        let element = readyText.map { app.staticTexts[$0].firstMatch } ?? app.descendants(matching: .any)[ready].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(readyText ?? ready) did not appear for \(name)")
        if let tap {
            let target = app.buttons[tap].firstMatch
            XCTAssertTrue(target.waitForExistence(timeout: 10), "\(tap) is missing for \(name)")
            target.tap()
        }
        // Let the cascade, the artwork bake and the background crossfade settle.
        Thread.sleep(forTimeInterval: settle)
        for _ in 0..<swipes {
            app.swipeUp(velocity: .fast)
            Thread.sleep(forTimeInterval: 1.5)
        }
        then?(app)
        attach(app, name: "\(name)-\(appearance)")
    }

    /// Swipes the More sheet up (the first swipe grows a half-height sheet) until `element` can take a tap at least
    /// `clearOfBottom` points above the screen's bottom edge, letting each swipe settle.
    private func reveal(_ element: XCUIElement, in sheet: XCUIElement, app: XCUIApplication, clearOfBottom: CGFloat) {
        let limit = app.frame.maxY - clearOfBottom
        var swipes = 0
        while !(element.isHittable && element.frame.maxY <= limit), swipes < 5 {
            sheet.swipeUp()
            Thread.sleep(forTimeInterval: 1.2)
            swipes += 1
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
