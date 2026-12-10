import Foundation
import ImageIO
import UniformTypeIdentifiers

func check(_ ok: Bool, _ name: String) {
    print("\(ok ? "PASS" : "FAIL") \(name)")
    if !ok { exit(1) }
}

let tmp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

// 40x20 image tagged "rotate 90°", as a phone held upright would write it.
let context = CGContext(data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
let heic = tmp.appendingPathComponent("photo.HEIC")
let dest = CGImageDestinationCreateWithURL(heic as CFURL, UTType.heic.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, context.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
check(CGImageDestinationFinalize(dest), "made HEIC fixture")

let base = tmp.appendingPathComponent("out/nested", isDirectory: true)
let now = Date()
let first = try Converter.makeBatchFolder(in: base, date: now)
let second = try Converter.makeBatchFolder(in: base, date: now)
check(first != second, "same-second batches get separate folders")

let png = try Converter.convert(heic, into: first, as: .png)
let source = CGImageSourceCreateWithURL(png as CFURL, nil)!
check(CGImageSourceGetType(source) as String? == UTType.png.identifier, "output is PNG")
let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
check(image.width == 20 && image.height == 40, "rotation applied at full size")

let again = try Converter.convert(heic, into: first, as: .png)
check(again.lastPathComponent == "photo-2.png", "duplicate names are not overwritten")

for (name, label) in [("bad.heic", "corrupt file throws"), ("a.txt", "non-image throws")] {
    let url = tmp.appendingPathComponent(name)
    try Data("nope".utf8).write(to: url)
    check((try? Converter.convert(url, into: first, as: .png)) == nil, label)
}

for format in OutputFormat.allCases {
    let out = try Converter.convert(png, into: second, as: format)
    check(Converter.detect(out) == format.type, "PNG to \(format.label)")
}

let disguised = tmp.appendingPathComponent("really-a-png.jpg")
try FileManager.default.copyItem(at: png, to: disguised)
check(Converter.detect(disguised) == .png, "type is detected from contents")

let clear = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let clearURL = tmp.appendingPathComponent("clear.png")
let clearDest = CGImageDestinationCreateWithURL(clearURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(clearDest, clear.makeImage()!, nil)
check(CGImageDestinationFinalize(clearDest), "made transparent fixture")
let jpg = try Converter.convert(clearURL, into: second, as: .jpeg)
let jpgImage = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(jpg as CFURL, nil)!, 0, nil)!
let pixel = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
pixel.draw(jpgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
check(pixel.data!.load(as: UInt8.self) > 250, "transparency becomes white in JPEG")
