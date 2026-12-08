import AppKit
import CoreImage

// [savannah] The window's three buttons at rest, in place of Search's
// RestingLights (Stage.swift): with Grey traffic lights on, all three wear
// the middle button's own shape and gloss, turned grey, whether the app is
// in front or not, and show their colours only under the pointer, as macOS
// does. Off, the default, they are the Mac's own: in colour while the
// window is in front. Kept up by ContentView (App.swift).

/// Uses the middle window button's shape and finish for all three at rest.
final class GreyLights: NSView {
    static let key = "window.lights.grey"
    /// Whether the buttons are grey at rest. Off unless turned on.
    static var wanted: Bool {
        get { Store.settings.bool(forKey: key) }
        set {
            Store.settings.set(newValue, forKey: key)
            refreshAll()
        }
    }

    /// Every window's buttons, as the setting now has them.
    static func refreshAll() {
        for window in NSApp.windows {
            guard let titlebar = window.standardWindowButton(.closeButton)?.superview else { continue }
            for view in titlebar.subviews.compactMap({ $0 as? GreyLights }) {
                view.updateVisibility()
                view.needsDisplay = true
            }
        }
    }

    private static let imageContext = CIContext()
    private static let linearRGB = CGColorSpace(name: CGColorSpace.linearSRGB)
    private var buttons: [NSButton] = []
    private var spots: [CGRect] = []
    private var image: NSImage?
    private weak var reference: NSButton?
    private var active = false
    private var fullScreen = false
    private var hovering = false {
        didSet {
            guard hovering != oldValue else { return }
            if hovering || image != nil {
                updateVisibility()
            } else {
                // Give AppKit time to clear its hover symbols before sampling.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    guard let self, !self.hovering else { return }
                    self.updateVisibility()
                    self.needsDisplay = true
                }
            }
        }
    }

    func setFullScreen(_ value: Bool) {
        guard fullScreen != value else { return }
        fullScreen = value
        updateVisibility()
    }

    func updateVisibility() {
        isHidden = fullScreen || hovering || !Self.wanted
        showNativeButtons(isHidden || image == nil)
    }

    func measure(_ current: [NSButton], reference: NSButton?) {
        if buttons != current || self.reference !== reference { invalidateImages() }
        buttons = current
        self.reference = reference
        let measured = current.map { $0.convert($0.bounds, to: self) }
        if measured != spots {
            spots = measured
            updateTrackingAreas()
        }
        needsDisplay = true
        refreshHover()
        updateVisibility()
    }

    func refreshHover() {
        let isActive = window?.isKeyWindow == true && NSApp.isActive
        if active != isActive {
            active = isActive
            invalidateImages()
        }
        // In front or behind: macOS lights the buttons under the pointer
        // either way (#1838).
        let pointer = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
        hovering = !Self.drawn(spots: spots, pointer: pointer)
    }

    /// Whether the grey circles are drawn with the pointer at `pointer`:
    /// not while it is over the buttons, the gaps between them included, as
    /// macOS lights all three at once.
    static func drawn(spots: [CGRect], pointer: NSPoint?) -> Bool {
        guard let pointer, let group = group(spots) else { return true }
        return !group.contains(pointer)
    }

    private static func group(_ spots: [CGRect]) -> CGRect? {
        guard let first = spots.first else { return nil }
        return spots.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -3, dy: -3)
    }

    private var tracking: NSTrackingArea?

    /// With the app behind, no local event monitor hears the pointer: a
    /// tracking area of its own over the buttons does.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = nil
        guard let group = Self.group(spots) else { return }
        let area = NSTrackingArea(rect: group, options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { refreshHover() }
    override func mouseExited(with event: NSEvent) { refreshHover() }

    /// The pointer over the buttons: macOS lights them up, colours and
    /// signs, even with the app in the background, and these drawn on top
    /// left grey circles over them, half covering what macOS drew (#1838,
    /// seen on Sequoia in every layout). They step aside while it is there.
    override func draw(_ dirty: NSRect) {
        guard !hovering, Self.wanted else { return }
        if image == nil, let reference { image = grayImage(of: reference) }
        guard let image else { return }
        for (button, spot) in zip(buttons, spots) where spot.intersects(dirty) && !button.isHidden {
            image.draw(in: spot)
        }
        // Hide the native pixels so their tints cannot show through the rim.
        // Keep the NSButtons themselves visible to AppKit hit testing.
        showNativeButtons(false)
    }

    private func showNativeButtons(_ visible: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for button in buttons { button.layer?.opacity = visible ? 1 : 0 }
        CATransaction.commit()
    }

    private func grayImage(of button: NSButton) -> NSImage? {
        guard let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds) else { return nil }
        button.cacheDisplay(in: button.bounds, to: bitmap)
        guard let source = bitmap.cgImage else { return nil }
        let gray = CIImage(cgImage: source).applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        // Match the gray at the center without flattening the button's shading.
        let center = gray.extent.insetBy(dx: gray.extent.width / 4, dy: gray.extent.height / 4)
        let average = gray.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: center)])
        var pixel = SIMD4<Swift.Float>(repeating: 0)
        Self.imageContext.render(average, toBitmap: &pixel, rowBytes: MemoryLayout.size(ofValue: pixel),
                                 bounds: average.extent, format: .RGBAf, colorSpace: Self.linearRGB)
        let shade = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.30 : 0.80
        let target = pow((shade + 0.055) / 1.055, 2.4)
        let shift = target - Double(pixel.x)
        let balanced = gray.applyingFilter("CIColorMatrix", parameters: [
            "inputBiasVector": CIVector(x: shift, y: shift, z: shift, w: 0)
        ])
        guard let image = Self.imageContext.createCGImage(balanced, from: gray.extent) else { return nil }
        return NSImage(cgImage: image, size: button.bounds.size)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        invalidateImages()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        invalidateImages()
    }

    private func invalidateImages() {
        image = nil
        showNativeButtons(true)
        needsDisplay = true
    }

    /// Let the native buttons handle clicks and accessibility.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The window or the app coming to the front or going behind: the grey
    /// made again for it, and shown again with the pointer away from the
    /// buttons. Mouse moves alone told it only while the window had the keys.
    private var watching: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        guard let window else { return }
        let center = NotificationCenter.default
        let names: [(NSNotification.Name, AnyObject?)] = [
            (NSWindow.didBecomeKeyNotification, window), (NSWindow.didResignKeyNotification, window),
            (NSApplication.didBecomeActiveNotification, NSApp), (NSApplication.didResignActiveNotification, NSApp),
        ]
        watching = names.map { name, object in
            center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshHover() }
            }
        }
    }

    deinit {
        watching.forEach(NotificationCenter.default.removeObserver)
    }
}
