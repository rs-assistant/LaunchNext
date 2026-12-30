import XCTest

// EmptiedFolderGate.swift is compiled into this target through an explicit entry
// in the test target's Sources build phase, like GridReorderPlan.swift.
final class EmptiedFolderGateTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    func testFirstEmptyScanHoldsFolder() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        let decision = gate.evaluate(emptied: ["a"], now: start)
        XCTAssertEqual(decision.held, ["a"])
        XCTAssertEqual(decision.nextCheck, 60)
    }

    func testRapidRescanDoesNotConfirmRemoval() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        _ = gate.evaluate(emptied: ["a"], now: start)
        let decision = gate.evaluate(emptied: ["a"], now: start.addingTimeInterval(2))
        XCTAssertEqual(decision.held, ["a"])
        XCTAssertEqual(decision.nextCheck, 58)
    }

    func testFolderStillEmptyAfterIntervalIsReleased() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        _ = gate.evaluate(emptied: ["a"], now: start)
        XCTAssertEqual(gate.evaluate(emptied: ["a"], now: start.addingTimeInterval(60)),
                       EmptiedFolderGate.Decision())
    }

    func testRecoveredFolderStartsOver() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        _ = gate.evaluate(emptied: ["a"], now: start)
        XCTAssertEqual(gate.evaluate(emptied: [], now: start.addingTimeInterval(10)),
                       EmptiedFolderGate.Decision())
        let decision = gate.evaluate(emptied: ["a"], now: start.addingTimeInterval(70))
        XCTAssertEqual(decision.held, ["a"])
        XCTAssertEqual(decision.nextCheck, 60)
    }

    func testFoldersAreTrackedIndependently() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        _ = gate.evaluate(emptied: ["a"], now: start)
        _ = gate.evaluate(emptied: ["a", "b"], now: start.addingTimeInterval(40))
        let decision = gate.evaluate(emptied: ["a", "b"], now: start.addingTimeInterval(60))
        XCTAssertEqual(decision.held, ["b"])
        XCTAssertEqual(decision.nextCheck, 40)
    }

    func testClockMovedBackwardsRestartsInterval() {
        var gate = EmptiedFolderGate(confirmationInterval: 60)
        _ = gate.evaluate(emptied: ["a"], now: start)
        _ = gate.evaluate(emptied: ["a"], now: start.addingTimeInterval(-3_600))
        XCTAssertEqual(gate.evaluate(emptied: ["a"], now: start.addingTimeInterval(-3_540)),
                       EmptiedFolderGate.Decision())
    }
}
