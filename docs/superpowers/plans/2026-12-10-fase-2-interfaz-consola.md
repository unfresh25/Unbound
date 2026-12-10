# Unbound Fase 2: interfaz de consola y biblioteca de Steam — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cambiar la ventana técnica por una biblioteca de estilo consola que lee el Steam de Windows del bottle, muestra los juegos con su arte oficial y los abre con el mando. Unbound se aparta mientras juegas y vuelve al cerrar el juego.

**Architecture:**
- Toda la lógica nueva va en `UnboundCore`, sin SwiftUI, y se prueba con `swift test`: lector VDF, biblioteca de Steam, arte, sesiones, acciones de Steam, detección de procesos y motor de foco.
- La app de XcodeGen solo tiene entrada (GameController y teclado → `ConsoleAction`), vistas SwiftUI y un modelo `@Observable` que conecta el núcleo con las vistas.
- El foco es un `struct` puro (`ConsoleNavigator`): recibe una acción y devuelve el nuevo estado más, si toca, un comando para la app.

**Tech Stack:** Swift 6 (toolchain 6.4.2, modo de lenguaje 6), SwiftUI, GameController, Swift Testing, CoreServices (FSEvents), XcodeGen, Hugeicons (`@hugeicons/core-free-icons`, MIT) y Node solo para exportar los iconos.

**Spec:** `docs/superpowers/specs/2026-12-10-fase-2-interfaz-consola-design.md`. Maqueta aprobada: `.superpowers/brainstorm/17373-1796926146/content/inicio-v3.html` (local y fuera de git; abrir con un navegador).

## Global Constraints

- Apple Silicon y macOS 15 mínimo. El paquete sigue en `swiftLanguageModes: [.v6]`.
- Todos los comandos van precedidos de `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- **D3DMetal nunca va dentro de la app ni se descarga.**
- Textos de interfaz en `App/Localizable.xcstrings`, con español como base e inglés. No se ven términos técnicos (bottle, Wine, rutas, variables) en el camino normal.
- **Principios de diseño (decisión del dueño).** Antes de escribir o revisar cualquier vista o animación se cargan las guías `tactile-design`, `emil-design-eng` y `apple-design`. Antes de escribir Swift se carga `write-swift`.
- **Iconos solo de Hugeicons** (colección gratuita, MIT), como SVG plantilla en el catálogo de recursos. Los botones del mando usan el `sfSymbolsName` de GameController. No se dibujan iconos a mano ni se usa el logo de Steam.
- Wine se ejecuta directamente, nunca a través de `/bin/sh`, `env`, `nohup`, `perl` ni `arch`, porque SIP borra `DYLD_*` (aprendido en la fase 1).
- Toda prueba manual que arranque Wine termina con `wineserver -k` en el bottle usado y comprueba con `pgrep -fl wine` que no queda nada de Unbound. **Nunca se tocan procesos de CrossOver.app.**
- Los procesos de Steam y de juegos se identifican también por su `WINEPREFIX`, para no confundirlos con los de CrossOver.
- Commits en inglés, terminados en `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Ruta de Steam en el bottle: `drive_c/Program Files (x86)/Steam/`. Bottle real de pruebas: `c210b9bb-6bcf-4b3f-b5c9-e7fc92c1ebbe`. Just Volleyball tiene el appid `5037200` y el `installdir` `just volleyball`.

## Review Focus

1. **Un archivo de Steam roto o a medio escribir** (Steam lo está guardando mientras Unbound lee): la biblioteca no se vacía ni se cae. Se omite ese juego y los demás siguen. Lo cubre `brokenManifestIsSkipped` en la Tarea 3.
2. **El Steam o los juegos de CrossOver abiertos a la vez:** Unbound no los toma por suyos. Lo cubren `ignoresProcessesFromOtherPrefixes` y `steamFromOtherPrefixIsIgnored` en la Tarea 8.
3. **Nombres con mayúsculas, espacios o acentos** en `installdir` o en las rutas de las bibliotecas (`D:\Juegos Ñ`): se encuentran igual. Lo cubren `matchesInstallDirCaseInsensitively` en la Tarea 8 y `translatesOtherDriveLetters` en la Tarea 3.
4. **La biblioteca cambia mientras el foco está en un juego** (se desinstala el enfocado o aparece uno nuevo delante): el foco no salta a otro sitio sin motivo y nunca queda fuera de rango. Lo cubren `updateKeepsFocusOnSameItem` y `updateClampsWhenFocusedItemDisappears` en la Tarea 10.
5. **Pulsar A dos veces seguidas** o pulsar A mientras un juego está abriéndose: no se lanza dos veces. Lo cubre `confirmWhileOpeningIsIgnored` en la Tarea 10.

---

### Task 1: Prueba de verificación (con el dueño) y decisión

Verifica las tres suposiciones de las que dependen las tareas 7 y 8 (spec 6.7 y 7.5):
1. que un juego en marcha se puede detectar;
2. cuándo escribe Steam el tiempo jugado;
3. que se pueden leer las variables de entorno de un proceso de Wine.

Hace falta el dueño, porque el juego se abre en su pantalla y lo tiene que cerrar él.

**Files:**
- Create: `scripts/procenv.swift`, un script de prueba que imprime el entorno de un PID con `sysctl(KERN_PROCARGS2)`. Se queda en el repositorio para diagnóstico.
- Modify: `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`, con la sección nueva "Fase 2: verificaciones".

- [ ] **Step 1: Steam con el entorno de Unbound.**
  - Cierra el bottle de Steam: `wineserver -k` con su `WINEPREFIX`.
  - Abre Steam: `swift run unbound run --detach c210b9bb-6bcf-4b3f-b5c9-e7fc92c1ebbe "<bottle>/drive_c/Program Files (x86)/Steam/steam.exe" -silent`.
  - Espera a que `pgrep -fl steamwebhelper` muestre procesos.
- [ ] **Step 2: Entorno legible.** Ejecuta `swift scripts/procenv.swift <pid de steam.exe>`. Esperado: aparece `WINEMSYNC=1` y `WINEPREFIX=<ruta del bottle>`. Prueba también con un PID de `winedevice.exe`.
- [ ] **Step 3: Lanzar el juego.** Ejecuta `swift run unbound run --detach <sid> "<steam.exe>" -silent -applaunch 5037200` y pide al dueño que espere en el menú del juego.
- [ ] **Step 4: Señal de procesos.** `ps -axo pid,command | grep -i 'steamapps\\common\\just volleyball\\'`. Esperado: al menos una línea con el `.exe` del juego. Apunta el texto exacto de la línea.
- [ ] **Step 5: Señal de registro y del manifiesto.**
  - `wine reg query "HKCU\Software\Valve\Steam" /v RunningAppID`, lanzado directamente con el entorno de Unbound. Esperado: `0x4cdc10` (5037200).
  - Apunta `StateFlags` de `appmanifest_5037200.acf`; podría incluir 64, "AppRunning".
- [ ] **Step 6: Cierre.**
  - Pide al dueño que cierre el juego.
  - Mide cuántos segundos tarda en desaparecer la línea del paso 4 y cuándo vuelve `RunningAppID` a 0.
  - Apunta la hora de modificación de `userdata/*/config/localconfig.vdf` y del manifiesto, antes y después de cerrar, y si `Playtime` cambió sin cerrar Steam.
- [ ] **Step 7: Limpieza.** Ejecuta `wineserver -k` en el bottle y `pgrep -fl wine | grep -v CrossOver`. Esperado: vacío.
- [ ] **Step 8: Decidir y apuntar.**
  - Escribe los resultados en el documento de verificaciones y elige la señal:
    - la de procesos si el paso 4 funcionó;
    - si no, la del registro;
    - si ninguna funcionó, **para y consulta al dueño** (spec 8).
  - Si `KERN_PROCARGS2` no da el entorno, la comprobación de la Tarea 8 se cambia por "Steam abierto por esta sesión de Unbound" y se apunta.
  - Haz commit: `docs: phase 2 verifications — game detection, playtime, process env`.

