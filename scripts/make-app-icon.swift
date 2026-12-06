// Renders the app icon master (2048 px): swift scripts/make-app-icon.swift out.png, then sips -z to each size in AppIcon.appiconset.
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
// macOS icon grid: 824 pt tile, 100 pt margin, continuous-ish corners.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let path = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor(white: 0, alpha: 0.28).cgColor)
ctx.addPath(path); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(path); ctx.clip()
let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [NSColor(srgbRed: 0.965, green: 0.976, blue: 0.965, alpha: 1).cgColor,
             NSColor(srgbRed: 0.867, green: 0.906, blue: 0.878, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// Lattice from the 18-unit menu bar glyph, scaled into the tile (y flipped: AppKit origin is bottom-left).
let scale: CGFloat = 33, origin = CGPoint(x: 512 - 9 * scale, y: 512 - 9 * scale)
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + (18 - y) * scale) }
let growth = NSColor(srgbRed: 0x3F/255.0, green: 0x7D/255.0, blue: 0x58/255.0, alpha: 1).cgColor
let light = NSColor(srgbRed: 0x6F/255.0, green: 0xBF/255.0, blue: 0x8E/255.0, alpha: 1).cgColor
ctx.setLineCap(.round); ctx.setLineWidth(1.15 * scale)
// Diagonals first, in the lighter green, so the uprights read as the structure in front.
ctx.setStrokeColor(light)
ctx.move(to: p(2.5, 13.5)); ctx.addLine(to: p(15.5, 4.5))
ctx.move(to: p(2.5, 4.5)); ctx.addLine(to: p(15.5, 13.5)); ctx.strokePath()
ctx.setStrokeColor(growth)
for x in [4.0, 9.0, 14.0] as [CGFloat] { ctx.move(to: p(x, 2.5)); ctx.addLine(to: p(x, 15.5)) }
ctx.strokePath()
// A leaf sprouting from the top of the centre upright.
ctx.saveGState()
ctx.translateBy(x: p(9, 2.5).x, y: p(9, 2.5).y + 0.2 * scale)
ctx.rotate(by: -.pi / 4)
let leaf = CGMutablePath()
let l = 3.6 * scale, w = 1.7 * scale
leaf.move(to: .zero)
leaf.addQuadCurve(to: CGPoint(x: 0, y: l), control: CGPoint(x: w, y: l / 2))
leaf.addQuadCurve(to: .zero, control: CGPoint(x: -w, y: l / 2))
ctx.addPath(leaf); ctx.setFillColor(growth); ctx.fillPath()
ctx.restoreGState()
ctx.restoreGState()
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
