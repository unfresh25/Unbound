# Unbound Fase 1: base y viabilidad — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tener el núcleo que descarga Wine, crea bottles y abre un .exe (por CLI y desde una ventana mínima), y con él decidir si Steam de Windows y Just Volleyball funcionan antes de construir la interfaz de consola.

**Architecture:** Paquete Swift `UnboundCore` (lógica sin interfaz y con tests) más un ejecutable `unbound` (CLI para las pruebas manuales). Encima va una app macOS mínima generada con XcodeGen que usa el mismo paquete. Todo proceso externo pasa por el protocolo `ProcessRunner`, así los tests usan un runner falso y solo las pruebas de integración tocan Wine de verdad.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, swift-argument-parser 1.5.x, CryptoKit, XcodeGen, Wine Staging 11.23 (compilación de Gcenx, x86_64 bajo Rosetta 2), DXVK-macOS 1.10.3 (Gcenx).

**Spec:** `docs/superpowers/specs/2026-12-09-unbound-design.md`. Este plan cubre la **fase 1** de la sección 9. Las fases 2 a 6 tendrán su propio plan cuando pase el punto de decisión de la Tarea 9.

## Global Constraints

- Apple Silicon, macOS 15 mínimo (`.macOS(.v15)` / `MACOSX_DEPLOYMENT_TARGET: "15.0"`).
- Swift 6 con concurrencia estricta (`swiftLanguageModes: [.v6]`).
- Licencia MIT para el código propio. No se copia código de Whisky (GPL-3).
- **D3DMetal nunca va dentro de la app ni se descarga por el usuario.** Ninguna tarea descarga el Game Porting Toolkit (tampoco el de Gcenx, que trae D3DMetal dentro).
- Runtimes en `~/Library/Application Support/Unbound/Runtimes/`, bottles en `~/Library/Application Support/Unbound/Bottles/<id>/`.
- Textos de interfaz en String Catalog (`Localizable.xcstrings`), con español e inglés.
- Wine es x86_64, así que **se necesita Rosetta 2** (dato nuevo que no estaba en el spec). La app lo comprueba y, si falta, lo explica con el comando `softwareupdate --install-rosetta --agree-to-license`.
- Hoy `xcode-select` apunta a las Command Line Tools. Todos los comandos de este plan van precedidos de `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (Xcode 27.2), para no tocar la configuración del sistema.
- Cambio respecto al spec 5.2: Gcenx ya no publica "wine-crossover". Uso **Wine Staging 11.23** de `Gcenx/macOS_Wine_builds` (LGPL), y la Tarea 9 decide si basta. El spec deja la versión de Wine al constructor (sección 11).

## Review Focus

1. **Descarga cortada o sin internet:** no puede quedar un runtime a medias que luego cuente como instalado. Reintentar tiene que funcionar. Lo cubre `installIsAtomicWhenExtractionFails` en la Tarea 3.
2. **Rutas con espacios y acentos** ("Wine Staging.app", "~/Juegos Ñ/Mi Juego.exe"): el lanzamiento no puede romperse. Lo cubre `specKeepsPathsWithSpacesAsSingleArguments` en la Tarea 6.
3. **`wineboot` que falla:** el bottle no queda registrado y el error llega al usuario. Lo cubre `createFailsAndCleansUpWhenWinebootFails` en la Tarea 5.
4. **Atributo de cuarentena en lo descargado:** Gatekeeper bloquearía los binarios de Wine. Lo cubre `installRemovesQuarantine` en la Tarea 3.
5. **Borrar un bottle con un juego abierto:** hay que matar sus procesos antes de borrar. Lo cubre `deleteKillsWineserverBeforeRemoving` en la Tarea 5.

---

### Task 1: Esqueleto del proyecto

**Files:**
- Create: `Package.swift`, `Sources/UnboundCore/UnboundCore.swift`, `Sources/unbound/Main.swift`, `Tests/UnboundCoreTests/SmokeTests.swift`
- Create: `project.yml` (XcodeGen), `App/UnboundApp.swift`, `App/Localizable.xcstrings`, `App/Info.plist`
- Create: `.gitignore` (`.build/`, `*.xcodeproj`, `DerivedData/`, `.swiftpm/`), `LICENSE` (MIT, "Copyright (c) 2026 Jorge Borja"), `README.md` (una línea de qué es + "en desarrollo")

**Interfaces:**
- Produces: target `UnboundCore` (library), target `unbound` (executable, depende de `UnboundCore` y `ArgumentParser`), target de app `Unbound` (bundle id `io.github.unbound.Unbound`) que enlaza el paquete local.

- [ ] **Step 1: Instalar XcodeGen**

Run: `brew install xcodegen && xcodegen --version`
Expected: imprime una versión (2.4x o superior).

- [ ] **Step 2: Escribir el test de humo**

```swift
import Testing
@testable import UnboundCore

