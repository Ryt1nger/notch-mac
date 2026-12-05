import XCTest
@testable import NotchMac
final class GeometryTests: XCTestCase {
    func testEasingEndpointsAndMidpoint() {
        XCTAssertEqual(eased(-1), 0)
        XCTAssertEqual(eased(0.5), 0.5)
        XCTAssertEqual(eased(2), 1)
        XCTAssertLessThan(eased(0.25), eased(0.75))
    }
    func testShapeHitArea() {
        let path = NotchShape().path(in: CGRect(x: 0, y: 0, width: 620, height: 200))
        XCTAssertTrue(path.contains(CGPoint(x: 310, y: 100)))
        XCTAssertFalse(path.contains(CGPoint(x: 1, y: 198)))
    }
}
