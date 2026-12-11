# Fase 4b: Mac games outside Steam — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apps in the Applications folders that macOS marks as games (League of Legends) show up, open and are watched in Unbound like any other game.

**Architecture:** A scanner in `UnboundCore` finds the apps. `LibraryItem` gets an `origin` (a Steam game or a Mac app) so a game no longer needs a Steam number. `PlayTracker` learns to wait out a launcher that restarts itself. The app wires those in and draws covers from the app's icon, or from Riot's public art for LoL.

**Tech Stack:** Swift 6, SwiftUI, AppKit (`NSWorkspace`), Swift Testing, macOS 15.

**Spec:** `docs/superpowers/specs/2026-12-11-fase-4b-juegos-mac-design.md`

## Global Constraints

- `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` before `swift test`, `xcodebuild`, `xcodegen`; `xcodegen generate` after adding app files.
- Item id: `mac-app:<bundle id>`. Category: `public.app-category.games` or ending in `-games`. Folders: `/Applications`, `~/Applications`, plus one level of subfolders.
- Restart window: first 120 s; tolerated gap: 60 s. Only for Mac apps; Steam games behave as before.
- Only a process's executable path is looked at; process arguments are never logged or stored.
- Never close LoL, the Riot client, Steam or CrossOver. Never delete or modify an app.
- UI strings in Spanish with English in `App/Localizable.xcstrings`; the catalog matches the `.stringsdata` (0 missing, 0 stale).
- Every commit builds both the package and the app.

## Review Focus

1. LoL's client restarts 30 s after opening: Unbound must not come back → Task 3 `aRestartWhileOpeningIsNotTheEnd`.
2. A crash handler left running after the game closed: Unbound must come back → Task 3 `crashHandlersDoNotKeepAnAppRunning`.
3. LoL writes logs inside its own app all the time: the library must not be read again → Task 1 `onlyAppsComingAndGoingMatter`.
4. A Mac with no Steam at all still shows these games → Task 2 `macAppsNeedNoSteam` (core) and Task 5 (no early return in `reloadLibrary`).
5. State files from 4a, without `hidden`, keep favorites and sessions → Task 2 `readsStateWithoutHidden`.

---

### Task 1: Find the games

**Files:** Create `Sources/UnboundCore/Library/MacAppScanner.swift`, `Tests/UnboundCoreTests/MacAppScannerTests.swift`.

