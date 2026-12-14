import AppKit

// Render the same paths as the status item, without starting the application.
func render(size: Int, icon: MicIcon? = nil) throws -> Data {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 18
    context.scaleBy(x: scale, y: scale)
    if let icon {
        icon.draw(in: context, ink: NSColor.black.cgColor)
    } else {
        let tile = CGRect(x: 1.6, y: 1.6, width: 14.8, height: 14.8)
        context.addPath(CGPath(roundedRect: tile, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        context.clip()
        let colors = [NSColor(srgbRed: 0, green: 0.66, blue: 0.61, alpha: 1).cgColor,
                      NSColor(srgbRed: 0.02, green: 0.24, blue: 0.34, alpha: 1).cgColor]
        let gradient = CGGradient(colorsSpace: context.colorSpace, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: CGPoint(x: 6, y: 18),
                                   end: CGPoint(x: 12, y: 0), options: [])
        context.translateBy(x: 3.6, y: 3.6)
        context.scaleBy(x: 0.6, y: 0.6)
        MicIcon.open.draw(in: context, ink: NSColor.white.cgColor, grille: true)
    }
    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: "build/MicToggle.iconset")
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let suffix = factor == 1 ? "" : "@2x"
        let name = "icon_\(points)x\(points)\(suffix).png"
        try render(size: points * factor).write(to: output.appendingPathComponent(name))
    }
}
for icon in MicIcon.allCases {
    try render(size: 72, icon: icon).write(to: URL(fileURLWithPath: "build/\(icon).png"))
}

// Offline preview of the status artwork on representative light and dark bars.
func preview() throws {
    let c = CGContext(data: nil, width: 288, height: 144, bitsPerComponent: 8,
                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: 2, y: 2)
    for dark in [false, true] {
        let y: CGFloat = dark ? 0 : 36
        c.setFillColor(NSColor(white: dark ? 0.12 : 0.94, alpha: 1).cgColor)
        c.fill(CGRect(x: 0, y: y, width: 144, height: 36))
        for (i, icon) in MicIcon.allCases.enumerated() {
            c.saveGState()
            c.translateBy(x: CGFloat(i * 48 + 15), y: y + 9)
            icon.draw(in: c, ink: (dark ? NSColor.white : NSColor.black).cgColor)
            c.restoreGState()
        }
    }
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try rep.representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "build/StatusPreview.png"))
}
try preview()