---

### Task 2: Lector VDF

**Files:**
- Create: `Sources/UnboundCore/Steam/VDF.swift`
- Test: `Tests/UnboundCoreTests/VDFTests.swift`

**Interfaces:**
- Produces:
  - `public struct VDFObject: Sendable, Equatable` con `entries: [VDFEntry]` y estos accesos, todos con claves que no distinguen mayúsculas:
    - `subscript(key: String) -> VDFValue?`
    - `func string(_ key: String) -> String?`
    - `func object(_ key: String) -> VDFObject?`
    - `func object(at path: [String]) -> VDFObject?`
  - `public struct VDFEntry: Sendable, Equatable { key: String; value: VDFValue }`
  - `public indirect enum VDFValue: Sendable, Equatable { case string(String), object(VDFObject) }`
  - `public enum VDF { static func parse(_ text: String) throws(VDFError) -> VDFObject }`
  - `public enum VDFError: Error, Equatable { case unexpectedEnd, unexpectedToken(line: Int) }`

- [ ] **Step 1: Write the failing tests.** Tests con `@Test`:
  - `parsesManifest`: con el texto real de `appmanifest_5037200.acf` (sección "Datos" de abajo), `root.object("AppState")?.string("installdir") == "just volleyball"` y `string("StateFlags") == "4"`.
  - `parsesLibraryFoldersWithEscapes`: `"path"		"C:\\Program Files (x86)\\Steam"` da `C:\Program Files (x86)\Steam`, y `\"` da una comilla.
  - `keysAreCaseInsensitive`: `object(at: ["UserLocalConfigStore","Software","Valve","Steam","apps","5037200"])?.string("Playtime") == "260"` sobre un texto que escribe `"Apps"` y `"playtime"`.
  - `skipsCommentsAndConditionals`: `// comentario` y `"k" "v" [$WIN32]` se ignoran.
  - `truncatedFileThrows`: `"AppState" { "appid" "1"` lanza `.unexpectedEnd`.
- [ ] **Step 2:** `swift test --filter VDFTests`. Esperado: FAIL (no compila).
- [ ] **Step 3: Implement.** Tokenizador de cadenas entre comillas (escapes `\\`, `\"`, `\n` y `\t`), cadenas sin comillas hasta un espacio, `{`, `}` y comentarios `//` hasta fin de línea. Un `[...]` después de un valor se descarta. Una clave repetida se conserva en `entries`, y la búsqueda devuelve la primera.
- [ ] **Step 4:** `swift test --filter VDFTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: VDF (KeyValues) parser`.

**Datos** (manifiesto real, recortado y suficiente para los tests):
```
"AppState"
{
	"appid"		"5037200"
	"name"		"just volleyball"
	"StateFlags"		"4"
	"installdir"		"just volleyball"
	"LastPlayed"		"1796921491"
	"SizeOnDisk"		"292643668"
	"LastOwner"		"76561198185567994"
}
```

---

### Task 3: Encontrar Steam y leer sus juegos

**Files:**
- Create: `Sources/UnboundCore/Steam/SteamWindowsInstall.swift`, `Sources/UnboundCore/Steam/SteamLibraryReader.swift`
- Test: `Tests/UnboundCoreTests/SteamLibraryReaderTests.swift`, y `Tests/UnboundCoreTests/Support/FakeSteamBottle.swift` (crea en un directorio temporal un bottle con Steam, `dosdevices`, manifiestos y `localconfig.vdf`)

**Interfaces:**
- Consumes: `VDF` (Tarea 2), `Bottle`, `AppPaths`.
- Produces:
  - `public struct SteamWindowsInstall: Sendable, Equatable` con:
    - `bottle: Bottle` y `prefix: URL`;
    - `var root: URL` (`prefix/drive_c/Program Files (x86)/Steam`) y `var steamExe: URL`;
    - `func hostURL(windowsPath: String) -> URL?`
    - `static func locate(in bottles: [Bottle], paths: AppPaths) -> SteamWindowsInstall?`
  - `public struct SteamApp: Sendable, Equatable` con los campos `appID: Int`, `name: String`, `installDirName: String`, `installDir: URL`, `sizeOnDisk: Int64`, `lastPlayed: Date?`, `ownerSteamID64: UInt64?`, `stateFlags: Int` y `hasAntiCheat: Bool`.
  - `public struct SteamLibraryReader: Sendable` con `init(install: SteamWindowsInstall)` y:
    - `func libraryFolders() -> [URL]`, que siempre incluye `root`;
    - `func installedGames() -> [SteamApp]`: completamente instalados y sin herramientas;
    - `func playtimeMinutes(appID: Int, owner: UInt64?) -> Int?`
    - `func localConfigModified(owner: UInt64?) -> Date?`
    - `func isDownloading() -> Bool`
    - `func steamappsFolders() -> [URL]`, para la Tarea 9.

- [ ] **Step 1: Write the failing tests.**
  - `locatesBottleThatHasSteam`: entre dos bottles, devuelve el que tiene `steam.exe`. Si hay dos con Steam, devuelve el de `createdAt` más reciente.
  - `translatesOtherDriveLetters`: con `dosdevices/d:` → un directorio temporal `Juegos Ñ`, `hostURL(windowsPath: "D:\\Juegos Ñ\\SteamLibrary")` devuelve ese directorio más `SteamLibrary`. Con una letra sin enlace devuelve `nil`.
  - `readsGamesFromAllLibraryFolders`: dos carpetas en `libraryfolders.vdf` dan los juegos de las dos.
  - `onlyFullyInstalledGamesAppear`: `StateFlags` `4` y `6` aparecen; `1026` (descargando) y `2` no.
  - `hidesSteamTools`: el appid 228980 y el nombre `"Proton 9.0"` no aparecen.
  - `brokenManifestIsSkipped`: un `.acf` truncado se omite y los demás se leen.
  - `detectsAntiCheat`: `installDir/EasyAntiCheat/` o `installDir/Bin/BEService_x64.exe` da `hasAntiCheat == true`.
  - `readsPlaytimeForOwner`: con `LastOwner` 76561198185567994 lee `userdata/225302266/config/localconfig.vdf` y devuelve 260. Sin archivo devuelve `nil`.
  - `downloadingDetected`: es `true` si algún manifiesto tiene `StateFlags & (256|1024|524288|1048576|2097152|4194304) != 0`, o si `steamapps/downloading/` tiene alguna entrada que no sea un archivo oculto.
