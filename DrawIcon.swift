import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
let sizes = [16, 32, 128, 256, 512]
let pixelsToRender = Set(sizes + sizes.map { $0 * 2 }).sorted()

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
}

for pixels in pixelsToRender {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    let transform = AffineTransform(scale: CGFloat(pixels) / 1024)
    (transform as NSAffineTransform).concat()

    func color(_ rgb: Int, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255,
                blue: CGFloat(rgb & 255)/255, alpha: alpha)
    }
    let background = rounded(72, 72, 880, 880, radius: 202)
    NSGradient(starting: color(0xf6f6f9), ending: color(0xffffff))!.draw(in: background, angle: 90)
    background.addClip()
    NSGradient(starting: color(0xffffff, alpha: 0.22), ending: color(0xffffff, alpha: 0))!
        .draw(in: background, relativeCenterPosition: NSPoint(x: 0.13,y: 0.15))
    color(0xcacbd0, alpha: 0.6).setStroke()
    background.lineWidth = 12
    background.stroke()
    // The same faceted speech bubble and command prompt as the sidebar.
    func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: 512 + (x-16)*22, y: 512 - (y-16)*22)
    }
    let mark = NSBezierPath()
    mark.move(to:pt(13,2.4))
    mark.curve(to:pt(19,2.4), controlPoint1:pt(14.65,0.75), controlPoint2:pt(17.35,0.75))
    mark.line(to:pt(29.6,13))
    mark.curve(to:pt(29.6,19), controlPoint1:pt(31.25,14.65), controlPoint2:pt(31.25,17.35))
    mark.line(to:pt(19,29.6))
    mark.curve(to:pt(13,29.6), controlPoint1:pt(17.35,31.25), controlPoint2:pt(14.65,31.25))
    mark.line(to:pt(9.8,26.4))
    mark.line(to:pt(3,27.7))
    mark.line(to:pt(4.6,21.2))
    mark.line(to:pt(2.4,19))
    mark.curve(to:pt(2.4,13), controlPoint1:pt(0.75,17.35), controlPoint2:pt(0.75,14.65))
    mark.close()
    NSGradient(colors:[color(0xe7294d), color(0xff5c55), color(0xff8d71)])!.draw(in:mark,angle:72)
    color(0xffc7ba,alpha:0.6).setStroke()
    mark.lineWidth = 6
    mark.stroke()
    let prompt = NSBezierPath()
    prompt.move(to:pt(10.3,11.8))
    prompt.line(to:pt(14.5,16))
    prompt.line(to:pt(10.3,20.2))
    prompt.move(to:pt(16.9,20.2))
    prompt.line(to:pt(22,20.2))
    color(0xffffff).setStroke()
    prompt.lineCapStyle = .round
    prompt.lineJoinStyle = .round
    prompt.lineWidth = 54
    prompt.stroke()

    NSGraphicsContext.restoreGraphicsState()
    let png = image.representation(using: .png, properties: [:])!
    for factor in [1, 2] where sizes.contains(pixels / factor) {
        let points = pixels / factor
        let name = "icon_\(points)x\(points)" + (factor == 2 ? "@2x" : "") + ".png"
        try png.write(to: destination.appendingPathComponent(name))
    }
}
