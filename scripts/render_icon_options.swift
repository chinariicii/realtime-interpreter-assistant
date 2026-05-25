import AppKit
import Foundation

func color(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
    NSColor(
        calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
        green: CGFloat((hex >> 8) & 0xFF) / 255.0,
        blue: CGFloat(hex & 0xFF) / 255.0,
        alpha: alpha
    )
}

func savePNG(_ image: NSImage, to url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconOptions", code: 1)
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url)
}

func drawLine(_ from: CGPoint, _ to: CGPoint, width: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    path.move(to: from)
    path.line(to: to)
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

func drawTextLine(_ rect: NSRect, color: NSColor) {
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
    color.setFill()
    path.fill()
}

func drawArrowBadge(in rect: NSRect, size: CGFloat, foreground: NSColor = .white, background: NSColor = color(0x0F172A, alpha: 0.90)) {
    background.setFill()
    NSBezierPath(ovalIn: rect).fill()
    color(0xFFFFFF, alpha: 0.26).setStroke()
    let ring = NSBezierPath(ovalIn: rect.insetBy(dx: size * 0.006, dy: size * 0.006))
    ring.lineWidth = size * 0.008
    ring.stroke()

    let y = rect.midY
    let left = rect.minX + size * 0.050
    let right = rect.maxX - size * 0.050
    let arrow = NSBezierPath()
    arrow.move(to: CGPoint(x: left, y: y + size * 0.017))
    arrow.line(to: CGPoint(x: right, y: y + size * 0.017))
    arrow.move(to: CGPoint(x: right - size * 0.024, y: y + size * 0.041))
    arrow.line(to: CGPoint(x: right, y: y + size * 0.017))
    arrow.line(to: CGPoint(x: right - size * 0.024, y: y - size * 0.007))
    arrow.move(to: CGPoint(x: right, y: y - size * 0.034))
    arrow.line(to: CGPoint(x: left, y: y - size * 0.034))
    arrow.move(to: CGPoint(x: left + size * 0.024, y: y - size * 0.058))
    arrow.line(to: CGPoint(x: left, y: y - size * 0.034))
    arrow.line(to: CGPoint(x: left + size * 0.024, y: y - size * 0.010))
    arrow.lineWidth = size * 0.012
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    foreground.setStroke()
    arrow.stroke()
}

func drawWave(size: CGFloat, y: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    let startX = size * 0.18
    let step = size * 0.065
    let amplitudes: [CGFloat] = [0.04, 0.09, 0.15, 0.08, 0.19, 0.11, 0.06, 0.13, 0.07, 0.04]
    path.move(to: CGPoint(x: startX, y: y))
    for (index, amplitude) in amplitudes.enumerated() {
        let x = startX + CGFloat(index + 1) * step
        let nextY = y + (index.isMultiple(of: 2) ? amplitude : -amplitude) * size
        path.line(to: CGPoint(x: x, y: nextY))
    }
    path.lineWidth = size * 0.035
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

func makeOption(_ index: Int, size: CGFloat = 1024) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    defer { image.unlockFocus() }

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let clip = NSBezierPath(roundedRect: rect, xRadius: size * 0.22, yRadius: size * 0.22)
    clip.addClip()

    switch index {
    case 1:
        NSGradient(colors: [color(0x101828), color(0x2563EB), color(0x0EA5A7)])?.draw(in: rect, angle: -35)
        color(0xFFFFFF, alpha: 0.10).setFill()
        NSBezierPath(ovalIn: NSRect(x: -size * 0.16, y: size * 0.58, width: size * 0.62, height: size * 0.44)).fill()
        drawWave(size: size, y: size * 0.66, color: color(0xECFEFF))
        let panel = NSBezierPath(roundedRect: NSRect(x: size * 0.16, y: size * 0.18, width: size * 0.68, height: size * 0.34), xRadius: size * 0.075, yRadius: size * 0.075)
        color(0xF8FAFC, alpha: 0.94).setFill()
        panel.fill()
        drawTextLine(NSRect(x: size * 0.25, y: size * 0.38, width: size * 0.50, height: size * 0.035), color: color(0x1D4ED8))
        drawTextLine(NSRect(x: size * 0.30, y: size * 0.28, width: size * 0.40, height: size * 0.035), color: color(0x0F766E))
        drawArrowBadge(in: NSRect(x: size * 0.62, y: size * 0.45, width: size * 0.20, height: size * 0.20), size: size)
    case 2:
        NSGradient(colors: [color(0x111827), color(0x7C3AED), color(0x06B6D4)])?.draw(in: rect, angle: -28)
        drawWave(size: size, y: size * 0.70, color: color(0xFDF4FF))
        let bubble = NSBezierPath(roundedRect: NSRect(x: size * 0.18, y: size * 0.18, width: size * 0.64, height: size * 0.36), xRadius: size * 0.12, yRadius: size * 0.12)
        color(0xFFFFFF, alpha: 0.92).setFill()
        bubble.fill()
        drawTextLine(NSRect(x: size * 0.29, y: size * 0.39, width: size * 0.42, height: size * 0.035), color: color(0x7C3AED))
        drawTextLine(NSRect(x: size * 0.34, y: size * 0.29, width: size * 0.32, height: size * 0.035), color: color(0x0E7490))
        drawArrowBadge(in: NSRect(x: size * 0.40, y: size * 0.52, width: size * 0.20, height: size * 0.20), size: size, background: color(0x111827, alpha: 0.88))
    case 3:
        NSGradient(colors: [color(0x064E3B), color(0x0F766E), color(0x38BDF8)])?.draw(in: rect, angle: -45)
        let mic = NSBezierPath(roundedRect: NSRect(x: size * 0.39, y: size * 0.46, width: size * 0.22, height: size * 0.34), xRadius: size * 0.11, yRadius: size * 0.11)
        color(0xECFEFF, alpha: 0.96).setFill()
        mic.fill()
        drawLine(CGPoint(x: size * 0.33, y: size * 0.55), CGPoint(x: size * 0.33, y: size * 0.66), width: size * 0.035, color: color(0xECFEFF))
        drawLine(CGPoint(x: size * 0.67, y: size * 0.55), CGPoint(x: size * 0.67, y: size * 0.66), width: size * 0.035, color: color(0xECFEFF))
        let panel = NSBezierPath(roundedRect: NSRect(x: size * 0.16, y: size * 0.17, width: size * 0.68, height: size * 0.24), xRadius: size * 0.07, yRadius: size * 0.07)
        color(0xFFFFFF, alpha: 0.92).setFill()
        panel.fill()
        drawTextLine(NSRect(x: size * 0.28, y: size * 0.29, width: size * 0.44, height: size * 0.036), color: color(0x047857))
        drawTextLine(NSRect(x: size * 0.34, y: size * 0.22, width: size * 0.32, height: size * 0.032), color: color(0x0284C7))
        drawArrowBadge(in: NSRect(x: size * 0.61, y: size * 0.38, width: size * 0.19, height: size * 0.19), size: size)
    case 4:
        NSGradient(colors: [color(0x172554), color(0x2563EB), color(0xF59E0B)])?.draw(in: rect, angle: -25)
        let leftPanel = NSBezierPath(roundedRect: NSRect(x: size * 0.15, y: size * 0.23, width: size * 0.33, height: size * 0.45), xRadius: size * 0.06, yRadius: size * 0.06)
        let rightPanel = NSBezierPath(roundedRect: NSRect(x: size * 0.52, y: size * 0.23, width: size * 0.33, height: size * 0.45), xRadius: size * 0.06, yRadius: size * 0.06)
        color(0xFFFFFF, alpha: 0.88).setFill()
        leftPanel.fill()
        color(0xFFFFFF, alpha: 0.80).setFill()
        rightPanel.fill()
        drawTextLine(NSRect(x: size * 0.22, y: size * 0.53, width: size * 0.20, height: size * 0.032), color: color(0x2563EB))
        drawTextLine(NSRect(x: size * 0.20, y: size * 0.42, width: size * 0.24, height: size * 0.032), color: color(0x334155))
        drawTextLine(NSRect(x: size * 0.58, y: size * 0.53, width: size * 0.20, height: size * 0.032), color: color(0xF59E0B))
        drawTextLine(NSRect(x: size * 0.57, y: size * 0.42, width: size * 0.22, height: size * 0.032), color: color(0x334155))
        drawArrowBadge(in: NSRect(x: size * 0.40, y: size * 0.62, width: size * 0.20, height: size * 0.20), size: size)
    case 5:
        NSGradient(colors: [color(0x1E1B4B), color(0xBE185D), color(0xF97316)])?.draw(in: rect, angle: -35)
        drawWave(size: size, y: size * 0.60, color: color(0xFFF7ED))
        let caption = NSBezierPath(roundedRect: NSRect(x: size * 0.18, y: size * 0.19, width: size * 0.64, height: size * 0.28), xRadius: size * 0.08, yRadius: size * 0.08)
        color(0xFFF7ED, alpha: 0.92).setFill()
        caption.fill()
        drawTextLine(NSRect(x: size * 0.29, y: size * 0.34, width: size * 0.42, height: size * 0.036), color: color(0xBE185D))
        drawTextLine(NSRect(x: size * 0.34, y: size * 0.25, width: size * 0.32, height: size * 0.034), color: color(0xEA580C))
        drawArrowBadge(in: NSRect(x: size * 0.64, y: size * 0.47, width: size * 0.18, height: size * 0.18), size: size, background: color(0x1E1B4B, alpha: 0.90))
    default:
        NSGradient(colors: [color(0x0F172A), color(0x4F46E5), color(0x14B8A6)])?.draw(in: rect, angle: -32)
        let circle = NSBezierPath(ovalIn: NSRect(x: size * 0.20, y: size * 0.22, width: size * 0.60, height: size * 0.60))
        color(0xFFFFFF, alpha: 0.90).setFill()
        circle.fill()
        drawWave(size: size, y: size * 0.58, color: color(0x4F46E5))
        drawTextLine(NSRect(x: size * 0.32, y: size * 0.39, width: size * 0.36, height: size * 0.035), color: color(0x0F766E))
        drawArrowBadge(in: NSRect(x: size * 0.58, y: size * 0.18, width: size * 0.20, height: size * 0.20), size: size)
    }

    let border = NSBezierPath(roundedRect: rect.insetBy(dx: 3, dy: 3), xRadius: size * 0.21, yRadius: size * 0.21)
    color(0xFFFFFF, alpha: 0.20).setStroke()
    border.lineWidth = 6
    border.stroke()
    return image
}

let outputDir = URL(fileURLWithPath: "/tmp/realtime-icon-options", isDirectory: true)
for index in 1...6 {
    try savePNG(makeOption(index), to: outputDir.appendingPathComponent("icon-option-\(index).png"))
}
print(outputDir.path)
