// The app's icon, drawn rather than exported, so it stays a crisp vector at
// every size instead of a raster scaled up. The mark is Wim's "Leader": the
// space bar's sign ␣ with a pressed key inside it — Wim's leader is the space
// bar (␣s, ␣t, ␣␣). The same geometry is WimMark.swift's, without the plate;
// a change to the numbers here goes there too.

import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset")

/// A dev build (build.sh) turns the plate yellow and the mark ink, as Chrome
/// Canary does, so the build from a worktree and the installed app are told
/// apart at a glance: in the Dock, in ⌘Tab, at 16 points.
let dev = ProcessInfo.processInfo.environment["SEARCH_DEV"] == "1"
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

/// The three colours, as sRGB components: the ink plate (#141416), the cream
/// bracket (#F2EEE6) and the coral key (#FF5B3A), the one accent.
typealias RGB = (r: CGFloat, g: CGFloat, b: CGFloat)
let ink: RGB = (0.0784, 0.0784, 0.0863)
let cream: RGB = (0.9490, 0.9333, 0.9020)
let coral: RGB = (1.0, 0.3569, 0.2275)
let yellow: RGB = (1.0, 0.8, 0.2)
let plateColor = dev ? yellow : ink
let bracketColor = dev ? ink : cream
let keyColor = dev ? ink : coral

func ns(_ c: RGB) -> NSColor { NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1) }

/// The mark on a plate 100 units across, y downward as in the design:
/// ␣ from (24, 36) down to 63 and up again at 76, 9 units thick, round ends,
/// corners of 5; the key a 14-unit square at (43, 40), corners of 3.5.
/// Together they are centred on the plate, 61 × 36 with the stroke.
let bracketWidth: CGFloat = 9
let keyRect = (x: 43.0, y: 40.0, side: 14.0, radius: 3.5)

/// The SVG of the same two shapes, for the Icon Composer layers below. The
/// bracket is its stroke's outline, filled, rather than a stroke: a layer's
/// colour is a fill, and a fill is what Icon Composer recolours.
let bracketSVG = #"<path d="M19.5 36 V58 A9.5 9.5 0 0 0 29 67.5 H71 A9.5 9.5 0 0 0 80.5 58 V36 A4.5 4.5 0 0 0 71.5 36 V58 A0.5 0.5 0 0 1 71 58.5 H29 A0.5 0.5 0 0 1 28.5 58 V36 A4.5 4.5 0 0 0 19.5 36 Z""#
let keySVG = #"<rect x="43" y="40" width="14" height="14" rx="3.5""#

/// Plate units to the drawing's points: `plate` is the plate's rectangle in
/// AppKit's coordinates, whose y grows upward, so every y is flipped.
func mapper(_ plate: NSRect) -> (CGFloat, CGFloat) -> NSPoint {
    let k = plate.width / 100
    return { x, y in NSPoint(x: plate.minX + x * k, y: plate.maxY - y * k) }
}

func bracketPath(in plate: NSRect) -> NSBezierPath {
    let p = mapper(plate)
    let k = plate.width / 100
    let path = NSBezierPath()
    path.move(to: p(24, 36))
    path.appendArc(from: p(24, 63), to: p(76, 63), radius: 5 * k)
    path.appendArc(from: p(76, 63), to: p(76, 36), radius: 5 * k)
    path.line(to: p(76, 36))
    path.lineWidth = bracketWidth * k
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    return path
}

func keyPath(in plate: NSRect) -> NSBezierPath {
    let p = mapper(plate)
    let k = plate.width / 100
    // The rectangle's lower-left corner, in AppKit's flipped y.
    let corner = p(keyRect.x, keyRect.y + keyRect.side)
    let rect = NSRect(x: corner.x, y: corner.y, width: keyRect.side * k, height: keyRect.side * k)
    return NSBezierPath(roundedRect: rect, xRadius: keyRect.radius * k, yRadius: keyRect.radius * k)
}

