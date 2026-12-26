// Logo candidates. Usage: swift options.swift <folder>
import AppKit

func c(_ h: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
let ink = c(0x1F5C3A)
func paint(_ p: NSBezierPath, _ fill: Int, _ line: CGFloat = 16) {
    c(fill).setFill(); p.fill()
    if line > 0 { ink.setStroke(); p.lineWidth = line; p.lineJoinStyle = .round; p.lineCapStyle = .round; p.stroke() }
}
func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Int, _ line: CGFloat = 16) {
    paint(NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)), fill, line)
}
func eye(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    oval(x - r, y - r, 2 * r, 2 * r, 0x17301F, 0)
    oval(x, y + r * 0.15, r * 0.6, r * 0.6, 0xFFFFFF, 0)
}
func smile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, open: Bool = false) {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: x - w / 2, y: y))
    p.curve(to: NSPoint(x: x + w / 2, y: y), controlPoint1: NSPoint(x: x - w / 4, y: y - w / 2), controlPoint2: NSPoint(x: x + w / 4, y: y - w / 2))
    if open { p.close(); paint(p, 0x8E2F45, 14) } else { ink.setStroke(); p.lineWidth = 16; p.lineCapStyle = .round; p.stroke() }
}
func cheeks(_ a: CGFloat, _ b: CGFloat, _ y: CGFloat) {
    for x in [a, b] { c(0xFF8FA3, 0.6).setFill(); NSBezierPath(ovalIn: NSRect(x: x - 32, y: y - 20, width: 64, height: 40)).fill() }
}
func line(_ a: NSPoint, _ b: NSPoint, _ color: Int, _ width: CGFloat) {
    let p = NSBezierPath(); p.move(to: a); p.line(to: b); p.lineWidth = width; p.lineCapStyle = .round; c(color).setStroke(); p.stroke()
}
func dome(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Int) {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: x, y: y))
    p.curve(to: NSPoint(x: x + w, y: y), controlPoint1: NSPoint(x: x + w * 0.05, y: y + h * 1.33), controlPoint2: NSPoint(x: x + w * 0.95, y: y + h * 1.33))
    p.close(); paint(p, fill)
}

// 2: the story itself, a turtle flying while holding on to a stick.
func flying() {
    for (x, y, w) in [(150.0, 240.0, 220.0), (660, 330, 200), (560, 180, 260)] { oval(x, y, w, w * 0.35, 0xFFFFFF, 0) }
    oval(250, 330, 130, 90, 0x9BD873); oval(520, 310, 130, 90, 0x9BD873)
    dome(230, 390, 450, 210, 0x2F8F55)
    for x in [320.0, 425, 530] { oval(x, 450, 70, 70, 0x6CC77A, 0) }
    oval(570, 500, 270, 270, 0xA9E07C)
    eye(665, 680, 30); eye(765, 688, 30); cheeks(630, 800, 625)
    line(NSPoint(x: 150, y: 560), NSPoint(x: 900, y: 600), 0x9C6B3F, 40)
    smile(720, 610, 100)
}
// 3: simple round face, readable at small sizes.
func face() {
    oval(212, 190, 600, 600, 0xA9E07C, 22)
    for (x, y, d) in [(452.0, 700.0, 62.0), (540, 718, 38), (392, 712, 34)] { oval(x, y, d, d * 0.7, 0x7CC862, 0) }
    eye(400, 540, 66); eye(624, 540, 66); cheeks(318, 706, 430); smile(512, 430, 170, open: true)
}
// 4: the shell is a speech bubble.
func bubble() {
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: 300, y: 390)); tail.line(to: NSPoint(x: 210, y: 220)); tail.line(to: NSPoint(x: 440, y: 350)); tail.close()
    paint(tail, 0x2F8F55)
    oval(170, 310, 560, 450, 0x2F8F55)
    for (x, y) in [(300.0, 500.0), (414, 500), (528, 500)] { oval(x, y, 76, 76, 0xD9F5C8, 0) }
    oval(630, 250, 250, 250, 0xA9E07C)
    eye(712, 405, 27); eye(806, 405, 27); cheeks(682, 840, 352); smile(758, 358, 76)
}
// 5: peeking out from under the shell.
func peek() {
    dome(170, 430, 684, 330, 0x2F8F55)
    for (x, y, d) in [(300.0, 500.0, 120.0), (452, 610, 120), (604, 500, 120)] { oval(x, y, d, d * 0.8, 0x6CC77A, 0) }
    oval(318, 140, 388, 320, 0xA9E07C)
    eye(440, 312, 40); eye(584, 312, 40); cheeks(376, 648, 250); smile(512, 248, 100, open: true)
    oval(150, 385, 724, 90, 0x45AD66)
}
// 6: night mode.
func night() {
    for (x, y) in [(230.0, 760.0), (800, 700), (720, 820), (200, 560)] { oval(x, y, 18, 18, 0xFFF3B0, 0) }
    oval(160, 200, 704, 500, 0x2F8F55)
    for (x, y) in [(250.0, 400.0), (680, 400), (330, 560), (600, 560)] { oval(x, y, 100, 86, 0x45AD66, 0) }
    oval(302, 250, 420, 390, 0xA9E07C)
    for x in [430.0, 594] { smile(x, 480, 90) }
    cheeks(370, 654, 410); smile(512, 390, 120)
}

let out = CommandLine.arguments[1]
func canvas(_ w: Int, _ h: Int, _ draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    return rep
}
func save(_ rep: NSBitmapImageRep, _ name: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

let designs: [(() -> Void, Int, Int)] = [(flying, 0xBFE3FF, 0xEAF6FF), (face, 0xE4F7D6, 0xF8FFF2), (bubble, 0xFFF1D6, 0xFFFAEF),
                                        (peek, 0xBDEBD9, 0xEAF9E4), (night, 0x14213D, 0x2B4570)]
var images = [NSImage(contentsOfFile: "\(out)/../icon.png")!]
for (i, d) in designs.enumerated() {
    let rep = canvas(1024, 1024) {
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
        NSGradient(starting: c(d.1), ending: c(d.2))!.draw(in: tile, angle: 90)
        tile.addClip()
        d.0()
    }
    save(rep, "logo-\(i + 2).png")
    let image = NSImage(size: NSSize(width: 1024, height: 1024)); image.addRepresentation(rep); images.append(image)
}
save(canvas(1500, 1040) {
    c(0xFFFFFF).setFill(); NSRect(x: 0, y: 0, width: 1500, height: 1040).fill()
    for (i, image) in images.enumerated() {
        let x = CGFloat(i % 3) * 500, y = CGFloat(1 - i / 3) * 520
        image.draw(in: NSRect(x: x, y: y + 30, width: 500, height: 500))
        ("\(i + 1)" as NSString).draw(at: NSPoint(x: x + 236, y: y + 2), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 44), .foregroundColor: NSColor.black])
    }
}, "sheet.png")
