import AppKit
import ImageIO

/// How light the desktop picture is, for the sidebar's ink on savannah's
/// glass (TabGlow.Surface.glass). Ink was worked out as though dark glass
/// lay under the space's colour; but glass turned up to Transparency lets
/// the desktop through, and over a light picture a white space's sidebar
/// came out a light grey under white ink, which hardly read.
///
/// Measured once per picture, from a small thumbnail. A picture kept where
/// reading it would make macOS ask (Desktop, Documents, Downloads, iCloud
/// Drive, another disk) is never read: the ink goes as before.
@MainActor
enum DesktopBehind {
    /// How much of the desktop savannah's glass lets through at
    /// Transparency one, read off a screenshot: a white space at
    /// Transparency 0.92 over a picture of mean grey 0.41 drew its sidebar
    /// at 0.55, white ink 3.4 : 1 on it and black 6.2 : 1.
    nonisolated static let seen = 0.75

    private static var kept: (url: URL, grey: Double?)?

    /// The picture's mean lightness as an sRGB grey, 0 to 1; nil unknown.
    static func grey(on screen: NSScreen?) -> Double? {
        guard let screen = screen ?? NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        if let kept, kept.url == url { return kept.grey }
        let grey = readable(url) ? measure(url) : nil
        kept = (url, grey)
        return grey
    }

    /// The grey under the colour on glass whose own grey is BASE, with the
    /// desktop showing through by Transparency CLEAR.
    nonisolated static func under(base: Double, desktop: Double?, clear: Double) -> Double {
        guard let desktop else { return base }
        return base + seen * min(max(clear, 0), 1) * (desktop - base)
    }

    /// Not in a folder macOS guards, nor on another disk.
    nonisolated static func readable(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let path = url.standardizedFileURL.path
        if path.hasPrefix("/Volumes/") { return false }
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let guarded = ["Desktop", "Documents", "Downloads", "Library/Mobile Documents", "Library/CloudStorage"]
        return !guarded.contains { path.hasPrefix(home + "/" + $0 + "/") }
    }

    /// The picture's mean relative luminance, encoded back to an sRGB grey.
    nonisolated static func measure(_ url: URL) -> Double? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 32] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let (w, h) = (image.width, image.height)
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var sum = 0.0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            sum += ArdiaColour.unitRelativeLuminance([Double(bytes[i]) / 255, Double(bytes[i + 1]) / 255,
                                                       Double(bytes[i + 2]) / 255])
        }
        return ArdiaColour.encode(sum / Double(w * h))
    }
}
