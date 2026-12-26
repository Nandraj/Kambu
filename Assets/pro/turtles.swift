// Professional logo concepts. Usage: swift pro.swift <folder>
import AppKit

func c(_ h: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
func P(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
func fill(_ p: NSBezierPath, _ color: NSColor) { color.setFill(); p.fill() }
func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
func stroke(_ p: NSBezierPath, _ color: NSColor, _ w: CGFloat) {
    p.lineWidth = w; p.lineCapStyle = .round; p.lineJoinStyle = .round; color.setStroke(); p.stroke()
}
func gradient(_ p: NSBezierPath, _ a: Int, _ b: Int, _ angle: CGFloat = -60) { NSGradient(starting: c(a), ending: c(b))!.draw(in: p, angle: angle) }
func hexagon(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    for i in 0..<6 {
        let a = CGFloat(i) * .pi / 3 + .pi / 6
        i == 0 ? p.move(to: P(x + r * cos(a), y + r * sin(a))) : p.line(to: P(x + r * cos(a), y + r * sin(a)))
    }
    p.close(); return p
}
func capsule(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ degrees: CGFloat) -> NSBezierPath {
    let p = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: min(w, h) / 2, yRadius: min(w, h) / 2)
    var t = AffineTransform(translationByX: x, byY: y); t.rotate(byDegrees: degrees); p.transform(using: t); return p
}
func smile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ color: NSColor, _ line: CGFloat) {
    let p = NSBezierPath(); p.move(to: P(x - w / 2, y))
    p.curve(to: P(x + w / 2, y), controlPoint1: P(x - w / 4, y - w * 0.4), controlPoint2: P(x + w / 4, y - w * 0.4))
    stroke(p, color, line)
}

// Side-view turtle facing right, shared by every option.
let shellTop: (NSBezierPath) -> Void = { p in
    p.move(to: P(196, 420))
    p.curve(to: P(436, 722), controlPoint1: P(196, 590), controlPoint2: P(298, 722))
    p.curve(to: P(676, 420), controlPoint1: P(574, 722), controlPoint2: P(676, 590))
}
func dome() -> NSBezierPath { let p = NSBezierPath(); shellTop(p); p.close(); return p }
func rim() -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: 180, y: 374, width: 512, height: 66), xRadius: 33, yRadius: 33) }
func tailShape() -> NSBezierPath {
    let p = NSBezierPath(); p.move(to: P(200, 428)); p.line(to: P(126, 384)); p.line(to: P(226, 386)); p.close(); return p
}
func headShape() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: P(650, 500))
    p.curve(to: P(706, 592), controlPoint1: P(694, 516), controlPoint2: P(702, 552))
    p.appendArc(withCenter: P(794, 578), radius: 89, startAngle: 171, endAngle: 262, clockwise: true)
    p.curve(to: P(664, 408), controlPoint1: P(748, 440), controlPoint2: P(724, 408))
    return p
}
func leg(_ x: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: P(x - 52, 390)); p.line(to: P(x - 58, 318))
    p.curve(to: P(x - 24, 286), controlPoint1: P(x - 60, 298), controlPoint2: P(x - 46, 286))
    p.line(to: P(x + 36, 286))
    p.curve(to: P(x + 66, 318), controlPoint1: P(x + 58, 286), controlPoint2: P(x + 68, 298))
    p.line(to: P(x + 50, 390))
    return p
}
/// Lines that split the dome into turtle plates.
func plates(_ color: NSColor, _ w: CGFloat) {
    NSGraphicsContext.saveGraphicsState(); dome().addClip()
    let hex = NSBezierPath()
    for (i, p) in [P(436, 646), P(528, 594), P(528, 500), P(436, 450), P(344, 500), P(344, 594)].enumerated() { i == 0 ? hex.move(to: p) : hex.line(to: p) }
    hex.close(); stroke(hex, color, w)
    for (a, b) in [(P(436, 646), P(436, 740)), (P(528, 594), P(640, 650)), (P(528, 500), P(640, 420)), (P(344, 500), P(232, 420)), (P(344, 594), P(232, 650))] {
        let l = NSBezierPath(); l.move(to: a); l.line(to: b); stroke(l, color, w)
    }
    NSGraphicsContext.restoreGraphicsState()
}
func face(_ color: NSColor) {
    fill(circle(818, 604, 19), color)
    smile(822, 558, 64, color, 16)
}
/// Filled turtle. `gap` is the background-like color that separates the parts.
func solid(skin: NSColor, shell: NSColor, gap: NSColor, eye: NSColor, pattern: () -> Void) {
    for p in [tailShape(), leg(292), leg(568), headShape()] { fill(p, skin) }
    stroke(dome(), gap, 30)
    fill(dome(), shell)
    pattern()
    stroke(rim(), gap, 26); fill(rim(), skin)
    face(eye)
}
func outline(_ color: NSColor, _ w: CGFloat, dots: Bool = false) {
    // Keep limbs from running into the shell.
    NSGraphicsContext.saveGraphicsState()
    let outside = NSBezierPath(rect: NSRect(x: -200, y: -200, width: 1400, height: 1400))
    outside.append(dome()); outside.windingRule = .evenOdd; outside.addClip()
    for p in [tailShape(), headShape()] { stroke(p, color, w) }
    for x in [292.0, 568] {
        let l = leg(x); l.transform(using: AffineTransform(translationByX: 0, byY: 34)); stroke(l, color, w)
    }
    NSGraphicsContext.restoreGraphicsState()
    if dots { for x in [330.0, 436, 542] { fill(circle(x, 548, 34), color) } } else { plates(color, w * 0.72) }
    stroke(dome(), color, w)
    face(color)
}
func bubble(_ color: NSColor, _ ink: NSColor) {
    fill(NSBezierPath(roundedRect: NSRect(x: 668, y: 728, width: 190, height: 116), xRadius: 58, yRadius: 58), color)
    let t = NSBezierPath(); t.move(to: P(712, 742)); t.line(to: P(728, 684)); t.line(to: P(770, 736)); t.close(); fill(t, color)
    for x in [718.0, 763, 808] { fill(circle(x, 786, 15), ink) }
}
func shift(_ dy: CGFloat, _ scale: CGFloat = 0.94) {
    var t = AffineTransform(translationByX: 512, byY: 512 + dy); t.scale(scale); t.translate(x: -500, y: -505)
    (t as NSAffineTransform).concat()
}
let white = c(0xFFFFFF), deep = c(0x0A5C43), mint = c(0x6EF2B0)

