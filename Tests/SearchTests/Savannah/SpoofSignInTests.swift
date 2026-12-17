import XCTest
@testable import Search

/// A spoofed site's sign-in keeps the site's identity all the way through
/// (SpoofAgent.carries).
final class SpoofSignInTests: XCTestCase {
    private let onenote = URL(string: "https://onenote.cloud.microsoft/notebooks/")!
    private let login = URL(string: "https://login.microsoftonline.com/common/oauth2/authorize")!
    private let mysignins = URL(string: "https://mysignins.microsoft.com/register")!
    private func spoofed(_ url: URL?) -> Bool { url?.host() == "onenote.cloud.microsoft" }

    func testSignInFromASpoofedSiteKeepsItsIdentity() {
        XCTAssertTrue(SpoofAgent.carries(from: onenote, carried: false, to: login, isSpoofed: spoofed))
        XCTAssertTrue(SpoofAgent.carries(from: login, carried: true, to: mysignins, isSpoofed: spoofed),
                      "the next sign-in page, a navigation of its own")
    }

    func testSignInFromElsewhereStaysWebKits() {
        XCTAssertFalse(SpoofAgent.carries(from: URL(string: "https://example.com")!, carried: false, to: login, isSpoofed: spoofed))
        XCTAssertFalse(SpoofAgent.carries(from: login, carried: false, to: mysignins, isSpoofed: spoofed))
        XCTAssertFalse(SpoofAgent.carries(from: nil, carried: false, to: login, isSpoofed: spoofed))
    }

    func testOnlySignInPagesCarryIt() {
        XCTAssertFalse(SpoofAgent.carries(from: login, carried: true, to: URL(string: "https://example.com")!, isSpoofed: spoofed))
    }
}
