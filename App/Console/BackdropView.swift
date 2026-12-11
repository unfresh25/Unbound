import CoreImage
import SwiftUI
import UnboundCore

/// How the backdrop is shaded for the screen on top of it.
enum BackdropStyle: Equatable {
    /// Home: dark at the top and bottom, a little on the left.
    case home
    /// The Library: much darker, so the grid reads well.
    case library
    /// A game page: dark at the bottom and on the left, where its text sits; the art leans in.
    case page
    /// A game page with a list down the left (Logros): darker on the left.
    case pageList
}

/// The focused game's art behind everything, shared by Home, the Library and the game page:
/// it never moves between screens, only its shading changes. A new game's art comes in from the
/// side focus moved to (`direction`, from `ConsoleNavigator.lastDirection`). `overArt` sits on
/// the art and under the shading (Home's idle trailer).
struct BackdropView<OverArt: View>: View {
    let item: LibraryItem?
    var style: BackdropStyle = .home
    var direction: Int = 0
    @ViewBuilder var overArt: () -> OverArt

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(item: LibraryItem?, style: BackdropStyle = .home, direction: Int = 0,
         @ViewBuilder overArt: @escaping () -> OverArt) {
        self.item = item
        self.style = style
        self.direction = direction
        self.overArt = overArt
    }

    private var onPage: Bool { style == .page || style == .pageList }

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
                    .transition(artTransition)
                }
                .scaleEffect(onPage && !reduceMotion ? 1.05 : 1)
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.9), value: onPage)
                .clipped()

            overArt()

            Group {
                homeShade.opacity(style == .home ? 1 : 0)
                Color.consoleBackground.opacity(style == .library ? 0.85 : 0)
                pageShade.opacity(style == .page ? 1 : 0)
                pageListShade.opacity(style == .pageList ? 1 : 0)
            }
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: reduceMotion ? 0.18 : 0.4), value: style)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// In from the side focus moved to, settling from 1.04; out with a quicker fade.
    /// Removal can't know the new direction (it keeps the old view's), so it only fades.
    private var artTransition: AnyTransition {
        if reduceMotion {
            return .opacity.animation(.easeOut(duration: 0.15))
        }
        let insertion = AnyTransition.offset(x: 48 * CGFloat(direction))
            .combined(with: .scale(scale: 1.04))
            .combined(with: .opacity)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.52))
        return .asymmetric(insertion: insertion, removal: .opacity.animation(.easeOut(duration: 0.42)))
    }

    private var homeShade: some View {
        ZStack {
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
        }
    }

    /// Dark at the bottom (the name, stats and Jugar) and on the left, after the PS5 page.
    private var pageShade: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.92), location: 0),
                    .init(color: .consoleBackground.opacity(0.55), location: 0.32),
                    .init(color: .consoleBackground.opacity(0), location: 0.62),
                ],
                startPoint: .bottom, endPoint: .top
            )
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.7), location: 0),
                    .init(color: .consoleBackground.opacity(0), location: 0.58),
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    /// Logros: a list runs down the left half, so the left is much darker.
    private var pageListShade: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.9), location: 0),
                    .init(color: .consoleBackground.opacity(0), location: 0.5),
                ],
                startPoint: .bottom, endPoint: .top
            )
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0.94), location: 0),
                    .init(color: .consoleBackground.opacity(0.8), location: 0.5),
                    .init(color: .consoleBackground.opacity(0.15), location: 0.8),
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }
}

extension BackdropView where OverArt == EmptyView {
    init(item: LibraryItem?, style: BackdropStyle = .home, direction: Int = 0) {
        self.init(item: item, style: style, direction: direction) { EmptyView() }
    }
}

// MARK: - Colour from artwork

/// Draws `content` with the average colour of one of the game's images (a Mac app's icon), or
/// the neutral colour when that image doesn't exist.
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
            let key = "\(item.artKey)/\(source.rawValue)"
            if let cached = ArtworkPalette.cache[key] {
                color = cached.map(Color.init)
                return
            }
            color = nil
            let average = if item.store == nil {
                await AppIcon.image(for: item).asyncMap(AppIcon.averageColor)
            } else {
                await model.artwork(source, for: item).asyncMap(ArtworkPalette.averageColor)
            }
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