let designs: [(String, () -> Void, Int, Int)] = [
    ("A1  Plated shell", { shift(0); solid(skin: white, shell: white, gap: c(0x128A63), eye: deep) { plates(c(0x128A63), 24) } }, 0x1FBF80, 0x08664B),
    ("A2  Chat shell", { shift(0); solid(skin: white, shell: white, gap: c(0x128A63), eye: deep) { for x in [330.0, 436, 542] { fill(circle(x, 540, 36), deep) } } }, 0x1FBF80, 0x08664B),
    ("A3  Green on white", { shift(0); solid(skin: c(0x5FCB86), shell: c(0x0F7A55), gap: c(0xF6FBF8), eye: c(0x063B2A)) { plates(c(0xB9EBCB), 22) } }, 0xFFFFFF, 0xEAF5EF),
    ("A4  Talking turtle", { shift(-36); solid(skin: c(0xB6F2C9), shell: white, gap: c(0x0E7251), eye: c(0x063B2A)) { plates(c(0x128A63), 24) }; bubble(white, deep) }, 0x18A870, 0x064B36),
    ("E1  Mint line", { shift(0); outline(mint, 32) }, 0x123B30, 0x06170F),
    ("E2  White line", { shift(0); outline(white, 34) }, 0x22C083, 0x08664B),
    ("E3  Line chat", { shift(0); outline(mint, 34, dots: true) }, 0x123B30, 0x06170F),
    ("E4  Green line", { shift(0); outline(c(0x0F7A55), 36) }, 0xFFFFFF, 0xEAF5EF),
]
let out = CommandLine.arguments[1]
func canvas(_ w: Int, _ h: Int, _ draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(); return rep
}
func save(_ rep: NSBitmapImageRep, _ name: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
var images: [NSImage] = []
for d in designs {
    let rep = canvas(1024, 1024) {
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
        gradient(tile, d.2, d.3, -90)
        NSGraphicsContext.saveGraphicsState(); tile.addClip(); d.1(); NSGraphicsContext.restoreGraphicsState()
    }
    save(rep, "turtle-\(d.0.prefix(2)).png")
    let image = NSImage(size: NSSize(width: 1024, height: 1024)); image.addRepresentation(rep); images.append(image)
}
save(canvas(2080, 1200) {
    c(0xF2F2F4).setFill(); NSRect(x: 0, y: 0, width: 2080, height: 1200).fill()
    for (i, image) in images.enumerated() {
        let x = CGFloat(i % 4) * 520, y = CGFloat(1 - i / 4) * 600
        image.draw(in: NSRect(x: x + 40, y: y + 150, width: 440, height: 440))
        (designs[i].0 as NSString).draw(at: P(x + 80, y + 118), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 30), .foregroundColor: c(0x111111)])
        for (size, offset) in [(96.0, 80.0), (48, 210), (26, 290)] {  // how it reads small
            image.draw(in: NSRect(x: x + offset, y: y + 14, width: size, height: size))
        }
    }
}, "turtles.png")
