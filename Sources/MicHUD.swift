import AppKit

struct HUDSize: Equatable {
    let width: CGFloat
    init(_ width: CGFloat) {
        self.width = min(440, max(88, width.rounded()))
    }
    var size: NSSize { NSSize(width: width, height: (width * 26 / 88).rounded()) }
    static func load(_ defaults: UserDefaults) -> Self { Self(defaults.double(forKey: "hudWidth")) }
    func save(_ defaults: UserDefaults) { defaults.set(Double(width), forKey: "hudWidth") }
}

enum HUDPosition: String, CaseIterable {
    case off = "Off"
    case topRight = "Top Right"
    case topLeft = "Top Left"
    case bottomRight = "Bottom Right"
    case bottomLeft = "Bottom Left"

    case custom = "Last Dragged Position"

    static let size = HUDSize(88).size

    func frame(in visible: NSRect, size: NSSize = HUDPosition.size) -> NSRect? {
        guard self != .off && self != .custom else { return nil }
        let area = visible.insetBy(dx: 8, dy: 8)
        let right = self == .topRight || self == .bottomRight
        let top = self == .topLeft || self == .topRight
        return NSRect(x: right ? area.maxX - size.width : area.minX,
                      y: top ? area.maxY - size.height : area.minY, width: size.width, height: size.height)
    }
}

struct HUDPlacement: Codable, Equatable {
    let display: String
    let left: CGFloat
    let top: CGFloat

    init(origin: NSPoint, display: String, visible: NSRect, size: NSSize = HUDPosition.size) {
        self.display = display
        left = origin.x - visible.minX
        top = visible.maxY - origin.y - size.height
    }

    func frame(in visible: NSRect, size: NSSize = HUDPosition.size) -> NSRect {
        let x = max(visible.minX, min(visible.minX + left, visible.maxX - size.width))
        let y = max(visible.minY, min(visible.maxY - top - size.height, visible.maxY - size.height))
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: "hudPlacement")
    }

    static func load(from defaults: UserDefaults) -> Self? {
        guard let data = defaults.data(forKey: "hudPlacement") else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

private extension NSScreen {
    var hudID: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return localizedName }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

extension Snapshot {
    var hudLabel: String {
        let icon = MicIcon(state)
        guard icon == .uncertain, let name = inputName else { return icon.hudLabel }
        // A device may itself be named after one of the status labels.
        return ["MIC ON", "ON", "MUTED", "UNKNOWN"].contains(name.uppercased()) ? "Input: " + name : name
    }
}

extension MicIcon {
    var hudLabel: String {
        switch self {
        case .open: return "MIC ON"
        case .muted: return "MUTED"
        case .uncertain: return "UNKNOWN"
        }
    }

    private var tint: NSColor {
        switch self {
        case .muted: return NSColor(srgbRed: 1, green: 0.42, blue: 0.43, alpha: 1)
        case .open: return NSColor(srgbRed: 0.38, green: 0.91, blue: 0.74, alpha: 1)
        case .uncertain: return NSColor(srgbRed: 1, green: 0.77, blue: 0.30, alpha: 1)
        }
    }

    func drawHUD(in bounds: NSRect, label: String? = nil) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: bounds.width / 88, y: bounds.height / 26)
        let bounds = NSRect(origin: .zero, size: HUDPosition.size)
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: 12.5, yRadius: 12.5)
        NSColor(white: 0.06, alpha: 0.82).setFill()
        pill.fill()
        tint.withAlphaComponent(0.65).setStroke()
        pill.stroke()
        if self == .uncertain {
            drawWarning(label ?? hudLabel, in: context)
            return
        }
        context.saveGState()
        context.translateBy(x: 7, y: 4)
        draw(in: context, ink: tint.cgColor)
        context.restoreGState()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let size = hudLabel.size(withAttributes: attributes)
        hudLabel.draw(at: NSPoint(x: round(53 - size.width / 2), y: round((bounds.height - size.height) / 2)),
                      withAttributes: attributes)
    }

    private func drawWarning(_ name: String, in context: CGContext) {
        context.setStrokeColor(tint.cgColor)
        context.setLineWidth(1.55)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 13, y: 20))
        context.addLine(to: CGPoint(x: 5.7, y: 7))
        context.addLine(to: CGPoint(x: 20.3, y: 7))
        context.closePath()
        context.strokePath()
        context.move(to: CGPoint(x: 13, y: 15))
        context.addLine(to: CGPoint(x: 13, y: 12))
        context.strokePath()
        context.setFillColor(tint.cgColor)
        context.fillEllipse(in: CGRect(x: 12.1, y: 8.8, width: 1.8, height: 1.8))

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingMiddle
        let title = NSFont.systemFont(ofSize: 8, weight: .semibold, width: .compressed)
        let caption = NSFont.systemFont(ofSize: 7, weight: .medium, width: .condensed)
        name.draw(in: NSRect(x: 22, y: 13, width: 60, height: 10), withAttributes: [
            .font: title, .foregroundColor: NSColor.white, .paragraphStyle: style
        ])
        "Mute unverified".draw(in: NSRect(x: 22, y: 3, width: 60, height: 10), withAttributes: [
            .font: caption, .foregroundColor: tint, .paragraphStyle: style
        ])
    }
}