@Test func versionIsSet() {
    #expect(UnboundCore.version == "0.1.0")
}
```

- [ ] **Step 3: Comprobar que falla**

Run: `swift test`
Expected: FAIL (no existe `UnboundCore`).

- [ ] **Step 4: Crear `Package.swift` y `public enum UnboundCore { public static let version = "0.1.0" }`**

`swift-tools-version: 6.0`, plataforma `.macOS(.v15)`, dependencia `https://github.com/apple/swift-argument-parser` `from: "1.5.0"`.

- [ ] **Step 5: Comprobar que pasa**

Run: `swift test`
Expected: PASS, 1 test.

- [ ] **Step 6: App mínima con XcodeGen**

En `project.yml`: un target `Unbound` (application, macOS 15.0, Swift 6, sin sandbox porque necesita lanzar Wine y escribir en Application Support, Hardened Runtime desactivado en Debug) con dependencia del paquete local `UnboundCore`. `UnboundApp.swift` abre una ventana con el texto localizado "Unbound".

Run: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build | tail -1`
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 7: Commit**

```bash
git add -A && git commit -m "chore: scaffold Swift package, CLI and app"
```

---

### Task 2: Rutas de la app y comprobación de Rosetta

**Files:**
- Create: `Sources/UnboundCore/AppPaths.swift`, `Sources/UnboundCore/SystemCheck.swift`
- Test: `Tests/UnboundCoreTests/AppPathsTests.swift`

**Interfaces:**
- Produces:
  - `public struct AppPaths: Sendable { public let root: URL; public init(root: URL); public static var standard: AppPaths; public var runtimes: URL; public var bottles: URL; public var logs: URL; public var downloads: URL; public func runtime(_ id: String) -> URL; public func bottle(_ id: String) -> URL; public func createDirectories() throws }`
  - `public enum SystemCheck { public static func rosettaInstalled() -> Bool }`

- [ ] **Step 1: Tests**

```swift
@Test func layoutUnderRoot() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let p = AppPaths(root: root)
    #expect(p.runtimes == root.appending(path: "Runtimes"))
    #expect(p.bottles == root.appending(path: "Bottles"))
    #expect(p.logs == root.appending(path: "Logs"))
    #expect(p.downloads == root.appending(path: "Downloads"))
    #expect(p.bottle("abc") == root.appending(path: "Bottles/abc"))
    try p.createDirectories()
    #expect(FileManager.default.fileExists(atPath: p.bottles.path))
}

