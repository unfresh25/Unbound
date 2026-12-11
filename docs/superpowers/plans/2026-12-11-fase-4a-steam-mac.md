# Fase 4a: Steam de Mac — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Native Mac games from Mac Steam appear in Unbound's console next to the Windows ones, marked "Mac", and open, hide and return like the Windows ones; a second store tile "Steam (Mac)" sits in the Library.

**Architecture:** `SteamLibraryReader` stops depending on `SteamWindowsInstall` and reads any Steam root through a path resolver, so Mac Steam reuses manifests, playtime, achievements and change watching. `LibraryItem` gains its store; the two composed lists are merged in `Library.merge` (Mac wins unless the owner chose Windows). The navigator learns two store tiles and a page option to switch copies; the app opens Mac games with `steam://` URLs and watches their native process.

**Tech Stack:** Swift 6, SwiftUI, macOS 15, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-11-fase-4a-steam-mac-design.md`

## Global Constraints

- Swift 6 with MainActor default isolation in the app; core logic in `UnboundCore` with Swift Testing tests.
- Run `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` before `swift test`, `xcodegen` or `xcodebuild`. `Unbound.xcodeproj` is gitignored: `xcodegen generate` after adding files.
- New UI strings go in `App/Localizable.xcstrings` with English; the catalog must match the build's `.stringsdata` (0 missing / 0 stale).
- Icons only from Hugeicons via `scripts/export-hugeicons.mjs` (this plan needs none new).
- Motion follows `App/Console/Motion.swift` (`Animation.console`) and honours Reduce Motion.
- Never quit, restart or kill the owner's Mac Steam, Unbound session, or CrossOver while testing. Mac Steam is only closed when the owner chooses "Cerrar Steam" on its tile, and always with a normal quit request, never forced.
- Quitting Unbound leaves Mac Steam and Mac games as they are; `QuitPlan` keeps talking only about Windows Steam.
- Commits in English, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. A `library.json` written before this phase (no `preferWindows` key) must load with its favorites and sessions intact — pinned by `decodesStateWrittenBeforePreferWindows` (Task 2).
2. Mac Steam installed but with no `libraryfolders.vdf` (never signed in) shows no games and no error; the tile still appears — pinned by `macRootWithoutLibraryFoldersStillReadsItself` (Task 1).
3. A game in both Steams whose Mac copy is mid-update shows the Windows copy, with no "switch" option — pinned by `mergeWithOnlyWindowsCopyHasNoOtherCopy` (Task 2).
4. Mac Steam disappears while its tile is focused or its menu is open: focus moves to the Windows tile and the menu closes — pinned by `macStoreGoneMovesFocusAndClosesMenu` (Task 4).
5. A Wine process whose arguments contain a Mac game folder path is never taken for the native game; neither is a folder whose name only starts the same — pinned by `nativeDetectionIgnoresWineAndSimilarNames` (Task 3).

---

### Task 1: One Steam reader for Windows and Mac

**Files:**
- Modify: `Sources/UnboundCore/Steam/SteamLibraryReader.swift`
- Create: `Sources/UnboundCore/Steam/SteamMacInstall.swift`
- Create: `Tests/UnboundCoreTests/Support/FakeMacSteam.swift`
- Modify: `Tests/UnboundCoreTests/Support/FakeSteamBottle.swift` (move the manifest and localconfig writers into a shared helper both fakes use)
- Test: `Tests/UnboundCoreTests/SteamLibraryReaderTests.swift`

**Interfaces:**
- Produces:
  - `public struct SteamMacInstall: Sendable, Equatable { public let root: URL; public init(root: URL) }`
  - `public static let bundleID = "com.valvesoftware.steam"`
  - `public static func defaultRoot(home: URL) -> URL` → `home/Library/Application Support/Steam`
  - `public static func locate(root: URL, appInstalled: Bool) -> SteamMacInstall?` — non-nil only when `appInstalled` and `root/steamapps` is a directory.
  - `public static func runURL(appID: Int) -> URL` → `steam://rungameid/<appID>`; `public static func uninstallURL(appID: Int) -> URL` → `steam://uninstall/<appID>`.
  - `SteamLibraryReader`: `public let root: URL`; `public init(install: SteamWindowsInstall)` (unchanged call sites); `public init(mac: SteamMacInstall)`. Internally a `@Sendable (String) -> URL?` path resolver: Windows uses `install.hostURL(windowsPath:)`; Mac accepts only absolute paths (`URL(filePath:directoryHint: .isDirectory)`), anything else is skipped.
  - `SteamApp.hasAntiCheat` is always `false` from a Mac reader (spec: the heuristic doesn't apply to Mac games).
- `FakeMacSteam` (tests): `init() throws`, `root: URL`, `steamapps: URL`, `writeLibraryFolders(_ paths: [String]) throws`, `addGame(_ appID: Int, name: String, installdir: String? = nil, flags: Int = 4, steamapps: URL? = nil) throws -> URL`, `writeLocalConfig(playtimes: [Int: Int]) throws`, plus `install: SteamMacInstall`. Uses `FakeSteamBottle.owner` / `accountID`.

- [ ] **Step 1: Write the failing tests** in `SteamLibraryReaderTests.swift`:

```swift
@Test func readsMacLibraryWithAbsolutePaths() throws {
    let mac = try FakeMacSteam()
    let other = try Fixtures.tempDir().appending(path: "Juegos Ñ/SteamLibrary/steamapps")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    try mac.writeLibraryFolders([mac.root.path, other.deletingLastPathComponent().path])
    try mac.addGame(367520, name: "Hollow Knight")
    try mac.addGame(1030300, name: "Hollow Knight Silksong", steamapps: other)
    let reader = SteamLibraryReader(mac: mac.install)
    let games = reader.installedGames()
    #expect(Set(games.map(\.appID)) == [367520, 1030300])
    #expect(reader.libraryFolders().count == 2)
    #expect(games.allSatisfy { !$0.hasAntiCheat })
}

@Test func macRootWithoutLibraryFoldersStillReadsItself() throws {
    let mac = try FakeMacSteam()   // no libraryfolders.vdf written
    try mac.addGame(367520, name: "Hollow Knight")
    let reader = SteamLibraryReader(mac: mac.install)
    #expect(reader.libraryFolders() == [mac.root])
    #expect(reader.installedGames().map(\.appID) == [367520])
}

@Test func macIgnoresRelativeAndWindowsPaths() throws {
    let mac = try FakeMacSteam()
    try mac.writeLibraryFolders([mac.root.path, #"D:\SteamLibrary"#, "relative/lib"])
    #expect(SteamLibraryReader(mac: mac.install).libraryFolders() == [mac.root])
}

@Test func macPlaytimeComesFromItsRoot() throws {
    let mac = try FakeMacSteam()
    try mac.addGame(367520, name: "Hollow Knight")
    try mac.writeLocalConfig(playtimes: [367520: 1234])
    let reader = SteamLibraryReader(mac: mac.install)
    #expect(reader.playtimes(owner: FakeSteamBottle.owner) == [367520: 1234])
    #expect(reader.steamappsFolders() == [mac.root.appending(path: "steamapps")])
}

@Test func locatesMacSteamOnlyWithAppAndSteamapps() throws {
    let mac = try FakeMacSteam()
    #expect(SteamMacInstall.locate(root: mac.root, appInstalled: true) == mac.install)
    #expect(SteamMacInstall.locate(root: mac.root, appInstalled: false) == nil)
    #expect(SteamMacInstall.locate(root: try Fixtures.tempDir(), appInstalled: true) == nil)
    #expect(SteamMacInstall.defaultRoot(home: URL(filePath: "/Users/x")).path == "/Users/x/Library/Application Support/Steam")
    #expect(SteamMacInstall.runURL(appID: 367520).absoluteString == "steam://rungameid/367520")
    #expect(SteamMacInstall.uninstallURL(appID: 367520).absoluteString == "steam://uninstall/367520")
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter SteamLibraryReaderTests`
Expected: build failure — `FakeMacSteam`, `SteamMacInstall` and `init(mac:)` don't exist.

- [ ] **Step 3: Implement** `SteamMacInstall` and the root + resolver split in `SteamLibraryReader` with the interfaces above. Every place that read `install.root` reads `root`; `libraryFolders()` uses the resolver; `app(from:steamapps:)` sets `hasAntiCheat` only when the reader is Windows. Write `FakeMacSteam` reusing the shared manifest/localconfig writers.

- [ ] **Step 4: Run the whole suite**

Run: `swift test`
Expected: all pass (211 existing + 5 new).

- [ ] **Step 5: Commit**

```bash
git add Sources/UnboundCore/Steam Tests/UnboundCoreTests
git commit -m "feat: one Steam library reader for Windows and Mac Steam"
```

---

### Task 2: Items know their store; Mac and Windows lists merge

**Files:**
- Modify: `Sources/UnboundCore/Library/LibraryItem.swift`
- Modify: `Sources/UnboundCore/Library/LibraryState.swift`
- Create: `Sources/UnboundCore/Library/SteamStore.swift`
- Test: `Tests/UnboundCoreTests/LibraryTests.swift`

**Interfaces:**
- Consumes: `SteamApp` (Task 1).
- Produces:
  - `public enum SteamStore: String, Codable, Sendable, Equatable, CaseIterable { case windows, mac }`
  - `LibraryItem.store: SteamStore` — new last init parameter `store: SteamStore = .windows` (existing call sites keep compiling).
  - `LibraryItem.steamMacID(_ appID: Int) -> String` → `"steam-mac:\(appID)"`; `LibraryItem.steamIDs(_ appID: Int) -> [String]` → `[steamWindowsID, steamMacID]`.
  - `Library.compose(apps:playtime:steamWroteAt:state:store: SteamStore = .windows) -> [LibraryItem]` — ids per store; sessions of **both** ids of the appID count (last played and extra minutes); favorite if `state.favorites` holds either id.
  - `public struct MergedLibrary: Sendable, Equatable { public var items: [LibraryItem]; public var withOtherCopy: Set<String> }`
  - `Library.merge(windows: [LibraryItem], mac: [LibraryItem], preferWindows: Set<Int>) -> MergedLibrary` — one item per appID; for an appID in both, the Mac item unless `preferWindows` contains it; `withOtherCopy` holds the chosen item's id for every appID present in both lists. Order: Windows items in their order, then Mac-only items (callers sort with `homeRail`/`grid` anyway).
  - `LibraryState.preferWindows: Set<Int>` (default empty), decoded with `decodeIfPresent` so older files keep working; `mutating func togglePreferWindows(_ appID: Int)`.
  - `LibraryState.toggleFavorite(_ id: String, aliases: [String])` — if `id` or any alias is a favorite, removes all of them; otherwise inserts `id`. The existing `toggleFavorite(_:)` stays.

- [ ] **Step 1: Write the failing tests** in `LibraryTests.swift`:

```swift
@Test func macItemsHaveMacIDsAndNoAntiCheat() {
    var a = app(367520, "Hollow Knight"); a.hasAntiCheat = true
    let items = Library.compose(apps: [a], playtime: { _ in nil }, steamWroteAt: nil, state: LibraryState(), store: .mac)
    #expect(items[0].id == "steam-mac:367520")
    #expect(items[0].store == .mac)
}

@Test func favoriteAndSessionsCountAcrossBothIDs() {
    var state = LibraryState()
    state.toggleFavorite("steam-win:367520")
    state.record(PlaySession(itemID: "steam-win:367520", start: t0, end: t0.addingTimeInterval(600)))
    let items = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                                steamWroteAt: nil, state: state, store: .mac)
    #expect(items[0].isFavorite)
    #expect(items[0].playtimeMinutes == 10)
    #expect(items[0].lastPlayed == t0)
}

@Test func macWinsUnlessWindowsIsPreferred() {
    let win = Library.compose(apps: [app(367520, "Hollow Knight"), app(570, "Dota 2")], playtime: { _ in nil },
                              steamWroteAt: nil, state: LibraryState())
    let mac = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                              steamWroteAt: nil, state: LibraryState(), store: .mac)
    let merged = Library.merge(windows: win, mac: mac, preferWindows: [])
    #expect(Set(merged.items.map(\.id)) == ["steam-mac:367520", "steam-win:570"])
    #expect(merged.withOtherCopy == ["steam-mac:367520"])
    let preferred = Library.merge(windows: win, mac: mac, preferWindows: [367520])
    #expect(Set(preferred.items.map(\.id)) == ["steam-win:367520", "steam-win:570"])
    #expect(preferred.withOtherCopy == ["steam-win:367520"])
}

@Test func mergeWithOnlyWindowsCopyHasNoOtherCopy() {
    let win = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                              steamWroteAt: nil, state: LibraryState())
    let merged = Library.merge(windows: win, mac: [], preferWindows: [])
    #expect(merged.items.map(\.id) == ["steam-win:367520"])
    #expect(merged.withOtherCopy.isEmpty)
}

@Test func favoriteToggleCoversBothIDs() {
    var state = LibraryState()
    state.toggleFavorite("steam-win:367520")
    state.toggleFavorite("steam-mac:367520", aliases: LibraryItem.steamIDs(367520))
    #expect(state.favorites.isEmpty)
    state.toggleFavorite("steam-mac:367520", aliases: LibraryItem.steamIDs(367520))
    #expect(state.favorites == ["steam-mac:367520"])
}

@Test func decodesStateWrittenBeforePreferWindows() throws {
    let json = #"{"favorites":["steam-win:570"],"sessions":[]}"#
    let state = try JSONDecoder().decode(LibraryState.self, from: Data(json.utf8))
    #expect(state.favorites == ["steam-win:570"])
    #expect(state.preferWindows.isEmpty)
}

@Test func preferWindowsTogglesAndRoundTrips() throws {
    var state = LibraryState()
    state.togglePreferWindows(367520)
    #expect(state.preferWindows == [367520])
    let back = try JSONDecoder().decode(LibraryState.self, from: JSONEncoder().encode(state))
    #expect(back.preferWindows == [367520])
    state.togglePreferWindows(367520)
    #expect(state.preferWindows.isEmpty)
}
```

(`app(_:_:)` returns a `var`-able `SteamApp`; `SteamApp.hasAntiCheat` is already `var`.)

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter LibraryTests`
Expected: build failure — `store:`, `merge`, `preferWindows`, `toggleFavorite(_:aliases:)` don't exist.

- [ ] **Step 3: Implement** the interfaces above. `LibraryState` gets an explicit `init(from:)` using `decodeIfPresent` for all three properties (encoding stays synthesized). In `compose`, a Mac item's `hasAntiCheat` is `false` regardless of the app.

- [ ] **Step 4: Run the whole suite**

Run: `swift test`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/UnboundCore/Library Tests/UnboundCoreTests/LibraryTests.swift
git commit -m "feat: library items know their Steam and Mac copies win"
```

---

### Task 3: Seeing a native Mac game run

**Files:**
- Modify: `Sources/UnboundCore/Steam/GameDetector.swift`
- Test: `Tests/UnboundCoreTests/GameDetectorTests.swift`

**Interfaces:**
- Produces: `GameDetector.isRunningNatively(installDir: URL, in processes: [ProcessSnapshot]) -> Bool` — true when a process with **no** `WINEPREFIX` has `arguments.first` (standardized, lowercased) starting with the standardized, lowercased `installDir.path + "/"`.

- [ ] **Step 1: Write the failing tests**:

```swift
@Test func detectsNativeGameInsideItsFolder() {
    let dir = URL(filePath: "/Users/x/Library/Application Support/Steam/steamapps/common/Hollow Knight")
    let game = ProcessSnapshot(pid: 1, arguments: [dir.path + "/hollow_knight.app/Contents/MacOS/Hollow Knight"], environment: [:])
    #expect(GameDetector.isRunningNatively(installDir: dir, in: [game]))
    #expect(!GameDetector.isRunningNatively(installDir: dir, in: []))
}

@Test func nativeDetectionIgnoresWineAndSimilarNames() {
    let dir = URL(filePath: "/Users/x/Library/Application Support/Steam/steamapps/common/Hollow Knight")
    let wine = ProcessSnapshot(pid: 2, arguments: [dir.path + "/game.exe"], environment: ["WINEPREFIX": "/b"])
    let sibling = ProcessSnapshot(pid: 3, arguments: [dir.path + " Silksong/Silksong.app/Contents/MacOS/Silksong"], environment: [:])
    let steam = ProcessSnapshot(pid: 4, arguments: ["/Users/x/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS/steam_osx"], environment: [:])
    #expect(!GameDetector.isRunningNatively(installDir: dir, in: [wine, sibling, steam]))
}

@Test func nativeDetectionIsCaseInsensitive() {
    let dir = URL(filePath: "/Users/x/Library/Application Support/Steam/steamapps/common/Hollow Knight")
    let game = ProcessSnapshot(pid: 1, arguments: ["/users/x/library/application support/steam/steamapps/common/hollow knight/hk.app/Contents/MacOS/hk"], environment: [:])
    #expect(GameDetector.isRunningNatively(installDir: dir, in: [game]))
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter GameDetectorTests`
Expected: build failure — `isRunningNatively` doesn't exist.

- [ ] **Step 3: Implement** `isRunningNatively` as specified.

- [ ] **Step 4: Run the whole suite**

Run: `swift test`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/UnboundCore/Steam/GameDetector.swift Tests/UnboundCoreTests/GameDetectorTests.swift
git commit -m "feat: detect a native Mac game by its process"
```

---

### Task 4: Navigator — two store tiles and switching copies

**Files:**
- Modify: `Sources/UnboundCore/Navigation/ConsoleAction.swift`
- Modify: `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`
- Test: `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift`

**Interfaces:**
- Consumes: `SteamStore` (Task 2).
- Produces:
  - `ConsoleNavigator.libraryStore: SteamStore?` (private(set)) — which tile has focus; `libraryStoreFocused` becomes a computed `libraryStore != nil` so existing callers keep working.
  - `ConsoleNavigator.macSteamInstalled: Bool` (private(set), default `false`).
  - `update(tabs:library:antiCheat:steamInstalled:macSteamInstalled: Bool = false, macGames: Set<String> = [], withOtherCopy: Set<String> = [])`.
  - `DialogKind.storeOptions(SteamStore)` replaces `.storeOptions`.
  - `ConsoleCommand.openMacSteam`, `.closeMacSteam`, `.switchCopy(String)`.
  - `PageOption.switchCopy` added between `.files` and `.uninstall`; `OpenPage.options: [PageOption]` — `[.favorite, .files, .uninstall]`, plus `.switchCopy` before `.uninstall` when `OpenPage.hasOtherCopy` (internal set var, set by the navigator from `withOtherCopy` on `openPage` and every `update`). Option ↑/↓ moves by index in `options`, not by raw value.
  - `public mutating func follow(itemID old: String, to new: String)` — if the open page shows `old`, it now shows `new` (tab, focus, filter kept; achievements cleared to `nil` until the app sets them again).
- Rules:
  - Library positions for `lastDirection`: Windows tile −2, Mac tile −1, games ≥ 0.
  - On the Windows tile, → goes to the Mac tile when `macSteamInstalled`; on the Mac tile, ← goes to the Windows tile. ↓ from either goes to game 0 (when there are games). ↑ from the grid's first row goes to the Windows tile (unchanged).
  - Mac tile: confirm → `.openMacSteam`; options → `present(.storeOptions(.mac))`. Windows tile unchanged (`.openSteam`/`.installSteam`, `.storeOptions(.windows)` only when installed).
  - `storeOptions(.mac)` options `[.openSteam, .closeSteam]` map to `.openMacSteam` / `.closeMacSteam`.
  - `openFailed(itemID:)` "Abrir Steam" maps to `.openMacSteam` when the item is in `macGames`, else `.openSteam`.
  - `update`: when `macSteamInstalled` becomes false, focus on the Mac tile moves to the Windows tile and an open `storeOptions(.mac)` closes; `storeOptions(.windows)` still closes when Windows Steam is gone. An empty library focuses the Windows tile.
  - Page confirm on `.option(.switchCopy)` → `.switchCopy(itemID)`.

- [ ] **Step 1: Write the failing tests** (extend the existing `navigator(...)` helper with `macSteamInstalled:`, `macGames:` and `withOtherCopy:` parameters; update the existing tests that compare `dialog?.kind` with `.storeOptions` to `.storeOptions(.windows)`):

```swift
@Test func macTileSitsRightOfSteam() {
    var nav = navigator(macSteamInstalled: true)
    openLibrary(&nav)
    nav.focusStore()
    #expect(nav.libraryStore == .windows)
    _ = nav.handle(.right)
    #expect(nav.libraryStore == .mac)
    #expect(nav.lastDirection == 1)
    #expect(nav.handle(.confirm) == .openMacSteam)
    _ = nav.handle(.left)
    #expect(nav.libraryStore == .windows)
    _ = nav.handle(.right); _ = nav.handle(.down)
    #expect(nav.libraryStore == nil)
    #expect(nav.libraryIndex == 0)
}

@Test func noMacTileWithoutMacSteam() {
    var nav = navigator()
    openLibrary(&nav); nav.focusStore()
    _ = nav.handle(.right)
    #expect(nav.libraryStore == .windows)
}

@Test func macStoreOptionsOpenAndCloseMacSteam() {
    var nav = navigator(macSteamInstalled: true)
    openLibrary(&nav); nav.focusStore(); _ = nav.handle(.right)
    _ = nav.handle(.options)
    #expect(nav.dialog?.kind == .storeOptions(.mac))
    #expect(nav.handle(.confirm) == .openMacSteam)
    _ = nav.handle(.options); _ = nav.handle(.down)
    #expect(nav.handle(.confirm) == .closeMacSteam)
}

@Test func macStoreGoneMovesFocusAndClosesMenu() {
    var nav = navigator(macSteamInstalled: true)
    openLibrary(&nav); nav.focusStore(); _ = nav.handle(.right); _ = nav.handle(.options)
    nav.update(tabs: Self.tabs, library: ["a", "b", "c"], antiCheat: [], steamInstalled: true, macSteamInstalled: false)
    #expect(nav.libraryStore == .windows)
    #expect(nav.dialog == nil)
}

@Test func failedMacGameOffersMacSteam() {
    var nav = navigator(macGames: ["a"])
    nav.present(.openFailed(itemID: "a"))
    #expect(nav.handle(.confirm) == .openMacSteam)
    nav.present(.openFailed(itemID: "b"))
    #expect(nav.handle(.confirm) == .openSteam)
}

@Test func switchCopyOptionOnlyForGamesInBothSteams() {
    var nav = navigator(withOtherCopy: ["a"])
    _ = nav.handle(.options)                    // page of "a"
    #expect(nav.page?.options == [.favorite, .files, .switchCopy, .uninstall])
    nav.selectPageTab(.manage)
    nav.focusPage(.option(.files)); _ = nav.handle(.down)
    #expect(nav.page?.focus == .option(.switchCopy))
    #expect(nav.handle(.confirm) == .switchCopy("a"))
    _ = nav.handle(.back); _ = nav.handle(.right); _ = nav.handle(.options)   // page of "b"
    #expect(nav.page?.options == [.favorite, .files, .uninstall])
    nav.selectPageTab(.manage)
    nav.focusPage(.option(.files)); _ = nav.handle(.down)
    #expect(nav.page?.focus == .option(.uninstall))
}

@Test func followKeepsThePageOnTheGame() {
    var nav = navigator(withOtherCopy: ["a"])
    _ = nav.handle(.options); nav.selectPageTab(.manage)
    nav.follow(itemID: "a", to: "a2")
    nav.update(tabs: [HomeTab(genre: nil, games: ["a2", "b", "c"])], library: ["a2", "b", "c"], antiCheat: [],
               steamInstalled: true, withOtherCopy: ["a2"])
    #expect(nav.page?.itemID == "a2")
    #expect(nav.page?.tab == .manage)
}
```

`openLibrary(&nav)` is the file's existing helper ("+" from Home, then confirm on Biblioteca).

- [ ] **Step 2: Run them to see them fail**

Run: `swift test --filter ConsoleNavigatorTests`
Expected: build failure — `libraryStore`, `macSteamInstalled`, `.storeOptions(_)`, `.openMacSteam`, `.switchCopy`, `follow` don't exist.

- [ ] **Step 3: Implement** the interfaces and rules above.

- [ ] **Step 4: Run the whole suite**

Run: `swift test`
Expected: all pass. The app target won't compile yet where it matched `.storeOptions` — fix those matches in `App/Console/DialogView.swift` and `App/Console/LibraryView.swift` to `.storeOptions` with a pattern (`case .storeOptions:`) in this task so `xcodebuild` still succeeds:

Run: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build 2>&1 | grep -E "BUILD (SUCCEEDED|FAILED)"`
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add Sources/UnboundCore/Navigation Tests/UnboundCoreTests/ConsoleNavigatorTests.swift App/Console
git commit -m "feat: navigator with a Mac Steam tile and a copy switch"
```

---

### Task 5: The app reads, opens and watches Mac Steam games

**Files:**
- Modify: `App/Console/ConsoleModel.swift`
- Modify: `App/Console/PlaySession+App.swift`
- Create: `App/Console/MacSteam.swift`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces (app only, no core tests — verified by build and the manual pass):
  - `MacSteam` (`App/Console/MacSteam.swift`), a small MainActor helper: `static func locate() -> SteamMacInstall?` (app URL from `NSWorkspace.shared.urlForApplication(withBundleIdentifier: SteamMacInstall.bundleID)`, root from `defaultRoot(home: FileManager.default.homeDirectoryForCurrentUser)`); `static func open()` (opens the app with `NSWorkspace.shared.openApplication(at:configuration:)`); `static func play(appID:)` and `static func uninstall(appID:)` (open the `SteamMacInstall` URLs with `NSWorkspace.shared.open`); `static func quit()` (`NSRunningApplication.runningApplications(withBundleIdentifier:)` → `terminate()`, never `forceTerminate()`).
  - `PlayWatch.isRunningNatively(installDir: URL) async -> Bool` (`@concurrent`, one process listing).
  - `ConsoleModel.macSteam: SteamMacInstall?` (located in `start()` next to Windows Steam, and again on every `reloadLibrary`, so installing or removing Mac Steam is picked up).
- Behaviour:
  - `reloadLibrary`: compose Windows items (as today) and Mac items (`store: .mac`, Mac reader, Mac owner from its manifests, Mac playtimes and `localConfigModified`), then `Library.merge(windows:mac:preferWindows: state.preferWindows)`. Keep one owner per store (`owners: [SteamStore: UInt64]`); achievements for an item are read with the reader and owner of `item.store`. The library is no longer empty just because Windows Steam is missing.
  - `updateNavigator` passes `macSteamInstalled: macSteam != nil`, `macGames` (ids with `store == .mac`) and `withOtherCopy`.
  - `watchLibrary` watches the Windows and Mac `steamappsFolders()` together.
  - `play` for a Mac item: no foreign-Steam check, `tracker.start`, present `.opening`, watch with `PlayWatch.isRunningNatively(installDir: item.installDir)`, then `MacSteam.play(appID:)`. Windows items unchanged. Generalise `watchPlay` to take a `@Sendable () async -> Bool` check.
  - Commands: `.openMacSteam` → `MacSteam.open()`; `.closeMacSteam` → `MacSteam.quit()`; `.uninstall` of a Mac item → `MacSteam.uninstall(appID:)`; `.toggleFavorite(id)` → `state.toggleFavorite(id, aliases: LibraryItem.steamIDs(item.appID))`; `.switchCopy(id)` → `state.togglePreferWindows(item.appID)`, save, compute the new id (`steamWindowsID` or `steamMacID`), `navigator.follow(itemID: id, to: newID)`, `reloadLibrary()`.
  - `gameIsRunning` (quit check) and `steamIsDownloading` only look at Windows items and Windows Steam.
  - The Steam install flow (`installSteam`) is unchanged.

- [ ] **Step 1: Implement** the behaviour above.

- [ ] **Step 2: Build and run the suite**

Run: `swift test && xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build 2>&1 | grep -E "BUILD (SUCCEEDED|FAILED)"`
Expected: all tests pass; `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Console
git commit -m "feat: read, open and watch Mac Steam games"
```

---

### Task 6: The look — Steam (Mac) tile, "Mac" mark, switch label

**Files:**
- Modify: `App/Console/LibraryView.swift` (store row), `App/Console/GameRail.swift` and the Library cell (Mac mark), `App/Console/GamePageView.swift` (store line, `.switchCopy` row), `App/Console/HintBar.swift`, `App/Console/DialogView.swift` (store options for either store)
- Modify: `App/Localizable.xcstrings`
- Modify: `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md` (one line: phase 4a and the owner's check)

**Interfaces:**
- Consumes: `ConsoleNavigator.libraryStore`, `macSteamInstalled` (Task 4); `LibraryItem.store` (Task 2); `PageOption.switchCopy` and `OpenPage.options` (Task 4).
- Copy (Spanish keys, English in the catalog):
  - Tile label `"Steam (Mac)"` → "Steam (Mac)". The Windows tile keeps `"Steam"`.
  - Mark `"Mac"` → "Mac".
  - Page store line `"Steam · Mac"` → "Steam · Mac" (Windows keeps "Steam").
  - Option `"Jugar la versión de Windows"` → "Play the Windows version" when the shown copy is Mac; `"Jugar la versión de Mac"` → "Play the Mac version" when it is Windows.
- Look:
  - The Mac tile is the same 150 × 225 brand-gradient tile with the white `store-steam` logo, 24 pt to the right of the Windows tile, label "Steam (Mac)", same focus ring and scale; it enters with the store row's existing `.entrance` order and carries `.leavesForLaunch()`. The store options popover anchors under whichever tile opened it.
  - The "Mac" mark: a small capsule in the cover's bottom-leading corner, 11 pt semibold uppercase text with 0.6 tracking, white on black at 55 % with a 0.5 pt white 14 % edge, 6 pt inset; shown on Home's rail and the Library grid for `store == .mac`.
  - The page's "Steam" line reads "Steam · Mac" for Mac items.
  - The `.switchCopy` row uses the existing option row style (ink colour, not the danger colour) and the Hugeicons `icon-settings` asset.
  - Hints: on the Mac tile, "Atrás", "Opciones", "Abrir Steam".
  - Store options dialog for `.storeOptions(.mac)` renders like the Windows one.

- [ ] **Step 1: Implement** the look above and add the strings to the catalog.

- [ ] **Step 2: Build, test and check the catalog**

Run: `swift test && xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build 2>&1 | grep -E "BUILD (SUCCEEDED|FAILED)"`
Expected: all tests pass; `** BUILD SUCCEEDED **`; the catalog check script reports `missing: []` and `stale: []`.

- [ ] **Step 3: Visual check (only if the owner's Unbound isn't running)** — launch the built app, drive it with keystrokes: Home shows Hollow Knight with the "Mac" mark; Library shows "Steam" and "Steam (Mac)" tiles; → moves between them; the page reads "Steam · Mac". Do **not** press Play (that would start Mac Steam's game) and do not use "Cerrar Steam". Quit Unbound normally and confirm nothing of Unbound is left running. Leave Mac Steam as it was.

- [ ] **Step 4: Commit**

```bash
git add App docs/superpowers/spikes/2026-12-fase-1-viabilidad.md
git commit -m "feat: Steam (Mac) tile, Mac mark and copy switch in the console"
```
