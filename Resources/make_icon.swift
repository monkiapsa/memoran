import AppKit
// Piirtää retrohenkisen sovelluskuvakkeen: beige "ikkuna", raidallinen otsikkopalkki, valintaruudut.
let out = CommandLine.arguments[1]
func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    let u = s / 64
    let ink = NSColor(red: 0.11, green: 0.10, blue: 0.13, alpha: 1)
    // varjo + runko
    ink.setFill(); NSBezierPath(roundedRect: NSRect(x: 8*u, y: 4*u, width: 52*u, height: 52*u), xRadius: 4*u, yRadius: 4*u).fill()
    NSColor(red: 0.95, green: 0.93, blue: 0.87, alpha: 1).setFill()
    let body = NSBezierPath(roundedRect: NSRect(x: 5*u, y: 7*u, width: 52*u, height: 52*u), xRadius: 4*u, yRadius: 4*u)
    body.fill(); ink.setStroke(); body.lineWidth = 1.5*u; body.stroke()
    // otsikkopalkin raidat
    ink.setFill()
    var y = 50*u
    while y < 56*u { NSRect(x: 9*u, y: y, width: 44*u, height: 0.9*u).fill(); y += 2*u }
    NSRect(x: 5*u, y: 47.5*u, width: 52*u, height: 1.2*u).fill()
    // rivit
    let colors = [NSColor(red: 0.82, green: 0.27, blue: 0.20, alpha: 1), NSColor(red: 0.13, green: 0.44, blue: 0.75, alpha: 1), NSColor(red: 0.93, green: 0.55, blue: 0.10, alpha: 1)]
    for i in 0..<3 {
        let ry = (37 - CGFloat(i) * 12) * u
        let box = NSRect(x: 11*u, y: ry, width: 8*u, height: 8*u)
        if i == 0 { colors[i].setFill(); box.fill() } else { NSColor.white.setFill(); box.fill() }
        colors[i].setStroke(); let bp = NSBezierPath(rect: box); bp.lineWidth = 1.4*u; bp.stroke()
        if i == 0 {
            NSColor.white.setStroke()
            let c = NSBezierPath(); c.move(to: NSPoint(x: 12.8*u, y: ry+4*u)); c.line(to: NSPoint(x: 14.6*u, y: ry+2*u)); c.line(to: NSPoint(x: 17.6*u, y: ry+6.2*u)); c.lineWidth = 1.6*u; c.stroke()
        }
        ink.setFill()
        NSRect(x: 23*u, y: ry + 4.5*u, width: (i == 1 ? 22 : 28)*u, height: 2*u).fill()
        NSColor(white: 0.45, alpha: 1).setFill()
        NSRect(x: 23*u, y: ry + 0.8*u, width: (i == 2 ? 12 : 18)*u, height: 1.4*u).fill()
    }
    img.unlockFocus()
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    return rep.representation(using: .png, properties: [:])!
}
let fm = FileManager.default
try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, px) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
