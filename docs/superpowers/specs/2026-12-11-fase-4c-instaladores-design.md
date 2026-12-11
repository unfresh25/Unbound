# Fase 4c: juegos de Windows desde un instalador

Va después de la 4b. Cumple el objetivo 4 del diseño general (`2026-12-09-unbound-design.md`): "Instaladores .exe sueltos como fuente secundaria: arrastrar el .exe, se instala y aparece en la biblioteca", con un bottle por instalación (§8.2).

El dueño pidió hacerla sin más preguntas ("Haz la fase 4c… y dale", 2026-12-11), así que las decisiones marcadas *(mi decisión)* son mías y él puede corregirlas al probar.

## Intención

El dueño compra juegos sin DRM en GOG y descarga sus instaladores sin conexión (`setup_<juego>_<versión>.exe` más uno o varios `.bin`). Quiere instalarlos desde la consola, con el mando, y que el juego quede en la Biblioteca como los de Steam: con portada, Jugar, vuelta a Unbound al cerrar y tiempo jugado.

Éxito: con *Overcooked 2* en Descargas, el dueño entra en la Biblioteca, elige "Instalador", elige el juego de la lista y, sin tocar el teclado, el juego se instala, aparece con la portada de Steam y se juega.

## Lo que se comprobó (2026-12-11)

- *The Last Spell* (GOG, Unity, Direct3D 11) se instaló sola con `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /DIR=C:\Games\The Last Spell` en 75 s: 6,2 GB a partir de 1,67 GB de instalador.
- Sin DXVK falla al arrancar ("Failed to initialize graphics", D3D11 80004005). Con DXVK llega al menú y se juega.
- Avisa de que no encuentra GOG Galaxy y sigue sin problema.
- Deja `goggame-<id>.info` (JSON) con `name`, `gameId`, `rootGameId` y `playTasks`, donde la principal (`isPrimary`) trae `path` relativo a esa carpeta.
- Los instaladores de GOG, y también sus parches (`patch_*.exe`), son Inno Setup 5.6: el `.exe` contiene el texto "Inno Setup Setup Data".
- La búsqueda pública de la tienda de Steam (`store.steampowered.com/api/storesearch/?term=…`) encuentra *The Last Spell* (1105670) y *Overcooked! 2* (728880), y su CDN tiene portada, fondo y logo de ambos.
- Wine solo creó accesos directos dentro del bottle, nada en el Mac.

## Objetivos

- Instalar desde la consola un instalador de Windows (`.exe` o `.msi`), cada uno en su propio bottle con DXVK.
- Encontrar solos los instaladores de Descargas, para elegirlos con el mando. Con ratón se puede elegir otro archivo o soltarlo sobre la ventana.
- Saber solo cuál es el ejecutable del juego. Preguntar con una lista solo si hay varios candidatos.
- Que el juego quede en Inicio y Biblioteca con todo lo de los demás: portada, fondo, favorito, Ver archivos, tiempo jugado, tamaño, Jugar y vuelta.
- Desinstalarlo desde Gestionar, con confirmación, borrando su bottle.

## No objetivos

- Leer la biblioteca de GOG Galaxy o de otros launchers, e instalar GOG Galaxy.
- Aplicar parches sueltos (`patch_*.exe`): se ocultan de la lista.
- Juegos que ya vienen sin instalador (un `.exe` suelto que es el juego).
- Renombrar un juego o elegir su ejecutable después de instalarlo.
- Instalar varios juegos a la vez, o seguir usando la consola mientras se instala.
- Logros y antitrampas de estos juegos.
- Extraer el icono del `.exe` (formato PE). Sin portada de Steam se usa la portada con el nombre.

## Anti-objetivos

- Que algo de un instalador o un juego toque los demás bottles, el de Steam o los juegos de Steam.
- Dejar bottles a medias si la instalación falla, se cancela o Unbound se cierra en mitad.
- Borrar un juego (y sus partidas guardadas, que viven en su bottle) sin confirmarlo.
- Leer más de Descargas que los nombres, tamaños y fechas de los `.exe` y `.msi`.

