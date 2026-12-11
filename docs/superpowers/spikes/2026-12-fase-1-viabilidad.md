# Fase 1: viabilidad

Fechas: 2026-12-09 y 2026-12-10 · Equipo: Mac mini M4, macOS 26.7.3, Rosetta 2 instalado.

## Resultados con el Wine de Unbound (`wine-cx-26.3.0-3`)

Compilado en GitHub Actions a partir del código fuente de CrossOver 26.3.0, más `patches/wine/` ([release](https://github.com/unfresh25/Unbound/releases/tag/wine-cx-26.3.0-3)). Carga MoltenVK directamente e incluye Mono, Gecko y las licencias.

| Comprobación | Resultado | Notas |
|---|---|---|
| Unbound descarga e instala el Wine (`unbound runtime install`) | ✅ | Comprueba el SHA-256 |
| El bottle de Steam pasa al Wine nuevo (`wineboot -u`) | ✅ | Hay que desactivar Mono (`mscoree,mshtml=`) o aparece su instalador |
| Steam arranca con `unbound run` | ✅ | |
| Ventana de login de Steam visible | ✅ | Gracias al parche de `kernelbase` (ver diagnóstico) |
| Login, biblioteca, tienda, descarga | ✅ | El dueño inició sesión e instaló Just Volleyball (279 MB) |
| Just Volleyball abre y se juega | ✅ | Sin D3DMetal, con la opción normal de "Play": Godot pasa solo a Vulkan (MoltenVK). Sin lag, confirmado por el dueño |
| Just Volleyball con mando | — | No aplica: el juego no se juega con mando |
| Just Volleyball online | ✅ | Confirmado por el dueño |
| Hollow Knight nativo vía Steam de Mac | ⏸ | Steam de Mac no está instalado en este equipo |
| D3DMetal | ⏸ | Opcional, sin investigar |

## Diagnóstico de la ventana de Steam

Con Wine Staging/Devel 11.23 la ventana de login se dibujaba transparente, y con el Wine de CrossOver sin parchear se dibujaba negra o no aparecía. La causa: el proceso de GPU del navegador de Steam (`steamwebhelper`, CEF) falla tres veces al crear su superficie OpenGL, y Steam cierra el navegador. Si se fuerza el dibujo por software con `-cef-disable-gpu`, Steam añade también `--disable-gpu-compositing`, y la ventana sale negra.

CrossOver arranca `steamwebhelper` con `--no-sandbox --in-process-gpu --disable-gpu` (su log dice `Disabled/CommandLine`). Esas opciones no salen de Steam ni del código fuente publicado de CrossOver; probando su bottle con nuestro Wine, Steam falla igual, así que vienen de una parte compilada que no está en el código publicado. Unbound las añade con un parche propio en `kernelbase` (`patches/wine/0001-steamwebhelper-cef-switches.patch`). Steam dibuja su interfaz por CPU, igual que en CrossOver; los juegos no se ven afectados.

## Diagnóstico del lag y de Vulkan

- **Lag:** Unbound pedía `WINEESYNC=1`, pero el Wine de CrossOver no tiene esync, solo msync. Sin ninguno, cada espera pasa por wineserver. Ahora usa `WINEMSYNC=1`, como el bottle de Steam de CrossOver.
- **Vulkan:** con la build 2, Wine usaba el cargador de Vulkan (`libvulkan.1.dylib`) y el juego no conseguía una superficie, así que caía a OpenGL (lento en Mac). La build 3 carga `libMoltenVK.dylib` directamente, como CrossOver.
- **DirectX 12:** con Vulkan funcionando, Godot probaba primero DirectX 12 (vkd3d sobre MoltenVK), que no puede crear sus pipelines, y el juego se cerraba. Unbound desactiva `d3d12` cuando no hay D3DMetal; el juego pasa a Vulkan solo.

## Intentos anteriores (Wine Staging 11.23)

| Comprobación | Resultado |
|---|---|
| Wine instala, bottle arranca, `cmd /c echo`, Bloc de notas | ✅ |
| Instalar Steam (`SteamSetup.exe /S`), se actualiza y arranca | ✅ |
| Ventana de login visible (también con flags de CEF y con Wine Devel) | ❌ transparente |
| Motor de Sikarugir basado en CrossOver 24.0.7 | ⚠️ el instalador de Steam se colgó |

## Pendientes para Unbound

- ~~Desactivar el depurador de fallos de Wine~~: hecho. Todo lo que Unbound arranca lleva `winedbg.exe=d` (y lo heredan los juegos que abre Steam). En el bottle de Steam además se vació `AeDebug` a mano.
- Actualizar bottles al cambiar de Wine sin que salga el instalador de Mono.
- Steam arranca oculto (`-silent`) cuando Wine actualiza el bottle: Steam está en el inicio automático de Windows y `wineboot` lo abre sin el entorno de Unbound. Hay que quitarlo de `Run` o actualizar el bottle sin lanzar ese inicio.
- Una vez Steam abrió con un bloque gris a la derecha (primer arranque tras actualizar el Wine). No se repitió.

## Decisión

Viable. Steam de Windows y Just Volleyball (online, sin lag, sin D3DMetal) funcionan en Unbound. Quedan para más adelante Hollow Knight vía Steam de Mac y D3DMetal opcional.

## Fase 2: verificaciones (2026-12-10)

Prueba con Just Volleyball real, lanzado con `steam.exe -silent -applaunch 5037200` sobre un Steam abierto con el entorno de Unbound.

| Pregunta | Resultado |
|---|---|
| ¿Se lee el entorno de un proceso de Wine? | ✅ `sysctl(KERN_PROCARGS2)` devuelve `WINEPREFIX`, `WINEMSYNC=1`, `DYLD_FALLBACK_LIBRARY_PATH`… del `steam.exe` y de los `steamwebhelper.exe`. Ojo: Wine reescribe el área de `argv`, así que `argc` no es fiable (dice 2 y el segundo "argumento" ya es una variable de entorno). Hay que tratar el bloque como una lista de cadenas: la ruta de Windows del ejecutable es la primera cadena tras el `exec`, y las variables son las cadenas `CLAVE=valor`. `scripts/procenv.swift` sirve para diagnosticarlo. |
| ¿Se ve el juego como proceso? | ✅ A los ~10 s aparece `C:\Program Files (x86)\Steam\steamapps\common\just volleyball\volleyball.exe`, con el `WINEPREFIX` del bottle. Desapareció en menos de 1 s tras cerrar el juego. |
| ¿Registro? | ✅ `RunningAppID` = `0x4cdc90` (5037200) con el juego abierto y `0x0` después. Funciona, pero cada consulta arranca un proceso de Wine. |
| ¿Manifiesto? | `StateFlags` se queda en `4` mientras se juega (no marca "AppRunning"). No sirve como señal. |
| ¿Cuándo escribe Steam los datos? | Al cerrar el juego, sin cerrar Steam: el manifiesto (`LastPlayed` = hora de cierre) 1 s después y `localconfig.vdf` (`Playtime` 260 → 270) entre 1 y 4 s después. |

**Decisión:** la señal es la de procesos (`steamapps\common\<installdir>\` y el `WINEPREFIX` del bottle). Es barata y no arranca Wine. Las sesiones propias de Unbound se mantienen como dice el spec, aunque Steam escribe pronto. Al cerrarse el juego, la biblioteca se relee también unos 5 s después para recoger lo que escribe Steam.

## Fase 2: resultado (2026-12-10)

Probado en la app con el bottle real y Just Volleyball:

- **Inicio:** aparece con su portada, su logo, el fondo amarillo legible, 4 h 31 min y 279 MB (unidades binarias, como Steam).
- **Jugar:** "Abriendo…" sale al instante; Unbound se oculta unos 2 s después de aparecer el juego y vuelve al frente unos 2 s después de cerrarlo, con el juego enfocado y "Última vez: ahora".
- **Tres hallazgos de la prueba real:**
  - Wine rellena con ceros el resto del `argv` que reescribe, así que hay cadenas vacías entre la línea de órdenes y el entorno. El lector ya no las toma como final; sin eso, el juego nunca se detectaba.
  - Con Unbound oculto, App Nap estiraba la comprobación de 5 s hasta unos 25 s. Durante la partida se mantiene una actividad (`beginActivity`) para que no pase.
  - Desde macOS 14 la activación es cooperativa: `NSApp.activate()` mostraba la ventana sin traerla al frente, y el mando no le llegaba. Se usa `activate(from:)` en nombre de la app que está delante.
- **Instalar Steam** en una raíz limpia (`UNBOUND_ROOT`): Wine, DXVK, bottle y Steam en unos 100 s; luego se abre el inicio de sesión de Steam.
- **Salir con ⌘Q** con Steam abierto y sin descargas: Steam y su bottle se cierran y no queda ningún proceso de Wine.
- **Inglés:** con el idioma en inglés, todos los textos de la consola salen en inglés.

## Fase 3: resultado (2026-12-10)

Biblioteca rediseñada al estilo PS5:

- **Inicio** con la biblioteca, pestañas por género (cambian con LB/RB) y filtro.
- **Tráiler** en silencio tras 30 s sin actividad en Inicio; se para con cualquier botón, parada de la pantalla o cuelgue.
- **Página del juego** con pestañas y logros reales de Steam (conseguidos con fecha, ocultos, últimos logros).
- **Menú** con acceso a la Biblioteca y siempre en pantalla completa.
- **Pruebas:** `swift test` pasa con 202 pruebas en 28 suites; `xcodebuild` compila sin avisos. El catálogo de textos coincide con los `.stringsdata` (0 faltan / 0 sobran) y todo tiene inglés.
- **Ajustes tras probarla:** al abrir un juego solo queda su fondo; el menú (+) es un centro de control con Inicio, Biblioteca y Salir; Steam está en la Biblioteca como una portada con sus opciones (abrir y cerrar). `swift test` pasa con 208 pruebas.
- **Página y movimiento:** página del juego al estilo PS5 sobre un único fondo compartido; al abrir un juego la interfaz se va al borde más cercano; movimiento direccional en la fila, las pestañas, la Biblioteca, el menú y las pistas. `swift test` pasa con 211 pruebas.

Comprobaciones del dueño: superadas (2026-12-10).

## Fase 4a: Steam de Mac

- **Qué hay:** los juegos nativos del Steam de Mac (como *Hollow Knight*) salen junto a los de Windows, con la marca "Mac", su tiempo jugado y sus logros; se abren con `steam://rungameid/` y Unbound vuelve al cerrarlos. En la Biblioteca hay una tarjeta "Steam (Mac)" con sus opciones. Si un juego está en los dos Steam, gana el de Mac y en Gestionar se puede jugar la versión de Windows.
- **Pruebas:** `swift test` pasa con 235 pruebas; el catálogo de textos coincide (0 faltan / 0 sobran).

Comprobaciones del dueño: superadas (2026-12-11), también con mando.

## Fase 4b: juegos de Mac fuera de Steam

- **Qué hay:** las apps de `/Applications` y `~/Applications` que macOS marca como juegos (en el Mac del dueño, *League of Legends*) salen solas en la consola, con la marca "Mac". Se abren con Jugar, y Unbound vuelve al cerrarlas y lleva su tiempo jugado. En Gestionar se pueden ocultar y volver a mostrar.
- **League of Legends al arrancar:** su cliente se cierra y vuelve a abrirse unos 30 s después, y deja vivo su proceso de informes de fallos. Unbound espera hasta 60 s sin verlo durante los 2 primeros minutos, y no cuenta los procesos de informes de fallos.
- **Pruebas:** `swift test` pasa con 270 pruebas; el catálogo de textos coincide (0 faltan / 0 sobran).

Comprobaciones del dueño: superadas (2026-12-11).

## Fase 4c: juegos de Windows desde un instalador

- **Prueba previa (2026-12-11):** *The Last Spell* (GOG, Unity, Direct3D 11) se instaló sola con Inno Setup (`/VERYSILENT … /DIR=C:\Games\The Last Spell`) en 75 s, 6,2 GB. Sin DXVK no arranca ("Failed to initialize graphics"); con DXVK llega al menú y se juega.
- **Qué hay:** en la Biblioteca, la portada "Instalador" lista los instaladores de Descargas (sin parches, GOG Galaxy ni Steam); también se puede elegir otro archivo o soltarlo sobre la ventana. Cada juego va en un bottle propio con DXVK. Los instaladores Inno Setup se instalan solos; los demás muestran su ventana. El juego sale de `goggame-<id>.info` o de los `.exe` nuevos; si hay varios, se elige con el mando.
- **Encontrado en el bottle real:** GOG deja también una copia suelta de `goggame-<id>.info` en `ProgramData/GOG.com/supportInstaller`; solo cuenta la que tiene el juego al lado.
- **Portada:** la de Steam cuando el nombre coincide exactamente en su tienda (*The Last Spell* → 1105670, *Overcooked! 2* → 728880).
- **Pruebas:** `swift test` pasa con 327 pruebas; el catálogo de textos coincide (0 faltan / 0 sobran).

Comprobaciones del dueño: pendientes (instalar *Overcooked 2* desde la consola).
