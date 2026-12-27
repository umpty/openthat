import AppKit

// Draws the mark of the logo as an application icon: swift tools/icon.swift packaging/icon.icns
let output = URL(filePath: CommandLine.arguments[1])
let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: folder) }

func color(_ hex: Int) -> CGColor {
  CGColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}

for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    guard
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    // The grid of the system leaves 100 of 1024 free on each side. The mark is drawn on 512.
    let unit = CGFloat(pixels) / 1024
    context.translateBy(x: 100 * unit, y: CGFloat(pixels) - 100 * unit)
    context.scaleBy(x: 824 * unit / 512, y: -824 * unit / 512)
    context.setFillColor(color(0x4f9dff))
    context.addPath(
      CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 512, height: 512), cornerWidth: 115,
        cornerHeight: 115, transform: nil))
    context.fillPath()
    context.setFillColor(color(0x111111))
    context.fillEllipse(in: CGRect(x: 132, y: 152, width: 88, height: 88))
    context.fillEllipse(in: CGRect(x: 292, y: 152, width: 88, height: 88))
    context.addPath(
      CGPath(
        roundedRect: CGRect(x: 132, y: 304, width: 172, height: 88), cornerWidth: 44,
        cornerHeight: 44, transform: nil))
    context.fillPath()
    context.fill(CGRect(x: 344, y: 284, width: 36, height: 128))
    guard let image = context.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    try data.write(
      to: folder.appending(
        path: scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"))
  }
}

let iconutil = try Process.run(
  URL(filePath: "/usr/bin/iconutil"),
  arguments: ["--convert", "icns", "--output", output.path, folder.path])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
