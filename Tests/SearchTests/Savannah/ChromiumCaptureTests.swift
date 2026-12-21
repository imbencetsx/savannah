import CefKit
import WebKit
import XCTest
@testable import Search

/// A Chromium page's camera and microphone requests, as Search's card asks
/// them (ChromiumCapture).
@MainActor
final class ChromiumCaptureTests: XCTestCase {
    func testTheDevicesAskedFor() {
        XCTAssertEqual(ChromiumCapture.type(of: .microphone), .microphone)
        XCTAssertEqual(ChromiumCapture.type(of: .camera), .camera)
        XCTAssertEqual(ChromiumCapture.type(of: [.camera, .microphone]), .cameraAndMicrophone)
        XCTAssertEqual(ChromiumCapture.type(of: [.camera, .cameraPanTiltZoom]), .camera)
    }

    func testAnythingElseIsStillRefused() {
        XCTAssertNil(ChromiumCapture.type(of: .geolocation))
        XCTAssertNil(ChromiumCapture.type(of: .screenCapture))
        XCTAssertNil(ChromiumCapture.screen(of: .geolocation))
        XCTAssertNil(ChromiumCapture.screen(of: .microphone))
        XCTAssertNil(ChromiumCapture.type(of: [.microphone, .notifications]))
        XCTAssertNil(ChromiumCapture.type(of: []))
    }

    func testTheSiteIsKeptAsWebKitsIs() {
        XCTAssertEqual(ChromiumCapture.site(of: URL(string: "https://www.instagram.com")!), "https://www.instagram.com")
        XCTAssertEqual(ChromiumCapture.site(of: URL(string: "https://Example.com:443/")!), "https://example.com")
        XCTAssertEqual(ChromiumCapture.site(of: URL(string: "http://127.0.0.1:8080")!), "http://127.0.0.1:8080")
        XCTAssertNil(ChromiumCapture.site(of: URL(string: "about:blank")!))
    }

    func testTheScreenAndItsSound() {
        XCTAssertEqual(ChromiumCapture.screen(of: .screenCapture), false)
        XCTAssertEqual(ChromiumCapture.screen(of: [.screenCapture, .systemAudioCapture]), true)
        XCTAssertNil(ChromiumCapture.screen(of: .systemAudioCapture))
        XCTAssertNil(ChromiumCapture.screen(of: [.screenCapture, .camera]))
    }

    func testSeveralDownloadsAreAllowedAsInWebKit() {
        XCTAssertTrue(ChromiumCapture.allowedOutright(.multipleDownloads))
        XCTAssertFalse(ChromiumCapture.allowedOutright([.multipleDownloads, .camera]))
        XCTAssertFalse(ChromiumCapture.allowedOutright(.geolocation))
    }
}
