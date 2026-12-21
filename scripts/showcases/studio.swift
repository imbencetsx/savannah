// Takes the pictures Settings shows (scripts/showcases/take.py): a wallpaper
// of savannah's own in a window at the desktop's level, and pictures of it
// with one app's windows over it and no other, so their glass is drawn over
// the wallpaper by the Mac itself. Nothing else on the screen is ever in a
// picture: the capture's filter names the windows it may hold.
//
//   studio WALLPAPER.png PID
// then on stdin: OUT.png X Y W H   (points, from the screen's top left)
//            or: windows           (the app's windows, one a line)
//            or: wallpaper FILE
import AppKit
import ScreenCaptureKit

setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let pid = pid_t(CommandLine.arguments[2])!
let screen = NSScreen.screens[0]
let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
window.ignoresMouseEvents = true
window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
let view = NSImageView(frame: NSRect(origin: .zero, size: screen.frame.size))
view.imageScaling = .scaleAxesIndependently
view.image = NSImage(contentsOfFile: CommandLine.arguments[1])
window.contentView = view
window.orderFrontRegardless()

func shoot(_ out: String, _ rect: CGRect) async throws {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    let ours = content.windows.filter {
        $0.owningApplication?.processID == pid || $0.windowID == CGWindowID(window.windowNumber)
    }
    let filter = SCContentFilter(display: content.displays.first { $0.displayID == CGMainDisplayID() }!, including: ours)
    let configuration = SCStreamConfiguration()
    configuration.sourceRect = rect
    configuration.width = Int(rect.width * 2)
    configuration.height = Int(rect.height * 2)
    configuration.showsCursor = false
    configuration.captureResolution = .best
    configuration.colorSpaceName = CGColorSpace.displayP3
    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: out))
}

Task { @MainActor in
    print("ready \(Int(screen.frame.width)) \(Int(screen.frame.height))")
    let lines = AsyncStream<String> { stream in
        Thread.detachNewThread { while let line = readLine() { stream.yield(line) }; stream.finish() }
    }
    for await line in lines {
        let words = line.split(separator: " ").map(String.init)
        if words.first == "windows" {
            let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let found = (content?.windows ?? []).filter { $0.owningApplication?.processID == pid && $0.frame.width > 100 }
            print("windows " + found.map { "\(Int($0.frame.minX)),\(Int($0.frame.minY)),\(Int($0.frame.width)),\(Int($0.frame.height)),\($0.windowLayer),\(($0.title ?? "").replacingOccurrences(of: " ", with: "_"))" }.joined(separator: " "))
        } else if words.first == "wallpaper" {
            view.image = NSImage(contentsOfFile: words[1]); print("done")
        } else if words.count == 5 {
            let n = words[1...].compactMap(Double.init)
            do { try await shoot(words[0], CGRect(x: n[0], y: n[1], width: n[2], height: n[3])); print("done") }
            catch { print("error \(error)") }
        }
    }
    exit(0)
}
app.run()