- [ ] **Step 2:** `swift test --filter SteamLibraryReaderTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.** Detalles:
  - Las rutas de Windows se traducen así: letra en minúscula más `:` dentro de `prefix/dosdevices`, se resuelve el enlace y se añade el resto con `\` cambiado por `/`.
  - Un juego está instalado si `stateFlags & 4 != 0` y no está descargando según la máscara anterior.
  - Herramientas que se ocultan:
    - appids 228980, 1070560, 1391110, 1628350, 1493710, 1826330, 2180100 y 250820;
    - nombres que contienen, sin distinguir mayúsculas, "Proton", "Steam Linux Runtime", "Steamworks" o "Redistributable".
  - `accountID = owner - 76561197960265728`.
  - El antitrampas se busca en el primer y segundo nivel de `installDir`, sin distinguir mayúsculas:
    - carpetas `EasyAntiCheat`, `EasyAntiCheat_EOS` y `BattlEye`;
    - archivos `EasyAntiCheat_Setup.exe`, `EasyAntiCheat_EOS_Setup.exe` y `BEService*.exe`.
- [ ] **Step 4:** `swift test --filter SteamLibraryReaderTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: read installed games from Windows Steam`.

---

### Task 4: Biblioteca: elementos, favoritos y sesiones

**Files:**
- Create: `Sources/UnboundCore/Library/LibraryItem.swift`, `Sources/UnboundCore/Library/LibraryState.swift`
- Modify: `Sources/UnboundCore/AppPaths.swift`, para añadir `var artwork: URL` (`root/Artwork`) y `var libraryState: URL` (`root/library.json`).
- Test: `Tests/UnboundCoreTests/LibraryTests.swift`

**Interfaces:**
- Consumes: `SteamApp`, `SteamLibraryReader` (Tarea 3).
- Produces:
  - `public struct LibraryItem: Sendable, Equatable, Identifiable` con:
    - `id: String`, con la forma `"steam-win:<appid>"`;
    - `appID: Int`, `name: String`, `installDir: URL` y `sizeOnDisk: Int64`;
    - `lastPlayed: Date?` y `playtimeMinutes: Int?`;
    - `isFavorite: Bool` y `hasAntiCheat: Bool`.
  - `public struct PlaySession: Codable, Sendable, Equatable { itemID: String; start: Date; end: Date }`
  - `public struct LibraryState: Codable, Sendable, Equatable` con `favorites: Set<String>` y `sessions: [PlaySession]`, y los métodos `mutating func toggleFavorite(_ id: String)` y `mutating func record(_ s: PlaySession)` (guarda como mucho 200 sesiones; descarta primero las más antiguas).
  - `public struct LibraryStateStore: Sendable` con `init(paths: AppPaths)`, `func load() -> LibraryState` (devuelve un estado vacío si el archivo falta o está roto) y `func save(_ s: LibraryState) throws` (escritura atómica).
  - `public enum Library` con:
    - `static func compose(apps: [SteamApp], playtime: (SteamApp) -> Int?, steamWroteAt: Date?, state: LibraryState) -> [LibraryItem]`
    - `static func homeRail(_ items: [LibraryItem], limit: Int = 10) -> [LibraryItem]`
    - `static func grid(_ items: [LibraryItem]) -> [LibraryItem]`

- [ ] **Step 1: Write the failing tests.**
  - `sessionNewerThanSteamWinsLastPlayed`: Steam dice `LastPlayed` = t0 y hay una sesión con `start` = t0 + 3600. `lastPlayed` es t0 + 3600.
  - `sessionsAfterSteamWriteAddToPlaytime`: Steam da 260 min y `steamWroteAt` = t1. Una sesión de 20 min que termina después de t1 suma (resultado 280); una que terminó antes de t1 no suma.
  - `neverShowsLessThanSteam`: sin sesiones, `playtimeMinutes == 260`.
  - `homeRailFavoritesFirstThenRecent`: con favoritos [B] y fechas A > C > B, el orden es B, A, C, y el resultado no pasa de 10.
  - `gridFavoritesFirstThenAlphabetical`: el orden alfabético usa `localizedStandardCompare`, así que "just volleyball" va antes que "Lost Ark".
  - `storeRoundTripsAndToleratesCorruptFile`: guardar y cargar da lo mismo; un JSON basura carga como `LibraryState()`.
  - `sessionsAreCapped`: con 205 sesiones registradas quedan 200, las más nuevas.
- [ ] **Step 2:** `swift test --filter LibraryTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.** Los nombres de tipos y los cálculos salen de los tests.
- [ ] **Step 4:** `swift test --filter LibraryTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: library items, favorites and play sessions`.

---

### Task 5: Arte

**Files:**
- Create: `Sources/UnboundCore/Library/Artwork.swift`
- Test: `Tests/UnboundCoreTests/ArtworkTests.swift`

**Interfaces:**
- Consumes: `AppPaths.artwork` (Tarea 4).
- Produces:
  - `public enum ArtworkKind: String, CaseIterable, Sendable { case capsule, hero, logo, header }`
  - `public protocol ArtworkFetcher: Sendable { func fetch(_ url: URL) async throws -> Data? }`. Devuelve `nil` si la respuesta es 404.
  - `public struct URLSessionArtworkFetcher: ArtworkFetcher`
  - `public struct ArtworkResolver: Sendable` con:
    - `init(steamRoot: URL?, cacheDir: URL, fetcher: any ArtworkFetcher, now: @escaping @Sendable () -> Date = Date.init)`
    - `func local(_ kind: ArtworkKind, appID: Int) -> URL?`: caché de Steam y luego la propia, sin red.
    - `func resolve(_ kind: ArtworkKind, appID: Int) async -> URL?`: lo mismo y, si falta, el CDN.

- [ ] **Step 1: Write the failing tests.**
  - `findsHashedFileInSteamCache`: `librarycache/5037200/6b5a…/library_capsule.jpg` se encuentra para `.capsule`.
  - `findsFlatLegacyFile`: `librarycache/570_library_600x900.jpg` se encuentra para `.capsule` con el appid 570.
  - `capsulePrefersLargest`: si existen `library_600x900_2x.jpg` y `library_capsule.jpg`, gana el primero.
  - `downloadsFromCDNWhenMissing`: el fetcher falso recibe `https://cdn.cloudflare.steamstatic.com/steam/apps/570/library_hero.jpg`, y el resultado queda en `cacheDir/570/hero.jpg`.
  - `remembers404For7Days`: tras un 404 no hay segunda llamada; con `now` + 8 días sí la hay.
