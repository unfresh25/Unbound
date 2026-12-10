# Unbound Fase 3: diseño de biblioteca al estilo PS5 — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Inicio al estilo PS5 con pestañas de género y tráiler en reposo, página del juego con pestañas y logros reales, menú con Biblioteca, pistas de botones blancas y pantalla completa siempre. Todo sobre la biblioteca de Steam de la fase 2.

**Architecture:**
- Como en la fase 2, la lógica va en `UnboundCore`, sin SwiftUI, y se prueba con `swift test`:
  - lector binario KV y logros;
  - datos de la tienda (géneros, tráiler) con caché;
  - pestañas de género;
  - el motor de foco (`ConsoleNavigator`), reescrito para pestañas de género, la página con pestañas y la Biblioteca como pantalla;
  - el temporizador de reposo.
- La app solo conecta datos y vistas: `ConsoleModel`, las vistas SwiftUI, un envoltorio de `AVPlayerLayer` y los glifos de mando.

**Tech Stack:** Swift 6 (toolchain 6.4.2, modo de lenguaje 6), SwiftUI, AVFoundation (HLS), GameController, Swift Testing, XcodeGen, Hugeicons y la marca de Steam de Simple Icons.

**Spec:** `docs/superpowers/specs/2026-12-10-fase-3-diseno-biblioteca-design.md`. Maquetas aprobadas (locales, fuera de git; abrir con un navegador), en `.superpowers/brainstorm/41186-1796935301/content/`:
- `inicio-ps5.html` (opción vertical);
- `pagina-juego.html`;
- `pistas-botones.html`.

## Global Constraints

- **Plataforma:** Apple Silicon y macOS 15 mínimo. El paquete sigue en `swiftLanguageModes: [.v6]`, y la app con aislamiento por defecto en MainActor y concurrencia accesible.
- **Comandos:** todos van precedidos de `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
  - App: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build`.
  - Núcleo: `swift test`.
- **D3DMetal nunca va dentro de la app ni se descarga.** **Nunca se tocan procesos de CrossOver.app.** Toda prueba manual que arranque Wine termina con `wineserver -k` en el bottle usado y comprueba con `pgrep -fl wine | grep -v CrossOver` que no queda nada de Unbound.
- **Textos:** en `App/Localizable.xcstrings`, con español como base e inglés.
  - `xcodebuild` no sincroniza el catálogo. Las claves nuevas se sacan de los `.stringsdata` de DerivedData (`Build/Intermediates.noindex/Unbound.build/Debug/Unbound.build/Objects-normal/arm64/`) y se añaden a mano.
  - Se conserva el formato de Xcode: `" : "`, sangría de 2 y el orden de claves de primer nivel.
  - Sin términos técnicos en el camino normal.
- **Diseño:** antes de escribir o revisar cualquier vista o animación se cargan `tactile-design`, `emil-design-eng` y `apple-design`. Antes de escribir Swift se carga `write-swift`. Las vistas copian las maquetas aprobadas.
- **Iconos:**
  - de Hugeicons, como SVG plantilla en el catálogo;
  - **excepción:** la marca de Steam de Simple Icons (`simple-icons@13.21.0/icons/steam.svg`, CC0), anotada en `packaging/THIRD_PARTY_LICENSES.md`;
  - los botones del mando usan símbolos SF **rellenos**;
  - antes de usar un nombre de símbolo SF, se comprueba con `NSImage(systemSymbolName:)`. En la fase 2 un nombre inexistente dejó glifos vacíos.
- **Red:** solo endpoints públicos de Steam, sin SteamID ni nombre del usuario:
  - `store.steampowered.com/api/appdetails`;
  - `shared.akamai.steamstatic.com` (iconos de logros);
  - `video.akamai.steamstatic.com` (tráiler).
