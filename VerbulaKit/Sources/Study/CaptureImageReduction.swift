import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Door 3 (AD-060, criterion 33): the capture kept with a context saved from P4 is a PNG whose longest
/// side is at most 800 px; a smaller capture keeps its size (never enlarged). Only `Vocabulary.save`
/// calls it, for a lookup that carries the P4 image (Must never "Imagem fora do lugar").
public enum CaptureImageReduction {
    /// Longest side of the stored image, in pixels.
    public static let maxSide = 800

    /// The size the capture is stored at: scaled down so the longest side is `maxSide`, aspect kept
    /// (each side at least 1 px); unchanged when it already fits.
    public static func size(width: Int, height: Int, maxSide: Int = maxSide) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (0, 0) }
        let longest = max(width, height)
        guard longest > maxSide else { return (width, height) }
        let scale = Double(maxSide) / Double(longest)
        let scaled = { (side: Int) in side == longest ? maxSide : max(1, Int((Double(side) * scale).rounded())) }
        return (scaled(width), scaled(height))
    }

    /// The reduced capture as PNG data, in memory; `nil` when the image cannot be drawn or encoded.
    public static func png(from image: CGImage, maxSide: Int = maxSide) -> Data? {
        let size = size(width: image.width, height: image.height, maxSide: maxSide)
        guard size.width > 0, size.height > 0 else { return nil }
        let reduced: CGImage
        if size.width == image.width, size.height == image.height {
            reduced = image
        } else {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
            guard let drawn = context.makeImage() else { return nil }
            reduced = drawn
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, reduced, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
