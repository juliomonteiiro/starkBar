import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class EnergyLinkClampTests: XCTestCase {
    private let left = CGRect(x: 2, y: 0, width: 24, height: 24)
    private let right = CGRect(x: 30, y: 0, width: 24, height: 24)

    func testEndpointsStayBetweenTheTwoCentersWhenNothingClips() throws {
        let limits = left.union(right)
        let ends = try XCTUnwrap(EnergyLinkLayers.endpoints(from: left, to: right, limits: limits))
        XCTAssertEqual(ends.start.x, left.midX + left.width * EnergyLinkLayers.horizontalReach, accuracy: 0.001)
        XCTAssertEqual(ends.end.x, right.midX - right.width * EnergyLinkLayers.horizontalReach, accuracy: 0.001)
        XCTAssertLessThan(ends.start.x, ends.end.x)
    }

    func testEndpointsNeverLeaveTheVisibleLaneRectangle() throws {
        let narrow = CGRect(x: 10, y: 0, width: 40, height: 24)
        let ends = try XCTUnwrap(EnergyLinkLayers.endpoints(from: left, to: right, limits: narrow))
        XCTAssertGreaterThanOrEqual(ends.start.x, narrow.minX)
        XCTAssertLessThanOrEqual(ends.end.x, narrow.maxX)
    }

    func testAnEmptyIntersectionHidesTheLinkInsteadOfDrawingBackwards() {
        let tiny = CGRect(x: 100, y: 0, width: 2, height: 24)
        XCTAssertNil(EnergyLinkLayers.endpoints(from: left, to: right, limits: tiny))
    }

    func testFiveAgentLinksStayInsideTheBar() throws {
        try GraphicalSession.require()
        let status = TouchBarStatusView(environment: PresentationTestEnvironment.hologram(reducesMotion: true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: TouchBarStatusView.preferredSize), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.apply(lanes: MascotKind.allCases.map { AgentLane(mascot: $0, state: .working, sessionCount: 1) }, reducesMotion: true)
        status.layoutSubtreeIfNeeded()
        let links = status.effectsLayers.linkLayers
        XCTAssertEqual(links.filter { !$0.line.isHidden }.count, 4)
        for link in links where !link.line.isHidden {
            let box = try XCTUnwrap(link.line.path?.boundingBoxOfPath)
            XCTAssertGreaterThanOrEqual(box.minX, status.bounds.minX)
            XCTAssertLessThanOrEqual(box.maxX, status.bounds.maxX)
        }
        _ = window
    }

    func testLinksOnlyJoinAdjacentActiveVisibleAgents() throws {
        try GraphicalSession.require()
        let status = TouchBarStatusView(environment: PresentationTestEnvironment.hologram(reducesMotion: true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: TouchBarStatusView.preferredSize), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        let states: [AssistantState] = [.working, .idle, .working, .working, .idle]
        status.apply(lanes: zip(MascotKind.allCases, states).map {
            AgentLane(mascot: $0, state: $1, sessionCount: $1 == .idle ? 0 : 1)
        }, reducesMotion: true)
        XCTAssertEqual(status.currentEffectsPlan.links.map { [$0.from, $0.to] }, [[.friday, .edith]])
        XCTAssertEqual(status.effectsLayers.visibleLinkCount, 1)
        _ = window
    }
}

@MainActor
final class AlertBadgePlacementTests: XCTestCase {
    func testBadgeSitsInTheBottomRightCornerAwayFromTheHologramCore() {
        let layers = AgentAlertLayers(mascot: .jarvis)
        let frame = CGRect(x: 40, y: 2, width: 26, height: 26)
        layers.layout(frame: frame, contentsScale: 2)
        layers.apply(badge: 3, intensity: 1, tint: MascotPalette.satelliteWhite)
        let box = layers.badge.frame
        XCTAssertFalse(layers.badge.isHidden)
        XCTAssertFalse(box.contains(CGPoint(x: frame.midX, y: frame.midY)))
        XCTAssertGreaterThan(box.midX, frame.midX)
        XCTAssertLessThan(box.midY, frame.midY)
        XCTAssertLessThanOrEqual(box.maxX, frame.maxX + AgentAlertLayers.badgeOverhang + 0.001)
        XCTAssertGreaterThanOrEqual(box.minY, frame.minY - 0.001)
        XCTAssertLessThanOrEqual(box.height, 9.001)
    }

    func testWideBadgeStillAnchorsToTheSameCorner() {
        let layers = AgentAlertLayers(mascot: .vision)
        let frame = CGRect(x: 0, y: 0, width: 30, height: 30)
        layers.layout(frame: frame, contentsScale: 2)
        layers.apply(badge: 40, intensity: 1, tint: MascotPalette.satelliteWhite)
        XCTAssertEqual(layers.badgeText.string as? String, "\(MultiAgentEffectsPlan.badgeCeiling)+")
        XCTAssertEqual(layers.badge.frame.minY, frame.minY, accuracy: 0.001)
        XCTAssertEqual(layers.badge.frame.maxX, frame.maxX + AgentAlertLayers.badgeOverhang, accuracy: 0.001)
    }
}
