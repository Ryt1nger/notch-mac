import XCTest
import SwiftUI
@testable import NotchMac

final class LockScreenTests: XCTestCase {
    func testVisibilityFailsClosed() {
        XCTAssertTrue(LockScreenVisibility.allows(locked: true, onConsole: true, loginDone: true, displaySleeping: false, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: false, onConsole: true, loginDone: true, displaySleeping: false, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: true, onConsole: nil, loginDone: true, displaySleeping: false, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: true, onConsole: false, loginDone: true, displaySleeping: false, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: true, onConsole: true, loginDone: false, displaySleeping: false, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: true, onConsole: true, loginDone: true, displaySleeping: true, enabled: true))
        XCTAssertFalse(LockScreenVisibility.allows(locked: true, onConsole: true, loginDone: true, displaySleeping: false, enabled: false))
    }

    func testClockGlyphPathFitsFrame() {
        let frame = CGRect(x: 0, y: 0, width: 135, height: 38)
        let path = ClockGlyphs(text: "12:36", size: 45).path(in: frame)
        XCTAssertFalse(path.isEmpty)
        let b = path.boundingRect
        XCTAssertGreaterThan(b.width, 0)
        XCTAssertLessThanOrEqual(b.width, frame.width + 0.01)
        XCTAssertLessThanOrEqual(b.height, frame.height + 0.01)
    }
}