@Test func standardRoot() {
    #expect(AppPaths.standard.root.path.hasSuffix("Library/Application Support/Unbound"))
}
```

- [ ] **Step 2: Comprobar que fallan**

Run: `swift test --filter AppPathsTests`
Expected: FAIL.

- [ ] **Step 3: Implementar `AppPaths` y `SystemCheck.rosettaInstalled()`**

`rosettaInstalled` ejecuta `/usr/bin/arch -x86_64 /usr/bin/true` y devuelve `exitCode == 0`.

- [ ] **Step 4: Comprobar que pasan**

Run: `swift test --filter AppPathsTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat(core): app paths and Rosetta check"
```

---

### Task 3: Ejecutar procesos e instalar runtimes

**Files:**
- Create: `Sources/UnboundCore/Process/ProcessRunner.swift`, `Sources/UnboundCore/Process/SystemProcessRunner.swift`
- Create: `Sources/UnboundCore/Runtime/RuntimeDescriptor.swift`, `Sources/UnboundCore/Runtime/Downloader.swift`, `Sources/UnboundCore/Runtime/RuntimeInstaller.swift`
- Test: `Tests/UnboundCoreTests/RuntimeInstallerTests.swift`, `Tests/UnboundCoreTests/Support/FakeProcessRunner.swift`, `Tests/UnboundCoreTests/Support/Fixtures.swift`

**Interfaces:**
- Consumes: `AppPaths` (Task 2).
- Produces:
  - `public struct ProcessSpec: Sendable, Equatable { public var executable: URL; public var arguments: [String]; public var environment: [String: String]; public var workingDirectory: URL?; public var logFile: URL? }`
  - `public struct ProcessResult: Sendable { public let exitCode: Int32; public let output: String }`
  - `public protocol RunningProcess: Sendable { var pid: Int32 { get }; func waitUntilExit() async -> Int32; func terminate() }`
  - `public protocol ProcessRunner: Sendable { func run(_ spec: ProcessSpec) async throws -> ProcessResult; func start(_ spec: ProcessSpec) throws -> any RunningProcess }`
  - `public struct SystemProcessRunner: ProcessRunner` (Foundation `Process`. `run` espera y junta stdout+stderr. `start` redirige a `logFile` si existe).
  - `public enum RuntimeKind: String, Codable, Sendable { case wine, dxvk }`
  - `public struct RuntimeDescriptor: Sendable, Codable, Equatable { public let id: String; public let kind: RuntimeKind; public let version: String; public let url: URL; public let sha256: String; public let rootSubpath: String }`. `rootSubpath` es la carpeta dentro del archivo que se considera la raíz instalada.
  - `public enum Runtimes { public static let wine: RuntimeDescriptor; public static let dxvk: RuntimeDescriptor }`
  - `public protocol Downloader: Sendable { func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws }`, más `public struct URLSessionDownloader: Downloader`
  - `public actor RuntimeInstaller { public init(paths: AppPaths, downloader: any Downloader, runner: any ProcessRunner); public func installedRoot(_ d: RuntimeDescriptor) -> URL?; public func install(_ d: RuntimeDescriptor, progress: @escaping @Sendable (Double) -> Void) async throws -> URL }`
  - `public enum RuntimeError: Error, Equatable { case checksumMismatch(expected: String, actual: String); case extractionFailed(exitCode: Int32); case missingRoot(String) }`

Valores fijados:
- `Runtimes.wine`: id `"wine-staging-11.23"`, url `https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.23/wine-staging-11.23-macos-x64.tar.xz`, sha256 `a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63`, `rootSubpath` es la ruta a la carpeta `wine` (la que contiene `bin/wine`), que se confirma en el Step 1.
- `Runtimes.dxvk`: id `"dxvk-macos-1.10.3"`, url `https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507-repack/dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz`, con sha256 y `rootSubpath` (la carpeta que contiene `x64/` y `x32/`) medidos en el Step 1.

Algoritmo de `install` (todo o nada):
1. Si `installedRoot(d) != nil`, devolverlo sin descargar.
2. Descargar a `paths.downloads/<archivo>`, calcular el SHA-256 con CryptoKit por bloques y, si no coincide, borrar y lanzar `checksumMismatch`.
3. Extraer con `/usr/bin/tar -xf <archivo> -C <tmp>` a `paths.runtimes/.<id>.partial-<uuid>`. Si falla, borrar tmp y lanzar `extractionFailed`.
4. Comprobar que `<tmp>/<rootSubpath>` existe. Si no, borrar y lanzar `missingRoot`.
5. `/usr/bin/xattr -dr com.apple.quarantine <tmp>`.
6. Escribir `<tmp>/.unbound-runtime.json` con el descriptor y `rename` atómico a `paths.runtime(id)`.
7. `installedRoot` devuelve `runtime(id)/<rootSubpath>` solo si existe `.unbound-runtime.json` con el mismo `id` y `sha256`.

- [ ] **Step 1: Medir los archivos reales**

Run: `cd "$(mktemp -d)" && curl -sLO <url wine> && tar -tf wine-staging-11.23-macos-x64.tar.xz | grep -m1 '/bin/wine$' && shasum -a 256 wine-staging-*.tar.xz`, y lo mismo para DXVK con `grep -m2 '/x64/d3d11.dll$\|/x32/d3d11.dll$'`.
Expected: la suma de Wine coincide con la fijada arriba. Apunta `rootSubpath` de los dos y la suma de DXVK en `Runtimes`.

- [ ] **Step 2: Tests (con `FakeDownloader`, que copia un fixture local, y el `SystemProcessRunner` real para tar/xattr)**

`Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"]) -> (url: URL, sha256: String)` crea un .tar.gz en un directorio temporal.

