import SwiftUI
import UnboundCore

/// The Library screen: the stores on top (Steam, as a cover with its logo), then every installed
/// game as a vertical cover: favourites first, then A–Z. It sits on the shared backdrop (darker
/// than on Home); its sections rise in one after another when it opens.
struct LibraryView: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    static let tile = CGSize(width: 150, height: 225)
    static let spacing: CGFloat = 24
    static let gutter: CGFloat = 52
    private static let storeID = "store-steam"

    var body: some View {
        let nav = model.navigator
        ZStack(alignment: .topLeading) {
            Text("Biblioteca")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .padding(.top, 84)
                .padding(.leading, Self.gutter)
                .accessibilityAddTraits(.isHeader)
                .entrance(shown, order: 0)
                .leavesForLaunch()
                .stepsAsideForPage()

            GeometryReader { geo in
                let columns = Self.columns(for: geo.size.width)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionTitle(Text("Añadir juegos"))
                                .entrance(shown, order: 1)
                                .leavesForLaunch()
                            storeRow(nav)
                                .padding(.top, 12)
                                .id(Self.storeID)
                                .entrance(shown, order: 2)
                                .leavesForLaunch()

                            if nav.library.isEmpty {
                                Text(nav.steamInstalled
                                     ? "Instala juegos en Steam o desde un instalador y aparecerán aquí"
                                     : "Instala Steam o un juego desde un instalador")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Color.consoleSoft)
                                    .padding(.top, 40)
                                    .entrance(shown, order: 3)
                                    .leavesForLaunch()
                            } else {
                                sectionTitle(Text("Juegos · \(model.items.count { !$0.isHidden })"))
                                    .padding(.top, 32)
                                    .entrance(shown, order: 3)
                                    .leavesForLaunch()
                                LazyVGrid(
                                    columns: Array(repeating: GridItem(.fixed(Self.tile.width), spacing: Self.spacing), count: columns),
                                    alignment: .leading,
                                    spacing: Self.spacing
                                ) {
                                    ForEach(Array(nav.library.enumerated()), id: \.element) { i, id in
                                        cell(id: id, index: i,
                                             focused: i == nav.libraryIndex && !nav.libraryStoreFocused && nav.page == nil)
                                    }
                                }
                                .padding(.top, 12)
                                .entrance(shown, order: 4)
                                .leavesForLaunch()
                            }
                        }
                        .padding(.horizontal, Self.gutter)
                        .padding(.top, 132)
                        .padding(.bottom, 96)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.never)
                    .onChange(of: scrollTarget(nav), initial: true) { _, target in
                        guard let target else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                            proxy.scrollTo(target, anchor: .center)
                        }
                    }
                }
                .onChange(of: columns, initial: true) { _, columns in
                    model.setLibraryColumns(columns)
                }
            }
            .stepsAsideForPage()
        }
        .onAppear { shown = true }
        .overlayPreferenceValue(StoreAnchorKey.self) { anchor in
            GeometryReader { geo in
                if let dialog = nav.dialog, case .storeOptions = dialog.kind, let anchor {
                    let tile = geo[anchor]
                    ZStack(alignment: .topLeading) {
                        // A click anywhere else closes Steam's menu.
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { model.handle(.back) }
                        StoreOptionsMenu(dialog: dialog)
                            .offset(x: tile.minX, y: tile.maxY + 8)
                            .transition(reduceMotion
                                ? .opacity
                                : .scale(scale: 0.97, anchor: .topLeading).combined(with: .opacity))
                    }
                }
            }
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: nav.showsStoreMenu ? 0.15 : 0.12),
                       value: nav.showsStoreMenu)
        }
    }

    static func columns(for width: CGFloat) -> Int {
        max(1, Int((width - 2 * gutter + spacing) / (tile.width + spacing)))
    }

    /// What to keep in view: Steam, or the focused game.
    private func scrollTarget(_ nav: ConsoleNavigator) -> String? {
        if nav.libraryStoreFocused { return Self.storeID }
        return nav.library.indices.contains(nav.libraryIndex) ? nav.library[nav.libraryIndex] : nil
    }

    private func sectionTitle(_ text: Text) -> some View {
        text
            .textCase(.uppercase)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.9)
            .foregroundStyle(Color.consoleMute)
            .accessibilityAddTraits(.isHeader)
    }

    /// Steam, and Steam (Mac) to its right when it is installed.
    private func storeRow(_ nav: ConsoleNavigator) -> some View {
        // The small menu opens under the cover it belongs to.
        let menuStore: SteamStore? = if case .storeOptions(let s) = nav.dialog?.kind { s } else { nil }
        return HStack(alignment: .top, spacing: Self.spacing) {
            storeTile(.windows, focused: nav.libraryStore == .windows && nav.page == nil,
                      anchorsMenu: menuStore != .mac)
            if nav.macSteamInstalled {
                storeTile(.mac, focused: nav.libraryStore == .mac && nav.page == nil, anchorsMenu: menuStore == .mac)
            }
            addTile(focused: nav.libraryAddFocused && nav.page == nil)
        }
    }

    /// "Instalador": a plain cover with a plus, for a Windows game from an installer.
    private func addTile(focused: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.03)],
                               startPoint: .top, endPoint: .bottom)
                Image(.iconAdd)
                    .resizable()
                    .frame(width: 40, height: 40)
                    .foregroundStyle(Color.consoleInk)
            }
            .frame(width: Self.tile.width, height: Self.tile.height)
            .background(Color.consoleBackground)
            .coverStyle(focused: focused)
            .scaleEffect(focused && !reduceMotion ? 1.05 : 1)
            .animation(reduceMotion ? nil : .console(0.26), value: focused)
            .contentShape(Rectangle())
            .gesture(TapGesture(count: 2).onEnded {
                model.focusAddTile()
                model.handle(.confirm)
            })
            .simultaneousGesture(TapGesture().onEnded { model.focusAddTile() })

            Text("Instalador")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.consoleSoft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Instalar un juego desde un instalador"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    /// A Steam as a cover: its brand gradient with the logo where a game's art goes.
    private func storeTile(_ store: SteamStore, focused: Bool, anchorsMenu: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0x2A / 255, green: 0x47 / 255, blue: 0x5E / 255),
                        Color(red: 0x1B / 255, green: 0x28 / 255, blue: 0x38 / 255),
                        Color(red: 0x17 / 255, green: 0x1A / 255, blue: 0x21 / 255),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                Image(.storeSteam)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.tile.width * 0.46)
                    .foregroundStyle(.white)
            }
            .frame(width: Self.tile.width, height: Self.tile.height)
            .coverStyle(focused: focused)
            .scaleEffect(focused && !reduceMotion ? 1.05 : 1)
            .animation(reduceMotion ? nil : .console(0.26), value: focused)
            .anchorPreference(key: StoreAnchorKey.self, value: .bounds) { anchorsMenu ? $0 : nil }
            .contentShape(Rectangle())
            .gesture(TapGesture(count: 2).onEnded {
                model.focusStore(store)
                model.handle(.confirm)
            })
            .simultaneousGesture(TapGesture().onEnded { model.focusStore(store) })

            storeName(store)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.consoleSoft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(storeName(store))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    private func storeName(_ store: SteamStore) -> Text {
        store == .mac ? Text("Steam (Mac)") : Text(verbatim: "Steam")
    }

    @ViewBuilder
    private func cell(id: String, index: Int, focused: Bool) -> some View {
        if let item = model.item(id) {
            GameCover(item: item)
                .frame(width: Self.tile.width, height: Self.tile.height)
                .coverStyle(focused: focused)
                .scaleEffect(focused && !reduceMotion ? 1.05 : 1)
                .zIndex(focused ? 1 : 0)
                .animation(reduceMotion ? nil : .console(0.26), value: focused)
                .contentShape(Rectangle())
                .gesture(TapGesture(count: 2).onEnded {
                    model.focusLibrary(index)
                    model.handle(.confirm)
                })
                .simultaneousGesture(TapGesture().onEnded { model.focusLibrary(index) })
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(focused ? .isSelected : [])
                .id(id)
        }
    }
}

/// Where the store cover with the open menu sits, so the menu opens right under it.
private struct StoreAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Steam's small menu, under its cover: Abrir Steam and Cerrar Steam.
private struct StoreOptionsMenu: View {
    let dialog: Dialog

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(dialog.options.enumerated()), id: \.offset) { i, option in
                row(option, index: i)
            }
        }
        .padding(4)
        .frame(width: 210)
        .background {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(Color(red: 0x1A / 255, green: 0x1C / 255, blue: 0x21 / 255))
                .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 4)
        }
        .environment(\.colorScheme, .dark)
    }

    private func row(_ option: DialogOption, index: Int) -> some View {
        let focused = dialog.focused == index
        return Button {
            model.focusDialog(index)
            model.handle(.confirm)
        } label: {
            Text(option == .closeSteam ? "Cerrar Steam" : "Abrir Steam")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .background {
                    if focused {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.consoleInk)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(focused ? .isSelected : [])
    }
}

private extension ConsoleNavigator {
    /// A store cover's small menu is open.
    var showsStoreMenu: Bool {
        if case .storeOptions = dialog?.kind { true } else { false }
    }
}