- **Archivos de Steam:** solo se leen, nunca se escriben.
- **Commits:** en inglés, terminados en `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Datos reales de prueba:**
  - Bottle: `c210b9bb-6bcf-4b3f-b5c9-e7fc92c1ebbe`. Steam en `drive_c/Program Files (x86)/Steam/`.
  - Estadísticas en `appcache/stats/`. `accountID` del dueño: `225302266`.
  - Just Volleyball `5037200`: tiene logros conseguidos con fecha.
  - Hollow Knight `367520`: 63 logros, archivo de usuario sin stats.
- **No se desinstala Just Volleyball** (decisión del dueño).

## Review Focus

1. **Sin internet, con la tienda caída o limitando peticiones:** Inicio se ve entero, con "Todos" como única pestaña si no hay copia guardada. Un juego que falla no frena a los demás. Lo cubren `refreshContinuesAfterAFailure` y `staleCacheIsUsedWhenOffline` (Tarea 3).
2. **Un archivo de estadísticas a medio escribir** (Steam lo guarda justo al cerrar el juego): la página no se cae y muestra "desconocido", no "0 %". Lo cubren `truncatedFileThrows` (Tarea 1) y `truncatedUserStatsIsUnknown` (Tarea 2).
3. **Los géneros llegan de la red mientras el jugador tiene un juego enfocado:** el foco no salta. Lo cubre `genresArrivingKeepFocusAndTab` (Tarea 5).
4. **Los logros cambian con la página abierta** (se recargan al volver de jugar, con otro número, o pasan a desconocidos): el foco nunca queda fuera de rango ni en una pestaña que ya no existe. Lo cubren `achievementFocusClampsWhenListShrinks` y `achievementsTabVanishesWhileOpen` (Tarea 6).
5. **Una entrada durante el tráiler:** lo corta al instante, y esa misma entrada hace lo suyo (mover el foco, abrir el menú). Lo cubre `inputStopsTrailerAndRestartsCount` (Tarea 7). La vista lo respeta en la Tarea 11.

---

### Task 1: Lector binario KV de Steam

**Files:**
- Create: `Sources/UnboundCore/Steam/BinaryKeyValues.swift`
- Create: `Tests/UnboundCoreTests/Support/BinaryKVWriter.swift` (codificador para fixtures)
- Test: `Tests/UnboundCoreTests/BinaryKeyValuesTests.swift`

**Interfaces:**
- Produces:
  - `public enum BinaryKVValue: Sendable, Equatable { case object(BinaryKVObject), string(String), int32(Int32), float(Float), uint64(UInt64) }`
  - `public struct BinaryKVObject: Sendable, Equatable`:
    - `public var entries: [(key: String, value: BinaryKVValue)]`, con `Equatable` escrito a mano;
    - `subscript(key: String) -> BinaryKVValue?` (sin distinguir mayúsculas);
    - `func object(_ key: String) -> BinaryKVObject?`;
    - `func string(_ key: String) -> String?`;
    - `func int(_ key: String) -> Int?` (acepta `int32` y `uint64`).
  - `public enum BinaryKVError: Error, Equatable { case truncated, unknownType(UInt8) }`
  - `public enum BinaryKV { public static func parse(_ data: Data) throws -> BinaryKVObject }`: lee entradas hasta el primer `0x08`.
  - Para las pruebas, `BinaryKVWriter.encode(_ object: BinaryKVObject) -> Data`.

- [ ] **Step 1: Write the failing tests.**
  - `parsesEveryType`: un objeto con cadena `"name"="CHARMED"`, int32 `-465534161`, float `1.5`, uint64 `76561198185567994` y un objeto anidado; se leen con los mismos valores.
  - `lookupIgnoresCase`: `obj.object("achievementtimes")` encuentra `AchievementTimes`.
  - `truncatedFileThrows`: los bytes de `parsesEveryType` sin los dos últimos lanzan `.truncated`.
  - `unknownTypeThrows`: un byte de tipo `0x05` lanza `.unknownType(5)`.
  - `parsesRealSchema` (opt-in con `UNBOUND_INTEGRATION=1`): `UserGameStatsSchema_367520.bin` del bottle real tiene `367520 → stats` con 63 entradas `bits` en total.
- [ ] **Step 2:** `swift test --filter BinaryKeyValuesTests`. Esperado: FAIL, no compila (`BinaryKV` no existe).
- [ ] **Step 3: Implement.**
  - Tipos: `0x00` objeto, `0x01` cadena terminada en cero (UTF-8), `0x02` int32 LE, `0x03` float32 LE, `0x07` uint64 LE, `0x08` fin.
  - Leer más allá del final lanza `.truncated`.
  - Recorrer con un índice sobre los bytes, sin copiar subrangos por entrada.
- [ ] **Step 4:** `swift test --filter BinaryKeyValuesTests`. Esperado: PASS (la prueba real se salta sin la variable).
- [ ] **Step 5: Commit** `feat: read Steam's binary KeyValues files`.

---

### Task 2: Logros desde los archivos de Steam

**Files:**
- Create: `Sources/UnboundCore/Steam/Achievements.swift`
- Modify: `Sources/UnboundCore/Steam/SteamLibraryReader.swift` (añadir `achievements`)
- Modify: `Sources/UnboundCore/AppPaths.swift` (añadir `achievementIcons`, `storeInfo`)
- Test: `Tests/UnboundCoreTests/AchievementsTests.swift`, `Tests/UnboundCoreTests/AppPathsTests.swift`

**Interfaces:**
- Consumes: `BinaryKV` (Tarea 1); `ArtworkFetcher` (fase 2).
- Produces:
  - `public struct Achievement: Sendable, Equatable, Identifiable`:
    - campos: `id: String` (nombre API), `name: String`, `description: String`, `hidden: Bool`, `icon: String`, `iconGray: String`, `isUnlocked: Bool`, `unlockedAt: Date?`.
  - `public struct AchievementProgress: Sendable, Equatable`:
    - `unlocked: Int`, `total: Int`;
    - `var percent: Int` (redondeado hacia abajo, 0 con total 0);
    - `init(_ list: [Achievement])`.
  - `public enum AchievementFilter: Int, CaseIterable, Sendable { case all, unlocked, locked }` con `func apply(_ list: [Achievement]) -> [Achievement]`.
  - `public enum AchievementReader`:
    - `public static func read(statsDir: URL, appID: Int, accountID: UInt64, languages: [String]) -> [Achievement]?`. Devuelve `nil` si falta el esquema o el archivo del usuario, o si cualquiera no se puede leer. Si no, la lista **en orden de pantalla**.
    - `public static func iconURL(appID: Int, file: String) -> URL`.
  - En `SteamLibraryReader`: `public func achievements(appID: Int, owner: UInt64?, languages: [String]) -> [Achievement]?`, que usa `install.root/appcache/stats` y `owner − steamID64Base`.
  - En `AppPaths`: `public var achievementIcons: URL` (`root/AchievementIcons`) y `public var storeInfo: URL` (`root/StoreInfo`).
  - `public struct AchievementIcons: Sendable`:
    - `init(cacheDir: URL, fetcher: any ArtworkFetcher)`;
    - `func local(appID: Int, file: String) -> URL?`;
    - `func resolve(appID: Int, file: String) async -> URL?`: la caché, y si falta, la descarga y la guarda en `cacheDir/<appid>/<file>`.