- [ ] **Step 2:** `swift test --filter ArtworkTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.** Nombres de archivo por tipo, en orden de preferencia:

  | Tipo | En la caché de Steam | En el CDN |
  |---|---|---|
  | capsule | `library_600x900_2x.jpg`, `library_600x900.jpg`, `library_capsule.jpg` | `library_600x900_2x.jpg` |
  | hero | `library_hero.jpg` | `library_hero.jpg` |
  | logo | `logo.png` | `logo.png` |
  | header | `library_header.jpg`, `header.jpg` | `header.jpg` |

  - En la caché de Steam se busca en `librarycache/<appid>/` de forma recursiva y en el formato antiguo `librarycache/<appid>_<archivo>`.
  - El 404 se recuerda con el archivo `cacheDir/<appid>/<kind>.missing`.
- [ ] **Step 4:** `swift test --filter ArtworkTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: resolve game artwork from Steam cache and CDN`.

---

### Task 6: Acciones de Steam

**Files:**
- Create: `Sources/UnboundCore/Steam/SteamController.swift`, `Sources/UnboundCore/Steam/SteamInstaller.swift`
- Modify: `Sources/UnboundCore/Launch/Launcher.swift`, para añadir `public func builtinSpec(_ arguments: [String], in bottle: Bottle) -> ProcessSpec` (ejecutable `wine.wine`, mismo entorno que `spec(for:)`, sin directorio de trabajo ni log).
- Test: `Tests/UnboundCoreTests/SteamControllerTests.swift`, `Tests/UnboundCoreTests/SteamInstallerTests.swift`

**Interfaces:**
- Consumes: `Launcher`, `BottleManager`, `RuntimeInstaller`, `DXVKInstaller`, `Downloader` y `SteamWindowsInstall` (Tarea 3).
- Produces:
  - `public struct SteamController: Sendable` con `init(install: SteamWindowsInstall, launcher: Launcher, bottles: BottleManager, runner: any ProcessRunner)` y:
    - `func play(appID: Int) async throws`: primero `removeAutostart`, luego lanza `steamExe` con `["-silent", "-applaunch", "\(appID)"]`.
    - `func open() async throws`: lanza `steamExe` sin argumentos.
    - `func uninstall(appID: Int) async throws`: lanza `steamExe` con `["steam://uninstall/\(appID)"]`.
    - `func removeAutostart() async throws`: ejecuta `builtinSpec(["reg", "delete", "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run", "/v", "Steam", "/f"])` e ignora el código de salida 1, que significa que no existía.
    - `func close() async throws`: llama a `bottles.killAll(in: install.bottle)`.
  - `public enum SteamInstallStep: Sendable, Equatable { case preparing(Double), creatingBottle, downloadingSteam(Double), installingSteam }`
  - `public struct SteamInstaller: Sendable`:
    - `init(paths: AppPaths, runtimes: RuntimeInstaller, downloader: any Downloader, runner: any ProcessRunner)`
    - `func install(progress: @escaping @Sendable (SteamInstallStep) -> Void) async throws -> SteamWindowsInstall`
    - `static let setupURL = URL(string: "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe")!`
  - `public enum SteamInstallError: Error, Equatable { case setupFailed(exitCode: Int32) }`

- [ ] **Step 1: Write the failing tests**, con `FakeProcessRunner` y `FakeDownloader`.
  - `playRemovesAutostartThenLaunchesSilently`: el primer spec es `reg delete … /v Steam /f` y el segundo tiene `arguments == [steamExe.path, "-silent", "-applaunch", "5037200"]` y `environment["WINEMSYNC"] == "1"`.
  - `uninstallUsesSteamURL`: los argumentos terminan en `"steam://uninstall/5037200"`.
  - `closeKillsWineserver`: el spec es `wineserver -k` con el `WINEPREFIX` del bottle.
  - `installCreatesBottleNamedSteamAndRunsSetupSilently`:
    - los pasos se reportan en orden: `preparing`, `creatingBottle`, `downloadingSteam`, `installingSteam`;
    - hay un `wineboot --init` y luego `SteamSetup.exe /S` con `run` (espera a que termine);
    - el bottle resultante se llama `"Steam"` y tiene `dxvkInstalled == true`.
  - `installFailureLeavesNoBottle`: si `SteamSetup` sale con código 2, se lanza el error y no queda ningún bottle `"Steam"`.
- [ ] **Step 2:** `swift test --filter SteamController && swift test --filter SteamInstaller`. Esperado: FAIL.
- [ ] **Step 3: Implement.**
  - `install` hace, en orden:
    1. Instala `Runtimes.wine` y `Runtimes.dxvk` si faltan; su progreso va a `preparing`.
    2. Crea el bottle con `BottleManager.create(name: "Steam")`.
    3. Instala DXVK con `DXVKInstaller` y guarda `dxvkInstalled = true`.
    4. Descarga `setupURL` a `paths.downloads`.
    5. Ejecuta `runner.run(launcher.spec(for: setup, arguments: ["/S"], in: bottle))`.
    6. Si el código de salida no es 0, llama a `BottleManager.delete` y lanza `SteamInstallError.setupFailed(exitCode:)`.
  - Si el paso 3 o el 4 fallan, también se borra el bottle.
- [ ] **Step 4:** `swift test`. Esperado: PASS, sin romper los tests anteriores.
- [ ] **Step 5: Commit** `feat: Steam actions — play, open, uninstall, close, install`.

---

### Task 7: Seguimiento de una partida

**Files:**
- Create: `Sources/UnboundCore/Launch/PlayTracker.swift`
- Test: `Tests/UnboundCoreTests/PlayTrackerTests.swift`

**Interfaces:**
- Consumes: `PlaySession` (Tarea 4).
- Produces:
  - `public struct PlayTracker: Sendable, Equatable`, con `static let openTimeout: TimeInterval = 60` y estas propiedades:
    - `private(set) var phase: PlayPhase`
    - `private(set) var panelVisible: Bool`
  - Sus métodos:
    - `mutating func start(itemID: String, at: Date)`
    - `mutating func dismissPanel()`
    - `mutating func observe(gameRunning: Bool, at: Date) -> PlayEvent?`
  - `public enum PlayPhase: Sendable, Equatable { case idle, opening(itemID: String, since: Date), playing(itemID: String, since: Date), failed(itemID: String) }`
  - `public enum PlayEvent: Sendable, Equatable { case started(itemID: String), ended(PlaySession), timedOut(itemID: String) }`

- [ ] **Step 1: Write the failing tests.**
  - `opensThenPlaysThenEnds`: `start`; `observe(false, +5s)` devuelve `nil`; `observe(true, +10s)` devuelve `.started`; `observe(false, +600s)` devuelve `.ended(PlaySession(start: +10s, end: +600s))`; y la fase vuelve a `.idle`.
  - `timesOutAfter60Seconds`: `observe(false, +61s)` devuelve `.timedOut` y la fase pasa a `.failed`.
  - `dismissKeepsWatching`: tras `dismissPanel()`, `panelVisible == false` y `observe(true, +20s)` sigue devolviendo `.started`.
  - `dismissedAndTimedOutGoesIdleSilently`: después de `dismissPanel()`, el tiempo agotado devuelve `nil` y la fase es `.idle`, para no sacar un panel de error que el jugador cerró.
- [ ] **Step 2:** `swift test --filter PlayTrackerTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** `swift test --filter PlayTrackerTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: track a game launch from opening to exit`.

---

### Task 8: Procesos: juego en marcha y entorno de Steam

Usa la señal elegida en la Tarea 1. Lo de abajo describe la señal de procesos. Si la Tarea 1 eligió el registro, `GameDetector` lee `RunningAppID` con `builtinSpec(["reg", "query", …])` y los tests cambian igual.

**Files:**
- Create: `Sources/UnboundCore/Process/ProcessSnapshot.swift`, `Sources/UnboundCore/Steam/GameDetector.swift`
- Test: `Tests/UnboundCoreTests/GameDetectorTests.swift`

**Interfaces:**
- Consumes: `SteamWindowsInstall`, `SteamApp` (Tarea 3).
- Produces:
  - `public struct ProcessSnapshot: Sendable, Equatable { pid: Int32; arguments: [String]; environment: [String: String] }`
  - `public protocol ProcessLister: Sendable { func snapshot() -> [ProcessSnapshot] }`
  - `public struct SystemProcessLister: ProcessLister`: `sysctl(KERN_PROC_ALL)` más `KERN_PROCARGS2` para cada PID del usuario actual. Los PIDs que no se pueden leer se omiten.
  - `public enum GameDetector` con:
    - `static func isRunning(installDirName: String, prefix: URL, in: [ProcessSnapshot]) -> Bool`
    - `static func steamEnvironment(prefix: URL, in: [ProcessSnapshot]) -> SteamEnvironmentStatus`
  - `public enum SteamEnvironmentStatus: Sendable, Equatable { case notRunning, unbound, foreign }`

- [ ] **Step 1: Write the failing tests**, con snapshots escritos a mano según el texto que apuntó la Tarea 1.
  - `detectsGameByInstallDir`: un proceso con `arguments[0] == "C:\\Program Files (x86)\\Steam\\steamapps\\common\\just volleyball\\just volleyball.exe"` y `WINEPREFIX` = prefix da `true`.
  - `matchesInstallDirCaseInsensitively`: `…\\Common\\Just Volleyball\\…` también da `true`.
  - `ignoresProcessesFromOtherPrefixes`: la misma línea con `WINEPREFIX` de CrossOver (`~/Library/Application Support/CrossOver/Bottles/Steam`) da `false`.
  - `doesNotMatchPrefixOfAnotherDir`: el `installdir` `"just"` no coincide con `…\\common\\just volleyball\\…`.
  - `steamWithMsyncIsUnbound`: un `steam.exe` con `WINEMSYNC=1` y el prefix correcto da `.unbound`; sin `WINEMSYNC` da `.foreign`; sin `steam.exe` da `.notRunning`.
  - `steamFromOtherPrefixIsIgnored`: el `steam.exe` de CrossOver da `.notRunning`.
- [ ] **Step 2:** `swift test --filter GameDetectorTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.**
  - Los prefijos se comparan normalizados: `standardizedFileURL` y sin distinguir mayúsculas, porque la ruta real apareció como `…/Unbound/bottles/…` en minúsculas.
  - La coincidencia del juego es `"\\steamapps\\common\\<installdir>\\"`, sin distinguir mayúsculas, sobre `arguments.joined(separator: " ")`.
  - `KERN_PROCARGS2` trae `argc` (Int32), la ruta del ejecutable, ceros de relleno, los `argc` argumentos y luego las variables `CLAVE=valor` hasta una cadena vacía.
- [ ] **Step 4:** `swift test --filter GameDetectorTests`. Esperado: PASS.
- [ ] **Step 5: Prueba real.** Añade un test `.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1")` que comprueba que `SystemProcessLister().snapshot()` incluye el PID del propio test con su `PATH`. Ejecuta `UNBOUND_INTEGRATION=1 swift test --filter GameDetectorTests`. Esperado: PASS.
- [ ] **Step 6: Commit** `feat: detect running games and how Steam was started`.

