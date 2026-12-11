# Ajustes de la fase 3: abrir juego, menú y Steam en la Biblioteca — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Al abrir un juego solo queda su fondo; el menú (+) pasa a ser un centro de control con Inicio, Biblioteca y Salir; Steam vive en la Biblioteca como una portada con sus opciones.

**Architecture:** La lógica de foco va en `ConsoleNavigator` (`UnboundCore`, probada con `swift test`). La app solo cambia cómo se dibujan los diálogos `.opening` y `.menu`, la Biblioteca y las pistas. El flujo de abrir un juego (`PlayTracker`, `.dismissOpening`, `.openFailed`) no cambia.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, XcodeGen, Hugeicons (script `scripts/export-hugeicons.mjs`), marca de Steam ya en `store-steam.imageset`.

**Spec:** `docs/superpowers/specs/2026-12-10-ajustes-fase-3-design.md`. Maqueta aprobada (local): `.superpowers/brainstorm/12700-1796960292/content/ajustes-fase3.html`, escenas 1b, 2, 3 y 3b (sin el estado "Abierto").

## Global Constraints

- Todos los comandos van precedidos de `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Núcleo: `swift test`. App: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build`.
- Nunca se tocan procesos de CrossOver.app. Nunca se mata la sesión de Steam del dueño. No se desinstala Just Volleyball.
- Textos en `App/Localizable.xcstrings` (español base, inglés), con el formato de Xcode (`" : "`, sangría 2, ordenar solo `d['strings']`). Las claves nuevas se sacan de los `.stringsdata` de DerivedData.
- Iconos solo de Hugeicons, exportados con el script; nunca dibujados a mano.
- UI con los principios tactile-design, emil-design-eng, apple-design y write-swift: curva `timingCurve(0.23, 1, 0.32, 1)`, transiciones de 150–300 ms, nada animado con el teclado salvo el foco, camino de "reducir movimiento" en todo lo que se mueve.
- Commits en inglés que terminan con `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Sin push ni merge.

## Review Focus

1. Steam se instala o desinstala con el menú pequeño de Steam abierto: no debe quedar un menú con opciones de un Steam que ya no existe.
2. La Biblioteca se vacía (se desinstala el último juego) con el foco en un juego: el foco pasa a Steam, sin índices fuera de rango.
3. Un juego termina de abrir (o falla) mientras el fondo de "abriendo" está en pantalla: desaparece sin parpadeo de pistas ni del panel viejo.
4. Clic y doble clic con el ratón en la portada de Steam se comportan como el mando (enfocar; abrir o instalar).
5. El menú abierto desde una página: "Inicio" cierra la página; B vuelve a la página tal como estaba.

---

### Task 1: Navegador — menú nuevo y Steam en la Biblioteca

**Files:**
- Modify: `Sources/UnboundCore/Navigation/ConsoleAction.swift`, `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`
- Test: `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift`

**Interfaces:**
- Produces:
  - `DialogOption.home` (nuevo); se quita `DialogOption.installSteam` (el menú era su único uso).
  - `DialogKind.storeOptions` (nuevo): opciones `[.openSteam, .closeSteam]`.
  - Menú: opciones `[.home, .library, .quit]` siempre, sin depender de Steam. Se mueve con ← →; ↑ ↓ no hacen nada. Abre enfocando `.library` si `screen == .home && page == nil`, y `.home` en otro caso.
  - `.home` al confirmar: cierra la página, `screen = .home`, sin comando; el foco de Inicio queda donde estaba.
  - `ConsoleNavigator.libraryStoreFocused: Bool` (`public private(set)`): true cuando el foco de la Biblioteca está en Steam.
  - `ConsoleNavigator.focusStore()`: clic en la portada de Steam (solo con la Biblioteca enfocada, como `focusLibrary`).
  - `focusedItemID` es nil en la Biblioteca con el foco en Steam.

- [ ] **Step 1: Reescribir los tests del menú y añadir los de la tienda.** Sustituir `menuHasLibrary`, `openMenuFollowsSteamInstall`, `openMenuNeverLandsOnQuitWhenSteamGoes` y `steamOptionsFromPageMenuBehaveAsFromHome`. Ajustar el ayudante `openLibrary` (el menú abre ya en Biblioteca desde Inicio: `press(.menu)`, `#expect(focused option == .library)`, confirmar devuelve nil) y los tests que usan índices del menú viejo (`clickFocusesDialogOption`, `dialogFocusClampsAndBackCloses`, el `press(&nav, .up, .confirm)` de los clics, `libraryFromPageMenuClosesPage`). Tests nuevos, con estas aserciones:

