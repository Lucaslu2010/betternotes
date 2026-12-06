import XCTest
@testable import BetterNotes

final class RecentSearchesTests: XCTestCase {
    func testNewestFirstAndCaseInsensitiveDedupe() {
        var stored = ""
        stored = RecentSearches.adding("physics", to: stored)
        stored = RecentSearches.adding("algebra", to: stored)
        stored = RecentSearches.adding("Physics", to: stored)
        XCTAssertEqual(RecentSearches.list(stored), ["Physics", "algebra"])
    }

    func testLimitBlankAndMultilineAreHandled() {
        var stored = ""
        for i in 0..<12 { stored = RecentSearches.adding("q\(i)", to: stored) }
        XCTAssertEqual(RecentSearches.list(stored).count, RecentSearches.limit)
        XCTAssertEqual(RecentSearches.list(stored).first, "q11")
        XCTAssertEqual(RecentSearches.adding("   ", to: stored), stored)
        XCTAssertEqual(RecentSearches.adding("a\nb", to: stored), stored)
    }
}