---

### Task 9: Vigilar cambios en Steam

**Files:**
- Create: `Sources/UnboundCore/Steam/DirectoryWatcher.swift`
- Test: `Tests/UnboundCoreTests/DirectoryWatcherTests.swift`

**Interfaces:**
- Produces: `public final class DirectoryWatcher: Sendable`, con:
  - `init(directories: [URL], latency: TimeInterval = 0.5)`
  - `func changes() -> AsyncStream<Void>`: un elemento por cada ráfaga de cambios.
  - Se detiene al cancelar la tarea que lo itera, con `onTermination`.

- [ ] **Step 1: Write the failing test** `emitsOnceForABurstOfWrites`: escribe 5 archivos seguidos en un directorio temporal. En 3 s llega al menos un elemento, y no más de 2.
- [ ] **Step 2:** `swift test --filter DirectoryWatcherTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.** Usa `FSEventStreamCreate` con `kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer`, una `DispatchQueue` propia y la latencia indicada. El estado mutable va protegido con `Mutex` de `Synchronization`.
- [ ] **Step 4:** `swift test --filter DirectoryWatcherTests`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: watch Steam folders for library changes`.

---

### Task 10: Motor de foco

**Files:**
- Create: `Sources/UnboundCore/Navigation/ConsoleAction.swift`, `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`, `Sources/UnboundCore/Navigation/StickRepeater.swift`
- Test: `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift`, `Tests/UnboundCoreTests/StickRepeaterTests.swift`

**Interfaces:**
- Produces:
  - `public enum ConsoleAction: Sendable, Equatable { case up, down, left, right, confirm, back, options, previousSection, nextSection, menu }`
  - `public enum ConsoleSection: Int, CaseIterable, Sendable { case home, games, add }`
  - `public enum RailEntry: Sendable, Equatable { case game(String), steam }`. La tarjeta `steam` dice "Abrir Steam" o "Instalar Steam" según `steamInstalled`.
  - `public enum HomeFocus: Sendable, Equatable { case rail(Int), play, more }`
  - `public enum PageFocus: Sendable, Equatable { case play, option(Int) }`. Las opciones, en orden, son `.favorite`, `.files` y `.uninstall`.
  - `public enum PageOption: Int, CaseIterable, Sendable { case favorite, files, uninstall }`
  - `public enum DialogKind: Sendable, Equatable` con estos casos:
    - `menu`
    - `antiCheat(itemID: String)`
    - `opening(itemID: String)`
    - `openFailed(itemID: String)`
    - `foreignSteam(itemID: String)`
    - `closeSteamWhileDownloading`
  - `public enum DialogOption: Sendable, Equatable` con los casos `openSteam`, `closeSteam`, `quit`, `playAnyway`, `cancel`, `back`, `restartSteam` y `closeAnyway`.
  - `public enum ConsoleCommand: Sendable, Equatable` con estos casos:
    - `play(String)`, `forcePlay(String)` (saltando la comprobación de Steam) y `restartSteamAndPlay(String)`
    - `toggleFavorite(String)`, `revealFiles(String)` y `uninstall(String)`
    - `openSteam`, `installSteam`, `closeSteam` y `quit`
    - `dismissOpening`
  - `public struct ConsoleNavigator: Sendable, Equatable` con estas propiedades:
    - `section: ConsoleSection`
    - `rail: [RailEntry]` y `homeFocus: HomeFocus`
    - `grid: [String]`, `gridIndex: Int` y `gridColumns: Int`
    - `page: OpenPage?`, con `public struct OpenPage: Sendable, Equatable { itemID: String; focus: PageFocus }`
    - `dialog: Dialog?`, con `public struct Dialog: Sendable, Equatable { kind: DialogKind; options: [DialogOption]; focused: Int }`
    - `steamInstalled: Bool` y `antiCheat: Set<String>`
  - Y estos métodos:
    - `mutating func update(rail: [RailEntry], grid: [String], antiCheat: Set<String>, steamInstalled: Bool)`
    - `mutating func setGridColumns(_ n: Int)`
    - `mutating func present(_ kind: DialogKind)`
    - `mutating func dismissDialog()`
    - `mutating func handle(_ action: ConsoleAction) -> ConsoleCommand?`
    - `var focusedItemID: String?`: el juego cuyo arte va de fondo.
  - `public struct StickRepeater: Sendable` con:
    - `init(deadzone: Float = 0.5, initialDelay: TimeInterval = 0.35, interval: TimeInterval = 0.12)`
    - `mutating func update(x: Float, y: Float, at time: TimeInterval) -> ConsoleAction?`

  Opciones de cada diálogo, en orden (el primero es el enfocado):

  | Diálogo | Opciones |
  |---|---|
  | `menu` | `[openSteam, closeSteam, quit]` |
  | `antiCheat` | `[playAnyway, cancel]` |
  | `opening` | `[back]` |
  | `openFailed` | `[openSteam, back]` |
  | `foreignSteam` | `[restartSteam, playAnyway]` |
  | `closeSteamWhileDownloading` | `[closeAnyway, cancel]` |

- [ ] **Step 1: Write the failing tests** (`ConsoleNavigatorTests`), con un raíl `[.game("a"), .game("b"), .game("c"), .steam]`.
  - `railMovesAndClamps`: `right` ×5 deja el foco en `.rail(3)`, y `left` ×5 en `.rail(0)`.
  - `confirmOnGamePlays`: devuelve `.play("a")`.
  - `confirmOnAntiCheatGameAsksFirst`: si `antiCheat` contiene `"a"`, `confirm` devuelve `nil` y abre el diálogo `antiCheat`; luego `confirm` devuelve `.forcePlay("a")` y cierra el diálogo.
  - `confirmOnSteamCard`: devuelve `.openSteam`, o `.installSteam` si `steamInstalled == false`.
  - `downGoesToButtonsUpReturns`: `down` lleva a `.play`; `right` a `.more`; `up` vuelve a `.rail(0)` (el mismo juego).
  - `downFromSteamCardDoesNothing`: en `.rail(3)`, `down` deja el foco igual.
  - `optionsOpensPageAndBackReturnsToSameGame`: en `.rail(1)`, `options` abre la página de `"b"` con foco en `.play`; `back` la cierra y el foco sigue en `.rail(1)`.
  - `confirmOnMoreOpensPage`: `.more` más `confirm` abre la página.
  - `pageNavigation`: `left` lleva a `.option(0)`; `down` ×3 a `.option(2)`; `right` a `.play`; `confirm` en `.option(1)` devuelve `.revealFiles("b")`.
  - `sectionsDontWrap`: `previousSection` en `home` se queda en `home`; `nextSection` ×3 termina en `add`.
  - `sectionsIgnoredWhilePageOrDialogOpen`.
  - `gridMovesByColumns`: con 7 elementos y 3 columnas, desde el índice 1, `down` lleva a 4 y `down` a 6 (se limita al último); `right` en el final de una fila no cambia de fila.
  - `menuDialog`: `menu` abre `[openSteam, closeSteam, quit]`; `down` ×2 y `confirm` devuelven `.quit`; `back` cierra el diálogo sin devolver comando.
  - `openingDialogBackDismisses`: con `present(.opening("a"))`, `back` o `confirm` devuelven `.dismissOpening` y cierran el diálogo.
  - `confirmWhileOpeningIsIgnored`: con el diálogo `opening` presente, las acciones distintas de `back`/`confirm` no devuelven comandos, y nunca hay un segundo `.play`.
  - `foreignSteamDialog`: `confirm` sobre `restartSteam` devuelve `.restartSteamAndPlay("a")`, y sobre `playAnyway` devuelve `.forcePlay("a")`.
  - `updateKeepsFocusOnSameItem`: en `.rail(1)` ("b"), si llega un raíl `[.game("z"), .game("a"), .game("b"), .steam]`, el foco pasa a `.rail(2)`.
  - `updateClampsWhenFocusedItemDisappears`: en `.rail(2)` ("c"), si llega `[.game("a"), .steam]`, el foco pasa a `.rail(1)`. Si la página de "c" estaba abierta, se cierra.
  - `emptyLibraryFocusesSteamCard`: con el raíl `[.steam]`, el foco es `.rail(0)`.