- [ ] **Step 1: Write the failing tests.** Fixtures escritos con `BinaryKVWriter`: un esquema con dos stats con `bits` (statID 1: bits 0, 1, 2; statID 3: bit 0) y un stat sin `bits` (statID 2, `type` 1).
  - `unlockedFollowsDataBits`: con `data` de stat 1 = `0b101` y fechas para los bits 0 y 2, los conseguidos son los bits 0 y 2, con su fecha.
  - `unlockedWithoutTimeHasNilDate`: bit en `data` pero sin entrada en `AchievementTimes`, así que `isUnlocked` y `unlockedAt == nil`.
  - `statsWithoutBitsAreIgnored`: el total es 4, no 5.
  - `displayOrderIsRecentFirstThenSchema`: conseguidos del más reciente al más antiguo (los sin fecha al final de los conseguidos); después los pendientes en orden de statID y bit numérico.
  - `hiddenFlagIsRead`: `display.hidden` como int32 `1` y como cadena `"1"` dan `hidden == true`; si falta, `false`.
  - `prefersRequestedLanguageThenEnglish`: con `languages: ["spanish"]`, el nombre sale de `spanish` si existe y de `english` si no.
  - `userFileWithoutStatsIsZeroUnlocked`: un archivo de usuario con solo `crc` y `PendingChanges` devuelve 4 logros, 0 conseguidos.
  - `missingUserFileIsUnknown` y `missingSchemaIsUnknown`: devuelven `nil`.
  - `truncatedUserStatsIsUnknown`: el archivo del usuario cortado devuelve `nil`.
  - `progressAndFilters`:
    - `AchievementProgress` de 1 de 3 es 33 %;
    - `.unlocked.apply` y `.locked.apply` separan la lista y conservan el orden.
  - `iconURLFormat`: `https://shared.akamai.steamstatic.com/community_assets/images/apps/367520/abc.jpg`.
  - `iconIsDownloadedOnceAndCached`: el fetcher falso se llama una vez; la segunda `resolve` sale de la caché.
  - `appPathsHaveNewFolders` (en `AppPathsTests`): `achievementIcons` y `storeInfo` cuelgan de `root`.
  - `readsRealAchievements` (opt-in): `achievements(appID: 5037200, owner: 76561198185567994, languages: ["spanish"])` no es `nil` y tiene al menos 1 conseguido con fecha de 2026.
- [ ] **Step 2:** `swift test --filter AchievementsTests`. Esperado: FAIL, no compila.
- [ ] **Step 3: Implement.**
  - **Archivos y formato:** spec 7.3.
    - Esquema: `UserGameStatsSchema_<appid>.bin` → `<appid>.stats.<statID>.bits.<bit>`, con `name`, `display.name.<idioma>`, `display.desc.<idioma>`, `display.hidden`, `display.icon` e `icon_gray`.
    - Usuario: `UserGameStats_<accountID>_<appid>.bin` → `cache.<statID>.data` (bits) y `AchievementTimes.<bit>` (Unix).
  - **`hidden`:** viene como int32 o cadena `"0"`/`"1"`; se aceptan las dos.
  - **Escritura de la caché de iconos:** atómica.
- [ ] **Step 4:** `swift test`. Esperado: PASS, toda la suite.
- [ ] **Step 5: Commit** `feat: read achievements from Steam's local stats`.

---

### Task 3: Datos de la tienda: géneros y tráiler, con caché

**Files:**
- Create: `Sources/UnboundCore/Steam/StoreInfo.swift`
- Create: `Tests/UnboundCoreTests/Fixtures/appdetails-5037200.json` (respuesta real recortada a `genres` y `movies`), registrado como recurso del target de pruebas en `Package.swift`
- Test: `Tests/UnboundCoreTests/StoreInfoTests.swift`

**Interfaces:**
- Consumes: `ArtworkFetcher` (fase 2, sirve para cualquier GET); `AppPaths.storeInfo` (Tarea 2).
- Produces:
  - `public struct Genre: Sendable, Equatable, Hashable, Codable { public var id: String; public var name: String }`
  - `public struct StoreInfo: Sendable, Equatable, Codable { public var genres: [Genre]; public var trailer: URL? }`
  - `public enum StoreInfoParser`:
    - `public static func parse(_ data: Data, appID: Int) throws -> StoreInfo?`;
    - devuelve `nil` con `success: false`;
    - el tráiler es el `hls_h264` del primer `movies` con `highlight: true` que lo tenga, o del primero que lo tenga.
  - `public enum StoreLanguage { public static func steam(for locale: Locale) -> String }`: `"spanish"` si el idioma es `es`; si no, `"english"`.
  - `public struct StoreInfoCache: Sendable`:
    - `init(dir: URL, now: @escaping @Sendable () -> Date = Date.init)`;
    - `static let maxAge: TimeInterval = 7 * 24 * 3600`;
    - `func load(appID: Int, language: String) -> (info: StoreInfo?, isFresh: Bool)?`: `nil` si nunca se guardó; `info == nil` si la tienda no tiene el juego;
    - `func save(_ info: StoreInfo?, appID: Int, language: String) throws`.
  - `public struct StoreInfoService: Sendable`:
    - `init(cache: StoreInfoCache, fetcher: any ArtworkFetcher, language: String)`;
    - `static func url(appID: Int, language: String) -> URL`;
    - `func cached(_ appIDs: [Int]) -> [Int: StoreInfo]`: cualquier copia, aunque esté caducada, sin red;
    - `func refresh(_ appIDs: [Int], onUpdate: @Sendable (Int, StoreInfo?) async -> Void) async`: en serie, solo los que no tienen copia vigente. Un error de red salta ese juego, sin guardar, y sigue.

- [ ] **Step 1: Write the failing tests.**
  - `parsesGenresAndHighlightedTrailer` con el fixture:
    - géneros `["1","4","23","18"]` con sus nombres;
    - `trailer` termina en `hls_264_master.m3u8` (con su `?t=`).
  - `trailerFallsBackToFirstWithHLS`: sin `highlight`, se usa el primero con `hls_h264`. Sin ninguno, `nil`.
  - `notInStoreIsNil`: `{"5":{"success":false}}` da `nil`.
  - `languageFromLocale`: `es_CO` da `spanish`; `en_US` y `fr_FR` dan `english`.
  - `urlFormat`: `https://store.steampowered.com/api/appdetails?appids=570&filters=genres,movies&l=spanish`.
  - `cacheFreshThenStale`: guardado y leído al momento da `isFresh`; con `now` + 8 días, `!isFresh` y la misma info. Otro idioma da `nil`.
  - `refreshSkipsFreshAndFetchesStale`: con un fetcher falso que cuenta, solo se piden los juegos sin copia vigente.
  - `refreshContinuesAfterAFailure`: el primer juego lanza un error y el segundo se guarda. Se llama `onUpdate` solo para el segundo.
  - `staleCacheIsUsedWhenOffline`: `cached` devuelve la copia caducada.
