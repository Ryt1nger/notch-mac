import XCTest
import Foundation
@testable import NotchMac

final class CountdownTests: XCTestCase {
    func testPauseResumeAndDeadline() {
        var c = Countdown()
        let start = Date(timeIntervalSince1970: 100)
        c.configure(60)
        c.start(at: start)
        c.pause(at: start.addingTimeInterval(10.5))
        XCTAssertEqual(c.phase, .paused)
        XCTAssertEqual(c.seconds, 50)
        c.start(at: start.addingTimeInterval(100))
        c.update(at: start.addingTimeInterval(150))
        XCTAssertEqual(c.phase, .finished)
        XCTAssertEqual(c.seconds, 0)
        c.reset()
        XCTAssertEqual(c.seconds, 60)
        XCTAssertEqual(c.phase, .ready)
    }
    func testFormatting() {
        XCTAssertEqual(Countdown.format(65), "01:05")
        XCTAssertEqual(Countdown.format(3600), "1:00:00")
        XCTAssertEqual(Countdown.format(0), "00:00")
    }
}
