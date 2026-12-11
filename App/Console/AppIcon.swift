import AppKit
import CoreImage
import UnboundCore

/// A Mac app's own icon, for the covers and colours of games that have no artwork.
enum AppIcon {
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 40
        return cache
    }()

    static func image(for item: LibraryItem) -> CGImage? {
        let key = item.installDir.path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        var rect = CGRect(x: 0, y: 0, width: 512, height: 512)
        guard let image = NSWorkspace.shared.icon(forFile: item.installDir.path)
            .cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    /// The icon's average colour, leaving its transparent pixels out.
    @concurrent
    nonisolated static func averageColor(_ icon: CGImage) async -> RGB? {
        let image = CIImage(cgImage: icon)
        guard let output = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: image,
            kCIInputExtentKey: CIVector(cgRect: image.extent),
        ])?.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            output, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil
        )
        // The average comes premultiplied: dividing by its alpha drops the transparent part.
        let alpha = Double(pixel[3])
        guard alpha > 0 else { return nil }
        func channel(_ i: Int) -> Double { min(Double(pixel[i]) / alpha, 1) }
        return RGB(red: channel(0), green: channel(1), blue: channel(2))
    }
}