- [ ] **Step 2:** `swift test --filter StoreInfoTests`. Esperado: FAIL, no compila.
- [ ] **Step 3: Implement.**
  - Copia guardada en `dir/<idioma>/<appid>.json`, con `fetchedAt` e `info` opcional, escrita de forma atómica.
  - `refresh` es un bucle `for` con `await`, nunca en paralelo; la tienda limita a unas 200 peticiones cada 5 min.
- [ ] **Step 4:** `swift test`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: store genres and trailer with a 7-day cache`.

---

### Task 4: Pestañas de género

**Files:**
- Modify: `Sources/UnboundCore/Library/LibraryItem.swift`
- Test: `Tests/UnboundCoreTests/LibraryTests.swift`

**Interfaces:**
- Consumes: `Genre` (Tarea 3); `Library.homeRail` (fase 2).
- Produces:
  - `public struct HomeTab: Sendable, Equatable { public var genre: Genre?; public var games: [String] }`. `genre == nil` es "Todos".
  - `public static func homeTabs(_ items: [LibraryItem], genres: [Int: [Genre]], limit: Int = 10) -> [HomeTab]`, en `extension Library`. `genres` va por `appID`.

- [ ] **Step 1: Write the failing tests.**
  - `allTabComesFirstWithHomeRailOrder`: la primera pestaña tiene `genre == nil` y los ids de `homeRail(items, limit: 10)`.
  - `genresOnlyFromInstalledGamesSortedByCount`:
    - Acción en 3 juegos, Indie en 1 y Deportes en 1: el orden es Acción, Deportes, Indie (el empate va por nombre);
    - un género de un appid que no está instalado no aparece.
  - `eachTabFiltersAndKeepsOrderAndLimit`: con 12 juegos de Acción, la pestaña tiene 10, en el orden de `homeRail`.
  - `noGenresGivesOnlyAll`: `genres: [:]` da una sola pestaña.
  - `genreIdentityIsByID`: el mismo id con nombres distintos (dos idiomas) cuenta como un género.
- [ ] **Step 2:** `swift test --filter LibraryTests`. Esperado: FAIL, no compila.
- [ ] **Step 3: Implement** con la ordenación de `homeRail` y el conteo por `Genre.id`.
- [ ] **Step 4:** `swift test`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: genre tabs for home`.

---

### Task 5: Motor de foco I: Inicio con pestañas, Biblioteca y menú

**Files:**
- Modify: `Sources/UnboundCore/Navigation/ConsoleAction.swift`, `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`
- Test: `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift` (se reescriben las pruebas de secciones, la tarjeta Steam y los botones de Inicio; se conservan las de diálogos, antitrampas, cuadrícula y apertura)

**Interfaces:**
- Consumes: `HomeTab` (Tarea 4).
- Produces (cambia la API de la fase 2):
  - Se eliminan `ConsoleSection`, `RailEntry` y `HomeFocus`, y `select(_:)` y `focusHome(_:)`.
  - `public enum ConsoleScreen: Sendable, Equatable { case home, library }`.
  - `DialogOption` gana `.library` y `.installSteam`. El menú es:
    - con Steam: `[.library, .openSteam, .closeSteam, .quit]`;
    - sin Steam: `[.library, .installSteam, .quit]`.
  - `ConsoleNavigator`:
    - `public private(set) var screen: ConsoleScreen`;
    - `tabs: [HomeTab]`, `tabIndex: Int`, `railIndex: Int`;
    - `library: [String]`, `libraryIndex: Int`, `libraryColumns: Int`;
    - `page`, `dialog`, `steamInstalled`, `antiCheat`;
    - `public var homeGames: [String]` (los de la pestaña actual);
    - `public var focusedItemID: String?`.
  - `public mutating func update(tabs: [HomeTab], library: [String], antiCheat: Set<String>, steamInstalled: Bool)`.
  - `public mutating func focus(itemID: String)`:
    - cierra la página;
    - en Biblioteca enfoca allí;
    - en Inicio, en la pestaña actual si está; si no, en "Todos"; si no está en ninguna, no hace nada.
  - Clics:
    - `public mutating func selectTab(_ index: Int)`;
    - `public mutating func focusRail(_ index: Int)`;
    - `public mutating func focusLibrary(_ index: Int)`;
    - `setLibraryColumns(_:)` (antes `setGridColumns`).
  - `ConsoleCommand` sigue igual. `.installSteam` sale también de Inicio vacío sin Steam y del menú.

- [ ] **Step 1: Write the failing tests** (spec 6.1 y 6.3):
  - `startsOnFirstGameOfAll`.
  - `lbRbChangeTabToFirstGameWithoutWrapping`: RB pasa a la pestaña 1 con `railIndex` 0; LB en la 0 no hace nada; RB en la última no hace nada.
  - `genresArrivingKeepFocusAndTab`:
    - estando en "b" en Todos, un `update` con nuevas pestañas de género mantiene Todos y "b";
    - estando en la pestaña Acción, un `update` que la reordena mantiene Acción (por id) y el juego.
  - `vanishedTabFallsBackToAllWithSameGame`.
  - `confirmPlaysAndOptionsOpensPage`: A da `.play("a")`; Y abre la página de "a"; B no hace nada en Inicio.
  - `emptyHomeWithoutSteamInstalls`: sin juegos y sin Steam, A da `.installSteam`. Con Steam y sin juegos, A no hace nada.
  - `menuHasLibrary`: "+" abre el menú con las opciones de arriba según `steamInstalled`.
  - `libraryOptionOpensLibraryAndBackReturns`: elegir `.library` pone `screen == .library` sin comando; B vuelve a `.home`.
  - `libraryActions`: en Biblioteca, A da `.play`, Y abre la página y "+" abre el menú (spec 6.3: el menú se abre en cualquier pantalla sin panel).
  - `libraryGridMoves`: se conservan las pruebas de la cuadrícula de la fase 2 (columnas, última fila más corta), ahora sobre `library`.
  - `focusAfterPlayFromLibraryStaysInLibrary` y `focusAfterPlayFromOtherTabFallsBackToAll`.
  - `clicksFocusAndSelectTab`: `selectTab`, `focusRail` y `focusLibrary` mueven el foco y no hacen nada con un diálogo o una página abiertos.