```swift
@Test func installsAndMarksRuntime() async throws {
    let (url, sha) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"])
    let d = RuntimeDescriptor(id: "w1", kind: .wine, version: "1", url: url, sha256: sha, rootSubpath: "pkg/wine")
    let inst = RuntimeInstaller(paths: .temp(), downloader: FakeDownloader(), runner: SystemProcessRunner())
    let root = try await inst.install(d) { _ in }
    #expect(FileManager.default.fileExists(atPath: root.appending(path: "bin/wine").path))
    #expect(await inst.installedRoot(d) == root)
}

@Test func rejectsChecksumMismatch() async throws {
    // mismo fixture, sha256 "00"; espera RuntimeError.checksumMismatch y que paths.runtime("w1") no exista
}

@Test func installIsAtomicWhenExtractionFails() async throws {
    // fixture con bytes que no son un tar pero con su sha correcto
    // espera RuntimeError.extractionFailed; installedRoot == nil; no queda ningún ".w1.partial-*" en runtimes
    // después, install con un fixture válido para el mismo id funciona
}

@Test func secondInstallDoesNotDownload() async throws {
    // FakeDownloader cuenta llamadas; dos installs -> 1 descarga
}

@Test func installRemovesQuarantine() async throws {
    // antes de install, aplicar xattr -w com.apple.quarantine "0081;0;Test;" al archivo del fixture
    // tras install, `xattr -p com.apple.quarantine <root>/bin/wine` sale con código distinto de 0
}
```

`AppPaths.temp()` y `WineInstallation.fake` (raíz `/fake/wine`) son extensiones que solo existen en `Tests/UnboundCoreTests/Support/`. `FakeProcessRunner` es una clase `@unchecked Sendable` con un lock, que guarda `specs: [ProcessSpec]` y devuelve sus `results` en orden.

- [ ] **Step 3: Comprobar que fallan**

Run: `swift test --filter RuntimeInstallerTests`
Expected: FAIL.

- [ ] **Step 4: Implementar `ProcessRunner`, `SystemProcessRunner`, `Downloader`, `URLSessionDownloader` (progreso con `URLSession.download` y su delegate) y `RuntimeInstaller` según el algoritmo**

- [ ] **Step 5: Comprobar que pasan**

Run: `swift test --filter RuntimeInstallerTests`
Expected: PASS, 5 tests.

- [ ] **Step 6: Commit**

```bash
git add -A && git commit -m "feat(core): process runner and atomic runtime installer"
```

---

### Task 4: Entorno de Wine y capa gráfica

**Files:**
- Create: `Sources/UnboundCore/Wine/WineInstallation.swift`, `Sources/UnboundCore/Wine/GraphicsBackend.swift`, `Sources/UnboundCore/Wine/WineEnvironment.swift`
- Test: `Tests/UnboundCoreTests/WineEnvironmentTests.swift`

**Interfaces:**
- Consumes: `RuntimeInstaller.installedRoot` (Task 3) para construir `WineInstallation`.
- Produces:
  - `public struct WineInstallation: Sendable, Equatable { public let root: URL; public init(root: URL); public var wine: URL /* root/bin/wine */; public var wineserver: URL /* root/bin/wineserver */ }`
  - `public enum GraphicsBackend: String, Codable, Sendable, CaseIterable { case automatic, d3dMetal, dxvk, wined3d; public func resolved(dxvkInstalled: Bool, d3dMetalAvailable: Bool) -> GraphicsBackend }`
  - `public enum WineEnvironment { public static func make(wine: WineInstallation, prefix: URL, backend: GraphicsBackend, base: [String: String]) -> [String: String] }` (recibe el backend ya resuelto)

Reglas:
- `resolved`: `.automatic` pasa a `.d3dMetal` si `d3dMetalAvailable`, si no a `.dxvk` si `dxvkInstalled`, y si no a `.wined3d`. `.dxvk` sin DXVK instalado cae a `.wined3d`. Los demás valores se quedan como están. En la fase 1, `d3dMetalAvailable` siempre es `false`.
- `make` parte de `base` y fija: `WINEPREFIX=<prefix.path>`, `WINEDEBUG=-all`, `WINEESYNC=1`, `PATH=<root>/bin:` seguido del `PATH` de base y `LANG` de base o `"es_ES.UTF-8"`. Con `.dxvk` añade `WINEDLLOVERRIDES="d3d9,d3d10core,d3d11,dxgi=n,b"` y `DXVK_ASYNC=1`. Con `.wined3d` añade `WINEDLLOVERRIDES="d3d9,d3d10core,d3d11,dxgi=b"`. No toca `.d3dMetal` (queda para la Tarea 9 y fases siguientes).

