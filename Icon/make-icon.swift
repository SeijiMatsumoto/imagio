// Regenerate with: swift Icon/make-icon.swift Icon
// A photo that is frozen on the left and thawed into colour on the right.
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func draw(_ c: CGContext) { // 1024x1024 canvas, origin bottom-left
    func gradient(_ top: Int, _ bottom: Int, from: CGFloat, to: CGFloat) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(top), rgb(bottom)] as CFArray, locations: nil)!
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func polygon(_ points: [(CGFloat, CGFloat)], _ color: CGColor) {
        c.beginPath()
        c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        c.closePath()
        c.setFillColor(color)
        c.fillPath()
    }
    func scene(sky: (Int, Int), sun: Int, back: Int, front: Int) {
        gradient(sky.0, sky.1, from: 760, to: 300)
        c.setFillColor(rgb(sun))
        c.fillEllipse(in: CGRect(x: 600, y: 555, width: 130, height: 130))
        polygon([(180, 260), (180, 380), (385, 600), (690, 260)], rgb(back))
        polygon([(330, 260), (640, 515), (844, 340), (844, 260)], rgb(front))
    }

    // Tile, on Apple's 824pt grid with a soft drop shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 0.3))
    c.addPath(tile); c.setFillColor(rgb(0x14325C)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(tile); c.clip()
    gradient(0x2A5C94, 0x10264A, from: 924, to: 100)
    c.restoreGState()

    // White photo print.
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -16), blur: 40, color: rgb(0, 0.4))
    c.addPath(CGPath(roundedRect: CGRect(x: 190, y: 232, width: 644, height: 560),
                     cornerWidth: 54, cornerHeight: 54, transform: nil))
    c.setFillColor(rgb(0xFFFFFF)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(CGPath(roundedRect: CGRect(x: 226, y: 268, width: 572, height: 488),
                     cornerWidth: 26, cornerHeight: 26, transform: nil))
    c.clip()
    scene(sky: (0xFF9A5A, 0xFFD27A), sun: 0xFFF3C4, back: 0x3FA66B, front: 0x23784F)

    // Frozen half, with a wavy melting edge.
    c.saveGState()
    c.beginPath()
    c.move(to: CGPoint(x: 200, y: 780))
    c.addLine(to: CGPoint(x: 560, y: 780))
    c.addCurve(to: CGPoint(x: 500, y: 520), control1: CGPoint(x: 610, y: 660), control2: CGPoint(x: 470, y: 620))
    c.addCurve(to: CGPoint(x: 460, y: 250), control1: CGPoint(x: 540, y: 400), control2: CGPoint(x: 420, y: 360))
    c.addLine(to: CGPoint(x: 200, y: 250))
    c.closePath()
    c.clip()
    scene(sky: (0x8FC4EC, 0xD9F0FC), sun: 0xFFFFFF, back: 0x78AFD6, front: 0x4F86B8)
    c.restoreGState()

    // Snowflake.
    c.setStrokeColor(rgb(0xFFFFFF))
    c.setLineWidth(22)
    c.setLineCap(.round)
    c.translateBy(x: 355, y: 625)
    for _ in 0..<6 {
        c.strokeLineSegments(between: [
            CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 92),
            CGPoint(x: 0, y: 55), CGPoint(x: -27, y: 80),
            CGPoint(x: 0, y: 55), CGPoint(x: 27, y: 80),
        ])
        c.rotate(by: .pi / 3)
    }
    c.restoreGState()
}

func write(pixels: Int, to url: URL) throws {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    c.scaleBy(x: scale, y: scale)
    draw(c)
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

let set = out.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try write(pixels: size, to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try write(pixels: size * 2, to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
