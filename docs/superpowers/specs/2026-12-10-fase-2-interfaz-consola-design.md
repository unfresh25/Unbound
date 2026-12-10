# Unbound fase 2: interfaz de consola y biblioteca de Steam

Fecha: 2026-12-10
Estado: aprobado (2026-12-10)
Parte de: [diseño general de Unbound](2026-12-09-unbound-design.md) (secciones 7 y 8)

## 1. Qué es y por qué

La fase 1 demostró que el Steam de Windows funciona dentro de Unbound y que Just Volleyball se juega bien, online incluido, sin D3DMetal. Hoy, para jugar, hay que usar una ventana técnica de desarrollo (`DevConsoleView`) o la línea de comandos.

La fase 2 cambia eso por lo que el dueño quiere de Unbound desde el principio: una biblioteca con aspecto de consola, que se maneja con el mando y abre un juego en uno o dos pasos. Para que la interfaz muestre juegos reales, esta fase incluye también leer la biblioteca de Steam de Windows y lanzar juegos desde ella. El diseño general tenía esto como dos fases (2 y 3). El dueño eligió juntarlas porque una interfaz sin juegos reales no sirve para nada.

Referencias que el dueño dio para el aspecto (decisión del dueño, 2026-12-10):
- La pantalla de inicio de la PS5: arte del juego a pantalla completa, una fila de iconos arriba y el logo con "Jugar" abajo a la izquierda.
- Un video de Dribbble ([enlace](https://cdn.dribbble.com/userupload/26597289/file/large-edef648c0c0d2fcb98b54aa82bc7586d.mp4)) con la misma fila y una página de juego: panel oscuro a la izquierda y arte a la derecha.
- Una captura de un concepto similar con estadísticas bajo el título.

La maqueta aprobada está en `.superpowers/brainstorm/17373-1796926146/content/inicio-v3.html`. Es local y no está en git: abrirla en un navegador y usar el teclado.

### Criterio de éxito

Desde la nueva interfaz, solo con mando (o solo con teclado si no hay mando):
1. Just Volleyball aparece en Inicio con su portada, su logo, el fondo y sus datos reales: tiempo jugado, última vez y espacio en disco.
2. Al pulsar A se abre a través de Steam. Unbound se aparta y, al cerrar el juego, vuelve al frente con Just Volleyball enfocado.
3. Un juego que se instala o desinstala en Steam aparece o desaparece de Unbound sin reiniciar la app.

## 2. Objetivos

1. **Biblioteca de Steam de Windows.**
   - Unbound encuentra solo el bottle que tiene Steam: es el que contiene `drive_c/Program Files (x86)/Steam/steam.exe`. No hay que configurar nada.
   - Lee los juegos instalados y sus datos.
   - Se actualiza sola cuando cambian.
2. **Arte oficial.** Portada vertical, fondo, logo y cabecera, sacados primero de la caché local de Steam y, si faltan, de su CDN, con caché propia de Unbound.
3. **Jugar.** A abre el juego a través de Steam. Unbound se oculta mientras juegas y vuelve cuando el juego se cierra.
4. **Interfaz de consola** con las pantallas Inicio, Página del juego, Juegos y Añadir (sección 6).
5. **Navegación completa con mando y teclado**, y también con ratón.
6. **Aviso de antitrampas** en la portada y antes de abrir.
7. **Instalar Steam** desde Unbound cuando no está instalado.

## 3. No objetivos de esta fase

Quedan para fases siguientes, según el diseño general:
- Salir de un juego con el botón Home del mando (fase 3 o posterior).
- El asistente de primer arranque y D3DMetal guiado (fase 5).
- Steam de Mac y juegos nativos de Mac, como Hollow Knight (fase 4).
- Instaladores `.exe` sueltos, la sección "Apps" y "Añadir" con soltar archivos (fase 4).
- "Ajustes del juego → Avanzado": capa gráfica, versión de Wine y variables por juego. Steam abre todos los juegos con su propio entorno, así que una capa gráfica por juego necesita otro mecanismo, por ejemplo `AppDefaults` en el registro. Se diseña aparte.
- Logros, amigos, tienda propia y cualquier dato que solo está en los servidores de Steam.

## 4. Anti-objetivos

Fallaría aunque funcione si:
- Hace falta teclado o ratón para lo normal: elegir, jugar, volver o ver opciones. Excepciones decididas por el dueño:
  - Iniciar sesión, comprar e instalar juegos se hace en la ventana real de Steam.
  - La confirmación de "Desinstalar" es el diálogo de Steam.
  - "Ver archivos" abre Finder.
- El foco salta a sitios inesperados, hay más de un elemento marcado o ninguno.
- Hay términos técnicos a la vista en el camino normal: bottles, Wine, rutas o variables.
- Unbound gasta recursos mientras juegas. Oculto, no anima nada, no consulta nada con frecuencia innecesaria y no escucha el mando.
- Los iconos parecen inventados o mezclan estilos.
- Un juego falla al abrir sin explicación.

## 5. Restricciones

- Las del diseño general: Swift 6, SwiftUI, macOS 15+, Apple Silicon, sin D3DMetal incluido, código MIT, español e inglés con String Catalogs.
- **Principios de diseño (decisión del dueño).** Todo el trabajo de interfaz sigue las guías `tactile-design`, `emil-design-eng`, `apple-design` y `write-swift`. Quien construya debe cargarlas al diseñar y escribir las vistas.
- **Iconos (decisión del dueño).**
  - Se usa Hugeicons, la colección gratuita `@hugeicons/core-free-icons` con licencia MIT. Se incluyen como SVG en el catálogo de recursos, como plantilla para que tomen el color del texto, y se añade su licencia a `packaging/THIRD_PARTY_LICENSES.md`. No se dibujan iconos a mano.
  - Excepción (mi decisión): los símbolos de los botones del mando salen de GameController (`sfSymbolsName` de cada botón), que da el símbolo correcto para mandos de Xbox, PlayStation y Nintendo.
- **Pruebas.** La lógica (lectura de Steam, arte, foco, lanzamiento) tiene pruebas con Swift Testing que corren con `swift test`. La interfaz se prueba a mano.
- **Limpieza.** Toda prueba que arranque Wine termina sus procesos y verifica que no quede ninguno. Nunca se tocan procesos de CrossOver.app.

## 6. La experiencia (decidida con el dueño)

### 6.1 Inicio

```
┌──────────────────────────────────────────────────────────────┐
│ ●●●  LB (Inicio) Juegos  Añadir RB                  🎮 13:20 │
│ ┌────┐┌──┐┌──┐┌──┐┌──┐┌──┐┌──────┐                           │
│ │ ◉  ││  ││  ││  ││  ││  ││Abrir │   (arte del juego         │
│ │    │└──┘└──┘└──┘└──┘└──┘│Steam │    enfocado a pantalla    │
│ └────┘ STEAM Hollow Knight└──────┘    completa)              │
│                                                              │
│   [LOGO DEL JUEGO]                                           │
│   ( Jugar )  (•••)                                           │
│   TIEMPO JUGADO  ÚLTIMA VEZ  EN DISCO                        │
│   31 h           ayer        9 GB                            │
│                                   Ⓨ Página del juego  Ⓐ Jugar│
└──────────────────────────────────────────────────────────────┘
```

- **Arte del juego enfocado a pantalla completa**, con degradados oscuros arriba, abajo y a la izquierda para que se lea el texto. Al mover el foco, el fondo cambia con un fundido corto.
- **Una fila de portadas arriba.**
  - Los juegos van ordenados por la última vez que se jugaron, con los favoritos primero, y se muestran como mucho 10 *(mi decisión)*.
  - La fila termina con la tarjeta "Abrir Steam".
  - La portada enfocada es más grande, con aro blanco, y su nombre aparece a su derecha, bajo las demás.
  - La fila se desplaza para que el foco nunca se salga de la ventana.
- **Abajo a la izquierda:**
  - el logo del juego (o su nombre en letra grande si no hay logo);
  - un botón "Jugar" y un botón "•••";
  - tres datos: tiempo jugado, última vez y espacio en disco;
  - el aviso de antitrampas, si aplica.
- **Con la tarjeta "Abrir Steam" enfocada**, se ocultan el logo y los datos, el fondo pasa a un degradado neutro y la etiqueta dice "Instalar o comprar juegos".
- **Biblioteca vacía (Steam instalado, sin juegos)** *(mi decisión)*: la fila tiene solo "Abrir Steam" y un texto breve: "Instala juegos en Steam y aparecerán aquí".
- **Sin Steam instalado** *(mi decisión)*: la fila tiene solo una tarjeta "Instalar Steam" (ver 6.6).

### 6.2 Página del juego

Se abre con Y o con "•••". Copia el video de referencia:
- **Panel oscuro a la izquierda** (unos 62 % del ancho) con:
  - el origen ("Steam · Windows"), el nombre y los tres datos;
  - la lista "Opciones": Añadir a favoritos (o Quitar de favoritos), Ver archivos y Desinstalar.
- **Arte del juego a la derecha** y un botón grande "Jugar" abajo a la derecha.
- Las pestañas "Logros" y "Ajustes" de la maqueta **no** entran en esta fase.
- **B** vuelve a Inicio con el mismo juego enfocado.
- Lo que hace cada opción:
  - **Ver archivos:** abre en Finder la carpeta de instalación del juego.
  - **Desinstalar:** pide a Steam la desinstalación (`steam://uninstall/<appid>`). La confirmación es el diálogo de Steam.
  - **Favorito:** lo guarda Unbound (sección 7.7).

### 6.3 Juegos *(mi decisión)*

- Una cuadrícula con todas las portadas verticales, favoritos primero y el resto en orden alfabético, con el mismo aro de foco.
- El fondo usa el arte del juego enfocado, más oscurecido que en Inicio para que la cuadrícula se lea bien.
- A juega e Y abre la página del juego.

### 6.4 Añadir

En esta fase, solo la tarjeta "Abrir Steam", o "Instalar Steam" si no está instalado. Muestra la ventana real de Steam (`steam.exe` sin `-silent`) para comprar, instalar o iniciar sesión.

### 6.5 Controles

| Acción | Mando | Teclado | Ratón |
|---|---|---|---|
| Mover foco | Cruceta o stick izquierdo | Flechas | Pasar por encima no mueve el foco; clic sí |
| Jugar / elegir | A (el botón de abajo, ✕ en PlayStation, como lo entrega GameController) | Enter o Espacio | Clic en "Jugar" o doble clic en la portada |
| Atrás | B | Esc | — |
| Página del juego | Y | O | Clic en "•••" |
| Cambiar sección | LB / RB | Q / E | Clic en la pestaña |
| Menú de Unbound | Menú (Start/Options/+) | — | Barra de menús de macOS |

- **A juega directo** desde la portada enfocada (decisión del dueño).
- **Botones visibles.** La barra inferior derecha muestra solo las acciones disponibles en esa pantalla, con el símbolo del mando conectado. Sin mando, muestra las teclas.
- **Stick.** El stick izquierdo repite el movimiento si se mantiene, con un retardo inicial y una cadencia que no se sienta lenta ni salte varios elementos de golpe (valores a criterio del constructor). Una zona muerta evita movimientos fantasma.
- **Menú de Unbound** *(mi decisión)*: un panel pequeño con "Abrir Steam", "Cerrar Steam" (cierra Steam y su bottle) y "Salir de Unbound".
- **Ventana de desarrollo.** La ventana técnica actual sigue disponible desde un menú "Desarrollador" de la barra de menús, no con el mando *(mi decisión, aceptada por el dueño)*.

### 6.5.1 Steam al salir de Unbound (decisión del dueño)

- **Al salir de Unbound** (menú, ⌘Q o cerrar la ventana), Unbound mira si Steam tiene una descarga en curso. La señal son los manifiestos con `StateFlags` distinto de "totalmente instalado", o la carpeta `steamapps/downloading` con contenido.
  - **Sin descarga:** cierra Steam y su bottle (`wineserver -k`) y sale.
  - **Con descarga:** cierra su ventana, se quita del Dock (política de activación `.accessory`), espera en silencio a que termine la descarga, cierra Steam y sale. Antes de cerrar la ventana avisa en una línea: "Steam terminará de descargar <juego> y se cerrará solo". Si el jugador vuelve a abrir Unbound mientras tanto, retoma la sesión normal.
- **Al cerrar un juego**, Steam se queda abierto mientras Unbound siga abierto, porque arrancarlo cuesta unos 30 s.
- **"Cerrar Steam"** del menú de Unbound cierra Steam enseguida. Si hay una descarga, pide confirmación.

### 6.6 Instalar Steam *(mi decisión, aceptada por el dueño)*

Si no hay un bottle con Steam, la tarjeta "Instalar Steam" hace todo seguido, con una barra de progreso y textos sin términos técnicos ("Preparando…", "Instalando Steam…"):
1. Instala Wine y DXVK si faltan.
2. Crea un bottle llamado "Steam".
3. Descarga `SteamSetup.exe` y lo ejecuta en silencio (`/S`).
4. Abre Steam para iniciar sesión.

Si algo falla, lo dice en una frase y ofrece reintentar. El asistente completo de primer arranque sigue siendo la fase 5.

### 6.7 Al jugar

1. Al pulsar A aparece un panel pequeño "Abriendo <juego>…" con la opción de cancelar con B.
2. Unbound lanza `steam.exe -silent -applaunch <appid>` en el bottle de Steam, con el entorno de Unbound. Si Steam ya está abierto, la orden le llega al Steam en marcha.
3. Cuando detecta que el juego está corriendo (sección 7.5), Unbound se oculta (`NSApplication.hide`).
4. Si a los 60 s no detecta el juego *(mi decisión; ajustable)*, cambia el panel por "No se abrió <juego>" con dos opciones: "Abrir Steam" para ver qué pasa (una actualización, un error o un inicio de sesión pendiente) y "Volver".
5. Cuando el juego se cierra, Unbound vuelve al frente con ese juego enfocado y sus datos actualizados.
6. Mientras está oculto, Unbound no escucha el mando (GameController no entrega eventos a apps en segundo plano por defecto, y así se queda), no anima nada y solo comprueba de vez en cuando si el juego sigue abierto.

Si el juego parece tener antitrampas, antes del paso 1 sale un aviso: "<juego> parece usar antitrampas y probablemente no funcione en Mac", con "Intentar igualmente" y "Cancelar".

**B en "Abriendo…"** *(mi decisión)*. Steam no deja parar un arranque que ya recibió, así que B no cancela el juego. Cierra el panel ("Volver") y Unbound sigue vigilando en silencio hasta el límite de 60 s. Si el juego aparece, se sigue el flujo normal: Unbound se oculta y vuelve al cerrarlo.

**Datos al volver** *(mi decisión)*. Steam puede tardar en reescribir `localconfig.vdf` y los manifiestos, a veces hasta que el propio Steam se cierra; se comprueba al principio del plan. Para que "Última vez" y "Tiempo jugado" estén al día al volver, Unbound guarda sus propias sesiones: inicio y fin de cada juego que lanzó. Muestra lo más reciente entre Steam y sus sesiones, y suma al tiempo jugado de Steam las sesiones posteriores a la última escritura de Steam. Así Unbound nunca muestra menos que Steam.

**Steam abierto sin el entorno de Unbound** *(mi decisión)*.
- Antes de lanzar un juego, Unbound mira si `steam.exe` está corriendo y lee sus variables de entorno. macOS permite leer las de procesos del mismo usuario con `sysctl KERN_PROCARGS2`, y los procesos de Wine no tienen restricciones que lo impidan; se verifica en el plan.
- Si falta `WINEMSYNC=1`, Steam se abrió por otro camino, y Unbound muestra un panel: "Steam se abrió sin la configuración de Unbound y los juegos irían peor", con "Reiniciar Steam" y "Jugar igualmente".
- "Reiniciar Steam" cierra el bottle de Steam y lo vuelve a abrir con el entorno de Unbound. Si hay una descarga en curso, el panel lo avisa antes.

**Ventanas de Steam y Finder** *(mi decisión)*. "Abrir Steam", "Instalar Steam", "Desinstalar" y "Ver archivos" muestran ventanas que se usan con ratón y teclado; es la excepción que aceptó el dueño.
- Unbound no se oculta ni sale de pantalla completa: macOS pone esa ventana delante.
- Para volver, el jugador usa el Dock, ⌘Tab o un clic. Ya está usando ratón y teclado en ese momento.
- Unbound no escucha el mando en segundo plano.
- Limitación conocida: si Unbound está a pantalla completa, macOS muestra la ventana de Steam en otro escritorio y hay que deslizar para volver.
- La desinstalación se nota sola, porque desaparece el manifiesto (FSEvents).

### 6.8 Aspecto y movimiento

- Oscuro, estilo consola, con la tipografía del sistema (SF Pro).
- Un único botón principal por pantalla. El elemento enfocado se marca con un aro blanco y una ampliación leve. El botón enfocado se vuelve blanco con texto oscuro.
- Bordes de 0,5 px, sombras nítidas y la pulsación con `scale(0.97)`, como en el diseño general.
- El foco se mueve rápido y sin rebote, porque es lo que más se repite. El fondo cambia con un fundido corto. Las transiciones largas se reservan para abrir la página de un juego y para "Abriendo…".
- Con "Reducir movimiento" activado en macOS, los cambios son instantáneos o fundidos simples, sin desplazamientos ni escalados.
- La ventana se puede poner a pantalla completa (⌃⌘F) y recuerda su tamaño y su modo *(mi decisión)*.

## 7. Cómo se construye

### 7.1 Enfoque elegido: motor de foco propio

| | Enfoque | A favor | En contra |
|---|---|---|---|
| **1 (elegido)** | **Motor de foco propio.** El estado del foco es un modelo de Swift puro, sin SwiftUI. El mando y el teclado se traducen a unas pocas acciones (arriba, abajo, izquierda, derecha, A, B, Y, LB, RB y Menú), que mueven ese estado. Las vistas solo lo dibujan y animan los cambios. | El foco hace exactamente lo de la maqueta, siempre hay un solo elemento enfocado y la navegación se prueba con tests sin abrir la app. | Hay que escribir esta pieza, que es pequeña. |
| 2 | El sistema de foco de SwiftUI (`@FocusState`, `.focusable`, `onMoveCommand`) | Viene hecho. | En macOS está pensado para formularios, no para mandos: habría que inyectar el mando como si fuera teclado, el foco salta a sitios inesperados y es difícil de probar. |
| 3 | Interfaz web | — | Descartada ya en el diseño general: menos nativa, más memoria y peor soporte de mandos. |

El dueño eligió el 1.

### 7.2 Piezas

La lógica va en el paquete de Swift para que se pruebe con `swift test`. La app (target `Unbound` de XcodeGen) solo tiene vistas y conexión con el sistema.

| Pieza | Dónde | Qué hace |
|---|---|---|
| Lector VDF | UnboundCore | Lee el formato de texto KeyValues de Steam (`.vdf`, `.acf`): claves y valores entre comillas, bloques anidados y escapes `\\` y `\"`. Es tolerante: un archivo roto se ignora y no tumba la biblioteca. |
| `SteamWindowsLibrary` | UnboundCore | Encuentra el bottle de Steam y lee `libraryfolders.vdf` (todas las carpetas de biblioteca, traduciendo rutas `C:\…`/`D:\…` con `dosdevices` del bottle), los `appmanifest_*.acf` y el tiempo jugado. Devuelve elementos de biblioteca. |
| Modelo de biblioteca | UnboundCore | `LibraryItem`: id estable (`steam-win:<appid>`), nombre, origen, appid, carpeta de instalación, tamaño, última vez jugado, minutos jugados, si es favorito, si parece tener antitrampas y las rutas o URLs de arte. |
| Arte | UnboundCore | Resuelve cada imagen: caché local de Steam, luego CDN de Steam, luego la caché propia de Unbound y, si no hay nada, un respaldo generado. |
| Lanzar y vigilar | UnboundCore | Construye la orden para Steam (sobre `Launcher`), detecta cuándo el juego corre y cuándo termina, e instala Steam. |
| Motor de foco | UnboundCore, o un target nuevo sin SwiftUI (a criterio del constructor) | Estado de navegación y reglas de movimiento por pantalla. Entra una acción y sale el nuevo estado. Es puro y se prueba con tests. |
| Entrada | App | GameController (mando conectado, botones, stick con repetición y zona muerta) y teclado traducidos a acciones. Publica el tipo de mando para los símbolos. |
| Vistas | App | Inicio, Página del juego, Juegos, Añadir, paneles (Abriendo, antitrampas, menú, instalar Steam) y la barra de botones. |
| Estado de Unbound | UnboundCore | Favoritos y otras preferencias propias, en un JSON en Application Support. |

### 7.3 Lectura de Steam (datos verificados en el bottle real)

- **Steam:** `drive_c/Program Files (x86)/Steam/`. Si hay más de un bottle con Steam, se usa el más reciente según su `createdAt` *(mi decisión)*.
- **Carpetas de biblioteca:** `steamapps/libraryfolders.vdf`, una entrada por carpeta con `path` (por ejemplo `"C:\\Program Files (x86)\\Steam"`).
- **Juegos:** en cada carpeta, `steamapps/appmanifest_<appid>.acf`. Campos que se usan: `appid`, `name`, `installdir`, `StateFlags`, `SizeOnDisk`, `LastPlayed` (época Unix) y `LastOwner` (SteamID64).
  - Un juego cuenta como instalado si `StateFlags` tiene el bit 4 ("totalmente instalado").
  - Los que se están descargando no aparecen *(mi decisión)*.
- **Tiempo jugado:** `userdata/<accountid>/config/localconfig.vdf`, en la ruta `UserLocalConfigStore > Software > Valve > Steam > apps > <appid> > Playtime` (en minutos).
  - El `accountid` sale del `LastOwner` del manifiesto: SteamID64 − 76561197960265728.
  - Si falta, el tiempo jugado no se muestra.
- **Lo que no es un juego:** se ocultan las herramientas de Steam (Steamworks Common Redistributables, appid 228980, y similares) con una lista de appids conocidos y nombres conocidos. Los detalles quedan para quien lo construya.
- **Antitrampas:** se marca si en la carpeta del juego hay `EasyAntiCheat/`, `BattlEye/`, `EasyAntiCheat_EOS_Setup.exe`, `EasyAntiCheat_Setup.exe`, `BEService*.exe` o similares.
- **Cambios:** se vigilan las carpetas `steamapps` con FSEvents y se relee con un pequeño retardo para agrupar ráfagas de cambios.

### 7.4 Arte

Steam guarda el arte de cada juego de la biblioteca en `appcache/librarycache/<appid>/`:
- En versiones recientes de Steam, cada imagen va dentro de una subcarpeta con un hash: `<hash>/library_capsule.jpg`, `library_600x900.jpg`, `library_hero.jpg`, `logo.png`, `library_header.jpg` y `header.jpg`.
- En versiones antiguas de Steam, los archivos van sueltos.

Se buscan por nombre de archivo, sin depender del hash.

Orden para cada imagen:
1. Caché local de Steam.
2. Caché propia de Unbound.
3. CDN de Steam con la ruta clásica (`cdn.cloudflare.steamstatic.com/steam/apps/<appid>/<archivo>`). Para juegos recientes devuelve 404: lo comprobé con Just Volleyball. Si sale 404, se guarda que no existe para no reintentarlo en cada arranque.
4. Respaldo:
   - Si falta el logo, el nombre en letra grande.
   - Si falta el fondo, un degradado con los colores de la portada.
   - Si falta la portada, una portada generada con el nombre y los colores del fondo o un color neutro.

Notas:
- Algunos fondos son planos. El de Just Volleyball, por ejemplo, es amarillo liso y no es un error. El degradado de legibilidad debe funcionar sobre fondos muy claros.
- El fondo de Steam es una franja ancha (1920 × 620). A pantalla completa se recorta centrado y debe verse bien en ventanas 16:10 y 16:9.

### 7.5 Saber si el juego está corriendo

Esto se verifica al principio del plan, antes de construir lo que depende de ello. Hay dos señales candidatas:
- **Procesos.** Los procesos de Wine se ven en macOS con la ruta de Windows del ejecutable. Un juego corre si hay algún proceso cuya ruta contiene `steamapps\common\<installdir>\`. Es barato, porque basta con listar procesos cada pocos segundos.
- **Registro.** Steam escribe `HKCU\Software\Valve\Steam\RunningAppID` en el bottle. Se puede leer en vivo con `wine reg query` o desde `user.reg`, aunque ese archivo se guarda con retraso.

El constructor prueba las dos con Just Volleyball real y elige la más fiable, que puede ser una combinación. Si ninguna funciona, se avisa al dueño antes de seguir.

### 7.6 Lanzar por Steam

- La orden es `steam.exe -silent -applaunch <appid>` en el bottle de Steam, con `Launcher`. Hereda el entorno de Unbound: msync, MoltenVK, sin depurador de fallos y DirectX 12 desactivado sin D3DMetal.
- **Problema conocido de la fase 1.** Steam está en el inicio automático de Windows (`HKCU\...\Run`), y `wineboot` lo arranca con `-silent` sin el entorno de Unbound. Así, los juegos irían sin msync ni MoltenVK.
  - En esta fase, Unbound quita Steam de esa clave del bottle antes de lanzarlo *(mi decisión)*.
  - Si Steam ya está abierto sin el entorno de Unbound, no hay forma limpia de corregirlo en caliente. Queda anotado como riesgo.

### 7.7 Datos propios de Unbound

Un JSON en `~/Library/Application Support/Unbound/` con:
- los favoritos por id de elemento;
- las sesiones de juego que lanzó Unbound (6.7), solo para no mostrar datos atrasados.

Steam sigue siendo la fuente de nombres, fechas y tiempos. Las sesiones propias solo cubren el hueco hasta que Steam escribe los suyos.

### 7.8 Iconos

- Los SVG de Hugeicons se copian al catálogo de recursos de la app como plantillas vectoriales. Solo se copian los que se usan: Steam y tienda, favorito, carpeta, papelera, ajustes, mando, más, aviso y jugar.
- El script o la nota de cómo se obtuvieron queda en el repositorio.
- La licencia de Hugeicons (MIT) se añade a `packaging/THIRD_PARTY_LICENSES.md`.
- No se usa el logo oficial de Steam. La tarjeta "Abrir Steam" lleva un icono genérico de tienda.

## 8. Riesgos

- **Detectar el juego.** Si ninguna de las dos señales de 7.5 es fiable, Unbound no sabe cuándo volver. La alternativa sería no ocultarse y mostrar "Jugando a <juego>" con un botón "Ya terminé". Se decide con el dueño si llega el caso.
- **Steam abierto sin el entorno de Unbound** (7.6).
- **Mando y foco del sistema.** Al ocultarse y volver, macOS tiene que devolver el foco de teclado a Unbound. Se prueba a mano.
- **Rendimiento del fondo a pantalla completa** con fundidos al mover el foco rápido. Hay que decodificar las imágenes fuera del hilo principal y mantener en memoria solo las cercanas.

## 9. Pruebas

- **Lector VDF:** archivos reales (copias anonimizadas del bottle de prueba), escapes, archivos rotos y anidamiento.
- **Biblioteca:** un bottle falso en disco con varias carpetas de biblioteca, juegos instalados y a medio descargar, herramientas que hay que ocultar, juegos con antitrampas y `localconfig.vdf` con y sin tiempo jugado.
- **Arte:** orden de resolución con cachés falsas y descargas simuladas, incluido el 404 recordado.
- **Motor de foco:** cada pantalla con sus movimientos, bordes (no salirse de la fila, volver al mismo juego tras B), listas vacías y cambio de sección.
- **Lanzamiento:** la orden y el entorno exactos, sin ejecutar Wine.
- **A mano**, con Just Volleyball real y, si el dueño tiene uno, con mando: el criterio de éxito de la sección 1.

## 10. Decisiones que tomé yo (revisables)

- Máximo 10 juegos en la fila de Inicio, con los favoritos primero.
- La sección Juegos en cuadrícula, favoritos primero y luego en orden alfabético.
- Los textos y casos de biblioteca vacía y sin Steam.
- "Instalar Steam" dentro de la interfaz en esta fase.
- El menú de Unbound con Abrir Steam, Cerrar Steam y Salir.
- La ventana de desarrollo en la barra de menús.
- 60 s para dar por fallido un "Abriendo…".
- Si hay varios bottles con Steam, el más reciente.
- Los juegos a medio descargar no aparecen.
- Quitar Steam del inicio automático de Windows del bottle.
- Los símbolos del mando salen de GameController y no de Hugeicons.
- Pantalla completa opcional y recordada.
- B en "Abriendo…" cierra el panel, pero Unbound sigue vigilando hasta 60 s.
- Unbound guarda sus propias sesiones para que "Última vez" y "Tiempo jugado" estén al día al volver.
- Si Steam se abrió sin el entorno de Unbound, se avisa y se ofrece reiniciarlo.
- Con ventanas de Steam o Finder, Unbound se queda como está y se vuelve con Dock, ⌘Tab o clic.

## 11. Lo que queda a criterio de quien lo construya

- La estructura interna: nombres de tipos, si el motor de foco va en UnboundCore o en un target propio, y cómo se conectan las vistas con el estado.
- Los valores exactos de animación, la repetición del stick y la zona muerta, dentro de las reglas de 6.8 y de las guías de diseño.
- La lista concreta de herramientas de Steam que se ocultan.
- Cómo se cachea y decodifica el arte.
- La señal concreta para detectar el juego (7.5), tras probarla.
- Los textos exactos en español e inglés.
