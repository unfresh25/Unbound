# Página del juego nueva y movimiento — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Página del juego al estilo PS5, un solo fondo que no se mueve, la interfaz que se va al borde más cercano al abrir un juego, y movimiento direccional en cada desplazamiento.

**Architecture:** `ConsoleNavigator` gana `lastDirection` (probado). La raíz dibuja un único `BackdropView` con un estilo por pantalla; Inicio, Biblioteca y página pasan a ser solo interfaz y se animan con transiciones de SwiftUI. Un modificador común (`leavesForLaunch()`) saca cada bloque de interfaz hacia su borde más cercano mientras un juego se abre.

**Tech Stack:** Swift 6, SwiftUI (`transition`, `matchedGeometryEffect`, `visualEffect`), Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-10-pagina-y-movimiento-design.md`. Prototipo aprobado (local): `.superpowers/brainstorm/12700-1796960292/content/pagina-movimiento.html`.

## Global Constraints

- Todos los comandos van precedidos de `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Núcleo: `swift test`. App: `xcodegen generate && xcodebuild -project Unbound.xcodeproj -scheme Unbound -configuration Debug build`, sin avisos.
- Nunca se tocan procesos de CrossOver.app ni la sesión de Steam o Unbound del dueño. No se desinstala Just Volleyball.
- Textos en `App/Localizable.xcstrings` con inglés y formato de Xcode; catálogo = `.stringsdata` (0 faltan / 0 sobran).
- Movimiento: curva `timingCurve(0.23, 1, 0.32, 1)`; entradas 300–450 ms, salidas 160–220 ms; solo `offset`, `scale` y `opacity`; con `accessibilityReduceMotion` todo pasa a fundido de 150–200 ms sin desplazamiento ni escala. Nada bloquea la entrada mientras anima.
- Commits en inglés con `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Sin push ni merge.

## Review Focus

1. Pulsar varias veces seguidas (← → rápido, LB/RB rápido, abrir y cerrar la página rápido): las animaciones se reencauzan sin saltos ni vistas duplicadas que se queden en pantalla.
2. Abrir un juego que falla o se cancela: la interfaz vuelve completa a su sitio, también tras abrirlo desde la página y desde la Biblioteca.
3. Con "reducir movimiento" activado, nada se desplaza ni escala.
4. El tráiler en reposo sigue saliendo solo en Inicio y se corta al abrir la página o la Biblioteca.
5. Ventana pequeña (no pantalla completa): el bloque de la página y la caja Jugar no se solapan.

---

### Task 1: Dirección del último movimiento en el navegador

**Files:** Modify `Sources/UnboundCore/Navigation/ConsoleNavigator.swift`; Test `Tests/UnboundCoreTests/ConsoleNavigatorTests.swift`.

**Interfaces:**
- Produces: `ConsoleNavigator.lastDirection: Int` (`public private(set)`, −1, 0 o 1). −1 cuando el último cambio de foco o de pestaña fue hacia atrás (←, ↑, LB, clic en un índice menor), 1 hacia delante, 0 al abrir o cerrar pantallas, páginas o diálogos. No cambia si la acción no movió nada.

- [ ] **Step 1: Tests.**

```swift
@Test func lastDirectionFollowsMoves() {
    var nav = navigator()
    #expect(nav.lastDirection == 0)
    press(&nav, .right)
    #expect(nav.lastDirection == 1)
    press(&nav, .left)
    #expect(nav.lastDirection == -1)
    press(&nav, .left)                       // already first: nothing moved
    #expect(nav.lastDirection == -1)
    press(&nav, .nextSection)
    #expect(nav.lastDirection == 1)
    press(&nav, .previousSection)
    #expect(nav.lastDirection == -1)
    nav.focusRail(2)
    #expect(nav.lastDirection == 1)
    press(&nav, .options)                    // a page opens
    #expect(nav.lastDirection == 0)
    press(&nav, .nextSection)                // page tab Gestionar
    #expect(nav.lastDirection == 1)
    nav.selectPageTab(.play)
    #expect(nav.lastDirection == -1)
}

