import XCTest
@testable import NotchMac

final class NativeMediaTests: XCTestCase {
    func testNativePayload() {
        let t = NativeMedia.decode(["bundleIdentifier":"test.player", "title":"Track", "artist":"Artist", "playing":true, "duration":120.0, "elapsedTimeNow":25.0, "artworkData":"AQID", "supportedCommands":[["id":2,"enabled":true],["id":4,"enabled":false]]])
        XCTAssertEqual(t?.title, "Track")
        XCTAssertEqual(t?.nativeBundle, "test.player")
        XCTAssertEqual(t?.position, 25)
        XCTAssertEqual(t?.commands, [2])
        XCTAssertEqual(t?.artworkData, Data([1,2,3]))
    }
    func testInvalidPayload() {
        XCTAssertNil(NativeMedia.decode(["title":"Track"]))
    }
}