- [ ] **Step 2:** `swift test --filter ConsoleNavigatorTests`. Esperado: FAIL, no compila.
- [ ] **Step 3: Implement.**
  - La pestaña se guarda por `genre?.id`, y el foco por id de juego. Se reutilizan la lógica de cuadrícula y la de diálogos.
  - La página (`OpenPage`) queda como en la fase 2 hasta la Tarea 6.
  - Compilar la app aún no es posible; la Tarea 8 la adapta.
- [ ] **Step 4:** `swift test`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: navigator with genre tabs, library screen and menu`.

---

### Task 6: Motor de foco II: página del juego con pestañas y logros

**Files:**
- Modify: `Sources/UnboundCore/Navigation/ConsoleAction.swift`, `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`
- Test: `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift`

**Interfaces:**
- Consumes: `AchievementFilter` (Tarea 2).
- Produces:
  - `public enum PageTab: Int, CaseIterable, Sendable { case play, achievements, manage }`.
  - `public enum PageFocus: Sendable, Equatable { case playButton, filter(AchievementFilter), achievement(Int), option(PageOption) }`. `achievement(i)` es el índice en la lista **filtrada**.
  - `public struct OpenPage: Sendable, Equatable { itemID, tab: PageTab, focus: PageFocus, filter: AchievementFilter }`.
  - `public var pageTabs: [PageTab]`: `[.play, .manage]`, o `[.play, .achievements, .manage]` si la página tiene logros.
  - `public mutating func setPageAchievements(itemID: String, unlocked: [Bool]?)`:
    - la lista de "conseguido" en orden de pantalla, o `nil` si es desconocido;
    - se ignora si `itemID` no es el de la página abierta.
  - `public mutating func focusPage(_ target: PageFocus)` (clic) y `public mutating func selectPageTab(_ tab: PageTab)` (clic).

- [ ] **Step 1: Write the failing tests** (spec 6.2, "Foco"):
  - `pageOpensOnPlayButtonInPlayTab`.
  - `playTabLeftDoesNothing`.
  - `achievementsTabNeedsAchievements`:
    - sin `setPageAchievements`, RB pasa de Jugar a Gestionar;
    - con `[true,false,true]`, pasa a Logros;
    - con `nil`, desaparece.
  - `tabSwitchKeepsPlayButtonOrGoesToFirstLeft`:
    - desde `playButton`, RB a Logros mantiene `playButton`;
    - con el foco a la izquierda en Gestionar, LB a Logros pone `filter(.all)`;
    - con el foco a la izquierda en Logros, LB a Jugar pone `playButton` (no hay nada a la izquierda) y RB a Gestionar pone `option(.favorite)`;
    - LB/RB no dan la vuelta.
  - `achievementGridMoves` con 5 logros y `.all`:
    - desde `filter(.all)`, ↓ da `achievement(0)`;
    - → desde `achievement(0)` da `achievement(1)`;
    - → desde `achievement(1)` da `playButton`, y ← vuelve a `achievement(1)`;
    - ↓ desde `achievement(3)` no hace nada (no hay 5);
    - ↑ desde `achievement(0)` da `filter(.all)`.
  - `filterRowMovesAndApplies`:
    - ← y → recorren los filtros, y → desde `.locked` da `playButton`;
    - A sobre `filter(.unlocked)` pone `filter = .unlocked` y el foco en `achievement(0)`;
    - con 0 conseguidos, el foco se queda en el filtro.
  - `manageOptionsAndCommands`: ↑/↓ recorren favorito, archivos y desinstalar; A da `.toggleFavorite`, `.revealFiles` y `.uninstall`; → va a `playButton`.
  - `playButtonConfirmPlays`, con el aviso de antitrampas si toca. B cierra la página.
  - `achievementFocusClampsWhenListShrinks`: en `achievement(4)`, un `setPageAchievements` con 2 logros deja `achievement(1)`.
  - `achievementsTabVanishesWhileOpen`: estando en Logros, `setPageAchievements(nil)` lleva a la pestaña Jugar con `playButton`.
  - `staleAchievementsForOtherGameIgnored`.
- [ ] **Step 2:** `swift test --filter ConsoleNavigatorTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.**
  - Dos columnas fijas: fila `i / 2`, columna `i % 2`.
  - El último foco de la izquierda se guarda en `OpenPage` para volver con ← desde `playButton`.