@Test func lastDirectionInLibrary() {
    var nav = navigator()
    openLibrary(&nav)
    #expect(nav.lastDirection == 0)
    press(&nav, .down)                       // nothing below in a 3-column grid of 3
    #expect(nav.lastDirection == 0)
    press(&nav, .right)
    #expect(nav.lastDirection == 1)
    press(&nav, .up)                         // to Steam
    #expect(nav.lastDirection == -1)
    press(&nav, .down)
    #expect(nav.lastDirection == 1)
}
```

- [ ] **Step 2:** `swift test --filter ConsoleNavigatorTests`. Esperado: FAIL, no compila (`lastDirection` no existe).
- [ ] **Step 3: Implementar.** Fijar `lastDirection` en `handleHome` (← → LB RB), `handleLibrary`/`handleStore` (← → ↑ ↓), en `PageTab` changes (LB/RB y `selectPageTab`, comparando el índice de la pestaña), en `selectTab`/`focusRail`/`focusLibrary` (signo del cambio de índice) y a 0 en `openPage`, cierre de página, `openLibrary`, `openHome` y `present`. Solo cuando el índice cambió de verdad.
- [ ] **Step 4:** `swift test`. Esperado: PASS, toda la suite.
- [ ] **Step 5: Commit.** `feat: navigator remembers the direction of the last move`.

### Task 2: Un solo fondo en la raíz; Inicio ↔ Biblioteca con movimiento

**Files:** Modify `App/Console/ConsoleRootView.swift`, `App/Console/BackdropView.swift`, `App/Console/HomeView.swift`, `App/Console/LibraryView.swift`.

**Interfaces:**
- Produces: `enum BackdropStyle { case home, library, page, pageList }`; `BackdropView(item:style:direction:overArt:)` en la raíz; las pantallas ya no dibujan fondo.

- [ ] **Step 1:** `BackdropView` recibe `style` (sustituye a `dim`): `home` = degradados de hoy; `library` = oscurecido 0.85; `page` = abajo 0.92→0 en el 62 % y a la izquierda 0.7→0 en el 58 % (prototipo, `.shade.pg`); `pageList` = el de `page` con la izquierda más oscura (0.94/0.8 hasta el 80 %). Los degradados cambian con un fundido de 400 ms. Con `page`/`pageList`, el arte se escala a 1.05 en 900 ms (sin escala con reducir movimiento).
- [ ] **Step 2:** cambio de arte direccional: el arte nuevo entra con `offset(x: 48 × direction)`, escala 1.04 y opacidad; el viejo sale con `offset(x: −24 × direction)` y opacidad. `direction` = `navigator.lastDirection` (0 = fundido con escala 1.04 → 1). 520 ms entrada, 420 ms salida.
- [ ] **Step 3:** `ConsoleRootView` dibuja el `BackdropView` (con el tráiler de `HomeView` como `overArt`) bajo la pantalla, con el estilo según `screen`, `page` y la pestaña de la página. Quitar el fondo de `HomeView` y `LibraryView`.
- [ ] **Step 4:** transiciones de pantalla: Inicio entra y sale por arriba (`offset(y: −40)` + opacidad), la Biblioteca por abajo (`offset(y: 40)` + opacidad, con sus secciones escalonadas 50 ms). La portada enfocada de la Biblioteca se escala 1.05.
- [ ] **Step 5:** compilar. Esperado: `** BUILD SUCCEEDED **`, sin avisos.
- [ ] **Step 6: Commit.** `feat: one shared backdrop and Home–Library transitions`.

### Task 3: Página del juego como la referencia

**Files:** Modify `App/Console/GamePageView.swift`, `App/Console/ConsoleRootView.swift`, `App/Console/HomeView.swift`, `App/Console/GenreTabs.swift`, `App/Localizable.xcstrings`.

**Interfaces:** Consumes `BackdropStyle.page`/`.pageList` (Task 2) y `lastDirection` (Task 1).

- [ ] **Step 1: Composición.** Sin columna ni arte propios (el fondo es el de la raíz). Bloque izquierdo anclado abajo (`leading 64`, `bottom 92`, ancho máx. 640): pestañas, "Steam" con logo (11.5 pt), nombre 40 pt heavy, cuerpo de la pestaña a 26 pt. En Logros el bloque se ancla arriba (`top 92`), y el cambio de anclaje se anima (mismo id, cambio de alineación dentro de `withAnimation`). Derecha (`trailing 40`, `bottom 92`, ancho 300): `AchievementProgressBar` y la caja Jugar de hoy. Quitar "Últimos logros" de la pestaña Jugar. Si el ancho no da para los dos sin solaparse (< 1000 pt), la caja Jugar baja bajo el bloque.
- [ ] **Step 2: Entrada y salida.** La página entra por partes: cada parte con `offset(y: 26)` + opacidad, 420 ms, 45 ms entre partes (pestañas, tienda, nombre, cuerpo, caja). Sale bajando 26 pt en 180 ms. La interfaz de Inicio (pestañas, fila) baja 36 pt y se desvanece mientras hay página, y vuelve al cerrarla.
- [ ] **Step 3: Pestañas.** En `GenreTabs`, el aro azul es un único `Capsule` con `matchedGeometryEffect` que se desliza entre pestañas (300 ms). El cuerpo de la página usa `.id(page.tab)` con transición de empuje: entra con `offset(x: 44 × lastDirection)` + opacidad (340 ms) y sale al contrario (160 ms). Las filas de logros y las opciones entran con `offset(y: 10)` + opacidad, 28 ms entre filas.
- [ ] **Step 4:** compilar y comprobar el catálogo (la clave "Últimos logros" pasa a sobrar: quitarla).
- [ ] **Step 5: Commit.** `feat: PS5-style game page with staged entry and pushed tabs`.

### Task 4: Abrir un juego: la interfaz se va al borde más cercano

**Files:** Create `App/Console/LaunchMotion.swift`; Modify `App/Console/LaunchView.swift` (pasa a ser solo el giro), `App/Console/DialogView.swift`, `App/Console/HomeView.swift`, `App/Console/LibraryView.swift`, `App/Console/GamePageView.swift`, `App/Console/ConsoleTopBar.swift` (o su uso), `App/Console/ConsoleRootView.swift`.

**Interfaces:**
- Produces: `extension View { func leavesForLaunch() -> some View }`, y `EnvironmentValues.consoleHeight: CGFloat` (alto de la ventana, puesto por la raíz con `onGeometryChange`).

- [ ] **Step 1:** `leavesForLaunch()`: con `visualEffect`, si `navigator.dialog` es `.opening`, desplaza la vista hasta fuera de la ventana por el borde más cercano a su centro: `midY < alto / 2` → `offset(y: −maxY)`, si no → `offset(y: alto − minY)`; opacidad 0. Entra (vuelve) en 420 ms y sale en 360 ms con la curva fuerte; con reducir movimiento, solo opacidad 180 ms. Capturar en la lista de captura solo los valores que necesita (`launching`, `height`).
- [ ] **Step 2:** aplicarlo a: barra superior, pestañas de Inicio, fila de Inicio, el texto de Inicio vacío, título/secciones/cuadrícula de la Biblioteca (cada sección por separado), bloque y caja Jugar de la página, y la barra de pistas.
- [ ] **Step 3:** `DialogLayer` con `.opening`: ya no hay capa opaca; solo `LaunchView`, que queda como el giro de 22 pt abajo a la derecha (aparece con fundido de 200 ms tras 150 ms) y una capa transparente que recoge el clic para cancelar.
- [ ] **Step 4:** compilar. Esperado: `** BUILD SUCCEEDED **`.
- [ ] **Step 5: Commit.** `feat: opening a game sends the interface to the nearest edge`.

### Task 5: El resto del movimiento

**Files:** Modify `App/Console/HomeView.swift`, `App/Console/ControlCenterView.swift`, `App/Console/DialogView.swift`, `App/Console/HintBar.swift`, `App/Console/LibraryView.swift`, `docs/superpowers/spikes/2026-12-fase-1-viabilidad.md`.

- [ ] **Step 1: Fila al cambiar de género.** Sustituir el fundido por empuje: `.id(tabKey)` con transición `offset(x: 60 × lastDirection)` + opacidad (320 ms entrada, 140 ms salida, salida hacia `−60 × lastDirection`).
- [ ] **Step 2: Menú.** El relleno blanco es una sola forma con `matchedGeometryEffect` que se desliza entre botones (280 ms); los botones entran escalonados (`offset(y: 14)` + opacidad, 40 ms entre ellos, tras 60 ms).
- [ ] **Step 3: Paneles.** `DialogView` entra con escala 0.96 + `offset(y: 8)` + opacidad.
- [ ] **Step 4: Pistas.** Cada pista nueva entra con `offset(y: 6)` + opacidad (200 ms); la que se va, con opacidad (120 ms).
- [ ] **Step 5:** compilar, `swift test`, catálogo 0/0. En el documento de viabilidad, una línea con estos cambios.
- [ ] **Step 6: Commit.** `feat: motion for genre tabs, menu, panels and hints`.

### Comprobación manual (dueño)

Abrir la app nueva y recorrer: mover la fila rápido, LB/RB, abrir y cerrar la página varias veces, pestañas de la página, Biblioteca y vuelta, menú, y abrir un juego (cancelar con B y dejarlo abrir). Repetir con "reducir movimiento" activado.
