import XCTest
@testable import Search
import CefKit

final class ChromiumEngineTests: XCTestCase {
    func testOnlyWebAddressesUseTheAlternateEngine() throws {
        for address in ["https://example.org", "http://ras-02:4141", "http://[::1]/"] {
            XCTAssertTrue(SavannahEngine.supports(try XCTUnwrap(URL(string: address))), address)
        }
        for address in ["file:///tmp/notes.md", "search://settings", "about:blank", "data:text/plain,test",
                        "javascript:void(0)", "https:relative", "webkit-extension://id/page"] {
            XCTAssertFalse(SavannahEngine.supports(try XCTUnwrap(URL(string: address))), address)
        }
    }

    @MainActor
    func testSettingsHasOneEngineChoiceInGeneral() throws {
        TestWorld.enter()
        let choices = SettingsIndex.items.filter { $0.id == "general.engine" }
        XCTAssertEqual(choices.count, 1)
        let choice = try XCTUnwrap(choices.first)
        XCTAssertEqual(choice.group, "browser")
        XCTAssertTrue(choice.words.contains("chromium"))
        XCTAssertTrue(choice.words.contains("webkit"))
    }

    /// WebKit's cookies as Chromium keeps them: a stale one is left behind,
    /// and one that names no SameSite stays sent with cross-site requests
    /// (WebKit's way) when it is secure, so an embedded sign-in still works.
    @MainActor
    func testWebKitCookiesComeOverAsWebKitSendsThem() throws {
        func cookie(_ more: [HTTPCookiePropertyKey: Any]) throws -> HTTPCookie {
            var properties: [HTTPCookiePropertyKey: Any] = [.name: "sid", .value: "ada", .domain: ".example.org", .path: "/",
                                                            .expires: Date().addingTimeInterval(3600)]
            properties.merge(more) { $1 }
            return try XCTUnwrap(HTTPCookie(properties: properties))
        }
        let secure = try XCTUnwrap(ChromiumTransfer.chromium(try cookie([.secure: "TRUE"])))
        XCTAssertEqual(secure.sameSite, .none)
        XCTAssertTrue(secure.isSecure)
        XCTAssertEqual(secure.domain, ".example.org")
        XCTAssertEqual(secure.value, "ada")
        XCTAssertEqual(ChromiumTransfer.chromium(try cookie([:]))?.sameSite, .unspecified)
        XCTAssertEqual(ChromiumTransfer.chromium(try cookie([.sameSitePolicy: "strict"]))?.sameSite, .strict)
        XCTAssertEqual(ChromiumTransfer.chromium(try cookie([.sameSitePolicy: "lax", .secure: "TRUE"]))?.sameSite, .lax)
        XCTAssertNil(ChromiumTransfer.chromium(try cookie([.expires: Date().addingTimeInterval(-60)])))
        let session = try XCTUnwrap(HTTPCookie(properties: [.name: "s", .value: "1", .domain: "example.org", .path: "/"]))
        XCTAssertNil(ChromiumTransfer.chromium(session)?.expirationDate, "a session cookie stays one")
    }

    @MainActor
    func testASiteWhoseVideoNeedsWebKitKeepsItsSubdomains() throws {
        let saved = Store.settings.object(forKey: SavannahEngine.webKitSitesKey)
        defer { Store.settings.set(saved, forKey: SavannahEngine.webKitSitesKey) }
        SavannahEngine.webKitSites = []
        func url(_ s: String) throws -> URL { try XCTUnwrap(URL(string: s)) }
        SavannahEngine.keepForWebKit(try url("https://www.Instagram.com/reel/1"))
        SavannahEngine.keepForWebKit(try url("https://instagram.com/p/2"))
        XCTAssertEqual(SavannahEngine.webKitSites, ["instagram.com"], "kept once, without www")
        for address in ["https://instagram.com", "https://www.instagram.com/x", "https://help.instagram.com"] {
            XCTAssertTrue(SavannahEngine.needsWebKit(try url(address)), address)
        }
        for address in ["https://notinstagram.com", "https://instagram.com.example.org", "https://youtube.com"] {
            XCTAssertFalse(SavannahEngine.needsWebKit(try url(address)), address)
        }
    }
}