**Interfaces — Produces:**
```swift
public struct MacApp: Sendable, Equatable { public var bundleID: String; public var name: String; public var url: URL }
public struct MacAppScanner: Sendable {
    public init(folders: [URL])
    public static func standardFolders(home: URL) -> [URL]      // [/Applications, home/Applications]
    public let folders: [URL]
    public func games() -> [MacApp]
    public func isAppChange(_ path: String) -> Bool             // for DirectoryWatcher.relevant
}
```
Excluded ids: prefixes `com.valvesoftware.`, `com.codeweavers.`, `com.epicgames.`, `io.github.unbound`; exact, case-insensitive: `com.riotgames.RiotGames.RiotClient`, `com.gog.galaxy`, `net.battle.app`, `com.ea.mac.eaapp`, `com.heroicgameslauncher.hgl`. (Check Unbound's real bundle id in `project.yml`.)

- [ ] **Step 1: Failing tests** (fake `.app` folders with an `Info.plist`, in a temp dir):
  - `findsAppsMarkedAsGames`: `games`, `role-playing-games` in; `productivity`, no category out.
  - `looksOneFolderDeep`: `Games/Foo.app` in; `A/B/Foo.app` out.
  - `skipsLaunchersAndAppsWithoutIdentifier`: Epic, Riot client, Steam, CrossOver wrapper, no `CFBundleIdentifier`.
  - `firstFolderWinsForTheSameApp`.
  - `missingFolderIsEmpty`.
  - `nameDropsTheExtension`: `"League of Legends"`.
  - `onlyAppsComingAndGoingMatter`: true for `/Applications/LoL.app`, `…/LoL.app/Contents/Info.plist`, `/Applications/Games`, `/Applications/Games/Foo.app`; false for `…/LoL.app/Contents/LoL/Logs/x.log`, `…/LoL.app/Contents/LoL/Game/Inner.app/Contents/Info.plist`, `/elsewhere/Foo.app`, `/Applications/A/B/Foo.app`.
- [ ] **Step 2:** `swift test --filter MacAppScannerTests` → FAIL (no such type).
- [ ] **Step 3:** Implement. Read `Contents/Info.plist` with `PropertyListSerialization` (no `Bundle`, which caches). Name: `FileManager.displayName(atPath:)` without a trailing `.app`.
- [ ] **Step 4:** Same filter → PASS. **Step 5:** Commit `feat: find the Mac games in the Applications folders`.

### Task 2: Games without a Steam number, and hidden games

**Files:** Modify `Library/LibraryItem.swift`, `Library/LibraryState.swift`; minimal fixes in `App/Console/{ConsoleModel,ArtworkImage,BackdropView,AchievementViews}.swift`; tests in `LibraryTests.swift`.

**Interfaces — Consumes:** `MacApp`. **Produces:**
```swift
public enum GameOrigin: Sendable, Equatable { case steam(appID: Int, store: SteamStore); case macApp(bundleID: String) }
// LibraryItem
public var origin: GameOrigin
public var isHidden: Bool
public var appID: Int?          // computed, nil for a Mac app
public var store: SteamStore?   // computed, nil for a Mac app
public var isMac: Bool          // Mac Steam or a Mac app
public var artKey: String       // "<appID>" or the bundle id
public static func macAppID(_ bundleID: String) -> String
init(id:origin:name:installDir:sizeOnDisk:lastPlayed:playtimeMinutes:isFavorite:hasAntiCheat:isHidden:)  // the old init(id:appID:…store:) stays
// Library
static func compose(macApps: [MacApp], sizes: [String: Int64], state: LibraryState) -> [LibraryItem]
// LibraryState
public var hidden: Set<String>; mutating func toggleHidden(_ id: String)
```
`homeRail` and `homeTabs` leave hidden games out; `grid` puts them last (then favorites, then A–Z).

- [ ] **Step 1: Failing tests:** `macAppsNeedNoSteam` (id, nil appID and store, isMac, artKey, size from `sizes` else 0, playtime nil with no sessions); `macAppSessionsCount` (minutes and lastPlayed from sessions only); `hiddenGamesLeaveHome` (rail and every tab); `hiddenGamesGoLastInTheGrid` (even a favorite); `toggleHiddenTwiceShowsIt`; `readsStateWithoutHidden` (4a JSON keeps favorites and sessions).
- [ ] **Step 2:** `swift test --filter LibraryTests` → FAIL. **Step 3:** Implement, and fix the app's uses of `appID`/`store`.
- [ ] **Step 4:** `swift test` → PASS; `xcodebuild` → BUILD SUCCEEDED. **Step 5:** Commit `feat: library games that don't come from Steam, and hidden games`.

### Task 3: Watch an app that restarts itself

**Files:** Modify `Steam/GameDetector.swift`, `Launch/PlayTracker.swift`; tests in `GameDetectorTests.swift`, `PlayTrackerTests.swift`.

**Interfaces — Produces:**
```swift
GameDetector.isAppRunning(_ app: URL, in processes: [ProcessSnapshot]) -> Bool
PlayTracker.start(itemID:at:mayRestart: Bool = false) -> Bool
PlayTracker.relaunchWindow = 120, relaunchGap = 60
```
`isAppRunning` ignores executables whose name contains `crashhandler`, `crashpad` or `crashreport`, any case.
With `mayRestart`: a gap that began less than 120 s after the game was first seen only ends the session after 60 s unseen; the session's `end` is when the game was last seen. Without it, nothing changes.

- [ ] **Step 1: Failing tests:** `crashHandlersDoNotKeepAnAppRunning` (LoL's real paths; `Crash Bandicoot` still counts); `processesOutsideTheAppDoNotCount` (the Riot client, with LoL's path in its arguments); `aRestartWhileOpeningIsNotTheEnd` (seen at 0, gone 5–30, seen at 35 → no event); `closingSoonAfterOpeningEndsAfterTheGap` (ends at last seen); `laterOnTheFirstMissEnds`; `steamGamesStillEndAtOnce`.
- [ ] **Step 2:** filter → FAIL. **Step 3:** Implement. **Step 4:** `swift test` → PASS. **Step 5:** Commit `feat: wait out a game whose launcher restarts itself`.

### Task 4: Page options, failed opening and artwork

**Files:** Modify `Navigation/ConsoleAction.swift`, `Navigation/ConsoleNavigator.swift`, `Library/Artwork.swift`; minimal `switch` cases in the app; tests in `ConsoleNavigatorTests.swift`, `ArtworkTests.swift`.

**Interfaces — Produces:**
```swift
PageOption.hide; ConsoleCommand.toggleHidden(String); OpenPage.isMacApp
ConsoleNavigator.update(…, macApps: Set<String> = [])
ArtworkResolver.resolve(_ kind: ArtworkKind, bundleID: String) async -> URL?
```
Options for a Mac app: `[.favorite, .files, .hide]`. `openFailed` for one: `[.back]`.
Art table, one entry, `com.riotgames.leagueoflegends`: capsule `https://ddragon.leagueoflegends.com/cdn/img/champion/loading/<Champion>_0.jpg`, hero `…/champion/splash/<Champion>_0.jpg`; champion picked by looking at the images. Same disk cache and 7-day "missing" marker as Steam art, in `<cacheDir>/<bundle id>/`. An app with no entry never touches the network.

- [ ] **Step 1: Failing tests:** `macAppPageOffersHideInsteadOfUninstall`, `hideAsksTheApp`, `failedMacAppOnlyOffersBack`, `steamPagesKeepTheirOptions`; `leagueArtComesFromRiot` (downloaded once, then from disk), `appsWithoutArtNeverAskTheNetwork`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** `swift test` → PASS, app builds. **Step 5:** Commit `feat: page options and artwork for Mac apps`.

### Task 5: Wire it into the console

**Files:** Create `App/Console/MacAppGames.swift`; modify `ConsoleModel.swift`, `PlaySession+App.swift`.

**Interfaces — Produces:** `MacAppGames.scanner`, `.open(_ app: URL) async throws`, `.bringForward(folder: URL) -> Bool`, `.size(of: URL) async -> Int64` (`@concurrent`); `PlayWatch.isAppRunning(_:)`.

- [ ] **Step 1:** `reloadLibrary` adds the scanned apps after the two Steams, with no early return when there's no Steam; store info only for items with an `appID`. `watchLibrary` also watches the scanner's folders, with `isLibraryFile(path) || scanner.isAppChange(path)`.
- [ ] **Step 2:** Play: bring the app's running window forward if there is one, else open it; `start(…, mayRestart: true)`.
- [ ] **Step 3:** While a game is watched, Play doesn't go silent: the same game, already playing → bring it forward and hide Unbound; another → notice "%@ sigue abierto"; still opening → "%@ se está abriendo". Notices go away after 3 s.
- [ ] **Step 4:** `toggleHidden`; size read when the page opens, again after playing; only Windows games block quitting.
- [ ] **Step 5:** `swift test` → PASS, app builds. Commit `feat: open and watch Mac games outside Steam`.

### Task 6: Draw it, words and docs

**Files:** Modify `GameRail.swift` (`GameCover`, `StoreLabel`, marks), `BackdropView.swift` (`PaletteGradient`), `GamePageView.swift`, `LibraryView.swift`, `DialogView.swift`, `App/Localizable.xcstrings`, `README.md`, `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`.

- [ ] **Step 1:** Generated cover: gradient of the icon's average colour (transparent pixels don't count), the icon centred at 62 % of the width, the name at the bottom left. The same colour fills the backdrop.
- [ ] **Step 2:** "Mac" mark on every Mac game; hidden ones at 45 % opacity with "Oculto" instead. Page line "Mac" and Home's label without Steam's logo. "Juegos · N" leaves hidden ones out. "Ocultar"/"Mostrar". Failed-opening text without Steam.
- [ ] **Step 3:** English for every new string; catalog 0 missing / 0 stale. README: what's new and Riot's fan-project notice.
- [ ] **Step 4:** Open Unbound (only if the owner's isn't open) and look: LoL in the Library, its page, hide and show, the Epic launcher absent. Don't press Jugar on LoL. Quit normally; no Wine processes left.
- [ ] **Step 5:** Commit `feat: covers, marks and words for Mac games`.
