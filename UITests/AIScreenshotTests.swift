import XCTest

/// Stage 13 screenshots with the scripted AI provider (`DemoAiClient`, no network): the AI playlist sheet (Android
/// `AiPlaylistSheet`) empty, with a prompt, and in its error state; the TAIS DJ chat (Android `TaisChatSheet`) empty
/// and with a scripted conversation (a genre request answered from the demo library, then a music question); and
/// the AI Playlist Lab (Android `CreateAiPlaylistDialog`).
@MainActor
final class AIScreenshotTests: XCTestCase {
    // MARK: AI playlist sheet

    func testAiPlaylistLight() throws { try capture("aiPlaylist", "light") }
    func testAiPlaylistDark() throws { try capture("aiPlaylist", "dark") }

    func testAiPlaylistPromptLight() throws {
        try capture("aiPlaylist", "light", name: "aiPlaylist-prompt") { app in
            let field = app.descendants(matching: .any)["aiPlaylist.prompt"].firstMatch
            field.tap()
            field.typeText("Late-night synthwave for a city drive")
            app.descendants(matching: .any)["Playlist size"].firstMatch.tap()
        }
    }

    func testAiPlaylistErrorDark() throws {
        try capture("aiPlaylist", "dark", name: "aiPlaylist-error") { app in
            let field = app.descendants(matching: .any)["aiPlaylist.prompt"].firstMatch
            field.tap()
            field.typeText("Rainy morning jazz #demo-error")
            app.descendants(matching: .any)["Playlist size"].firstMatch.tap()
            app.descendants(matching: .any)["aiPlaylist.generate"].firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["aiPlaylist.error"].firstMatch.waitForExistence(timeout: 15),
                          "the error card did not appear")
        }
    }

    /// "Use downloaded AI model" on without the model (2026-10-07, local AI phase 2): the sheet says how to get it.
    func testAiPlaylistLocalModelMissingLight() throws {
        try capture("aiPlaylist", "light", name: "aiPlaylist-localModelMissing") { app in
            let field = app.descendants(matching: .any)["aiPlaylist.prompt"].firstMatch
            field.tap()
            field.typeText("Rainy morning jazz #demo-local-model")
            app.descendants(matching: .any)["Playlist size"].firstMatch.tap()
            app.descendants(matching: .any)["aiPlaylist.generate"].firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["aiPlaylist.error"].firstMatch.waitForExistence(timeout: 15),
                          "the error card did not appear")
            let message = NSPredicate(format: "label CONTAINS %@", "downloaded AI model")
            XCTAssertTrue(app.staticTexts.containing(message).firstMatch.waitForExistence(timeout: 5),
                          "the downloaded-model message did not appear")
        }
    }

    // MARK: TAIS DJ chat

    func testTaisChatLight() throws { try capture("taisChat", "light") }
    func testTaisChatDark() throws { try capture("taisChat", "dark") }

    /// A phrase of the scripted provider's chat answer (`DemoAiClient.chatReply`). Since the grounding check (music
    /// brain 4, 2026-11-20) the scripted answer names no artist, so it no longer says "Daft Punk".
    private static let chatReplyText = "disco-funk"

    func testTaisChatConversationLight() throws {
        try capture("taisChatConversation", "light", name: "taisChat-conversation", wait: Self.chatReplyText)
    }

    func testTaisChatConversationDark() throws {
        try capture("taisChatConversation", "dark", name: "taisChat-conversation", wait: Self.chatReplyText)
    }

    /// The conversation scrolled back to Taizo's queue card (artwork stack, count, Play / Add to Queue, the songs).
    func testTaisChatQueueCardLight() throws {
        try capture("taisChatConversation", "light", name: "taisChat-queueCard", swipesDown: 1, wait: Self.chatReplyText)
    }

    func testTaisChatQueueCardDark() throws {
        try capture("taisChatConversation", "dark", name: "taisChat-queueCard", swipesDown: 1, wait: Self.chatReplyText)
    }

    /// A prompt being typed: the composer's send button lights up in the accent.
    func testTaisChatTypingDark() throws {
        try capture("taisChat", "dark", name: "taisChat-typing") { app in
            let field = app.textFields["taisChat.input"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5), "the composer's field (taisChat.input) is missing")
            field.tap()
            field.typeText("Something mellow for a rainy night")
        }
    }

    // MARK: Ask Taizo with Claude (scripted, no network)

    /// The scripted Claude: a streamed answer with its source link, then a 60-song playlist waiting for Confirm.
    func testTaisChatCloudLight() throws {
        try capture("taisChatCloud", "light", name: "taisChat-cloud", wait: "Road Trip")
    }

    func testTaisChatCloudDark() throws {
        try capture("taisChatCloud", "dark", name: "taisChat-cloud", wait: "Road Trip")
    }

    /// Confirm runs the tool: the playlist is created in the demo library and Taizo says so.
    func testTaisChatCloudConfirmLight() throws {
        try capture("taisChatCloud", "light", name: "taisChat-cloudConfirmed", wait: "Road Trip") { app in
            let confirm = app.buttons["ai.taizo.confirm.approve"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5), "the Confirm button is missing")
            confirm.tap()
            let done = NSPredicate(format: "label CONTAINS %@", "is in your library")
            XCTAssertTrue(app.staticTexts.containing(done).firstMatch.waitForExistence(timeout: 15),
                          "Taizo did not report the playlist")
        }
    }

    // MARK: AI Playlist Lab

    func testAiPlaylistLabLight() throws { try capture("aiPlaylistLab", "light") }
    func testAiPlaylistLabScrolledDark() throws { try capture("aiPlaylistLab", "dark", name: "aiPlaylistLab-scrolled", swipes: 2) }

    // MARK: - Helper

    private func capture(_ screen: String, _ appearance: String, name: String? = nil, swipes: Int = 0, swipesDown: Int = 0,
                         wait text: String? = nil, action: ((XCUIApplication) -> Void)? = nil) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-screen", screen, "-appearance", appearance, "-noSong"]
        app.launch()

        let ready = screen.hasPrefix("taisChat") ? "screen.taisChat" : "screen.\(screen)"
        let element = app.descendants(matching: .any)[ready].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(ready) did not appear")
        // Let the sheet settle and the glass render.
        Thread.sleep(forTimeInterval: 1.5)
        if let text {
            let predicate = NSPredicate(format: "label CONTAINS %@", text)
            // The text itself (a reply bubble is one static text without children) or an element that holds it.
            let match = app.descendants(matching: .any).matching(predicate).firstMatch
            // Redesign 2: the taller header and input pills leave less of the chat on screen, and the list is lazy, so an
            // earlier card may sit above the fold: scroll back up a little until it shows.
            var found = match.waitForExistence(timeout: 15)
            for _ in 0..<3 where !found {
                app.swipeDown(velocity: .slow)
                found = match.waitForExistence(timeout: 3)
            }
            XCTAssertTrue(found, "\"\(text)\" did not appear")
            Thread.sleep(forTimeInterval: 1.0)
        }
        if let action {
            action(app)
            Thread.sleep(forTimeInterval: 1.0)
        }
        for _ in 0..<swipes {
            app.swipeUp(velocity: .slow)
        }
        for _ in 0..<swipesDown {
            app.swipeDown(velocity: .slow)
        }
        Thread.sleep(forTimeInterval: swipes + swipesDown > 0 ? 1.5 : 0.5)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name ?? screen)-\(appearance)"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }
}
