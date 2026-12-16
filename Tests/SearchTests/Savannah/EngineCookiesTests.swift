import CefKit
import XCTest
@testable import Search

/// Sign-ins kept alike in WebKit and Chromium (EngineCookies): what goes
/// which way, from what each side has and what they last agreed on.
final class EngineCookiesTests: XCTestCase {
    typealias Side = EngineCookies.Side
    let later = Date().addingTimeInterval(86_400), sooner = Date().addingTimeInterval(3_600)

    func testAlikeGoesNowhere() {
        let plan = EngineCookies.plan(webkit: ["a": Side(value: "1")], chromium: ["a": Side(value: "1")], base: [:])
        XCTAssertEqual(plan, EngineCookies.Plan(base: ["a": "1"]))
    }

    func testOneSidesNewCookieGoesToTheOther() {
        let plan = EngineCookies.plan(webkit: ["w": Side(value: "1")], chromium: ["c": Side(value: "2")], base: [:])
        XCTAssertEqual(plan.toChromium, ["w"])
        XCTAssertEqual(plan.toWebKit, ["c"])
        XCTAssertEqual(plan.base, ["w": "1", "c": "2"])
    }

    func testAChangeGoesFromWhereItWasMade() {
        let base = ["a": "old", "b": "old"]
        let plan = EngineCookies.plan(webkit: ["a": Side(value: "new"), "b": Side(value: "old")],
                                      chromium: ["a": Side(value: "old"), "b": Side(value: "newer")], base: base)
        XCTAssertEqual(plan.toChromium, ["a"])
        XCTAssertEqual(plan.toWebKit, ["b"])
        XCTAssertEqual(plan.base, ["a": "new", "b": "newer"])
    }

    func testASignOutOnOneSideSignsOutTheOther() {
        let base = ["a": "1", "b": "2"]
        let plan = EngineCookies.plan(webkit: ["b": Side(value: "2")], chromium: ["a": Side(value: "1")], base: base)
        XCTAssertEqual(plan.deleteInChromium, ["a"])
        XCTAssertEqual(plan.deleteInWebKit, ["b"])
        XCTAssertTrue(plan.base.isEmpty)
    }

    func testNothingNeverAgreedOnIsDeleted() {
        // At launch, one side may not have its own back yet.
        let plan = EngineCookies.plan(webkit: [:], chromium: ["a": Side(value: "1")], base: [:])
        XCTAssertTrue(plan.deleteInChromium.isEmpty)
        XCTAssertEqual(plan.toWebKit, ["a"])
    }

    func testChangedOnBothTheLongerLastingWins() {
        let plan = EngineCookies.plan(webkit: ["a": Side(value: "w", expires: later)],
                                      chromium: ["a": Side(value: "c", expires: sooner)], base: ["a": "old"])
        XCTAssertEqual(plan.toChromium, ["a"])
        let session = EngineCookies.plan(webkit: ["a": Side(value: "w")], chromium: ["a": Side(value: "c")], base: [:])
        XCTAssertEqual(session.toWebKit, ["a"], "lasting alike: Chromium's, the one in use")
    }

    func testChromiumsCookieComesToWebKitAsItWas() throws {
        let made = try XCTUnwrap(EngineCookies.webkit(CefProfile.Cookie(
            name: "sid", value: "x", domain: ".example.org", path: "/app", isSecure: true, isHTTPOnly: true,
            expirationDate: later, sameSite: .lax)))
        XCTAssertEqual(made.domain, ".example.org")
        XCTAssertEqual(made.path, "/app")
        XCTAssertTrue(made.isSecure)
        XCTAssertTrue(made.isHTTPOnly)
        XCTAssertEqual(made.sameSitePolicy, .sameSiteLax)
        XCTAssertEqual(try XCTUnwrap(made.expiresDate).timeIntervalSince1970, later.timeIntervalSince1970, accuracy: 1)
        let session = try XCTUnwrap(EngineCookies.webkit(CefProfile.Cookie(name: "s", value: "1", domain: "example.org")))
        XCTAssertTrue(session.isSessionOnly)
    }
}

@MainActor
final class EngineCookiesHostTests: XCTestCase {
    func testHostCookieGoesToChromiumWithoutADomain() throws {
        let host = try XCTUnwrap(HTTPCookie(properties: [.name: "__Host-GAPS", .value: "1", .domain: "accounts.google.com",
                                                         .path: "/", .secure: "TRUE"]))
        let made = try XCTUnwrap(ChromiumTransfer.chromium(host))
        XCTAssertEqual(made.domain, "", "a host cookie set with a domain becomes a domain cookie")
        XCTAssertEqual(ChromiumTransfer.url(for: host)?.absoluteString, "https://accounts.google.com/")
    }

    func testDomainCookieKeepsItsDomain() throws {
        let shared = try XCTUnwrap(HTTPCookie(properties: [.name: "SID", .value: "1", .domain: ".google.com", .path: "/"]))
        XCTAssertEqual(ChromiumTransfer.chromium(shared)?.domain, ".google.com")
        XCTAssertEqual(ChromiumTransfer.url(for: shared)?.absoluteString, "http://google.com/")
    }

    func testStraysAreTheDomainDoublesOfHostCookies() {
        let strays = EngineCookies.strays([
            ("NID", "accounts.google.com", "/", "1"), ("NID", ".accounts.google.com", "/", "1"),
            ("SID", ".google.com", "/", "2"),
            ("a", "example.com", "/", "3"), ("a", ".example.com", "/x", "3"),
            ("__Host-GAPS", "accounts.google.com", "/", "new"), ("__Host-GAPS", ".accounts.google.com", "/", "old"),
        ])
        XCTAssertEqual(strays, [EngineCookies.same("NID", ".accounts.google.com", "/"),
                                EngineCookies.same("__Host-GAPS", ".accounts.google.com", "/")])
    }

    /// A site's own domain cookie beside its host cookie, with a value of
    /// its own (a sign-in shared with its subdomains), stays.
    func testASitesOwnDomainCookieStays() {
        let strays = EngineCookies.strays([
            ("session", "example.com", "/", "host"), ("session", ".example.com", "/", "shared"),
        ])
        XCTAssertTrue(strays.isEmpty)
    }
}