- [ ] **Step 4:** `swift test`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: game page tabs and achievement focus`.

---

### Task 7: Temporizador de reposo

**Files:**
- Create: `Sources/UnboundCore/Navigation/IdleTimer.swift`
- Test: `Tests/UnboundCoreTests/IdleTimerTests.swift`

**Interfaces:**
- Produces: `public struct IdleTimer: Sendable, Equatable` con:
  - `public static let delay: TimeInterval = 30`;
  - `public init(now: Date)`;
  - `public private(set) var isPlaying: Bool`;
  - `public mutating func noteInput(at: Date)`: para el tráiler y reinicia la cuenta;
  - `public mutating func trailerEnded(at: Date)`: lo mismo que una entrada;
  - `public mutating func tick(at: Date, eligible: Bool) -> Bool`: devuelve `true` justo cuando empieza a reproducirse. Si deja de ser elegible, para el tráiler y reinicia la cuenta.

- [ ] **Step 1: Write the failing tests.**
  - `startsAfterExactly30s`: con 29,9 s, `false`; con 30 s, `true` y `isPlaying`.
  - `inputStopsTrailerAndRestartsCount`: tras empezar, `noteInput` deja `!isPlaying`, y hacen falta otros 30 s.
  - `notEligibleNeverStartsAndResets`: 40 s con `eligible: false` no empieza; al volver a ser elegible, cuenta desde ese momento.
  - `trailerEndedRestartsCount`.
- [ ] **Step 2:** `swift test --filter IdleTimerTests`. Esperado: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** `swift test`. Esperado: PASS.
- [ ] **Step 5: Commit** `feat: idle timer for the home trailer`.

---

### Task 8: Modelo: tienda, pestañas y logros conectados

**Files:**
- Modify: `App/Console/ConsoleModel.swift`, `App/Console/ConsoleRootView.swift` (lo justo para compilar con la nueva API), `App/Console/HintBar.swift` (idem)
- Delete: `App/Console/AddView.swift`, `App/Console/TopBar.swift` (secciones). La barra nueva llega en la Tarea 10.

**Interfaces:**
- Consumes: Tareas 2–7.
- Produces, en `ConsoleModel`:
  - `private(set) var storeInfo: [Int: StoreInfo]`;
  - `private(set) var pageAchievements: [Achievement]?` (para la página abierta);
  - `func achievementIcon(_ a: Achievement, for item: LibraryItem) async -> URL?`;
  - `var progress: AchievementProgress?` (de `pageAchievements`).

- [ ] **Step 1: Implement.**
  - **Al empezar y al recargar:**
    - `storeInfo = service.cached(appIDs)`;
    - `navigator.update(tabs: Library.homeTabs(items, genres: storeInfo.mapValues(\.genres)), library: Library.grid(items).map(\.id), …)`.
  - **Refresco de la tienda:** después, una sola tarea `service.refresh(appIDs)` que en cada `onUpdate` guarda el resultado y vuelve a calcular las pestañas, en el actor principal.
    - Se lanza de nuevo solo al recargar la biblioteca si hay juegos sin copia.
    - El idioma sale de `StoreLanguage.steam(for: .current)`.
  - **Logros:** cuando cambia el juego de la página abierta (se compara después de cada `handle` y de cada clic), se leen con una función `@concurrent`.
    - Idiomas: `["spanish","latam"]` si la app está en español; si no, `["english"]`.
    - Después: `pageAchievements = list` y `navigator.setPageAchievements(itemID:unlocked: list?.map(\.isUnlocked))`.
    - Se vuelven a leer en la segunda recarga tras `.ended` si la página de ese juego está abierta.
  - Adaptar `ConsoleRootView` y `HintBar` a `screen`/`tabs`, sin diseño nuevo, solo para compilar.
- [ ] **Step 2: Compilar la app.** Esperado: `BUILD SUCCEEDED` sin avisos nuevos.
- [ ] **Step 3:** `swift test`. Esperado: PASS.
- [ ] **Step 4: Commit** `feat: wire store info, genre tabs and achievements into the model`.

---

### Task 9: Pistas de botones blancas con forma de mando

**Files:**
- Modify: `App/Input/InputController.swift`, `App/Input/ButtonGlyph.swift`, `App/Console/HintBar.swift`

**Interfaces:**
- Produces: `InputController.glyph(for:)` devuelve siempre símbolos **rellenos**:
  - el `sfSymbolsName` de GameController con `.fill`, si existe;
  - la tabla HID de la fase 2 con `.fill`;
  - el respaldo de hombros `lb/rb.rectangle.roundedbottom.fill`.
  - Todos los nombres están comprobados en este Mac: `a/b/x/y.circle.fill`, `xmark/circle/square/triangle.circle.fill`, `plus.circle.fill`, `line.3.horizontal.circle.fill`, `l/r/lb/rb/l1/r1.rectangle.roundedbottom.fill`.

- [ ] **Step 1: Implement** según `pistas-botones.html` y la spec 6.4.
  - `ButtonGlyphView`:
    - símbolo blanco (`.foregroundStyle(.white)`, sin `hierarchical`), de 18 pt;
    - teclas como tecla blanca rellena (radio 5, sombra interior inferior) con texto `#0A0B0E`.
  - **Etiquetas:** 11 pt, semibold, mayúsculas, con tracking de 0,07 em, en blanco.
  - **Reglas de `HintBar`:**
    - Inicio con juego: Menú · Detalles · Jugar;
    - Inicio vacío sin Steam: Instalar Steam;
    - Inicio vacío con Steam: Menú;
    - Biblioteca: Atrás · Detalles · Jugar;
    - página: Volver más la acción de A según el foco ("Jugar" en `playButton`, "Filtrar" en un filtro, "Elegir" en una opción, ninguna sobre un logro);
    - diálogos como en la fase 2.
  - Una función `filledSymbol(_ name: String) -> String` que comprueba con `NSImage(systemSymbolName:)` y cae al nombre sin `.fill`.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano con el mando del dueño** (Rock Candy, HID) y sin mando. Esperado: b · x · + blancos y rellenos; teclas Enter · O · M blancas.
- [ ] **Step 4: Commit** `feat: white filled controller glyphs in the hint bar`.

---

### Task 10: Inicio al estilo PS5

**Files:**
- Modify: `App/Console/HomeView.swift`, `App/Console/GameRail.swift`, `App/Console/BackdropView.swift`, `App/Console/ConsoleRootView.swift`
- Create: `App/Console/GenreTabs.swift`, `App/Console/ConsoleTopBar.swift` (hora e icono de mando), `App/Assets.xcassets/store-steam.imageset/` (SVG plantilla de Simple Icons)
- Modify: `App/Console/GameInfo.swift` (quitar de Inicio "Jugar"/"•••"; conservar `GameStats`, `StatFormat` y `AntiCheatWarning` para la página)
- Modify: `App/Console/GameRail.swift` también pierde `SteamCard` (ya no hay tarjeta Steam en la fila)
- Modify: `packaging/THIRD_PARTY_LICENSES.md`

