import XCTest
@testable import Search

/// Links from other apps open as a full tab unless small windows are turned [savannah]
// [savannah] begin
/// on, new install or old (Preferences.settleLittleLinks), each in a
/// settings suite of its own, removed afterwards.
// [savannah] end
final class LittleLinksDefaultTests: XCTestCase {
    private var suite = ""
    private var store: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "com.officecommun.search.test.little-default-\(getpid())-\(UUID().uuidString)"
        store = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suite)
        store = nil
        super.tearDown()
    }

    private var little: Bool? { store.object(forKey: Preferences.littleKey) as? Bool }

    func testANewInstallOpensLinksAsTabs() { // [savannah]
        Preferences.settleLittleLinks(in: store)
        XCTAssertEqual(little, false) // [savannah]
    }

    func testAnInstallFromBeforeKeepsThemOff() {
        for key in ["welcomed", "glyph", "passkeys.for", "passkeys.entitled"] {
            store.removePersistentDomain(forName: suite)
            store.set(key == "glyph" ? "letters" as Any : true as Any, forKey: key)
            Preferences.settleLittleLinks(in: store)
            XCTAssertEqual(little, false, "an install with \(key) written")
        }
    }

    func testAChoiceMadeStands() {
        store.set(true, forKey: "welcomed")
        store.set(true, forKey: Preferences.littleKey)
        Preferences.settleLittleLinks(in: store)
        XCTAssertEqual(little, true)

        store.removePersistentDomain(forName: suite)
        store.set(false, forKey: Preferences.littleKey)
        Preferences.settleLittleLinks(in: store)
        XCTAssertEqual(little, false)
    }

    /// Small windows turned on after the first launch stay on. [savannah]
    func testSettledOnceForANewInstall() {
        Preferences.settleLittleLinks(in: store)
        store.set(true, forKey: Preferences.littleKey) // [savannah]
        Preferences.settleLittleLinks(in: store)
        XCTAssertEqual(little, true)
    }
}
