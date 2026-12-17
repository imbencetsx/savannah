import XCTest
@testable import Search

final class SessionReuseTests: XCTestCase {
    func testOverlappingFirstRequestsShareThePublishedSession() {
        // Re-enter while the first factory is outside the lock, as a second
        // extension fetch can do before the first publishes its session.
        let purpose = UUID().uuidString
        let published = URLSession(configuration: .ephemeral)
        let result = ProxyNetwork.kept(purpose) {
            _ = ProxyNetwork.kept(purpose) { published }
            return URLSession(configuration: .ephemeral)
        }
        XCTAssertTrue(result === published)
    }
}
