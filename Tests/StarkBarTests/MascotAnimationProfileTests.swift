import XCTest
@testable import StarkBarCore

final class MascotAnimationProfileTests: XCTestCase {
    func testWorkingIsFasterThanIdle() throws {
        let idle = MascotAnimationProfile.profile(for: .idle, reduceMotion: false)
        let working = MascotAnimationProfile.profile(for: .working, reduceMotion: false)
        XCTAssertGreaterThan(try XCTUnwrap(idle.rotation?.outer), try XCTUnwrap(working.rotation?.outer))
        XCTAssertGreaterThan(try XCTUnwrap(idle.pulseDuration), try XCTUnwrap(working.pulseDuration))
        XCTAssertTrue(working.showsScanArc)
    }

    func testWaitingFreezesRingsAndEmitsRipples() {
        let waiting = MascotAnimationProfile.profile(for: .waiting, reduceMotion: false)
        XCTAssertFalse(waiting.rotates)
        XCTAssertFalse(waiting.showsScanArc)
        XCTAssertNotNil(waiting.rippleDuration)
        XCTAssertGreaterThan(waiting.glowOpacity, 0.7)
    }

    func testCompletionPlaysBurstOnce() {
        let completed = MascotAnimationProfile.profile(for: .completed, reduceMotion: false)
        XCTAssertTrue(completed.playsCompletionBurst)
        XCTAssertNil(completed.rippleDuration)
    }

    func testErrorJittersAndFlickers() {
        let error = MascotAnimationProfile.profile(for: .error, reduceMotion: false)
        XCTAssertTrue(error.jitters)
        XCTAssertTrue(error.usesFlicker)
    }

    func testThinkingIsSlowerThanWorkingButScans() throws {
        let thinking = MascotAnimationProfile.profile(for: .thinking, reduceMotion: false)
        let working = MascotAnimationProfile.profile(for: .working, reduceMotion: false)
        XCTAssertTrue(thinking.showsScanArc)
        XCTAssertGreaterThan(try XCTUnwrap(thinking.rotation?.outer), try XCTUnwrap(working.rotation?.outer))
    }

    func testReduceMotionDisablesRotationAndFlicker() {
        let error = MascotAnimationProfile.profile(for: .error, reduceMotion: true)
        XCTAssertFalse(error.rotates)
        XCTAssertFalse(error.usesFlicker)
        XCTAssertNil(error.pulseDuration)
        XCTAssertFalse(error.showsScanArc)
        XCTAssertFalse(error.jitters)
    }

    func testEveryStateHasAProfile() {
        for state in AssistantState.allCasesForTesting {
            let profile = MascotAnimationProfile.profile(for: state, reduceMotion: false)
            XCTAssertGreaterThan(profile.glowOpacity, 0)
        }
    }
}

private extension AssistantState {
    static var allCasesForTesting: [AssistantState] {
        [.idle, .thinking, .working, .waiting, .completed, .error, .inactive]
    }
}