func draw(_ size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    defer { image.unlockFocus() }

    // Apple's grid: the shape takes 824 of 1024, and its corners are 22.37%.
    let s = size / 1024
    let plate = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let radius = 824 * 0.2237 * s
    let shape = NSBezierPath(roundedRect: plate, xRadius: radius, yRadius: radius)

    // A soft shadow under the plate, the way every icon on the Dock has one.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
    shadow.shadowBlurRadius = 24 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.set()
    ns(plateColor).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    ns(bracketColor).setStroke()
    bracketPath(in: plate).stroke()
    ns(keyColor).setFill()
    keyPath(in: plate).fill()
    return image
}

func write(_ image: NSImage, to url: URL, pixels: Int) {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff)
    else { return }
    // The bitmap is asked for at the pixel size, whatever the screen thinks.
    let sized = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    sized.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sized)
    NSGraphicsContext.current?.imageInterpolation = .high
    rep.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    guard let png = sized.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: url)
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let image = draw(CGFloat(pixels))
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        write(image, to: out.appendingPathComponent(name), pixels: pixels)
    }
}
print("drew: \(out.path)")

// The same icon as an Icon Composer document, when a second path is given.
// macOS 26 lets the Dock show icons Dark, Clear or Tinted, and it can only
// do that well with an icon that says what each style should be (#337). The
// plate and the two shapes are separate layers: the icon is dark already, so
// Dark keeps it as it is; Tinted gets a white bracket and key whose
// brightness the system tints. No glass, gloss or shadow of its own.
// build.sh compiles it with actool; the images above stay the .icns.
if CommandLine.arguments.count > 2 {
    let doc = URL(fileURLWithPath: CommandLine.arguments[2])
    let assets = doc.appendingPathComponent("Assets")
    try? FileManager.default.removeItem(at: doc)
    try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

    // An Icon Composer canvas is the plate, 1024 points across. Each layer is
    // the whole canvas with its shape in place, so the default centring puts
    // it where the flat icon has it.
    func layerSVG(_ shape: String) -> String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 100 100">\
        \(shape) fill="#141416"/></svg>
        """
    }
    try layerSVG(bracketSVG).write(to: assets.appendingPathComponent("bracket.svg"), atomically: true, encoding: .utf8)
    try layerSVG(keySVG).write(to: assets.appendingPathComponent("key.svg"), atomically: true, encoding: .utf8)

    func solid(_ c: RGB) -> String {
        let f = { (v: CGFloat) in String(format: "%.5f", Double(v)) }
        return #"{ "solid" : "srgb:\#(f(c.r)),\#(f(c.g)),\#(f(c.b)),1.00000" }"#
    }
    let white = solid((1, 1, 1))
    // A dev build keeps its yellow in Dark too, as the mark on ink.
    let darkPlate = solid(ink)
    let darkMark = dev ? solid(yellow) : nil
    func layer(_ name: String, _ color: RGB) -> String {
        """
            {
              "name" : "\(name)",
              "image-name" : "\(name).svg",
              "glass" : false,
              "fill-specializations" : [
                { "value" : \(solid(color)) },
                { "appearance" : "dark", "value" : \(darkMark ?? solid(color)) },
                { "appearance" : "tinted", "value" : \(white) }
              ]
            }
        """
    }
    let json = """
    {
      "fill" : \(solid(plateColor)),
      "fill-specializations" : [
        { "value" : \(solid(plateColor)) },
        { "appearance" : "dark", "value" : \(darkPlate) }
      ],
      "groups" : [
        {
          "layers" : [
    \(layer("key", keyColor)),
    \(layer("bracket", bracketColor))
          ],
          "shadow" : { "kind" : "none", "opacity" : 0.5 },
          "specular" : false,
          "translucency" : { "enabled" : false, "value" : 0.5 }
        }
      ],
      "supported-platforms" : { "squares" : [ "macOS" ] }
    }
    """
    try json.write(to: doc.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
    print("wrote: \(doc.path)")
}
