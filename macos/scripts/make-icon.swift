import AppKit

let fullBleed = CommandLine.arguments[1] == "--ios"
let out = URL(fileURLWithPath: CommandLine.arguments[fullBleed ? 2 : 1])

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: (fullBleed ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1)

    let inset = fullBleed ? 0 : s * 0.1
    let tile = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let corner = fullBleed ? 0 : tile.width * 0.225
    let tilePath = CGPath(roundedRect: tile, cornerWidth: corner, cornerHeight: corner, transform: nil)
    ctx.saveGState()
    if !fullBleed {
        ctx.setShadow(offset: CGSize(width: 0, height: s * 0.01), blur: s * 0.03, color: color(0, 0, 0, 0.45))
    }
    ctx.addPath(tilePath)
    ctx.setFillColor(color(0.043, 0.047, 0.071))
    ctx.fillPath()
    ctx.restoreGState()

    let cx = s * 0.48
    let cy = s * 0.46
    let r = s * 0.165
    let lw = s * 0.082
    let t = s * 0.086
    let x1 = cx + r * 0.68, y1 = cy + r * 0.68
    let x2 = s * 0.76, y2 = s * 0.76
    let dx = x2 - x1, dy = y2 - y1
    let len = sqrt(dx*dx + dy*dy)
    let nx = -dy/len * t/2, ny = dx/len * t/2
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: x1 + nx, y: y1 + ny))
    tail.addLine(to: CGPoint(x: x2 + nx, y: y2 + ny))
    tail.addLine(to: CGPoint(x: x2 - nx, y: y2 - ny))
    tail.addLine(to: CGPoint(x: x1 - nx, y: y1 - ny))
    tail.closeSubpath()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let grad = CGGradient(colorsSpace: cs, colors: [color(0.37, 0.90, 0.82), color(0.65, 0.55, 0.98), color(0.94, 0.65, 0.79)] as CFArray,
                          locations: [0, 0.55, 1])!

    ctx.saveGState()
    let ringPath = CGMutablePath()
    ringPath.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    ctx.addPath(ringPath)
    ctx.setLineWidth(lw)
    ctx.replacePathWithStrokedPath()
    ctx.addPath(tail)
    ctx.clip()
    ctx.drawLinearGradient(grad, start: CGPoint(x: s*0.2, y: s*0.2), end: CGPoint(x: s*0.8, y: s*0.8), options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

if fullBleed {
    try render(1024).write(to: out)
    exit(0)
}

try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