```swift
@Test func menuIsHomeLibraryQuit() {
    var nav = navigator()
    press(&nav, .menu)
    #expect(nav.dialog?.options == [.home, .library, .quit])
    #expect(nav.dialog?.focused == 1)            // from Home it offers the Library
    press(&nav, .up, .down)
    #expect(nav.dialog?.focused == 1)            // vertical moves do nothing
    press(&nav, .right, .right)
    #expect(nav.dialog?.focused == 2)
    #expect(nav.handle(.confirm) == .quit)
    var missing = navigator(steamInstalled: false)
    press(&missing, .menu)
    #expect(missing.dialog?.options == [.home, .library, .quit])
}

@Test func menuHomeClosesPageAndLeavesLibrary() {
    var nav = navigator()
    openLibrary(&nav)
    press(&nav, .right, .menu)
    #expect(nav.dialog?.focused == 0)            // away from Home it offers Home
    #expect(nav.handle(.confirm) == nil)
    #expect(nav.screen == .home && nav.focusedItemID == "a")

    var page = pageNavigator()
    press(&page, .menu)
    #expect(page.dialog?.focused == 0)
    press(&page, .confirm)
    #expect(page.page == nil && page.screen == .home)
}

@Test func storeTileSitsAboveTheGrid() {
    var nav = navigator()
    openLibrary(&nav)
    press(&nav, .right, .up)
    #expect(nav.libraryStoreFocused && nav.focusedItemID == nil)
    #expect(nav.handle(.confirm) == .openSteam)
    press(&nav, .left, .right, .up)
    #expect(nav.libraryStoreFocused)
    press(&nav, .down)
    #expect(!nav.libraryStoreFocused && nav.focusedItemID == "a")
    press(&nav, .up, .back)
    #expect(nav.screen == .home)
}

@Test func storeOptionsOpenAndCloseSteam() {
    var nav = navigator()
    openLibrary(&nav)
    press(&nav, .up, .options)
    #expect(nav.dialog?.kind == .storeOptions && nav.dialog?.options == [.openSteam, .closeSteam])
    #expect(press(&nav, .down, .confirm) == .closeSteam)
    #expect(nav.dialog == nil && nav.libraryStoreFocused)
    press(&nav, .options, .back)
    #expect(nav.dialog == nil && nav.libraryStoreFocused)
}

@Test func storeWithoutSteamInstallsIt() {
    var nav = navigator(steamInstalled: false, tabs: [HomeTab(genre: nil, games: [])], library: [])
    openLibrary(&nav)
    #expect(nav.libraryStoreFocused)             // empty Library: focus is on Steam
    press(&nav, .options)
    #expect(nav.dialog == nil)                   // nothing to open or close yet
    #expect(nav.handle(.confirm) == .installSteam)
}

@Test func storeFocusSurvivesUpdates() {
    var nav = navigator()
    openLibrary(&nav)
    nav.update(tabs: Self.tabs, library: [], antiCheat: [], steamInstalled: true)
    #expect(nav.libraryStoreFocused && nav.focusedItemID == nil)

    var open = navigator()
    openLibrary(&open)
    press(&open, .up, .options)
    open.update(tabs: Self.tabs, library: ["a", "b", "c"], antiCheat: [], steamInstalled: false)
    #expect(open.dialog == nil)                  // Steam's menu closes when Steam goes
}

@Test func clickFocusesStore() {
    var nav = navigator()
    nav.focusStore()
    #expect(!nav.libraryStoreFocused)            // only on the Library
    openLibrary(&nav)
    nav.focusStore()
    #expect(nav.libraryStoreFocused)
    nav.focusLibrary(1)
    #expect(!nav.libraryStoreFocused && nav.focusedItemID == "b")
}
```

