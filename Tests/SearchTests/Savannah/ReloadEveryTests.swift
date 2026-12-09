import XCTest
@testable import Search

/// Reload Every (ReloadEvery.swift): the choices as the menu says them, a
/// tab set and unset, and the pages that are left alone when the time comes.
@MainActor
final class ReloadEveryTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testTheChoicesReadAsTheMenuSaysThem() {
        XCTAssertEqual(ReloadEvery.choices.map(ReloadEvery.name),
                       ["1 Minute", "5 Minutes", "15 Minutes", "30 Minutes", "1 Hour"])
    }

    func testATabIsSetAndStopped() {
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        let tab = browser.benchOpen(URL(string: "https://example.com/")!)
        let reloading = ReloadEvery()
        XCTAssertNil(reloading.every(tab))
        reloading.set(tab, to: 5)
        XCTAssertEqual(reloading.every(tab), 5)
        reloading.set(tab, to: 15)
        XCTAssertEqual(reloading.every(tab), 15, "a new choice in place of the old")
        reloading.set(tab, to: nil)
        XCTAssertNil(reloading.every(tab))
    }

    func testAPageAsleepOrLoadingIsLeftAlone() {
        XCTAssertTrue(ReloadEvery.reloads(asleep: false, loading: false))
        XCTAssertFalse(ReloadEvery.reloads(asleep: true, loading: false), "not woken")
        XCTAssertFalse(ReloadEvery.reloads(asleep: false, loading: true), "left to finish")
    }
}