- [ ] **Step 2: Write the failing tests** (`StickRepeaterTests`).
  - `deadzoneIgnoresSmallValues`: `x` = 0.3 devuelve `nil`.
  - `firesOnceThenRepeats`: `x` = 1 en t = 0 da `.right`; en t = 0.2 da `nil`; en t = 0.36 da `.right`; en t = 0.40 da `nil`; en t = 0.49 da `.right`.
  - `dominantAxisWins`: `x` = 0.6, `y` = -0.9 da `.down`. El eje `y` positivo es arriba, como en GameController.
  - `releaseResets`: volver a 0 y empujar de nuevo dispara enseguida.
- [ ] **Step 3:** `swift test --filter ConsoleNavigatorTests && swift test --filter StickRepeaterTests`. Esperado: FAIL.
- [ ] **Step 4: Implement.** Las reglas salen de los tests. `focusedItemID` devuelve el juego de la página abierta, el de la cuadrícula en `games`, el del raíl en `home` (también con el foco en `.play`/`.more`) y `nil` en la tarjeta Steam.
- [ ] **Step 5:** Mismos comandos. Esperado: PASS.
- [ ] **Step 6: Commit** `feat: console focus engine and stick repeat`.

---

### Task 11: Iconos de Hugeicons y ajustes de la app