**Interfaces:**
- Consumes: `navigator.tabs/tabIndex/homeGames/railIndex`, `selectTab`, `focusRail`.

- [ ] **Step 1: Implement según `inicio-ps5.html`** y la spec 6.1. Carga antes las tres guías de diseño.
  - **Fondo:** `BackdropView` con el héroe del juego enfocado, sin cambios de la fase 2.
  - **Barra superior:** la hora (13 pt) a la izquierda y el icono de mando a la derecha.
  - **`GenreTabs`:**
    - bajo la barra, en x ≈ 118 pt;
    - las pistas LB/RB rellenas en los extremos;
    - texto 12 pt bold en mayúsculas con tracking de 0,06 em;
    - la pestaña elegida con un aro de 1,5 pt `#4AA3FF` en cápsula;
    - "Todos" para `genre == nil`;
    - si no caben, se recortan a la derecha y desplazan su contenido para que la elegida se vea.
  - **Fila:**
    - portadas de 104×156 pt y la enfocada de 132×198 pt, con radio 6 y aro blanco de 3 pt;
    - alineadas abajo, a 120 pt del borde inferior;
    - la enfocada en segunda posición (como `inicio-ps5.html`: la anterior asoma);
    - bajo la enfocada, `store-steam` (16 pt, blanco) y el nombre (13 pt semibold).
  - **Estados vacíos:**
    - sin Steam: "Steam no está instalado" centrado;
    - con Steam y sin juegos: "Instala juegos en Steam y aparecerán aquí".
  - **Movimiento:**
    - foco de 200 ms con la curva `cubic-bezier(.23,1,.32,1)`;
    - con `accessibilityReduceMotion`, solo fundidos;
    - el cambio de pestaña no anima la fila; la sustituye con un fundido corto.
  - **Ratón:** un clic en una pestaña la elige; un clic en una portada la enfoca; un doble clic equivale a `confirm`.
  - **Licencias:** se añade a `packaging/THIRD_PARTY_LICENSES.md` la entrada "Steam logo — Simple Icons (CC0 1.0); trademark of Valve Corporation, used only to identify the game's store".
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano con el bottle real.** Esperado:
  - géneros reales (la primera vez tras unos segundos, sin que el foco salte);
  - LB/RB;
  - el logo de Steam bajo la portada enfocada;
  - B no hace nada.
- [ ] **Step 4: Commit** `feat: PS5-style home with genre tabs`.

---

### Task 11: Tráiler en reposo

**Files:**
- Create: `App/Console/TrailerView.swift`
- Modify: `App/Console/ConsoleModel.swift`, `App/Console/HomeView.swift`, `App/Console/ConsoleRootView.swift`

**Interfaces:**
- Consumes: `IdleTimer` (Tarea 7) y `storeInfo[appID]?.trailer` (Tarea 8).
- Produces:
  - `struct TrailerView: NSViewRepresentable`, con `url: URL`, `onReady: () -> Void` y `onEnd: () -> Void`;
  - en `ConsoleModel`: `private(set) var trailerURL: URL?` (no nil mientras se reproduce) y `func noteInput()`.

- [ ] **Step 1: Implement.**
  - **`TrailerView`:**
    - `AVPlayerLayer` con `videoGravity = .resizeAspectFill`, sobre un `AVPlayer` con `isMuted = true` y sin bucle;
    - `onReady` cuando `isReadyForDisplay` pasa a true, y solo entonces se funde (400 ms);
    - `onEnd` con `AVPlayerItemDidPlayToEndTime`;
    - un error del ítem equivale a `onEnd`, sin mostrar nada;
    - al desaparecer: `pause()` y `replaceCurrentItem(with: nil)`.
  - **`ConsoleModel`:**
    - `noteInput()` se llama en `handle(_:)`, en cada clic y en `.onContinuousHover` sobre la ventana;
    - una tarea que hace `tick` cada segundo, solo mientras Unbound está activo. Se para con `didResignActive` y vuelve con `didBecomeActive`;
    - `eligible` = `screen == .home && page == nil && dialog == nil && focusedItemID != nil && NSApp.isActive && !tracker.isWatching && trailer != nil`.
  - **`HomeView`:** el tráiler va sobre el arte y bajo los degradados, la fila, las pestañas y las pistas. Al parar, el arte vuelve con un fundido de 200 ms.
  - **La entrada que corta el tráiler también actúa:** `noteInput` va antes de `navigator.handle`, no lo sustituye.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.** Esperado:
  - quieto sobre Just Volleyball, a los 30 s aparece su tráiler sin sonido;
  - una flecha lo corta y mueve el foco;
  - con un panel abierto o la app en segundo plano no empieza;
  - sin red, nada cambia.
- [ ] **Step 4: Commit** `feat: muted trailer after 30 s idle on home`.

---

### Task 12: Página del juego con pestañas y logros

**Files:**
- Modify: `App/Console/GamePageView.swift`
- Create: `App/Console/AchievementViews.swift` (fila, icono con caché y barra de progreso)

**Interfaces:**
- Consumes: `navigator.page/pageTabs`, `focusPage`, `selectPageTab`, `model.pageAchievements`, `model.progress`, `model.achievementIcon` (Tarea 8), y `GameStats`/`StatFormat` (fase 2).

