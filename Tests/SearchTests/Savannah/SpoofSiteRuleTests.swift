import XCTest
@testable import Search

/// Spoof Mode for This Site (Spoof.swift) on a website a parent domain's
/// rule covers: the switch never takes Spoof Mode off every subdomain of it,
/// and Settings' find field shows Spoof Mode's switches as they stand.
@MainActor
final class SpoofSiteRuleTests: XCTestCase {
    private var savedSites: [SpoofSite] = []

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        super.setUp()
        let store = SpoofStore.shared
        savedSites = store.sites
        store.sites.forEach(store.remove)
    }

    override func tearDown() {
        let store = SpoofStore.shared
        store.sites.forEach(store.remove)
        savedSites.forEach(store.add)
        super.tearDown()
    }

    private func url(_ text: String) throws -> URL { try XCTUnwrap(URL(string: text)) }

    func testTheSwitchLeavesAParentDomainsRuleAlone() throws {
        let store = SpoofStore.shared
        store.add(SpoofSite(host: "example.com", includeSubdomains: true))
        let mail = try url("https://mail.example.com/inbox")
        XCTAssertTrue(store.applies(to: mail))
        XCTAssertEqual(store.coveringRule(for: mail)?.host, "example.com")

        XCTAssertFalse(store.toggle(mail), "nothing changed here")
        XCTAssertTrue(store.applies(to: try url("https://docs.example.com/")), "the other subdomains keep it")
        XCTAssertEqual(store.sites.map(\.host), ["example.com"])
        XCTAssertFalse(store.set(false, for: mail), "the site card's switch says so too")
        XCTAssertTrue(store.set(true, for: mail), "already on: nothing to do")
    }

    func testARuleForThisHostStillTurnsOff() throws {
        let store = SpoofStore.shared
        let site = try url("https://teams.example.org/")
        XCTAssertTrue(store.toggle(site))
        XCTAssertTrue(store.applies(to: site))
        XCTAssertNil(store.coveringRule(for: site), "named itself, not covered")
        XCTAssertTrue(store.toggle(site))
        XCTAssertFalse(store.applies(to: site))
        XCTAssertTrue(store.sites.isEmpty)
    }

    // Its own rule beside a parent's that covers it: taking it away would
    // change nothing on the page, so nothing changes and Settings is asked.
    func testAHostNamedBesideItsParentIsForSettings() throws {
        let store = SpoofStore.shared
        store.add(SpoofSite(host: "example.com", includeSubdomains: true))
        store.add(SpoofSite(host: "mail.example.com"))
        let mail = try url("https://mail.example.com/")
        XCTAssertFalse(store.toggle(mail), "changed nothing: the parent's rule still covers it")
        XCTAssertFalse(store.set(false, for: mail))
        XCTAssertEqual(store.sites.map(\.host), ["example.com", "mail.example.com"], "both rules stay")
        XCTAssertTrue(store.applies(to: mail))
    }

    func testFindShowsSpoofModesSwitchesNotAlwaysOn() throws {
        for id in SavannahSettingsControl.spoofFeatures.keys {
            let row = try XCTUnwrap(SettingsIndex.item(id), id)
            XCTAssertNotEqual(row.kind, .note, "\(id): a switch, not Always on")
            XCTAssertTrue(SavannahSettingsControl.draws(id), id)
        }
        let fullscreen = SettingsIndex.find("fullscreen lock")
        XCTAssertTrue(fullscreen.contains { $0.id == "spoof.fullscreen" && $0.kind != .note })
        XCTAssertFalse(SettingsIndex.items.contains { $0.group == "spoof" && $0.kind == .note },
                       "nothing of Spoof Mode's under Always on")
    }
}