- [ ] **Step 2:** `swift test --filter ConsoleNavigatorTests`. Esperado: FAIL, no compila (`.home`, `.storeOptions`, `libraryStoreFocused`, `focusStore` no existen).
- [ ] **Step 3: Implementar.** En `ConsoleNavigator`:
  - `options(for:)`: `.menu` → `[.home, .library, .quit]`; `.storeOptions` → `[.openSteam, .closeSteam]`.
  - `present(.menu)` fija el foco inicial descrito arriba.
  - `handleDialog`: para `.menu`, `.left`/`.right` mueven y `.up`/`.down` se ignoran; los demás diálogos siguen con ↑ ↓. Confirmar `.home` cierra página y pone `screen = .home`.
  - `update(...)`: borrar la recolocación del menú por Steam. Si la Biblioteca queda vacía, `libraryStoreFocused = true`. Si Steam deja de estar instalado con `.storeOptions` abierto, cerrar el diálogo.
  - `handleLibrary`: con el foco en Steam, ↓ va al juego 0 si hay; confirmar devuelve `.openSteam` o `.installSteam`; opciones presenta `.storeOptions` solo con Steam instalado; atrás vuelve a Inicio. En los juegos, ↑ desde la primera fila (`libraryIndex < libraryColumns`) va a Steam.
  - `openLibrary()`: con la Biblioteca vacía, foco en Steam; si no, `libraryStoreFocused = false` y el índice como hoy.
  - `focusLibrary(_:)` pone `libraryStoreFocused = false`.
  - Quitar `.installSteam` de `DialogOption` y de `command(for:in:)`.
- [ ] **Step 4:** `swift test`. Esperado: PASS, toda la suite.
- [ ] **Step 5: Commit.** `feat: control-center menu and Steam in the library (navigator)`.

### Task 2: Abrir un juego con solo el fondo y el menú como centro de control

**Files:**
- Create: `App/Console/LaunchView.swift`, `App/Console/ControlCenterView.swift`, `App/Assets.xcassets/icon-home.imageset/`
- Modify: `App/Console/DialogView.swift` (`DialogLayer`, quitar los casos de menú y opening del panel), `App/Console/HintBar.swift`, `App/Console/ConsoleRootView.swift`, `scripts/export-hugeicons.mjs`, `App/Localizable.xcstrings`

**Interfaces:**
- Consumes: de la Task 1, `DialogOption.home`, menú `[.home, .library, .quit]` con ← →.
- Produces: `LaunchView(item: LibraryItem?)`, `ControlCenterView(dialog: Dialog)`.

- [ ] **Step 1: Icono.** Añadir `"icon-home": "Home01Icon"` al mapa del script (comprobar que existe en el paquete) y ejecutarlo como dice su cabecera. Esperado: `App/Assets.xcassets/icon-home.imageset/` con su `.svg`, y ningún otro icono cambiado (`git status`).
- [ ] **Step 2: `LaunchView`.** El hero del juego a pantalla completa (usar `ArtworkImage(kind: .hero, …)` con el mismo respaldo de `BackdropView`), una viñeta suave, sin logo. Zoom lento de 1.0 a 1.04 en 6 s, ida y vuelta, solo sin "reducir movimiento". `ProgressView` pequeño (22 pt, blanco) abajo a la derecha a 30 pt. Fondo opaco: tapa todo.
- [ ] **Step 3: `ControlCenterView`.** Según la escena 2 de la maqueta: barra inferior que sube (translación 24 pt + opacidad, 240 ms; solo opacidad con "reducir movimiento"), con un degradado del fondo hacia `consoleBackground`. Izquierda: "Unbound" (28 pt) y "Mando conectado" o "Teclado" según `model.input.controllerConnected` (13 pt, `consoleMute`). Derecha: tres botones de 84 pt, radio 18, iconos `icon-home`, `icon-library`, `icon-quit` a 30 pt. Enfocado: relleno `consoleInk`, icono `consoleBackground`, escala 1.06, nombre debajo (13 pt). Sin foco: blanco al 8 % con borde `consoleLine`. Clic: `model.focusDialog(i)` y `model.handle(.confirm)`; pulsar escala 0.97.
- [ ] **Step 4: `DialogLayer`.** `.opening` → `LaunchView` con transición de opacidad (300 ms), sin oscurecer. `.menu` → oscurecer al 55 % y `ControlCenterView`. `.storeOptions` → nada aquí (lo dibuja la Biblioteca en la Task 3). El resto, como hoy. Quitar de `DialogView` los casos de menú, opening e iconos que ya no usa.
- [ ] **Step 5: Pistas.** `HintBar` devuelve `[]` con `.opening`; con `.menu`: Ⓐ "Volver", Ⓑ "Elegir". En `ConsoleRootView`, el aviso (`notice`) sigue por encima.
- [ ] **Step 6:** compilar la app (comando de Global Constraints). Esperado: `** BUILD SUCCEEDED **`, sin avisos nuevos. Añadir al catálogo las claves nuevas ("Inicio", "Mando conectado", "Teclado") con inglés.
- [ ] **Step 7: Commit.** `feat: full-screen art while a game opens and the control-center menu`.

