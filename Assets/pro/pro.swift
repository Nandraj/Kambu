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

// A. Side view: the shell is a chat bubble.
func bubbleShell() {
    let white = c(0xFFFFFF), deep = 0x0B6B4F
    let body = NSBezierPath()
    body.move(to: P(218, 420))
    body.curve(to: P(466, 718), controlPoint1: P(218, 590), controlPoint2: P(322, 718))
    body.curve(to: P(690, 420), controlPoint1: P(602, 718), controlPoint2: P(690, 590))
    body.curve(to: P(652, 382), controlPoint1: P(690, 398), controlPoint2: P(674, 382))
    body.line(to: P(392, 382))
    body.line(to: P(262, 276))           // bubble tail
    body.line(to: P(284, 382))
    body.line(to: P(256, 382))
    body.curve(to: P(218, 420), controlPoint1: P(234, 382), controlPoint2: P(218, 398))
    fill(body, white)
    for x in [344.0, 454, 564] { fill(circle(x, 500, 34), c(deep)) }
    fill(capsule(770, 508, 156, 188, 0), white)
    fill(circle(792, 540, 21), c(deep))
    smile(790, 486, 62, c(deep), 17)
    for x in [470.0, 608] { fill(capsule(x, 362, 82, 112, 0), white) }
    fill(capsule(700, 462, 112, 76, 0), white)  // neck
}
// B. Top view, geometric.
func topView() {
    let mint = c(0xC9F7D9)
    for (x, y, a) in [(290.0, 590.0, 45.0), (734, 590, -45), (300, 300, -45), (724, 300, 45)] { fill(capsule(x, y, 104, 196, a), mint) }
    fill(circle(512, 746, 112), mint)
    for x in [472.0, 552] { fill(circle(x, 772, 19), c(0x06402F)) }
    smile(512, 724, 66, c(0x06402F), 15)
    let tail = NSBezierPath(); tail.move(to: P(470, 250)); tail.line(to: P(512, 168)); tail.line(to: P(554, 250)); tail.close(); fill(tail, mint)
    let shell = circle(512, 446, 232)
    stroke(shell, c(0x0E7C57), 36); fill(shell, c(0xFFFFFF))
    NSGraphicsContext.saveGraphicsState(); shell.addClip()
    let core = hexagon(512, 446, 104)
    gradient(core, 0x34C77B, 0x0E7C57)
    for i in 0..<6 {
        let a = CGFloat(i) * .pi / 3 + .pi / 6
        let line = NSBezierPath(); line.move(to: P(512 + 104 * cos(a), 446 + 104 * sin(a))); line.line(to: P(512 + 240 * cos(a), 446 + 240 * sin(a)))
        stroke(line, c(0x0E7C57), 24)
    }
    NSGraphicsContext.restoreGraphicsState()
}
// C. Hexagon shell monogram.
func monogram() {
    let shell = hexagon(512, 512, 290)
    shell.lineJoinStyle = .round
    stroke(shell, c(0x34D399), 56); gradient(shell, 0x34D399, 0x059669)
    let k = NSBezierPath()
    k.move(to: P(424, 658)); k.line(to: P(424, 366))
    k.move(to: P(626, 658)); k.line(to: P(440, 500)); k.line(to: P(626, 366))
    stroke(k, c(0xFFFFFF), 70)
    fill(circle(722, 722, 74), c(0x0B1F1A))
    fill(circle(722, 722, 52), c(0xA7F3D0))
    for x in [704.0, 740] { fill(circle(x, 734, 8), c(0x0B1F1A)) }
    smile(722, 712, 40, c(0x0B1F1A), 9)
}
// D. Face mark: shell arc over a calm smile.
func arcFace() {
    let dome = NSBezierPath()
    dome.appendArc(withCenter: P(512, 486), radius: 300, startAngle: 0, endAngle: 180)
    dome.close()
    gradient(dome, 0x22B573, 0x0A6E4E, -90)
    NSGraphicsContext.saveGraphicsState(); dome.addClip()
    for (x, y) in [(512.0, 650.0), (335, 560), (689, 560)] { stroke(hexagon(x, y, 100), c(0xFFFFFF, 0.85), 20) }
    NSGraphicsContext.restoreGraphicsState()
    let head = NSBezierPath()
    head.move(to: P(302, 452)); head.line(to: P(722, 452))
    head.curve(to: P(512, 230), controlPoint1: P(722, 322), controlPoint2: P(628, 230))
    head.curve(to: P(302, 452), controlPoint1: P(396, 230), controlPoint2: P(302, 322))
    head.close()
    fill(head, c(0x8EE3A8))
    for x in [424.0, 600] { fill(circle(x, 378, 27), c(0x073B2A)) }
    smile(512, 340, 96, c(0x073B2A), 20)
}
// E. Continuous line.
func lineArt() {
    let mint = c(0x6EF2B0)
    let dome = NSBezierPath()
    dome.move(to: P(214, 394))
    dome.curve(to: P(450, 692), controlPoint1: P(214, 566), controlPoint2: P(316, 692))
    dome.curve(to: P(662, 394), controlPoint1: P(578, 692), controlPoint2: P(662, 566))
    dome.close()
    stroke(dome, mint, 34)
    stroke(hexagon(440, 514, 82), mint, 26)
    for (a, b) in [(P(440, 596), P(446, 688)), (P(369, 473), P(252, 414)), (P(511, 473), P(628, 414))] {
        let l = NSBezierPath(); l.move(to: a); l.line(to: b); stroke(l, mint, 26)
    }
    stroke(circle(752, 514, 92), mint, 34)
    fill(circle(778, 536, 17), mint)
    smile(766, 488, 54, mint, 15)
    for x in [306.0, 566] { let l = NSBezierPath(); l.move(to: P(x, 372)); l.line(to: P(x, 322)); stroke(l, mint, 54) }
}
// F. Two overlapping bubbles forming head and shell.
func overlap() {
    let shell = circle(456, 530, 262)
    gradient(shell, 0x17A673, 0x075E45)
    let tail = NSBezierPath(); tail.move(to: P(262, 355)); tail.line(to: P(212, 236)); tail.line(to: P(370, 294)); tail.close()
    fill(tail, c(0x086448))
    stroke(hexagon(440, 548, 112), c(0xFFFFFF, 0.9), 24)
    let head = circle(694, 388, 158)
    stroke(head, c(0xFFFFFF), 36); gradient(head, 0xC6F6A8, 0x6FD88B)
    for x in [672.0, 764] { fill(circle(x, 420, 22), c(0x063B2A)) }
    smile(718, 372, 88, c(0x063B2A), 19)
}

