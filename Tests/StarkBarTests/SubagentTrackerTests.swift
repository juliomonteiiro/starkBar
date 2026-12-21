import XCTest
@testable import StarkBarCore

final class SubagentTrackerTests: XCTestCase {
    func testStartWithIdentifierIsIdempotent() {
        var tracker = SubagentTracker()
        tracker.start(id: "a")
        tracker.start(id: "a")
        tracker.start(id: "b")
        XCTAssertEqual(tracker.count, 2)
        XCTAssertEqual(tracker.activeIDs, ["a", "b"])
        XCTAssertEqual(tracker.startOrder, ["a", "b"])
        XCTAssertTrue(tracker.contains("a"))
        XCTAssertFalse(tracker.contains("c"))
    }

    func testAnonymousStartsAreCounted() {
        var tracker = SubagentTracker()
        tracker.start(id: nil)
        tracker.start(id: nil)
        XCTAssertEqual(tracker.count, 2)
        XCTAssertEqual(tracker.anonymousCount, 2)
        XCTAssertTrue(tracker.activeIDs.isEmpty)
    }

    func testStopOfAnUnknownIdentifierIsIgnored() {
        var tracker = SubagentTracker()
        tracker.start(id: "a")
        tracker.stop(id: "ghost")
        XCTAssertEqual(tracker.count, 1)
        tracker.stop(id: "a")
        tracker.stop(id: "a")
        XCTAssertEqual(tracker.count, 0)
    }

    func testAnonymousStopRemovesAnonymousFirstThenTheOldestIdentifier() {
        var tracker = SubagentTracker()
        tracker.start(id: "old")
        tracker.start(id: "new")
        tracker.start(id: nil)

        tracker.stop(id: nil)
        XCTAssertEqual(tracker.anonymousCount, 0)
        XCTAssertEqual(tracker.startOrder, ["old", "new"])

        tracker.stop(id: nil)
        XCTAssertEqual(tracker.startOrder, ["new"])
        tracker.stop(id: nil)
        tracker.stop(id: nil)
        XCTAssertEqual(tracker.count, 0, "nunca fica negativo")
    }

    func testCountIsCappedAtTheMaximum() {
        var tracker = SubagentTracker()
        for index in 0..<(SubagentTracker.maximumTracked + 10) {
            tracker.start(id: "id-\(index)")
        }
        XCTAssertEqual(tracker.count, SubagentTracker.maximumTracked)
        tracker.start(id: nil)
        XCTAssertEqual(tracker.count, SubagentTracker.maximumTracked)
        tracker.stop(id: "id-0")
        tracker.start(id: nil)
        XCTAssertEqual(tracker.count, SubagentTracker.maximumTracked)
    }

    func testResetClearsEverything() {
        var tracker = SubagentTracker()
        tracker.start(id: "a")
        tracker.start(id: nil)
        tracker.reset()
        XCTAssertEqual(tracker, SubagentTracker())
        XCTAssertEqual(tracker.count, 0)
    }
}