## Restricciones

Las de siempre: Swift 6, macOS 15, núcleo en `UnboundCore` con Swift Testing, iconos de Hugeicons con `scripts/export-hugeicons.mjs`, textos en `App/Localizable.xcstrings` con su inglés, Reduce Motion, el estilo de la consola (un solo botón blanco por pantalla, bordes de 0,5 pt). Nunca se toca CrossOver ni se descarga D3DMetal.

## Enfoques considerados

1. **Instalación sola con Inno Setup y, para el resto, el asistente del propio instalador (elegido).** Los de GOG se instalan sin una sola ventana y en una carpeta conocida. Cualquier otro instalador también sirve: se ve su ventana y se sigue con ratón, como la ventana de Steam.
2. **Siempre con el asistente del instalador.** Más simple, pero obliga a usar ratón justo con los de GOG, que son el caso principal.
3. **Instalar a mano en la ventana de desarrollo y añadir el `.exe` después.** Es lo que hay hoy: técnico y sin mando.

## Cómo funciona

### Dónde se empieza
- En la Biblioteca, la fila de arriba pasa a llamarse **"Añadir juegos"** y tiene Steam, Steam (Mac) si está, y una portada nueva, **"Instalador"**, con el icono de añadir. *(Mi decisión: es donde ya se consiguen juegos.)*
- A sobre "Instalador" abre un panel con los instaladores encontrados en Descargas, los más nuevos primero, hasta 6. Cada fila dice el nombre y lo que ocupa. Debajo, "Elegir otro archivo…" (abre el selector de macOS) y "Cancelar". Si no hay ninguno, el panel lo dice y ofrece solo esas dos opciones.
- Soltar un `.exe` o `.msi` sobre la ventana de la consola lo instala directamente.

### Qué cuenta como instalador en Descargas
- Archivos `.exe` y `.msi` en `~/Downloads` y en sus carpetas, un nivel.
- Fuera: los parches (`patch_*`), los instaladores de GOG Galaxy (`GOG_Galaxy_*`) y `SteamSetup.exe`, que tiene su propio camino.
- El nombre en la lista sale del archivo. Para `setup_overcooked_2_6.231.1_dlcfix_(85597).exe` se quitan `setup_` y todo desde la primera parte con un punto o un paréntesis: "Overcooked 2". Si el archivo se llama solo `setup`, `install` o `installer`, se usa el nombre de su carpeta.
- Lo que ocupa suma el `.exe` y los `.bin` que lo acompañan (`<nombre>-1.bin`, `-2.bin`…).

### La instalación
- Pantalla completa, como la de Steam: icono, título, barra y una línea de estado. El único botón es **Cancelar**: borra el bottle a medias y vuelve a la Biblioteca.
- Pasos: preparar Wine y DXVK (si faltan), crear el bottle con el nombre del juego y DXVK, instalar y buscar el juego.
- Antes de empezar se comprueba el espacio libre: hace falta al menos el doble de lo que ocupa el instalador. Si no lo hay, no se empieza y se dice cuánto falta. *(Mi decisión: The Last Spell ocupó 3,7 veces su instalador; el doble ya avisa de los casos sin esperanza sin bloquear los justos.)*
- **Inno Setup** (los de GOG): sin ventanas, con `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /DIR=C:\Games\<nombre>`. La línea de estado dice cuánto se lleva copiado, mirando cada 3 s lo que ocupa esa carpeta.
- **Cualquier otro** `.exe` o `.msi` (este con `msiexec /i`): se abre su propio asistente, y la pantalla dice "Sigue los pasos del instalador".
- Un instalador que termina con error, o que no deja ningún juego, es un fallo: se borra el bottle y la pantalla dice "No se pudo instalar <nombre>" con un botón "Volver".
- Si Unbound se cierra en mitad, el bottle a medias se borra al salir. Si aun así queda uno (Unbound se colgó), se borra en el siguiente arranque. Un bottle está a medias mientras tiene el archivo `installing`.