let designs: [(String, () -> Void, Int, Int)] = [
    ("A  Bubble shell", bubbleShell, 0x1FBF80, 0x08664B),
    ("B  Top view", topView, 0x1B9E6E, 0x064534),
    ("C  K monogram", monogram, 0x17342C, 0x08130F),
    ("D  Arc face", arcFace, 0xFFFFFF, 0xEDF5F0),
    ("E  Line art", lineArt, 0x123B30, 0x06170F),
    ("F  Twin bubbles", overlap, 0xF7FBF8, 0xDFF2E6),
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
        tile.addClip(); d.1()
    }
    save(rep, "logo-\(d.0.prefix(1)).png")
    let image = NSImage(size: NSSize(width: 1024, height: 1024)); image.addRepresentation(rep); images.append(image)
}
save(canvas(1560, 1200) {
    c(0xF2F2F4).setFill(); NSRect(x: 0, y: 0, width: 1560, height: 1200).fill()
    for (i, image) in images.enumerated() {
        let x = CGFloat(i % 3) * 520, y = CGFloat(1 - i / 3) * 600
        image.draw(in: NSRect(x: x + 40, y: y + 150, width: 440, height: 440))
        (designs[i].0 as NSString).draw(at: P(x + 80, y + 118), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 30), .foregroundColor: c(0x111111)])
        for (size, offset) in [(96.0, 80.0), (48, 210), (26, 290)] {  // how it reads small
            image.draw(in: NSRect(x: x + offset, y: y + 14, width: size, height: size))
        }
    }
}, "sheet.png")
