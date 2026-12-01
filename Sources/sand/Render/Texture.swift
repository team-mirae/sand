import CoreGraphics
import CoreText
import Foundation

/// An RGBA8 image with premultiplied alpha, uploaded to the GPU on first draw.
/// Row 0 is the top of the image, matching UV (0,0) at the top-left.
public final class Texture: Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4, "Expected \(width * height * 4) bytes")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// Draws into a fresh transparent canvas with Core Graphics (origin bottom-left).
    public convenience init(width: Int, height: Int, draw: (CGContext) -> Void) {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            draw(context)
        }
        self.init(width: width, height: height, pixels: pixels)
    }

    /// A single opaque white pixel.
    public static let white = Texture(width: 1, height: 1, pixels: [255, 255, 255, 255])

    /// Text centred on a square canvas.
    public static func text(_ string: String, fontName: String = "Helvetica Neue", size: Int = 128,
                            color: CGColor = CGColor(gray: 1, alpha: 1)) -> Texture {
        Texture(width: size, height: size) { context in
            drawCentered(string, in: context, size: size, fontName: fontName, fontScale: 0.8, color: color)
        }
    }

    /// Draws `string` centred in a `size`-point square. Pass `strokeWidth` > 0 to stroke instead of fill.
    public static func drawCentered(_ string: String, in context: CGContext, size: Int, fontName: String,
                                    fontScale: CGFloat, color: CGColor, strokeWidth: CGFloat = 0) {
        let font = CTFontCreateWithName(fontName as CFString, CGFloat(size) * fontScale, nil)
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        if strokeWidth > 0 {
            attributes[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = strokeWidth
            attributes[NSAttributedString.Key(kCTStrokeColorAttributeName as String)] = color
        }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        let bounds = CTLineGetImageBounds(line, context)
        context.textPosition = CGPoint(x: (CGFloat(size) - bounds.width) / 2 - bounds.minX,
                                       y: (CGFloat(size) - bounds.height) / 2 - bounds.minY)
        CTLineDraw(line, context)
    }
}
