import ImageIO
import SwiftUI
import UnboundCore

/// A game's artwork. Decodes off the main thread, keeps the last 40 in memory and fades in
/// once ready. Shows `fallback` while loading and when the image doesn't exist.
struct ArtworkImage<Fallback: View>: View {
    let kind: ArtworkKind
    let item: LibraryItem
    var contentMode: ContentMode = .fill
    @ViewBuilder var fallback: () -> Fallback

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                fallback()
            }
        }
        .task(id: "\(item.id)/\(kind.rawValue)") {
            let key = "\(item.appID)/\(kind.rawValue)" as NSString
            if let cached = ArtworkCache.shared.object(forKey: key) {
                image = cached.image
                return
            }
            image = nil
            guard let url = await model.artwork(kind, for: item),
                  let decoded = await ArtworkDecoder.decode(url, maxPixel: kind.maxPixel) else { return }
            ArtworkCache.shared.setObject(ArtworkCache.Entry(decoded), forKey: key)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { image = decoded }
        }
    }
}

extension ArtworkImage where Fallback == Color {
    init(kind: ArtworkKind, item: LibraryItem, contentMode: ContentMode = .fill) {
        self.init(kind: kind, item: item, contentMode: contentMode) { Color.clear }
    }
}

nonisolated private enum ArtworkDecoder {
    /// Downsamples to the size the screen uses and forces the decode here, so the main thread
    /// only ever receives a ready bitmap.
    @concurrent
    static func decode(_ url: URL, maxPixel: Int) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private enum ArtworkCache {
    final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    static let shared: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 40
        return cache
    }()
}

private extension ArtworkKind {
    /// Longest side in pixels at the largest size the console draws it (2× for Retina).
    var maxPixel: Int {
        switch self {
        case .capsule: 900
        case .hero: 3840
        case .logo: 1280
        case .header: 920
        }
    }
}
