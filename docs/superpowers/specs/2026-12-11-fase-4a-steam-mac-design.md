# Fase 4a: juegos nativos de Mac desde Steam de Mac

Primera mitad de la fase 4 del diseño general (`2026-12-09-unbound-design.md`, §8.4). La otra mitad, los instaladores `.exe` sueltos, va después en su propio diseño.

## Intención

Unbound es una consola para jugar en el Mac. Hoy solo ve los juegos de Steam de Windows que corren con Wine. Muchos juegos de Steam tienen versión nativa de Mac (en el equipo del dueño, *Hollow Knight*), que rinde mejor y no necesita Wine. El dueño quiere que esos juegos aparezcan en la misma consola, mezclados con los de Windows, y que se abran desde ella igual que los demás.

Éxito: con Steam de Mac instalado, *Hollow Knight* aparece en Inicio y en Biblioteca con su portada, su marca "Mac", su tiempo jugado y sus logros. Al pulsar Jugar se abre, Unbound se aparta, y al cerrar el juego Unbound vuelve al frente enfocándolo.

## Objetivos

- Leer los juegos instalados del Steam de Mac (`~/Library/Application Support/Steam`) con el mismo lector que ya lee el de Windows: manifiestos, carpetas de biblioteca, tiempo jugado (`userdata/<cuenta>/config/localconfig.vdf`) y logros (`appcache/stats`).
- Mostrarlos mezclados con los de Windows en Inicio (pestañas por género) y en Biblioteca (cuadrícula), con una pequeña marca **"Mac"** en la portada y en la página del juego (decidido con el dueño).
- Una segunda tarjeta **"Steam (Mac)"** en la fila "Tiendas" de la Biblioteca, junto a la de Steam de Windows, con sus opciones (decidido con el dueño).
- Abrir un juego de Mac con `steam://rungameid/<appid>` y vigilar su proceso nativo para saber cuándo empieza y cuándo termina, con el mismo flujo de "Abriendo…", ocultarse y volver que ya tienen los de Windows.
- Si un mismo appid está instalado en los dos Steam, gana el de Mac (diseño general §8.4), con una opción para jugar la versión de Windows.
- Detectar cambios: un juego que se instala o desinstala en Steam de Mac aparece o desaparece solo.

## No objetivos

- Instalar Steam de Mac desde Unbound. Si no está, la tarjeta "Steam (Mac)" no aparece y nada más cambia.
- Apps de Mac que no son de Steam (diseño general §1: no aparecen en la v1).
- El gesto de mantener Home para salir de un juego (sigue pendiente para todos los juegos; no es de esta fase).
- Los instaladores `.exe` sueltos, "Apps" y "Añadir" (fase 4b).

## Anti-objetivos (sería un fracaso aunque funcione)

- Que Unbound cierre, reinicie o toque el Steam de Mac del usuario sin que él lo pida desde la tarjeta "Steam (Mac)". Al salir de Unbound, el Steam de Mac se queda como esté.
- Que un juego de Mac abierto por fuera de Unbound, sin pulsar Jugar en Unbound, o el propio Steam de Mac, se cuente como una partida de Unbound.
- Que con Steam de Mac ausente o vacío algo de lo que ya funciona cambie (Steam de Windows, sus diálogos, su instalación).
- Duplicar el lector de Steam: los arreglos deben servir para los dos.

## Restricciones

- Swift 6, macOS 15, aislamiento MainActor por defecto en la app; el núcleo (`UnboundCore`) con tests de Swift Testing.
- Iconos solo de Hugeicons, exportados con `scripts/export-hugeicons.mjs`.
- Textos nuevos en `App/Localizable.xcstrings` con su inglés.
- Reglas de movimiento de las fases anteriores (Reduce Motion, `Animation.console`).
- En las pruebas: nunca cerrar el Steam de Mac ni la sesión de Unbound del dueño, nunca tocar CrossOver.

## Enfoques considerados

1. **Un único lector para los dos Steam (elegido).** El lector actual (`SteamLibraryReader`) está atado a `SteamWindowsInstall`. Se separa para que reciba "dónde está la raíz de Steam" y "cómo traducir las rutas de `libraryfolders.vdf`". Así los juegos de Mac heredan manifiestos, tiempo jugado, logros, detección de descargas y vigilancia de cambios. La estructura de carpetas es la misma (comprobado en el equipo del dueño: `steamapps`, `userdata/<cuenta>`, `appcache/stats/UserGameStats_<cuenta>_367520.bin`).
2. **Un lector aparte para Mac.** Duplica lo que lee manifiestos, logros y tiempo jugado; cada arreglo habría que hacerlo dos veces. Descartado.
3. **Preguntar a Steam de Mac en lugar de leer sus archivos.** No hay una forma estable de hacerlo y la lectura de archivos ya está probada. Descartado.

## Cómo funciona (lo decidido)

