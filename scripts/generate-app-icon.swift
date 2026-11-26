import AppKit
import ImageIO
import UniformTypeIdentifiers

// Run from the repository root. Reuse the header's SF Symbol and app colors.
let assets = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Flowy/Assets.xcassets")
let output = assets.appendingPathComponent("AppIcon.appiconset")

func color(named name: String, dark: Bool) throws -> NSColor {
    let data = try Data(contentsOf: assets.appendingPathComponent("\(name).colorset/Contents.json"))
    let catalog = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let colors = catalog["colors"] as! [[String: Any]]
    let entry = colors.first { entry in
        let appearances = entry["appearances"] as? [[String: String]] ?? []
        return appearances.contains { $0["value"] == "dark" } == dark
    }!
    let components = (entry["color"] as! [String: Any])["components"] as! [String: String]
    return NSColor(
        srgbRed: Double(components["red"]!)!,
        green: Double(components["green"]!)!,
        blue: Double(components["blue"]!)!,
        alpha: 1
    )
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

for dark in [false, true] {
    let accent = try color(named: "AccentColor", dark: dark)
    let background = try color(named: "PageBackground", dark: dark)
    let configuration = NSImage.SymbolConfiguration(pointSize: 640, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [accent]))
    guard let symbol = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration) else {
        fatalError("Системный символ leaf.fill не найден")
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
            bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
        fatalError("Не удалось создать непрозрачный контекст sRGB")
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    background.setFill()
    NSBezierPath(rect: NSRect(x: 0, y: 0, width: 1024, height: 1024)).fill()

    let scale = 640 / max(symbol.size.width, symbol.size.height)
    let size = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
    symbol.draw(in: NSRect(
        x: (1024 - size.width) / 2, y: (1024 - size.height) / 2,
        width: size.width, height: size.height
    ))
    NSGraphicsContext.restoreGraphicsState()

    let filename = dark ? "AppIcon-dark.png" : "AppIcon.png"
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(
            output.appendingPathComponent(filename) as CFURL,
            UTType.png.identifier as CFString, 1, nil
        ) else {
        fatalError("Не удалось сохранить PNG")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        fatalError("Не удалось записать \(filename)")
    }
    print("Создана иконка: \(filename), 1024×1024, без прозрачности")
}