- [ ] **Step 1: Tests**

```swift
@Test func automaticPrefersDxvkWhenInstalled() {
    #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: true, d3dMetalAvailable: false) == .dxvk)
    #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: false, d3dMetalAvailable: false) == .wined3d)
    #expect(GraphicsBackend.dxvk.resolved(dxvkInstalled: false, d3dMetalAvailable: false) == .wined3d)
    #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: true, d3dMetalAvailable: true) == .d3dMetal)
}

@Test func dxvkEnvironment() {
    let w = WineInstallation(root: URL(filePath: "/R/Wine Staging.app/wine"))
    let env = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .dxvk, base: ["PATH": "/usr/bin"])
    #expect(env["WINEPREFIX"] == "/B/x")
    #expect(env["WINEDLLOVERRIDES"] == "d3d9,d3d10core,d3d11,dxgi=n,b")
    #expect(env["DXVK_ASYNC"] == "1")
    #expect(env["WINEESYNC"] == "1")
    #expect(env["PATH"] == "/R/Wine Staging.app/wine/bin:/usr/bin")
}

@Test func wined3dEnvironment() {
    // backend .wined3d -> WINEDLLOVERRIDES == "d3d9,d3d10core,d3d11,dxgi=b", DXVK_ASYNC == nil
}
```

- [ ] **Step 2: Comprobar que fallan.** Run: `swift test --filter WineEnvironmentTests`. Expected: FAIL.
- [ ] **Step 3: Implementar los tres tipos según las reglas.**
- [ ] **Step 4: Comprobar que pasan.** Run: `swift test --filter WineEnvironmentTests`. Expected: PASS.
- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat(core): wine environment and graphics backend resolution"
```

---

### Task 5: Bottles y DXVK

**Files:**
- Create: `Sources/UnboundCore/Bottles/Bottle.swift`, `Sources/UnboundCore/Bottles/BottleManager.swift`, `Sources/UnboundCore/Bottles/DXVKInstaller.swift`
- Test: `Tests/UnboundCoreTests/BottleManagerTests.swift`, `Tests/UnboundCoreTests/DXVKInstallerTests.swift`

**Interfaces:**
- Consumes: `AppPaths`, `ProcessRunner`/`ProcessSpec`, `WineInstallation`, `WineEnvironment`, `GraphicsBackend`.
- Produces:
  - `public struct Bottle: Codable, Sendable, Equatable, Identifiable { public let id: String; public var name: String; public let createdAt: Date; public var backend: GraphicsBackend; public var dxvkInstalled: Bool }`
  - `public actor BottleManager { public init(paths: AppPaths, wine: WineInstallation, runner: any ProcessRunner); public func create(name: String) async throws -> Bottle; public func list() throws -> [Bottle]; public func bottle(id: String) throws -> Bottle; public func save(_ b: Bottle) throws; public func killAll(in b: Bottle) async throws; public func delete(id: String) async throws }`
  - `public enum BottleError: Error, Equatable { case initFailed(exitCode: Int32, output: String); case notFound(String) }`
  - `public struct DXVKInstaller { public init(); public func install(dxvkRoot: URL, into prefix: URL) throws }`

Reglas:
- `create`: `id = UUID().uuidString.lowercased()`. Crea `paths.bottle(id)` y ejecuta `wine wineboot --init` con `WineEnvironment.make(..., backend: .wined3d, ...)` y `WINEDLLOVERRIDES="mscoree,mshtml="` (evita los diálogos de Mono y Gecko). Si sale con código distinto de 0, borra la carpeta y lanza `initFailed`. Si sale con 0, escribe `bottle.json` (ISO 8601) con `backend: .automatic` y `dxvkInstalled: false`.
- `list` lee los `bottle.json` de `paths.bottles`, ignora las carpetas sin él y ordena por `createdAt`.
- `killAll` ejecuta `wineserver -k` con el entorno del bottle e ignora el código de salida.
- `delete` llama a `killAll` y luego borra la carpeta. Si no existe, lanza `notFound`.
- `DXVKInstaller.install` copia `dxvkRoot/x64/*.dll` en `prefix/drive_c/windows/system32/` y `dxvkRoot/x32/*.dll` en `prefix/drive_c/windows/syswow64/`, sobrescribiendo lo que haya.

- [ ] **Step 1: Tests (`FakeProcessRunner` guarda cada `ProcessSpec` y devuelve resultados programados)**

```swift
@Test func createRunsWinebootAndPersists() async throws {
    let runner = FakeProcessRunner(results: [.init(exitCode: 0, output: "")])
    let paths = AppPaths.temp()
    let m = BottleManager(paths: paths, wine: .fake, runner: runner)
    let b = try await m.create(name: "Steam")
    #expect(runner.specs[0].arguments == ["wineboot", "--init"])
    #expect(runner.specs[0].environment["WINEPREFIX"] == paths.bottle(b.id).path)
    #expect(runner.specs[0].environment["WINEDLLOVERRIDES"] == "mscoree,mshtml=")
    #expect(try await m.list() == [b])
    #expect(b.backend == .automatic && b.dxvkInstalled == false)
}

@Test func createFailsAndCleansUpWhenWinebootFails() async throws {
    // runner devuelve exitCode 1, output "boom"
    // espera BottleError.initFailed(exitCode: 1, output: "boom"); list() vacía; paths.bottles sin subcarpetas
}

@Test func deleteKillsWineserverBeforeRemoving() async throws {
    // create y luego delete: el último spec tiene executable == wine.wineserver y arguments == ["-k"]; la carpeta ya no existe
}

@Test func deleteUnknownThrowsNotFound() async throws { /* BottleError.notFound("nope") */ }

