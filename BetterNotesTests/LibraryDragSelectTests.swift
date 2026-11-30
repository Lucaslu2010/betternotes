import XCTest
@testable import BetterNotes

final class LibraryDragSelectTests: XCTestCase {
    private func velocity(_ y: CGFloat) -> CGFloat {
        LibraryDragSelect.autoScrollVelocity(fingerY: y, top: 100, bottom: 900)
    }

    func testMiddleOfTheListDoesNotScroll() {
        XCTAssertEqual(velocity(500), 0)
        XCTAssertEqual(velocity(190), 0)   // exactly at the edge of the top zone
        XCTAssertEqual(velocity(810), 0)
    }

    func testNearTheTopScrollsUpAndNearTheBottomScrollsDown() {
        XCTAssertLessThan(velocity(150), 0)
        XCTAssertGreaterThan(velocity(850), 0)
    }

    func testSpeedGrowsTowardTheEdgeAndIsCappedPastIt() {
        XCTAssertGreaterThan(velocity(950), velocity(850))
        XCTAssertGreaterThan(velocity(850), velocity(820))
        XCTAssertEqual(velocity(2000), velocity(1500))   // beyond the edge stops accelerating
        XCTAssertEqual(velocity(-500), velocity(-900))
    }

    func testTopAndBottomAreSymmetric() {
        XCTAssertEqual(velocity(140), -velocity(860), accuracy: 0.001)
    }
}
