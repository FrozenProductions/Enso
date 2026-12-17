import AppKit

// Pack the supplied artwork into the standard macOS icon grid.
guard CommandLine.arguments.count == 3 else {
    throw CocoaError(.fileReadInvalidFileName)
}
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
guard let image = NSBitmapImageRep(data: try Data(contentsOf: source))?.cgImage else {
    throw CocoaError(.fileReadCorruptFile)
}

// Locate the visible square by its center lines, ignoring nearly transparent pixels.
func span(length: Int, alpha: (Int) -> UInt8) throws -> Range<Int> {
    let line = 0..<length
    guard let first = line.first(where: { alpha($0) >= 128 }),
        let last = line.last(where: { alpha($0) >= 128 })
    else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return first..<(last + 1)
}

let width = image.width
let height = image.height
guard
    let canvas = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
    let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self)
else {
    throw CocoaError(.fileReadUnknown)
}
canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
let x = try span(length: width) { pixels[4 * (height / 2 * width + $0) + 3] }
let y = try span(length: height) { pixels[4 * ($0 * width + width / 2) + 3] }
let artwork = CGRect(x: x.lowerBound, y: y.lowerBound, width: x.count, height: y.count)
guard let glyph = image.cropping(to: artwork.insetBy(dx: -2, dy: -2)) else {
    throw CocoaError(.fileReadCorruptFile)
}
func chunk(_ type: String, _ payload: Data) -> Data {
    var size = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &size) { Data($0) } + payload
}

var entries = Data()
for (points, normal, retina) in [
    (16, "icp4", "ic11"), (32, "icp5", "ic12"),
    (128, "ic07", "ic13"), (256, "ic08", "ic14"), (512, "ic09", "ic10"),
] {
    for (scale, type) in [(1, normal), (2, retina)] {
        let side = points * scale
        let inset = (CGFloat(side) * 100 / 1024).rounded()
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        guard
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.clear(box)
        context.interpolationQuality = .high
        context.draw(glyph, in: box.insetBy(dx: inset, dy: inset))
        guard let icon = context.makeImage(),
            let png = NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        entries.append(chunk(type, png))
    }
}
try chunk("icns", entries).write(to: destination, options: .atomic)