@Test func dxvkCopiesBothArchitectures() throws {
    // fixture dxvkRoot con x64/d3d11.dll y x32/d3d11.dll; prefix temporal con system32 y syswow64
    // tras install existen prefix/drive_c/windows/system32/d3d11.dll y syswow64/d3d11.dll con el contenido de cada arquitectura
}
```

- [ ] **Step 2: Comprobar que fallan.** Run: `swift test --filter "BottleManagerTests|DXVKInstallerTests"`. Expected: FAIL.
- [ ] **Step 3: Implementar `Bottle`, `BottleManager` y `DXVKInstaller` según las reglas.**
- [ ] **Step 4: Comprobar que pasan.** Run: el mismo comando. Expected: PASS.
- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat(core): bottle manager and DXVK installer"
```

---

### Task 6: Launcher

**Files:**
- Create: `Sources/UnboundCore/Launch/Launcher.swift`
- Test: `Tests/UnboundCoreTests/LauncherTests.swift`

**Interfaces:**
- Consumes: `AppPaths`, `WineInstallation`, `WineEnvironment`, `GraphicsBackend.resolved`, `Bottle`, `ProcessRunner`.
- Produces: `public struct Launcher: Sendable { public init(paths: AppPaths, wine: WineInstallation, runner: any ProcessRunner, now: @escaping @Sendable () -> Date = Date.init); public func spec(for exe: URL, arguments: [String], in bottle: Bottle) -> ProcessSpec; public func launch(_ exe: URL, arguments: [String], in bottle: Bottle) throws -> any RunningProcess }`

Reglas de `spec`:
- `executable = wine.wine`, `arguments = [exe.path] + arguments`, sin pasar nunca por un shell.
- `workingDirectory = exe.deletingLastPathComponent()`.
- `environment = WineEnvironment.make(wine:, prefix: paths.bottle(bottle.id), backend: bottle.backend.resolved(dxvkInstalled: bottle.dxvkInstalled, d3dMetalAvailable: false), base: ProcessInfo.processInfo.environment)`.
- `logFile = paths.logs/<bottle.id>/<yyyyMMdd-HHmmss>-<nombre del exe sin extensión>.log`. `launch` crea la carpeta antes de llamar a `runner.start`.

- [ ] **Step 1: Tests**