**Files:**
- Create: `scripts/export-hugeicons.mjs`, `App/Assets.xcassets/Contents.json` y un `App/Assets.xcassets/<nombre>.imageset/` por icono (con su `Contents.json` y su `.svg`).
- Modify: `packaging/THIRD_PARTY_LICENSES.md` (licencia MIT de Hugeicons y enlace a https://hugeicons.com) y `project.yml`. En `project.yml`, en los `settings` del target `Unbound`:
  - `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`
  - `SWIFT_APPROACHABLE_CONCURRENCY: YES`
  - `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS: YES`

**Interfaces:**
- Produces: imágenes plantilla con estos nombres de recurso:

  | Recurso | Icono de Hugeicons |
  |---|---|
  | `icon-store` | `ShoppingBag01Icon` |
  | `icon-star` | `StarIcon` |
  | `icon-folder` | `Folder01Icon` |
  | `icon-delete` | `Delete02Icon` |
  | `icon-settings` | `Settings01Icon` |
  | `icon-controller` | `GameController03Icon` |
  | `icon-more` | `MoreHorizontalIcon` |
  | `icon-alert` | `Alert02Icon` |
  | `icon-play` | `PlayIcon` |
  | `icon-download` | `Download01Icon` |
  | `icon-close` | `Cancel01Icon` |
  | `icon-quit` | `Logout01Icon` |

  Si alguna vista necesita otro icono, se añade con el mismo script, nunca a mano.

- [ ] **Step 1: Script.**
  - `node scripts/export-hugeicons.mjs <carpeta del paquete> App/Assets.xcassets`.
  - Lee `dist/esm/<Icono>.js` (un array de `[etiqueta, atributos]`) y escribe un SVG con `viewBox="0 0 24 24"`, `fill="none"` y los atributos de cada elemento tal cual, con `stroke` y `fill` reemplazados por `currentColor`.
  - Escribe `Contents.json` con `"preserves-vector-representation": true` y `"template-rendering-intent": "template"`.
  - Al principio, un comentario explica cómo descargar el paquete: `npm pack @hugeicons/core-free-icons` en un directorio temporal y descomprimir.
- [ ] **Step 2: Ejecutar** el script en el directorio de trabajo temporal. Abre un SVG generado con Quick Look (`qlmanage -p`) para comprobar que se dibuja.
- [ ] **Step 3: Compilar.** `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build | tail -1`. Esperado: `** BUILD SUCCEEDED **`. Si el modo `MainActor` por defecto da errores en `DevConsoleModel`/`DevConsoleView`, se arreglan quitando anotaciones `@MainActor` sobrantes.
- [ ] **Step 4: Commit** `build: Hugeicons asset catalog and app concurrency settings`.

---

### Task 12: Entrada: mando y teclado

Carga `write-swift` antes de empezar.

**Files:**
- Create: `App/Input/InputController.swift`, `App/Input/ButtonGlyph.swift`

**Interfaces:**
- Consumes: `ConsoleAction`, `StickRepeater` (Tarea 10).
- Produces:
  - `@Observable final class InputController` con:
    - `var onAction: (ConsoleAction) -> Void`
    - `private(set) var controllerConnected: Bool`
    - `func glyph(for action: ConsoleAction) -> ButtonGlyph`
    - `func keyboardAction(for press: KeyPress) -> ConsoleAction?`
  - `enum ButtonGlyph: Equatable { case symbol(String), key(String) }`

- [ ] **Step 1: Implement.**
  - Escucha `GCController.didConnectNotification` y `didDisconnectNotification`, y usa `GCController.current` sin escanear nada más.
  - Asigna `valueChangedHandler` (los manejadores llegan en la cola principal) a estos botones:

    | Botón | Acción |
    |---|---|
    | `buttonA` | `confirm` |
    | `buttonB` | `back` |
    | `buttonY` | `options` |
    | `leftShoulder` | `previousSection` |
    | `rightShoulder` | `nextSection` |
    | `buttonMenu` | `menu` |
    | cruceta | flechas |

  - El stick izquierdo pasa por `StickRepeater`, leído con un temporizador de 60 Hz **solo cuando el stick sale de la zona muerta**. Se para cuando vuelve a ella.
  - `GCController.shouldMonitorBackgroundEvents` se queda en `false`.
  - Los símbolos salen de `controller.physicalInputProfile.buttons[GCInputButtonA]?.sfSymbolsName` y equivalentes; si es `nil`, se usan los de Xbox (`a.circle`, …).
  - Sin mando, el teclado muestra `Enter`, `Esc`, `O`, `Q` y `E`, más un rótulo para las flechas.
  - Teclas:

    | Tecla | Acción |
    |---|---|
    | flechas | movimientos |
    | `return` y `space` | `confirm` |
    | `escape` | `back` |
    | `o` | `options` |
    | `q` | `previousSection` |
    | `e` | `nextSection` |

- [ ] **Step 2: Compilar** (comando de la Tarea 11). Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Commit** `feat: controller and keyboard input`.

---

### Task 13: Modelo de la consola y ventana

**Files:**
- Create: `App/Console/ConsoleModel.swift`, `App/Console/ConsoleRootView.swift`, `App/Console/TopBar.swift`, `App/Console/HintBar.swift`, `App/Console/ArtworkImage.swift`, `App/AppDelegate.swift`
- Modify: `App/UnboundApp.swift`

**Interfaces:**
- Consumes: todo `UnboundCore` de las Tareas 2 a 10 e `InputController` (Tarea 12).
- Produces:
  - `@Observable final class ConsoleModel`, con estas propiedades:
    - `items: [LibraryItem]`
    - `navigator: ConsoleNavigator`
    - `steam: SteamWindowsInstall?`
    - `installStep: SteamInstallStep?`
    - `errorText: String?`
    - `tracker: PlayTracker`
  - Y estos métodos:
    - `func start() async`: busca Steam, lee la biblioteca y empieza a vigilarla.
    - `func handle(_ action: ConsoleAction)`
    - `func perform(_ command: ConsoleCommand) async`
    - `func item(_ id: String) -> LibraryItem?`
    - `func artwork(_ kind: ArtworkKind, for item: LibraryItem) async -> URL?`
  - `ArtworkImage(kind:item:)`: una vista que pide la URL al modelo y decodifica la imagen fuera del hilo principal (`@concurrent`), con un fundido. Tiene una caché `NSCache` en memoria limitada a 40 imágenes.

- [ ] **Step 1: Implement.** Carga antes `tactile-design`, `emil-design-eng` y `apple-design`.
  - **Escena principal:** `Window("Unbound", id: "console")` con `ConsoleRootView`, tamaño por defecto 1280×800, mínimo 1024×640 y fondo `#0A0B0E`.
  - **Pantalla completa:** se guarda en `UserDefaults` (`console.fullScreen`) al entrar y salir, y se restaura al abrir con `NSWindow.toggleFullScreen`.
  - **Ventana de desarrollo:** `Window("Desarrollador", id: "dev")` con la `DevConsoleView` existente. Se abre desde un `CommandMenu("Desarrollador")` con la opción "Abrir ventana de desarrollo", nunca con el mando.
  - **`ConsoleRootView`:**
    - Muestra la sección actual (las vistas de las Tareas 14 y 15) con `TopBar` y `HintBar` encima.
    - Pasa `onKeyPress` a `InputController.keyboardAction`.
    - La barra superior tiene los tabs Inicio/Juegos/Añadir entre los glifos LB y RB, el icono `icon-controller` si hay mando y la hora.
    - `HintBar` muestra solo las acciones válidas para el foco actual, con el glifo del mando.
  - **Al leer la biblioteca:** `Library.compose`, y luego `navigator.update(rail: Library.homeRail(...).map { .game($0.id) } + [.steam], grid: Library.grid(...).map(\.id), …)`. Los cambios de `DirectoryWatcher` vuelven a leerla.
  - **Ocultarse y volver:** queda para la Tarea 16. Aquí `perform(.play)` solo llama a `SteamController.play`.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.**
  - Abre la app con `open` sobre el `.app` de DerivedData.
  - Esperado: la ventana de consola sin la vista de inicio todavía (un marcador), la barra superior con la hora y "Desarrollador → Abrir ventana de desarrollo" funcionando.
  - Cierra la app.
- [ ] **Step 4: Commit** `feat: console window, model and bars`.

---

### Task 14: Inicio

**Files:**
- Create: `App/Console/HomeView.swift`, `App/Console/GameRail.swift`, `App/Console/GameInfo.swift`, `App/Console/BackdropView.swift`

**Interfaces:**
- Consumes: `ConsoleModel`, `ArtworkImage`, `HomeFocus` y `RailEntry`.

- [ ] **Step 1: Implement según la maqueta `inicio-v3.html`** y la sección 6.1 del spec. Carga antes las tres guías de diseño.
  - **`BackdropView`:**
    - El fondo es `hero` a pantalla completa, recortado y centrado.
    - Encima van dos degradados de legibilidad: vertical (0,70 → 0,15 → 0,10 → 0,85 → opaco) y horizontal desde la izquierda (0,55 → 0 al 55 %). Se comprueba sobre el fondo amarillo liso de Just Volleyball.
    - Al cambiar de juego, fundido corto (alrededor de 250 ms, ease-out).
    - Si falta el fondo, un degradado radial con el color medio de la portada (`CIAreaAverage`). Si falta todo, un degradado neutro `#2A3442 → #0F1218`.
  - **`GameRail`:**
    - Portadas de 96×144 pt y la enfocada de 128×192 pt, con radio 10 pt, borde de 0,5 pt al 16 %, aro blanco de 3 pt y una sombra nítida.
    - La fila se desplaza para que el foco quede en la segunda posición en cuanto hay elementos anteriores.
    - A la derecha de la portada enfocada, bajo las demás, va una etiqueta "STEAM" más el nombre.
    - La etiqueta "Antitrampas" va arriba a la izquierda de la portada.
    - Si falta la portada, se genera una: el nombre en negrita abajo a la izquierda sobre un degradado con el color medio del fondo, o neutro si tampoco hay fondo.
    - La tarjeta Steam usa `icon-store` con "Abrir Steam" o "Instalar Steam".
  - **`GameInfo`:**
    - El logo, de 330 pt de ancho como máximo, o el nombre en 46 pt si no hay logo.
    - El botón "Jugar" en cápsula de 46 pt de alto (con material; blanco con texto oscuro cuando tiene el foco) y el botón redondo `icon-more`.
    - Tres datos en mayúsculas pequeñas: "Tiempo jugado" (`4 h 20 min`), "Última vez" (relativa: `hace 1 h`, `ayer`) y "En disco" (`ByteCountFormatter`).
    - El aviso de antitrampas con `icon-alert`.
  - **Movimiento:**
    - El foco cambia de tamaño en unos 180 ms con una curva ease-out, sin rebote. La pulsación hace `scale(0.97)`.
    - Con `accessibilityReduceMotion`, sin escalados ni desplazamientos animados; solo fundidos.
  - **Casos especiales:**
    - Sin juegos: "Instala juegos en Steam y aparecerán aquí" bajo la tarjeta Steam.
    - Sin Steam: solo la tarjeta "Instalar Steam".
  - **Ratón:** un clic enfoca; un clic en "Jugar" o un doble clic en una portada equivalen a `confirm`; el clic en "•••" equivale a `options`.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano con el bottle real.** Esperado:
  - Just Volleyball aparece con su portada, su logo, el fondo amarillo legible, 4 h 20 min (o más) y 279 MB.
  - Las flechas, Enter y la tecla O se comportan como en la maqueta.
  - Cierra la app.
- [ ] **Step 4: Commit** `feat: console home screen`.

---

### Task 15: Página del juego, Juegos y Añadir

**Files:**
- Create: `App/Console/GamePageView.swift`, `App/Console/GamesGridView.swift`, `App/Console/AddView.swift`

- [ ] **Step 1: Implement**, según el spec 6.2 a 6.4 y la maqueta (vista "página del juego"). Carga antes las tres guías.
  - **`GamePageView`:**
    - Un panel `#16181D` que ocupa el 62 % del ancho.
    - Dentro: "STEAM · WINDOWS", el nombre en 36 pt, los tres datos y la lista de opciones:

      | Icono | Texto | Subtítulo |
      |---|---|---|
      | `icon-star` | "Añadir a favoritos" o "Quitar de favoritos" | "Aparece primero en Inicio" |
      | `icon-folder` | "Ver archivos" | "Abre la carpeta del juego en Finder" |
      | `icon-delete` | "Desinstalar" | "Se hace a través de Steam" |

    - A la derecha, el fondo `hero` con un degradado hacia el panel.
    - Abajo a la derecha, el botón "Jugar" de 300×64 pt con `icon-play`.
    - Al abrir, una transición de unos 300 ms (el panel entra desde la izquierda y el fondo se funde); con movimiento reducido, solo el fundido.
  - **`GamesGridView`:**
    - Una cuadrícula de portadas de 2:3 y 150 pt de ancho, con el mismo aro.
    - Calcula las columnas a partir del ancho y llama a `navigator.setGridColumns`.
    - El fondo es el del juego enfocado, más oscuro (degradado completo al 0,85).
  - **`AddView`:** solo la tarjeta Steam, centrada.
  - **Comandos en `ConsoleModel.perform`:**
    - `toggleFavorite`: `LibraryState.toggleFavorite`, luego `save` y releer la biblioteca.
    - `revealFiles`: `NSWorkspace.shared.activateFileViewerSelecting([installDir])`.
    - `uninstall`: `SteamController.uninstall`.
    - `openSteam`: `SteamController.open`.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.** Esperado:
  - Con la tecla O y con "•••" se abre la página.
  - El favorito se guarda y sobrevive a reiniciar la app.
  - "Ver archivos" abre la carpeta `just volleyball`.
  - Q y E cambian de sección y la cuadrícula se recorre con las flechas.
  - **No** se pulsa "Desinstalar".
  - Cierra la app.
- [ ] **Step 4: Commit** `feat: game page, games grid and add section`.

---

### Task 16: Jugar: abrir, apartarse y volver

**Files:**
- Create: `App/Console/DialogView.swift`, `App/Console/PlaySession+App.swift`
- Modify: `App/Console/ConsoleModel.swift`

**Interfaces:**
- Consumes: `PlayTracker` (Tarea 7), `GameDetector` y `SystemProcessLister` (Tarea 8), `SteamController` (Tarea 6), `DialogKind` (Tarea 10).

- [ ] **Step 1: Implement**, según el spec 6.7.
  - **`perform(.play(id))`:**
    1. Toma un `snapshot()` y consulta `GameDetector.steamEnvironment`. Si da `.foreign`, llama a `navigator.present(.foreignSteam(itemID: id))` y termina.
    2. Si no, llama a `tracker.start` y `navigator.present(.opening(itemID: id))` **antes de cualquier `await`**, para que una segunda pulsación ya encuentre el diálogo, y después a `SteamController.play`.
  - **`.forcePlay`:** igual, pero sin el paso 1.
  - **`.restartSteamAndPlay`:**
    - Si `SteamLibraryReader.isDownloading()`, presenta primero `closeSteamWhileDownloading`. "Cerrar igualmente" continúa.
    - Luego `SteamController.close()` y `.forcePlay`.
  - **Vigilancia:**
    - Un único `Task` mientras la fase no es `.idle`.
    - Llama a `observe(gameRunning:at:)` cada 2 s en `.opening` y cada 5 s en `.playing`.
    - El `snapshot()` corre fuera del hilo principal (`@concurrent`).
  - **Eventos:**
    - `.started`: `dismissDialog()` y `NSApp.hide(nil)`.
    - `.ended(session)`:
      1. `state.record(session)` y `save`.
      2. Relee la biblioteca.
      3. `NSApp.unhide(nil)` y `NSApp.activate()`.
      4. Lleva el foco a ese juego: `update` conserva el id; si el juego ya no está en el raíl, el foco va al raíl.
    - `.timedOut`: `present(.openFailed(itemID:))`.
  - **`.dismissOpening`:** `tracker.dismissPanel()`.
  - **`DialogView`:**
    - Un panel centrado con material, radio 14 pt y borde de 0,5 pt.
    - Un título y una línea de texto por tipo:

      | Diálogo | Texto |
      |---|---|
      | `opening` | "Abriendo <juego>…", con indicador |
      | `openFailed` | "No se abrió <juego>" y "Puede que Steam esté actualizándose o necesite que inicies sesión." |
      | `antiCheat` | "<juego> parece usar antitrampas y probablemente no funcione en Mac." |
      | `foreignSteam` | "Steam se abrió sin la configuración de Unbound y los juegos irían peor." |
      | `menu` | "Unbound" |

    - Las opciones son botones en vertical con el mismo aro de foco y aparecen con un escalado de 0,96 a 1 y un fundido de unos 200 ms.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano con el dueño.**
  - Abre la app y pulsa Enter sobre Just Volleyball.
  - Esperado: "Abriendo…"; la app se oculta cuando aparece el juego; al cerrar el juego, la app vuelve con Just Volleyball enfocado y el tiempo jugado actualizado.
  - Con un mando, repite usando solo el mando.
  - Al terminar, `wineserver -k` y `pgrep` vacío (Global Constraints).
- [ ] **Step 4: Commit** `feat: play a game, step aside and come back`.

---

### Task 17: Instalar Steam, menú y salida

**Files:**
- Create: `App/Console/InstallSteamView.swift`
- Modify: `App/Console/ConsoleModel.swift`, `App/AppDelegate.swift`, `Sources/UnboundCore/AppPaths.swift`
- Test: `Tests/UnboundCoreTests/AppPathsTests.swift`

**Interfaces:**
- Produces: `public static func from(environment: [String: String]) -> AppPaths`. Con `UNBOUND_ROOT` usa esa raíz y, si no, la estándar. `AppPaths.standard` pasa a llamar a `from(environment: ProcessInfo.processInfo.environment)`.

- [ ] **Step 0: Test** `honorsUnboundRoot`: `AppPaths.from(environment: ["UNBOUND_ROOT": "/tmp/x"]).root.path == "/tmp/x"`, y sin la variable termina en `Application Support/Unbound`. Ejecuta `swift test --filter AppPathsTests` para verlo fallar, impleméntalo y verlo pasar.

- [ ] **Step 1: Implement**, según el spec 6.5, 6.5.1 y 6.6.
  - **`.installSteam`:**
    - Ejecuta `SteamInstaller.install`.
    - `InstallSteamView` cubre la ventana con una barra de progreso y textos por paso:

      | Paso | Texto |
      |---|---|
      | `preparing` | "Preparando…" |
      | `creatingBottle` | "Preparando Steam…" |
      | `downloadingSteam` | "Descargando Steam…" |
      | `installingSteam` | "Instalando Steam…" |

    - Si falla, muestra "No se pudo instalar Steam." con "Reintentar" y "Volver".
    - Si termina bien, `SteamController.open()` y relee la biblioteca.
  - **`menu`:** el diálogo `menu`.
    - `.closeSteam`: si está descargando, presenta `closeSteamWhileDownloading`; si no, llama a `close()`.
    - `.quit`: `NSApp.terminate(nil)`.
  - **`AppDelegate.applicationShouldTerminate`:**
    - Si Steam no está abierto (`steamEnvironment == .notRunning`), devuelve `.terminateNow`.
    - Si no está descargando:
      1. Devuelve `.terminateLater`.
      2. Ejecuta `SteamController.close()`.
      3. Llama a `reply(toApplicationShouldTerminate: true)`.
    - Si está descargando:
      1. Muestra la línea "Steam terminará de descargar y se cerrará solo." durante 2 s.
      2. Cierra las ventanas y pasa a `setActivationPolicy(.accessory)`.
      3. Comprueba `isDownloading()` cada 30 s. Cuando termina la descarga, llama a `close()` y `NSApp.terminate(nil)` con un indicador que evita repetir la pregunta.
      4. Devuelve `.terminateCancel`.
    - Si el jugador vuelve a abrir Unbound (`applicationShouldHandleReopen`), vuelve a `.regular` y reabre la ventana de consola.
  - **`applicationShouldTerminateAfterLastWindowClosed`:** devuelve `true` para la ventana de consola. Cerrar la ventana es como salir.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.**
  - Con Steam abierto y sin descargas: salir con ⌘Q. Esperado: no queda ningún proceso del bottle (`pgrep`).
  - Para la instalación: abre la app con `UNBOUND_ROOT` apuntando a un directorio temporal. Esperado: la tarjeta "Instalar Steam" instala Steam y abre su ventana de inicio de sesión.
  - Cierra todo, borra la raíz temporal y comprueba con `pgrep` que no queda nada.
- [ ] **Step 4: Commit** `feat: install Steam, Unbound menu and quit flow`.

---

### Task 18: Traducciones y prueba final

**Files:**
- Modify: `App/Localizable.xcstrings`, `README.md` (una línea: la fase 2 añade la biblioteca de consola) y `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md` (resultado de la fase 2).

- [ ] **Step 1: Traducciones.** Compila para que Xcode extraiga las cadenas. Revisa que todas las nuevas tengan traducción al inglés en `Localizable.xcstrings` y ninguna quede en `new` ni `needs_review`.
- [ ] **Step 2: Tests.** `swift test`. Esperado: todo en verde, incluidos los 30 tests de la fase 1.
- [ ] **Step 3: Criterio de éxito del spec, con el dueño:**
  1. Just Volleyball aparece en Inicio con su arte y sus datos.
  2. A lo abre, Unbound se aparta y vuelve al cerrarlo, con el juego enfocado.
  3. Desinstalar y reinstalar un juego pequeño gratuito en Steam lo hace desaparecer y aparecer sin reiniciar Unbound. El dueño elige el juego. Just Volleyball no se toca.
  4. Repetir los puntos 1 y 2 con el mando, si hay.
  5. Con el idioma del Mac en inglés, los textos salen en inglés.
- [ ] **Step 4: Limpieza.** `wineserver -k` y `pgrep -fl wine | grep -v CrossOver` vacío.
- [ ] **Step 5: Commit** `docs: phase 2 results` y `chore: English strings for the console UI`.
