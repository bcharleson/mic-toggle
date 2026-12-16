import AppKit

extension State {
    var label: String {
        switch self {
        case .unmuted: return "Mic On"
        case .muted: return "Muted"
        case .unknown: return "Unknown"
        case .zeroUnverified: return "Input level zero · mute unknown"
        case .unsupported: return "Unsupported"
        }
    }
}

extension Snapshot {
    var inputName: String? {
        guard let device else { return nil }
        let name = device.name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return name.isEmpty ? nil : name
    }

    // This driver prefix selects help text only. Hardware readings always decide
    // the state, including if a future Nimvo driver adds a real mute control.
    var inputHelp: String? {
        guard state == .unsupported else { return nil }
        if device?.uid.hasPrefix("dev.codewithbeto.duo.microphone") == true {
            return "Use Nimvo’s “Use as Mac mic” on iPhone. Check which input takes over."
        }
        return "No supported input mute or verified silent gain. Check the source."
    }

    var inputDetail: String {
        switch state {
        case .unsupported: return "Mute unknown · Unsupported input"
        case .unknown: return inputName == nil ? "Input unidentified · Mute unknown" : "Mute unknown · Read failed"
        default: return state.label
        }
    }
}

// Original artwork in an 18-point square, with the origin at bottom left.
enum MicIcon: CaseIterable {
    case open, muted, uncertain

    init(_ state: State) {
        switch state {
        case .muted: self = .muted
        case .unmuted: self = .open
        default: self = .uncertain
        }
    }

    // AppKit tints the alpha mask for the menu bar, including selection.
    func image(warning: Bool = false) -> NSImage {
        let size = NSSize(width: warning ? 26 : 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, ink: NSColor.black.cgColor)
            if warning {
                context.setFillColor(NSColor.black.cgColor)
                context.fill(CGRect(x: 21, y: 8, width: 2, height: 7))
                context.fillEllipse(in: CGRect(x: 20.75, y: 3.5, width: 2.5, height: 2.5))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    func draw(in c: CGContext, ink: CGColor, grille: Bool = false) {
        c.saveGState()
        defer { c.restoreGState() }
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        c.setStrokeColor(ink)
        c.setFillColor(ink)
        c.setLineCap(.round)
        c.setLineWidth(1.65)
        func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
            c.move(to: CGPoint(x: x, y: y))
            c.addLine(to: CGPoint(x: endX, y: endY))
            c.strokePath()
        }
        let capsule = CGRect(x: 5.8, y: 6.5, width: 6.4, height: 10.9)
        if self == .uncertain {
            // Hollow capsule and broken cradle, distinct without relying on color.
            c.setLineWidth(1.75)
            c.addPath(CGPath(roundedRect: capsule.insetBy(dx: 0.5, dy: 0.6),
                             cornerWidth: 2.7, cornerHeight: 2.7, transform: nil))
            c.strokePath()
            c.setLineDash(phase: 0, lengths: [1.8, 3.8])
        } else {
            c.addPath(CGPath(roundedRect: capsule, cornerWidth: 3.2, cornerHeight: 3.2, transform: nil))
            c.fillPath()
            if grille {
                c.setBlendMode(.clear)
                c.setLineWidth(1)
                line(5, 13.3, 8, 13.3)
                line(5, 11, 8, 11)
                c.setBlendMode(.normal)
                c.setLineWidth(1.65)
            }
        }
        c.addArc(center: CGPoint(x: 9, y: 9.5), radius: 5.9,
                 startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        c.strokePath()
        c.setLineDash(phase: 0, lengths: [])
        line(9, 3.6, 9, 1.1)
        line(6.6, 1.1, 11.4, 1.1)
        if self == .muted {
            c.setBlendMode(.clear)
            c.setLineWidth(4.8)
            line(1.6, 16.4, 16.4, 1.6)
            c.setBlendMode(.normal)
            c.setLineWidth(2.3)
            line(1.6, 16.4, 16.4, 1.6)
        }
        c.endTransparencyLayer()
    }
}