```swift
@Test func specKeepsPathsWithSpacesAsSingleArguments() {
    let exe = URL(filePath: "/Users/x/Juegos Ñ/Mi Juego.exe")
    let s = launcher.spec(for: exe, arguments: ["-applaunch", "5037200"], in: bottle)
    #expect(s.executable == wine.wine)
    #expect(s.arguments == ["/Users/x/Juegos Ñ/Mi Juego.exe", "-applaunch", "5037200"])
    #expect(s.workingDirectory == URL(filePath: "/Users/x/Juegos Ñ"))
}

@Test func specUsesResolvedBackend() {
    // bottle.backend = .automatic, dxvkInstalled = true -> WINEDLLOVERRIDES de DXVK
    // dxvkInstalled = false -> WINEDLLOVERRIDES de wined3d
}

@Test func logFileNamedByDateAndExe() {
    // now fijo 2026-12-09 15:04:05 UTC (zona del formateador = UTC) -> logs/<id>/20261209-150405-Mi Juego.log
}
```

- [ ] **Step 2: Comprobar que fallan.** Run: `swift test --filter LauncherTests`. Expected: FAIL.
- [ ] **Step 3: Implementar `Launcher` según las reglas.**
- [ ] **Step 4: Comprobar que pasan.** Run: `swift test --filter LauncherTests`. Expected: PASS.
- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat(core): launcher"
```

---

### Task 7: CLI `unbound` y prueba de integración real

**Files:**
- Modify: `Sources/unbound/Main.swift`
- Create: `Sources/unbound/Commands/*.swift`
- Test: `Tests/UnboundCoreTests/IntegrationTests.swift`

**Interfaces:**
- Consumes: todo lo anterior, con `AppPaths.standard`, `SystemProcessRunner` y `URLSessionDownloader`.
- Produces: estos comandos (la Tarea 9 los usa tal cual):
  - `unbound check`: imprime `rosetta: ok|missing` y, para Wine y DXVK, `installed <ruta>` o `missing`.
  - `unbound runtime install`: instala Wine y DXVK con progreso en porcentaje. Si falta Rosetta, sale con código 2 e imprime el comando de instalación.
  - `unbound bottle create <nombre>`: imprime el id.
  - `unbound bottle list`: una línea por bottle con `id  nombre  backend  dxvk:yes|no`.
  - `unbound bottle delete <id>`
  - `unbound bottle set-backend <id> automatic|d3dMetal|dxvk|wined3d`
  - `unbound dxvk install <id>`: copia DXVK y marca `dxvkInstalled = true`.
  - `unbound run <id> <exe> [args...]`: lanza, imprime la ruta del log y espera a que termine (`--detach` para no esperar).
  - `unbound kill <id>`

- [ ] **Step 1: Test de integración (solo corre con `UNBOUND_INTEGRATION=1`)**

```swift
@Test(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"))
func realBottleBootsAndRunsCmd() async throws {
    // runtime real en un AppPaths temporal: install(Runtimes.wine); create(name: "it");
    // ejecuta `wine cmd /c echo hola` con el entorno del bottle -> output contiene "hola", exit 0
    // existe drive_c/windows/system32 dentro del bottle
}
```

- [ ] **Step 2: Comprobar que falla.** Run: `UNBOUND_INTEGRATION=1 swift test --filter IntegrationTests`. Expected: FAIL o error de compilación.
- [ ] **Step 3: Implementar los comandos con `AsyncParsableCommand`.**
- [ ] **Step 4: Comprobar que pasa.** Run: `UNBOUND_INTEGRATION=1 swift test --filter IntegrationTests` (descarga ~230 MB). Expected: PASS.
- [ ] **Step 5: Probar la CLI de verdad**

Run: `swift run unbound runtime install && swift run unbound bottle create Pruebas && swift run unbound run <id> "C:\\windows\\notepad.exe"` (sin espacios en la ruta Windows también vale `notepad`).
Expected: se abre el Bloc de notas de Wine y al cerrarlo el comando termina con 0.

- [ ] **Step 6: Commit**

```bash
git add -A && git commit -m "feat(cli): unbound command for runtime, bottles and launching"
```

---

### Task 8: Ventana mínima

**Files:**
- Modify: `App/UnboundApp.swift`, `App/Localizable.xcstrings`
- Create: `App/DevConsoleView.swift`, `App/DevConsoleModel.swift`

**Interfaces:**
- Consumes: `RuntimeInstaller`, `BottleManager`, `Launcher`, `DXVKInstaller`, `SystemCheck`.
- Produces: una ventana de desarrollo (no es la interfaz final) con:
  - Estado de Rosetta, Wine y DXVK, más un botón "Instalar" con barra de progreso.
  - Lista de bottles con su capa gráfica (selector) y los botones "Instalar DXVK" y "Borrar".
  - "Nuevo bottle…" (pide el nombre).
  - "Abrir .exe…" (`NSOpenPanel` filtrado a .exe/.msi) que lanza en el bottle seleccionado y muestra la ruta del log con un botón "Mostrar en Finder".
  - Errores en un `alert` con el mensaje de `RuntimeError`/`BottleError` en lenguaje simple.

`DevConsoleModel` es `@MainActor @Observable`. Todos los textos van en `Localizable.xcstrings` (es y en).

- [ ] **Step 1: Compilar**

Run: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound build | tail -1`
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 2: Verificación manual**

Abrir la app compilada. Con Wine ya instalado por la Tarea 7, el estado aparece como instalado. Crea el bottle "Ventana", abre `notepad.exe` desde `~/Library/Application Support/Unbound/Bottles/<id>/drive_c/windows/` y se abre el Bloc de notas. Al borrar el bottle desaparece de la lista y de disco.

- [ ] **Step 3: Commit**

```bash
git add -A && git commit -m "feat(app): minimal developer window"
```

---

### Task 9: Punto de decisión — Steam y Just Volleyball

Tarea manual. Se hace con la CLI de la Tarea 7. El resultado es un documento con evidencias y una decisión.

**Files:**
- Create: `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`

- [ ] **Step 1: Steam de Windows**

```bash
swift run unbound bottle create Steam            # -> <sid>
swift run unbound dxvk install <sid>
curl -L -o ~/Downloads/SteamSetup.exe https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe
swift run unbound run <sid> ~/Downloads/SteamSetup.exe
swift run unbound run <sid> "$HOME/Library/Application Support/Unbound/Bottles/<sid>/drive_c/Program Files (x86)/Steam/steam.exe"
```

Expected: Steam se instala, se actualiza, muestra el login y deja iniciar sesión (con Steam Guard). Si la ventana sale negra o vacía, vuelve a probar añadiendo `-cef-disable-gpu-compositing -cef-disable-sandbox` y, si sigue igual, `-cef-disable-gpu`. Anota qué flags hicieron falta.

- [ ] **Step 2: Just Volleyball**

En Steam: instalar la app 5037200. Después:
`swift run unbound run <sid> ".../Steam/steam.exe" -silent -applaunch 5037200`

Anota para cada capa (`set-backend <sid> dxvk` y `set-backend <sid> wined3d`): ¿abre?, FPS aproximados (`DXVK_HUD=fps` con DXVK), ¿responde el mando (Xbox/PS por USB y Bluetooth)?, ¿funciona una partida online?, ¿se cierra bien con `unbound kill`?

- [ ] **Step 3: Steam de Mac (Hollow Knight)**

Comprueba que existe `~/Library/Application Support/Steam/steamapps/appmanifest_367520.acf` y que `open steam://rungameid/367520` abre el juego. Esto confirma el camino de la sección 8.4 del spec.

- [ ] **Step 4: Investigar D3DMetal (sin publicar nada)**

Con el Game Porting Toolkit descargado a mano desde developer.apple.com: ¿se puede añadir `D3DMetal.framework` y `libd3dshared.dylib` a Wine Staging 11.23 y que funcione? Anota el resultado. Si solo funciona con el Wine del propio GPTK, anota qué haría falta para compilar ese Wine (código LGPL de `apple/homebrew-apple`) **sin** D3DMetal y que el usuario lo añada. Esto alimenta la fase 5 y no bloquea la decisión.

- [ ] **Step 5: Escribir el documento y decidir**

Una tabla de comprobaciones (Steam login, Steam tienda, descarga, Just Volleyball con wined3d, con DXVK, mando, online, cierre, Hollow Knight nativo, D3DMetal) con resultado y notas. Termina con una de estas decisiones:
- **Sigue:** Just Volleyball abre y se juega con mando y online con al menos una capa sin D3DMetal. Pasar al plan de la fase 2.
- **Probar otro Wine:** algo crítico falla. Lista de candidatos, en este orden: Wine Devel 11.23 de Gcenx, el Wine del GPTK compilado sin D3DMetal y los motores de Sikarugir/Kegworks. Repetir los Steps 1 y 2 con cada uno.
- **Bajar el listón:** solo si fallan todos. Proponer al dueño qué cambiar en el criterio de éxito.

- [ ] **Step 6: Commit**

```bash
git add docs/superpowers/spikes && git commit -m "docs: phase 1 viability results"
```