### Task 3: La portada de Steam en la Biblioteca

**Files:**
- Modify: `App/Console/LibraryView.swift`, `App/Console/ConsoleModel.swift` (clic `focusStore()`), `App/Console/HintBar.swift`, `App/Localizable.xcstrings`, `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`

**Interfaces:**
- Consumes: de la Task 1, `libraryStoreFocused`, `focusStore()`, `DialogKind.storeOptions`.

- [ ] **Step 1: `ConsoleModel.focusStore()`**, como `focusLibrary`: `noteInput()`, `navigator.focusStore()`, `syncPageAchievements()`.
- [ ] **Step 2: Biblioteca.** Dentro del `ScrollView`: título de sección "Tiendas" (11 pt, mayúsculas, `consoleMute`), la portada de Steam y "Juegos · N" encima de la cuadrícula. La portada mide `LibraryView.tile`, con `coverStyle(focused:)`, degradado #2a475e → #1b2838 → #171a21 y `store-steam` en blanco al 46 % del ancho; "Steam" debajo (13 pt). Sin estado. Clic: `model.focusStore()`; doble clic: además `model.handle(.confirm)`. `scrollTo` a la portada cuando se enfoca. Con la Biblioteca vacía se ve la tienda y, debajo, el texto de hoy.
- [ ] **Step 3: Opciones de Steam.** Con `.storeOptions`, un menú pequeño anclado bajo la portada (escena 3b): superficie oscura con borde 0.5 pt, filas de 36 pt "Abrir Steam" y "Cerrar Steam", la enfocada en `consoleInk`. Entra en 150 ms desde escala 0.97 con origen en la portada; sale en 120 ms. Clic en una fila: `focusDialog` y `handle(.confirm)`. Un clic fuera cierra (`handle(.back)`).
- [ ] **Step 4: Pistas.** En la Biblioteca con el foco en Steam: Ⓐ "Atrás", Ⓧ "Opciones" (solo con Steam instalado), Ⓑ "Abrir Steam" o "Instalar Steam". Con `.storeOptions`: las de siempre (Cerrar, Elegir).
- [ ] **Step 5:** compilar la app y `swift test`. Esperado: `** BUILD SUCCEEDED **` y la suite en verde. Añadir al catálogo "Tiendas", "Juegos · %lld" y "Opciones" con inglés.
- [ ] **Step 6: Documento.** En `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`, cambiar "Comprobaciones del dueño: pendientes" por "Comprobaciones del dueño: superadas (2026-12-10)", con la línea en blanco que le falta antes, y una línea sobre estos ajustes.
- [ ] **Step 7: Commit.** `feat: Steam as a store tile in the library`.

### Comprobación manual (dueño)

Con la app compilada: abrir un juego (solo fondo y giro; B cancela), el menú (+) desde Inicio, Biblioteca y una página, y Steam en la Biblioteca (abrir, opciones, cerrar). Al acabar, `pgrep -fl wine | grep -v CrossOver` sin restos de pruebas (sin tocar la sesión de Steam del dueño).
