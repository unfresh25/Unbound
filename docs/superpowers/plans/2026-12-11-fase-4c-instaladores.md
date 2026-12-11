# Fase 4c: juegos de Windows desde un instalador — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Install a Windows game from an installer (GOG offline installers first) into its own bottle from the console, find its executable, and show and play it like the other games.

**Architecture:** Pure pieces in `UnboundCore` (installer list, game record store, game finder, installer pipeline, Steam name search, navigator and install-screen state), each with Swift Testing tests; the app wires them in `ConsoleModel` and draws a new tile, a panel and an install screen.

**Tech Stack:** Swift 6, SwiftUI, macOS 15, Swift Testing, Wine (CrossOver build) + DXVK.

**Spec:** `docs/superpowers/specs/2026-12-11-fase-4c-instaladores-design.md`

## Global Constraints

- `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` before `swift`/`xcodebuild`/`xcodegen`; `xcodegen generate` after adding app files.
- Icons only from Hugeicons through `scripts/export-hugeicons.mjs`.
- Every new UI string in `App/Localizable.xcstrings` (Xcode format, sorted) with English; catalog matches the `.stringsdata` (0 missing / 0 stale).
- Tests never run Wine, never touch CrossOver, Steam, LoL or the owner's Downloads.
- Commits in English, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

- A cancelled or failed install (and Unbound quitting mid-install) must leave no bottle and no Wine process behind.
- An installer that leaves several `.exe` (launcher, redistributables) must not pick a redistributable or uninstaller as the game.
- `isMac` must stay false for Windows games, or quitting and "close Steam" logic would ignore a running game.
- Uninstall must never run without the confirm dialog, and never while the game is running.
- The Steam name search must accept only an exact normalized match (no "Overcooked! 2 - Season Pass").

---

### Task 1: Installers in Downloads

**Files:** Create `Sources/UnboundCore/Library/InstallerScanner.swift`; Test `Tests/UnboundCoreTests/InstallerScannerTests.swift`

**Interfaces — Produces:**
- `struct InstallerFile: Sendable, Equatable, Identifiable { url: URL; name: String; bytes: Int64; modified: Date; id: String }`
- `enum InstallerKind { case innoSetup, msi, other }`
- `struct InstallerScanner(folder: URL)`: `installers(limit: Int = 6) -> [InstallerFile]` (newest first); `static func file(at: URL) -> InstallerFile?`; `static func displayName(for: URL) -> String`; `static func companions(of: URL) -> [URL]`; `static func kind(of: URL) -> InstallerKind`; `static var downloads: URL`.

- [ ] Tests: GOG names (`setup_the_last_spell_1.3.32.10_(89863).exe` → "The Last Spell", `setup_overcooked_2_6.231.1_dlcfix_(85597).exe` → "Overcooked 2"); `setup.exe` in folder "Foo" → "Foo"; `My_Game.msi` → "My Game"; scan finds top level and one folder level, skips deeper, skips `patch_*`, `GOG_Galaxy_*`, `SteamSetup.exe`, non-exe; bytes include `-1.bin`/`-2.bin`; newest first and limit; `kind` finds "Inno Setup Setup Data" → `.innoSetup`, `.msi` extension → `.msi`, else `.other`.
- [ ] Run RED, implement, run GREEN, commit `feat: find Windows installers in Downloads`.

### Task 2: Windows games as library items

**Files:** Create `Sources/UnboundCore/Library/WindowsGame.swift`; Modify `LibraryItem.swift`, `LibraryState.swift`; Test `Tests/UnboundCoreTests/WindowsGameTests.swift`, `LibraryTests.swift`

**Interfaces — Produces:**
- `struct WindowsGame: Codable { name, exe, folder: String (relative to drive_c, "/"); arguments: [String]; gogID: String?; steamAppID: Int?; artSearched: Bool; installedAt: Date }`
- `struct InstalledGame { bottleID: String; game: WindowsGame }`
- `struct WindowsGameStore(paths:)`: `all() -> [InstalledGame]` (skips bottles marked installing), `save(_:bottleID:)`, `markInstalling(_:)`, `clearInstalling(_:)`, `unfinished() -> [String]`, `driveC(_:) -> URL`, `static windowsPath(_ relative: String) -> String` (`Games/X` → `C:\Games\X`).
- `GameOrigin.windows(bottleID: String, isGOG: Bool, artAppID: Int?)`; `LibraryItem.isMacApp`, `isWindowsGame`, `storeAppID` (= `appID ?? artAppID`), `isMac` false for Windows games, `artKey` (artAppID or bottle id); `LibraryItem.windowsGameID(_:)` (`windows-game:<id>`); `Library.compose(windowsGames:paths:sizes:state:)`.
- `LibraryState.record` keeps `pastPlay` for every id Unbound alone tracks (mac-app and windows-game).

- [ ] Tests: store round trip; `all()` skips installing and bottles without `game.json`; `unfinished()`; `windowsPath`; compose (id, name, installDir = drive_c/folder, playtime from sessions and pastPlay, favorite, `isMac == false`, `storeAppID`, `artKey`); `record` keeps pastPlay for windows-game ids.
- [ ] RED, implement, GREEN, commit `feat: Windows games installed by Unbound as library items`.

### Task 3: Finding the game after an install

**Files:** Create `Sources/UnboundCore/Library/GameFinder.swift`; Test `Tests/UnboundCoreTests/GameFinderTests.swift`