- [ ] **Step 1: Implement según `pagina-juego.html`** y la spec 6.2. Carga antes las tres guías de diseño.
  - **Columna izquierda (64 %, `#15171C`):**
    - la hora;
    - pestañas como `GenreTabs` (Jugar · Logros · Gestionar), con el mismo componente;
    - `store-steam` con "STEAM" en mayúsculas, 12 pt;
    - el nombre en 38 pt extrabold.
  - **Jugar:**
    - tres cifras de 30 pt (Jugado, En disco, Última vez) con etiqueta de 10,5 pt en mayúsculas;
    - "Últimos logros": las 3 filas más recientes conseguidas; sin ninguna conseguida, la sección no se muestra.
  - **Logros:**
    - filtros en cápsula con su número;
    - `LazyVGrid` de dos columnas con un `ScrollViewReader` que lleva el foco a la vista;
    - filas con icono de 52 pt (radio 6), nombre de 15 pt bold, descripción de 12,5 pt atenuada y la fecha a la derecha;
    - pendientes: `iconGray` y nombre atenuado;
    - ocultos sin conseguir: "Logro oculto", sin descripción, con un icono neutro de Hugeicons: añadir `"icon-lock"` al mapa de `scripts/export-hugeicons.mjs` (el candado del paquete, p. ej. `SquareLock02Icon`; comprobar que existe) y ejecutarlo;
    - el foco de cada logro es un aro blanco de 2 pt.
  - **Gestionar:** tres filas de 340 pt de ancho; Desinstalar en `#FF8A80`.
  - **Columna derecha (36 %):**
    - el héroe recortado al centro-derecha, con un degradado hacia el panel y hacia abajo;
    - "LOGROS · N DE M" y el porcentaje sobre la barra (4 pt, relleno `#4AA3FF`), solo si `progress != nil`;
    - "JUGAR" en un recuadro con borde blanco de 2 pt y el disco de reproducción;
    - el foco en `playButton` rellena el recuadro de blanco con texto oscuro.
  - **Fechas:**
    - menos de 7 días: `RelativeDateTimeFormatter` (`.named`), p. ej. "hace 3 días";
    - más: `Date.FormatStyle` con día y mes abreviado ("12 nov").
  - **Ratón:** clic en una pestaña, un filtro, un logro o una opción equivale a `selectPageTab`/`focusPage`; doble clic, a `confirm`.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.** Esperado:
  - Just Volleyball muestra sus logros reales (número y fechas, que coinciden con el Steam del dueño) y el porcentaje;
  - Hollow Knight muestra 0 de 63, todos pendientes;
  - un juego sin archivo de usuario no tiene barra ni pestaña Logros;
  - LB/RB y la cuadrícula se mueven como en la Tarea 6.
- [ ] **Step 4: Commit** `feat: game page with tabs and real achievements`.

---

### Task 13: Menú, Biblioteca y pantalla completa siempre

**Files:**
- Modify: `App/Console/DialogView.swift`, `App/Console/GamesGridView.swift` (renombrar a `LibraryView.swift`), `App/Console/ConsoleRootView.swift`, `App/AppDelegate.swift`

**Interfaces:**
- Consumes: `DialogOption.library/.installSteam`, `ConsoleScreen.library`, `focusLibrary` y `setLibraryColumns` (Tarea 5).

- [ ] **Step 1: Implement.**
  - **Menú:** "Biblioteca", "Abrir Steam" o "Instalar Steam", "Cerrar Steam" y "Salir de Unbound".
  - **`LibraryView`:**
    - la cuadrícula de la fase 2 a pantalla completa;
    - título "Biblioteca" (20 pt) donde iban las pestañas;
    - sin pestañas de género;
    - el fondo del juego enfocado, más oscurecido.
  - **Pantalla completa:**
    - `AppDelegate` entra en pantalla completa en la primera `didBecomeKey` de la ventana de consola, siempre;
    - se borran la clave `console.fullScreen` y los observadores de entrar y salir;
    - la ventana de desarrollo no cambia.
- [ ] **Step 2: Compilar.** Esperado: `BUILD SUCCEEDED`.
- [ ] **Step 3: Prueba a mano.** Esperado:
  - Unbound abre en pantalla completa aunque se saliera de ella la vez anterior;
  - "+" y luego Biblioteca muestra todos los juegos;
  - B vuelve a Inicio;
  - jugar desde Biblioteca vuelve a Biblioteca con el juego enfocado.
- [ ] **Step 4: Commit** `feat: menu library screen and always full screen`.

---

### Task 14: Traducciones, documentación y prueba final

**Files:**
- Modify: `App/Localizable.xcstrings`, `README.md`, `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md` (sección "Fase 3: resultado")

- [ ] **Step 1: Traducciones.**
  - Añadir al catálogo las claves nuevas de los `.stringsdata`, con inglés: "Todos", "Biblioteca", "Logros", "Gestionar", "Logro oculto", "Últimos logros", "Conseguidos", "Pendientes", "Filtrar", "Steam no está instalado"…
  - Quitar del catálogo las claves que ya no salen en ningún `.stringsdata` ("Añadir", "Página del juego"…).
  - Esperado: ninguna clave del código queda sin inglés. Se comprueba con un script que compare las claves de los `.stringsdata` con el catálogo.
- [ ] **Step 2: Suite y compilación.** Esperado: `swift test` PASS y `BUILD SUCCEEDED` sin avisos.
- [ ] **Step 3: Comprobaciones del dueño** (spec 9). Con su mando:
  1. pantalla completa al abrir;
  2. géneros reales y LB/RB;
  3. tráiler a los 30 s, sin sonido, que para con cualquier botón;
  4. logros reales de Just Volleyball;
  5. pistas blancas;
  6. Biblioteca desde el menú.
  - Esperado: el dueño confirma cada una.
- [ ] **Step 4: Documentación.** Una línea en `README.md` sobre la fase 3 y el resultado en el documento de viabilidad.
- [ ] **Step 5: Limpieza.** `wineserver -k` en el bottle si se abrió Steam para las pruebas (salvo que el dueño lo esté usando). Esperado: `pgrep -fl wine | grep -v CrossOver` vacío.
- [ ] **Step 6: Commit** `chore: phase 3 strings and docs`.