### Encontrar el juego
1. Si el instalador dejó un `goggame-<id>.info` con una tarea principal (el que tiene `gameId == rootGameId`; los demás son DLC), de ahí salen el nombre, el ejecutable, sus argumentos y el número de GOG.
2. Si no, los `.exe` nuevos en `C:\` (los que no estaban en el bottle recién creado), fuera de `windows`. No cuentan los desinstaladores, los informes de fallos y los paquetes de requisitos: `unins*`, `uninstall*`, nombres con `crashhandler`, `crashpad` o `crashreport`, `vcredist*`, `vc_redist*`, `dxsetup*`, `dotnet*`, `ndp*`, y lo que esté en carpetas `redist`, `__redist`, `_commonredist` o `directx`.
3. Si queda uno, es el juego. Si quedan varios, la pantalla de instalación muestra la lista (ruta corta y tamaño, el más grande primero) para elegir con el mando. Si no queda ninguno, es un fallo.
- El nombre del juego es el de GOG o, si no lo hay, el del instalador.
- Se guarda en `Bottles/<id>/game.json`: nombre, ejecutable y carpeta del juego (relativos a `drive_c`), argumentos, número de GOG y cuándo se instaló. El bottle es del juego: borrarlo es desinstalarlo.

### En la consola
- Su identificador es `windows-game:<id del bottle>`. Sale mezclado con los demás en Inicio y Biblioteca, sin marca en la portada, como los juegos de Windows de Steam.
- Bajo la portada, y en la página, la línea de la tienda dice "GOG" si vino de GOG y "Windows" si no.
- Tiempo jugado y última vez: lo que se juegue desde Unbound, como las apps de Mac (también lo que salga de la lista de sesiones).
- Tamaño en disco: se suma en segundo plano al abrir su página, como las apps de Mac.
- Gestionar: Favorito, Ver archivos (abre la carpeta del juego en Finder) y Desinstalar.
- **Desinstalar** pide confirmación: "Se borrarán <nombre> y sus partidas guardadas", con "Desinstalar" y "Cancelar". Si el juego está abierto, no se desinstala y se avisa.

### Portada, fondo y géneros
- Después de instalar, Unbound busca el nombre en la tienda de Steam. Solo vale una coincidencia exacta, sin contar mayúsculas, acentos, espacios ni signos (`Overcooked 2` = `Overcooked! 2`). Con ella el juego usa la portada, el fondo, el logo, los géneros y el tráiler de Steam, como si fuera de Steam. Lo único que sale de Unbound es el nombre del juego. *(Mi decisión: casi todo lo de GOG está también en Steam y así se ve igual que el resto.)*
- Sin coincidencia, la portada es el nombre sobre el degradado neutro, como un juego de Steam sin arte.
- Sin conexión no se marca como buscado y se vuelve a intentar en el siguiente arranque.
- Las imágenes propias de la 4b siguen valiendo: `Artwork/custom/<número de Steam o id del bottle>/`.

### Jugar y vigilar
- Jugar abre el ejecutable con Wine en su bottle, con sus argumentos, desde su carpeta.
- El juego corre mientras haya un proceso de ese bottle cuya línea de órdenes incluya la carpeta del juego en Windows (`c:\games\the last spell\`), sin contar los informes de fallos. Como los launchers que se cierran y abren el juego, se tolera un hueco de hasta 60 s al arrancar.
- Si Unbound se quiere cerrar con el juego abierto, espera a que termine, como con los de Steam.

## Lo que queda al constructor

- La forma exacta de la pantalla de instalación y del panel de instaladores, dentro del estilo de la consola.
- Los textos que no están aquí, en el tono de los que ya hay.
