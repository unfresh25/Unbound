import CoreImage
import SwiftUI
import UnboundCore

/// The focused game's art behind everything, with the gradients that keep text readable
/// even over a flat, bright background. Crossfades when the game changes. `overArt` sits on the
/// art and under the gradients (Home's idle trailer).
struct BackdropView<OverArt: View>: View {
    let item: LibraryItem?
    /// Extra darkening for screens with a lot on top (the Games grid).
    var dim: Double = 0
    @ViewBuilder var overArt: () -> OverArt

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(item: LibraryItem?, dim: Double = 0, @ViewBuilder overArt: @escaping () -> OverArt) {
        self.item = item
        self.dim = dim
        self.overArt = overArt
    }

    var body: some View {
        ZStack {
            Color.consoleBackground
            // The art is an overlay on a flexible clear view so its own size never drives the layout.
            Color.clear
                .overlay {
                    ZStack {
                        if let item {
                            ArtworkImage(kind: .hero, item: item) {
                                PaletteGradient(item: item, source: .capsule) { color in
                                    RadialGradient(
                                        stops: [
                                            .init(color: color, location: 0),
                                            .init(color: color.darkened(0.55), location: 0.62),
                                            .init(color: .consoleBackground, location: 1),
                                        ],
                                        center: UnitPoint(x: 0.72, y: 0.35), startRadius: 0, endRadius: 1100
                                    )
                                }
                            }
                        } else {
                            Color.neutralArtGradient
                        }
                    }
                    .id(item?.id)
                    .transition(.opacity)
                }
                .clipped()

            overArt()

            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.70), location: 0),
                    .init(color: .consoleBackground.opacity(0.15), location: 0.30),
                    .init(color: .consoleBackground.opacity(0.10), location: 0.50),
                    .init(color: .consoleBackground.opacity(0.85), location: 0.88),
                    .init(color: .consoleBackground, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.55), location: 0),
                    .init(color: .consoleBackground.opacity(0), location: 0.55),
                ],
                startPoint: .leading, endPoint: .trailing
            )
            if dim > 0 {
                Color.consoleBackground.opacity(dim)
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.25), value: item?.id)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension BackdropView where OverArt == EmptyView {
    init(item: LibraryItem?, dim: Double = 0) {
        self.init(item: item, dim: dim) { EmptyView() }
    }
}

// MARK: - Colour from artwork

/// Draws `content` with the average colour of one of the game's images, or the neutral
/// colour when that image doesn't exist.
struct PaletteGradient<Content: View>: View {
    let item: LibraryItem
    let source: ArtworkKind
    @ViewBuilder var content: (Color) -> Content

    @Environment(ConsoleModel.self) private var model
    @State private var color: Color?

    var body: some View {
        Group {
            if let color {
                content(color)
            } else {
                Color.neutralArtGradient
            }
        }
        .task(id: "\(item.id)/\(source.rawValue)") {
            let key = "\(item.appID)/\(source.rawValue)"
            if let cached = ArtworkPalette.cache[key] {
                color = cached.map(Color.init)
                return
            }
            color = nil
            let average = await model.artwork(source, for: item).asyncMap(ArtworkPalette.averageColor)
            ArtworkPalette.cache[key] = .some(average ?? nil)
            color = (average ?? nil).map(Color.init)
        }
    }
}

struct RGB: Sendable, Equatable {
    var red, green, blue: Double
}

enum ArtworkPalette {
    static var cache: [String: RGB?] = [:]

    @concurrent
    nonisolated static func averageColor(_ url: URL) async -> RGB? {
        guard let image = CIImage(contentsOf: url),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [
                  kCIInputImageKey: image,
                  kCIInputExtentKey: CIVector(cgRect: image.extent),
              ]),
              let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            output, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil
        )
        return RGB(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
    }
}

private extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async -> T) async -> T? {
        guard let self else { return nil }
        return await transform(self)
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// Mixes toward black by `amount` (0…1).
    func darkened(_ amount: Double) -> Color {
        let resolved = resolve(in: EnvironmentValues())
        let keep = Float(1 - amount)
        return Color(red: Double(resolved.red * keep), green: Double(resolved.green * keep), blue: Double(resolved.blue * keep))
    }

    /// #2A3442 → #0F1218, used when a game has no art at all and behind the Steam install screen.
    static var neutralArtGradient: some View {
        RadialGradient(
            stops: [
                .init(color: Color(red: 42 / 255, green: 52 / 255, blue: 66 / 255), location: 0),
                .init(color: Color(red: 15 / 255, green: 18 / 255, blue: 24 / 255), location: 0.65),
            ],
            center: UnitPoint(x: 0.7, y: 0.3), startRadius: 0, endRadius: 1100
        )
    }
}
