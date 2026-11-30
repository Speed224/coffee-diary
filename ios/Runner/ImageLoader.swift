import Foundation
import ImageIO

/// The image cannot be decoded (reported to Dart as `unreadable`).
struct UnreadableImage: Error {}

/// Decodes images upright and downscaled (ADR-0022, ADR-0023). Shared by capture and OCR.
enum ImageLoader {
  /// The image at [url] with its long edge at most [maxEdge], orientation applied to the pixels.
  static func upright(_ url: URL, maxEdge: Int) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw UnreadableImage() }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxEdge,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
      throw UnreadableImage()
    }
    return image
  }
}
