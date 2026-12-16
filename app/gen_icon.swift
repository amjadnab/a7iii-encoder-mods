// gen_icon.swift — draw a 1024 app icon (blue squircle + aperture) to a PNG.
// Usage: swift gen_icon.swift <out.png>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("no ctx") }

// macOS squircle (continuous-corner superellipse approx via rounded rect, big radius)
let inset: CGFloat = 0
let rect = CGRect(x: inset, y: inset, width: S - 2*inset, height: S - 2*inset)
let corner = S * 0.2237
let path = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
ctx.addPath(path); ctx.clip()

// vertical blue gradient
let cs = CGColorSpaceCreateDeviceRGB()
let top = CGColor(colorSpace: cs, components: [0.23, 0.55, 1.0, 1])!
let bot = CGColor(colorSpace: cs, components: [0.03, 0.33, 0.93, 1])!
let grad = CGGradient(colorsSpace: cs, colors: [top, bot] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: S), end: CGPoint(x: 0, y: 0), options: [])

// subtle top sheen
ctx.saveGState()
let sheen = CGGradient(colorsSpace: cs,
    colors: [CGColor(colorSpace: cs, components: [1,1,1,0.18])!,
             CGColor(colorSpace: cs, components: [1,1,1,0])!] as CFArray, locations: [0,1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 0, y: S), end: CGPoint(x: 0, y: S*0.55), options: [])
ctx.restoreGState()

// camera aperture (iris): outer ring + 6 pinwheel blades forming a hex opening
let c = CGPoint(x: S/2, y: S/2)
let R = S * 0.315          // outer ring radius
let r2 = S * 0.125         // inner opening radius
let blades = 6
let white = CGColor(colorSpace: cs, components: [1,1,1,0.97])!
ctx.setLineCap(.round); ctx.setLineJoin(.round)

// outer ring
ctx.setStrokeColor(white); ctx.setLineWidth(S * 0.030)
ctx.addEllipse(in: CGRect(x: c.x-R, y: c.y-R, width: 2*R, height: 2*R)); ctx.strokePath()

// blades: each from an outer vertex to the NEXT inner vertex → pinwheel iris
ctx.setLineWidth(S * 0.026)
for i in 0..<blades {
    let ao = CGFloat(i)/CGFloat(blades)*2 * .pi - .pi/2
    let ai = ao + (2 * .pi / CGFloat(blades))      // 60° rotational offset = swirl
    let po = CGPoint(x: c.x + R*cos(ao), y: c.y + R*sin(ao))
    let pin = CGPoint(x: c.x + r2*cos(ai), y: c.y + r2*sin(ai))
    ctx.move(to: po); ctx.addLine(to: pin); ctx.strokePath()
}
// inner hex opening edges (connect the inner vertices)
ctx.setLineWidth(S * 0.026)
for i in 0..<blades {
    let ai = CGFloat(i)/CGFloat(blades)*2 * .pi - .pi/2 + (2 * .pi / CGFloat(blades))
    let p = CGPoint(x: c.x + r2*cos(ai), y: c.y + r2*sin(ai))
    if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
}
ctx.closePath(); ctx.strokePath()

img.unlockFocus()
guard let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else { fatalError("encode fail") }
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
