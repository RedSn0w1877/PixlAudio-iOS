import PixlFoundation
import XCTest
@testable import PixlAudio

/// The Library rows' entrance may never be what hides them (2026-12-30: a full library showed an empty page).
@MainActor
final class StaggerClockTests: XCTestCase {
    func testRowsAreVisibleUntilAnEntranceReallyRuns() {
        let clock = StaggerClock(skip: false)
        XCTAssertEqual(clock.progress(index: 0), 1)
        clock.setHasContent(true)
        XCTAssertEqual(clock.progress(index: 0), 1, "the page was never reported as visible: its rows must show anyway")
        XCTAssertEqual(clock.progress(index: nil), 1)
    }

    func testARunningEntranceEndsWithEveryRowVisible() async throws {
        let clock = StaggerClock(skip: false)
        clock.setHasContent(true)
        clock.setVisible(true)
        XCTAssertTrue(clock.isRunning)
        XCTAssertLessThan(clock.progress(index: 0), 1)
        XCTAssertEqual(clock.progress(index: StaggerMotion.maxItems), 1, "only the first rows take part")
        try await Task.sleep(for: .milliseconds(StaggerClock.deadlineMs + 600))
        XCTAssertFalse(clock.isRunning)
        XCTAssertFalse(clock.isActive)
        for index in 0..<StaggerMotion.maxItems { XCTAssertEqual(clock.progress(index: index), 1) }
        clock.setVisible(true)
        XCTAssertFalse(clock.isRunning, "once per launch")
    }

    func testReduceMotionHasNoEntrance() {
        let clock = StaggerClock(skip: true)
        clock.setHasContent(true)
        clock.setVisible(true)
        XCTAssertFalse(clock.isRunning)
        XCTAssertEqual(clock.progress(index: 0), 1)
    }
}