### Origen de cada juego
- Cada juego de la biblioteca lleva su origen: Steam Windows o Steam Mac.
- Los de Mac tienen su propio identificador (como `steam-mac:<appid>`, junto al `steam-win:<appid>` actual). Favoritos y sesiones de juego van por identificador, como hoy.
- Duplicados: si el appid está en los dos, la biblioteca muestra una sola entrada, la de Mac. En la pestaña **Gestionar** de su página aparece una opción **"Jugar la versión de Windows"** (y, activada, "Jugar la versión de Mac") solo para esos juegos. La elección se guarda por appid en el estado de la biblioteca. *(Mi decisión: el diseño general la ponía en "Avanzado", que aún no existe; Gestionar es donde ya están las opciones del juego.)*
- Con "Jugar la versión de Windows" activada, **la entrada entera pasa a ser la de Windows** (`steam-win:<appid>`): sin marca "Mac", con el tiempo jugado y los logros del Steam del bottle, la comprobación de antitrampas y los diálogos de Steam de Windows, y Ver archivos y Desinstalar sobre la copia de Windows. La opción para volver a Mac sigue en Gestionar. *(Mi decisión: una entrada es siempre una sola copia, así nada mezcla datos de dos Steam.)*
- Favorito y sesiones de un juego que está en los dos: cuenta como favorito si lo es con cualquiera de los dos identificadores, y las sesiones de Unbound de los dos identificadores suman. Así cambiar de copia, o instalarlo en Steam de Mac cuando ya estaba en Windows, no pierde nada. Marcar o desmarcar favorito actúa sobre los dos identificadores. *(Mi decisión.)*

### Leer Steam de Mac
- Steam de Mac está instalado si existe la app con el identificador `com.valvesoftware.steam` y la carpeta `~/Library/Application Support/Steam/steamapps`.
- Sus `libraryfolders.vdf` traen rutas de Mac absolutas (no letras de unidad).
- La heurística de antitrampas no se aplica a juegos de Mac *(mi decisión: busca carpetas de herramientas de Windows; en Mac no significa que el juego no vaya a funcionar)*.
- La portada, el arte y la información de tienda van por appid, igual que hoy.

### Abrir y vigilar
- Jugar un juego de Mac: `steam://rungameid/<appid>` abierto con `NSWorkspace`. Si Steam de Mac no estaba abierto, Steam se abre y luego lanza el juego.
- El diálogo "Steam se abrió por fuera de Unbound" y el reinicio de Steam son solo de Windows; para Mac no se comprueba nada antes de abrir.
- Si el juego ya estaba abierto (por fuera de Unbound) y el usuario pulsa Jugar, se trata como una partida de Unbound desde ese momento, igual que hoy con los de Windows: Steam lo trae al frente, Unbound se aparta y vuelve al cerrarlo. *(Mi decisión: es lo que ya hace Windows; distinguir procesos previos complicaría el seguimiento sin beneficio claro.)*
- Se considera que el juego corre cuando hay un proceso **sin** `WINEPREFIX` cuyo ejecutable está dentro de `<biblioteca>/steamapps/common/<carpeta del juego>/` de una de las bibliotecas del Steam de Mac. El propio Steam de Mac no cuenta.
- Mismo seguimiento que ahora (`PlayTracker`): "Abriendo…" hasta que aparece el proceso, Unbound se oculta, y al terminar vuelve al frente enfocando el juego, guarda la sesión y relee tiempo jugado y logros a los 5 s.
- Tiempo de espera para abrir: el mismo de hoy (60 s). *(Mi decisión: si Steam de Mac arranca en frío y pide iniciar sesión, puede no bastar; se verá en la prueba manual.)*

### Opciones de un juego de Mac
- Favorito y Ver archivos: igual que hoy.
- Desinstalar: `steam://uninstall/<appid>`, que muestra el diálogo del Steam de Mac.

### Tarjeta "Steam (Mac)"
- En "Tiendas", a la derecha de la de Steam de Windows, con el logo de Steam y el nombre "Steam (Mac)". Solo aparece si Steam de Mac está instalado.
- A: abre Steam de Mac.
- Opciones: "Abrir Steam" y "Cerrar Steam" (cerrar le pide a la app que salga de forma normal; nunca se fuerza).
- El foco se mueve entre las dos tarjetas con ←/→; ↓ baja a la cuadrícula, ↑ desde la primera fila de la cuadrícula sube a la tarjeta más cercana *(mi decisión: la de Windows, como hoy, para no cambiar lo que ya funciona)*.
- Las ayudas de botones se adaptan: "Abrir Steam" y "Opciones" sobre la tarjeta de Mac.

### Marca "Mac"
- Una etiqueta pequeña "Mac" en la esquina de la portada, en el carril de Inicio y en la cuadrícula de la Biblioteca.
- En la página del juego, la línea de la tienda dice "Steam · Mac" en lugar de "Steam".
- Estilo: el de las etiquetas que ya existen (como la de antitrampas), sin color de marca.

### Vigilar cambios
- Además de las carpetas `steamapps` del bottle, se vigilan las del Steam de Mac, con el mismo filtro de archivos relevantes.

### Salir de Unbound
- El plan de salida (`QuitPlan`) sigue hablando solo de Steam de Windows. Un juego de Mac abierto no bloquea la salida y Steam de Mac no se cierra.

## Lo que queda a criterio de quien lo construya

- Cómo se separa el lector (un protocolo, un valor con la raíz y el traductor de rutas, u otra forma), siempre que Windows y Mac compartan el mismo código de lectura.
- Cómo se representa el origen en `LibraryItem` y cómo se combina la lista de Windows y Mac antes de pasarla al navegador.
- Cómo modela el navegador las dos tarjetas de tienda (hoy es un booleano `libraryStoreFocused`).
- Detalles visuales de la etiqueta "Mac" dentro de las reglas anteriores.