**Interfaces — Produces:** `struct GameCandidate { exe: String; bytes: Int64 }`, `struct GOGGame { name, exe, folder, arguments, gogID }`, `enum GameSearch { case gog(GOGGame), candidates([GameCandidate]) }`, `GameFinder.executables(in driveC:) -> Set<String>`, `GameFinder.find(in driveC:, before:) -> GameSearch` (candidates biggest first).

- [ ] Tests: goggame info with DLC info beside it picks `gameId == rootGameId` and its primary task (path and arguments); folder = info's folder; without info, new exes minus `before`, filters (unins000, UnityCrashHandler64, vcredist_x64, `__redist/…`, `_CommonRedist/…`, `DirectX/…`, dotnet), `windows/` ignored; biggest first.
- [ ] RED, implement, GREEN, commit `feat: find a game's executable after its installer runs`.

### Task 4: The install pipeline

**Files:** Create `Sources/UnboundCore/Library/GameInstaller.swift`; Test `Tests/UnboundCoreTests/GameInstallerTests.swift`

**Interfaces — Consumes:** Tasks 1–3, `BottleManager`, `DXVKInstaller`, `Launcher`, `SteamInstaller.PrepareRuntimes`. **Produces:** `enum GameInstallStep { preparing(Double), creatingBottle, installing(copied: Int64?), waitingForInstaller, finding }`, `enum GameInstallError { notEnoughSpace(needed: Int64), installerFailed(exitCode: Int32), noGameFound }`, `struct PendingGameChoice { bottleID, name, candidates }`, `enum GameInstallOutcome { installed(InstalledGame), choose(PendingGameChoice) }`, `GameInstaller(paths:runner:freeSpace:now:prepareRuntimes:)` with `install(_:progress:) async throws -> GameInstallOutcome`, `finish(_:exe:) throws -> InstalledGame`, `abandon(bottleID:) async`.

- [ ] Tests (fake runner writes files): Inno installer gets `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /DIR=C:\Games\<name>`, bottle has DXVK, `game.json` from goggame info, no `installing` marker; `.msi` runs `msiexec /i <path>`; other `.exe` runs with no arguments and reports `waitingForInstaller`; non-zero exit → `installerFailed`, no bottle left; nothing found → `noGameFound`, no bottle left; several candidates → `.choose`, bottle kept marked installing, `finish` saves and clears; too little space → `notEnoughSpace` before any bottle; cancelling the task leaves no bottle.
- [ ] RED, implement, GREEN, commit `feat: install a Windows game into its own bottle`.

### Task 5: Running check and Steam art search

**Files:** Modify `Steam/GameDetector.swift`; Create `Sources/UnboundCore/Library/SteamAppSearch.swift`; Test `GameDetectorTests.swift`, `SteamAppSearchTests.swift`

**Interfaces — Produces:** `GameDetector.isRunning(gameFolder: String, prefix: URL, in:) -> Bool`; `SteamAppSearch(fetcher:)` with `appID(named:) async throws -> Int?`, `static normalized(_:)`, `static match(_:in:) -> Int?`.

- [ ] Tests: running only in the same prefix, by folder, not crash handlers; normalized equality (`Overcooked! 2` vs `Overcooked 2`, accents, ™); match skips DLC names; bad JSON → nil.
- [ ] RED, implement, GREEN, commit `feat: watch Windows games and find their Steam art`.

### Task 6: Console navigation

**Files:** Modify `Navigation/ConsoleAction.swift`, `ConsoleNavigator.swift`; Create `Navigation/GameInstallScreen.swift`; Test `ConsoleNavigatorTests.swift`, `GameInstallScreenTests.swift`

**Interfaces — Produces:** `ConsoleNavigator.libraryAddFocused`, `focusAddTile()`, `update(…, windowsGames:)`; `DialogKind.addGame([InstallerFile])`, `.confirmUninstall(itemID:)`; `DialogOption.installer(Int)`, `.chooseFile`, `.uninstall`; `ConsoleCommand.addGame`, `.install(URL)`, `.chooseInstallerFile`; `GameInstallScreen` (`working`, `choosing`, `failed`) with `handle(_:) -> GameInstallScreen.Command?` (`cancel`, `choose(Int)`, `close`).

- [ ] Tests: add tile right of Steam (and of Steam Mac), left back, down to first game, A → `.addGame`; add-game dialog options and commands; windows game page options and confirm-before-uninstall; `openFailed` for a windows game is `[.back]`; install screen moves and commands.
- [ ] RED, implement, GREEN, commit `feat: console navigation for adding Windows games`.

### Task 7: The app

**Files:** Modify `App/Console/ConsoleModel.swift`, `LibraryView.swift`, `DialogView.swift`, `HintBar.swift`, `GameRail.swift`, `GamePageView.swift`, `BackdropView.swift`, `ConsoleRootView.swift`, `App/AppDelegate.swift`, `PlaySession+App.swift`, `scripts/export-hugeicons.mjs`, `App/Localizable.xcstrings`, `README.md`, spike notes; Create `App/Console/InstallGameView.swift`, `App/Console/WindowsGames.swift`.

- [ ] Wire: scan on `.addGame`, NSOpenPanel on `.chooseInstallerFile`, drop on the console, install task + screen + cancel, choose exe, focus the new game in the Library, art search, play/watch with `mayRestart`, uninstall (refuse while running), measure size on page open, cleanup unfinished bottles at start and quit, quit waits for a running Windows game.
- [ ] Views: tile "Instalador" with `icon-add`, heading "Añadir juegos", panel rows, install screen, store line "GOG"/"Windows", hints.
- [ ] `swift test`, `xcodebuild` the app, catalog check, commit `feat: install Windows games from the console`.
