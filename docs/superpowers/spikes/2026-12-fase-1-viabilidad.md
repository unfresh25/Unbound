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