// Cancel a press if the displayed device or state changes before mouse-up.
final class Badge: NSButton {
    var toggle: ((Snapshot) -> Void)?
    private var displayed: Snapshot?
    // MicIcon draws with the origin at bottom left. NSButton normally flips it.
    override var isFlipped: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    var moveHUD: ((NSPoint, NSPoint, Bool) -> Void)?
    var resizeHUD: ((NSRect, Bool) -> Void)?
    private var resizeSide: CGFloat = 0
    private var initialFrame = NSRect.zero
    private var grip: CGFloat { min(14, bounds.width * 0.09) }

    private func side(at x: CGFloat) -> CGFloat {
        x < grip ? -1 : (x >= bounds.width - grip ? 1 : 0)
    }

    // Cursor rects alone are unreliable on a panel that never becomes key.
    // AppKit supports activeAlways for mouse tracking, but not cursorUpdate.
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect,
                                  .mouseEnteredAndExited, .mouseMoved], owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    // When another app owns the system pointer, draw the same native resize
    // glyph just above the pointer tip without taking focus or hiding the pointer.
    private(set) var resizeHint: NSRect? {
        didSet { if resizeHint != oldValue { needsDisplay = true } }
    }

    private func updateCursor(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let resize = start != nil ? resizeSide != 0 : bounds.contains(point) && side(at: point.x) != 0
        (resize ? NSCursor.resizeLeftRight : NSCursor.arrow).set()
        guard resize, bounds.contains(point), !NSApp.isActive else {
            resizeHint = nil
            return
        }
        let image = NSCursor.resizeLeftRight.image
        let width = min(24, bounds.height * 0.62)
        let height = width * image.size.height / image.size.width
        let x = max(0, min(bounds.width - width, point.x - width / 2))
        let y = min(bounds.height - height, point.y + 1)
        resizeHint = NSRect(x: x.rounded(), y: y.rounded(), width: width, height: height)
    }

    override func mouseEntered(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseExited(with event: NSEvent) {
        resizeHint = nil
        if start == nil && NSCursor.current == .resizeLeftRight { NSCursor.arrow.set() }
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for x in [CGFloat.zero, bounds.width - grip] {
            addCursorRect(NSRect(x: x, y: 0, width: grip, height: bounds.height), cursor: .resizeLeftRight)
        }
    }

    private var start: NSPoint?
    private var origin = NSPoint.zero
    private(set) var dragging = false
    private var pressed: Snapshot?

    func show(_ snapshot: Snapshot, busy: Bool) {
        let available = !busy && snapshot.device != nil && MicIcon(snapshot.state) != .uncertain
        guard displayed != snapshot || isEnabled != available else { return }
        pressed = nil
        displayed = snapshot
        isEnabled = available
        let action = snapshot.state == .muted ? "Unmute" : "Mute"
        let detail = available ? action + " default microphone" : snapshot.inputDetail
        let name = MicIcon(snapshot.state) == .uncertain ? snapshot.inputName : nil
        toolTip = [name, detail, snapshot.inputHelp, "Drag to move · Drag either end to resize"]
            .compactMap { $0 }.joined(separator: "\n")
        setAccessibilityLabel(["Default microphone", name, snapshot.inputDetail].compactMap { $0 }.joined(separator: ", "))
        setAccessibilityHelp(toolTip)
        needsDisplay = true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        start = window.convertPoint(toScreen: event.locationInWindow)
        initialFrame = window.frame
        let x = convert(event.locationInWindow, from: nil).x
        resizeSide = side(at: x)
        origin = window.frame.origin
        dragging = false
        pressed = resizeSide == 0 && isEnabled && event.clickCount == 1 ? displayed : nil
        highlight(pressed != nil)
    }

    override func mouseDragged(with event: NSEvent) { track(event, ending: false) }
    override func mouseUp(with event: NSEvent) { track(event, ending: true) }

    private func track(_ event: NSEvent, ending: Bool) {
        guard let window, let start else { return }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        let dx = point.x - start.x, dy = point.y - start.y
        // Latch once crossed, even if the pointer returns to the original spot.
        if dragging || hypot(dx, dy) >= 4 {
            dragging = true
            pressed = nil
            highlight(false)
            if resizeSide != 0 {
                let size = HUDSize(initialFrame.width + resizeSide * dx).size
                let x = resizeSide < 0 ? initialFrame.maxX - size.width : initialFrame.minX
                let y = initialFrame.maxY - size.height
                resizeHUD?(NSRect(origin: NSPoint(x: x, y: y), size: size), ending)
            } else {
                moveHUD?(NSPoint(x: origin.x + dx, y: origin.y + dy), point, ending)
            }
        }
        guard ending else { return }
        let click = pressed
        self.start = nil
        pressed = nil
        dragging = false
        highlight(false)
        updateCursor(event)
        if let click, isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) {
            toggle?(click)
        }
    }

    @objc func activateBadge() {
        guard start == nil, isEnabled, let displayed else { return }
        toggle?(displayed)
    }

    override func draw(_ dirtyRect: NSRect) {
        MicIcon(displayed?.state ?? .unknown).drawHUD(in: bounds, label: displayed?.hudLabel)
        if let resizeHint {
            NSCursor.resizeLeftRight.image.draw(in: resizeHint)
        }
        if isHighlighted {
            NSColor.white.withAlphaComponent(0.18).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: bounds.midY, yRadius: bounds.midY).fill()
        }
    }
}

final class MicHUD: NSPanel {
    private let badge = Badge()
    var hudSize = HUDSize(88)
    var onResize: ((HUDSize) -> Void)?
    var onDrop: ((HUDPlacement) -> Void)?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(toggle: @escaping (Snapshot) -> Void) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        badge.isBordered = false
        badge.title = ""
        badge.target = badge
        badge.action = #selector(Badge.activateBadge)
        badge.toggle = toggle
        badge.moveHUD = { [weak self] origin, pointer, ending in
            guard let self, let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) })
                ?? self.screen ?? NSScreen.screens.first else { return }
            self.place(NSRect(origin: origin, size: self.frame.size), on: screen, ending: ending)
        }
        badge.resizeHUD = { [weak self] frame, ending in
            guard let self, let screen = self.screen ?? NSScreen.screens.first else { return }
            self.place(frame, on: screen, ending: ending)
            if ending {
                self.hudSize = HUDSize(frame.width)
                self.onResize?(self.hudSize)
            }
        }
        acceptsMouseMovedEvents = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = badge
    }

    private func place(_ proposed: NSRect, on screen: NSScreen, ending: Bool) {
        let visible = screen.visibleFrame
        let placement = HUDPlacement(origin: proposed.origin, display: screen.hudID,
                                     visible: visible, size: proposed.size)
        let frame = placement.frame(in: visible, size: proposed.size)
        setFrame(frame, display: true)
        if ending {
            onDrop?(HUDPlacement(origin: frame.origin, display: placement.display, visible: visible, size: frame.size))
        }
    }

    func update(_ snapshot: Snapshot, busy: Bool, at position: HUDPosition) {
        badge.show(snapshot, busy: busy)
        guard !badge.dragging else { return }
        let screens = NSScreen.screens
        guard position != .off, let primary = screens.first else {
            if isVisible { orderOut(nil) }
            return
        }
        let frame: NSRect
        if position == .custom, let saved = HUDPlacement.load(from: .standard),
           let screen = screens.first(where: { $0.hudID == saved.display }) {
            frame = saved.frame(in: screen.visibleFrame, size: hudSize.size)
        } else {
            // Temporarily fall back without replacing a disconnected display's saved location.
            frame = (position == .custom ? HUDPosition.topRight : position).frame(in: primary.visibleFrame, size: hudSize.size)!
        }
        if self.frame != frame { setFrame(frame, display: true) }
        if !isVisible { orderFrontRegardless() }
    }
}
