# Fase 1: viabilidad (en curso)

Fecha: 2026-12-09 · Equipo: Mac mini M4, macOS 26.7.3, Rosetta 2 instalado.

| Comprobación | Resultado | Notas |
|---|---|---|
| Wine Staging 11.23 instala, bottle arranca, `cmd /c echo` | ✅ | Test de integración real, 42 s |
| Ventanas Win32 normales (Bloc de notas) | ✅ | Se ven y se cierran con `unbound kill` |
| Instalar Steam de Windows (`SteamSetup.exe /S`) | ✅ | 3 s |
| Steam se actualiza y arranca su interfaz (steamwebhelper/CEF) | ✅ | Procesos vivos, logs sin errores graves |
| Ventana de login de Steam visible | ❌ | La ventana "Sign in to Steam" existe (700×440, en el centro) pero se dibuja transparente |
| …con `-cef-disable-gpu-compositing -cef-disable-sandbox` | ❌ | Igual |
| …añadiendo `-cef-disable-gpu` | ❌ | Igual |
| …con Wine Devel 11.23 (Gcenx) | ❌ | Igual |
| …con motor de Sikarugir basado en CrossOver 24.0.7 | ⚠️ sin resultado | Necesita las librerías de su plantilla (libinotify, FreeType). Con ellas arranca el bottle, pero el instalador de Steam se colgó. Se dejó de lado |
| Steam login / tienda / descarga | ⏸ | Bloqueado por la ventana invisible |
| Just Volleyball (wined3d / DXVK, mando, online) | ⏸ | Bloqueado |
| Hollow Knight nativo vía Steam de Mac | ⏸ | Steam de Mac no está instalado en este equipo |
| D3DMetal con Wine Staging | ⏸ | Sin investigar |

## Diagnóstico provisional

Wine dibuja bien las ventanas Win32 clásicas, pero no las de la interfaz moderna de Steam (Chromium/CEF, ventanas sin borde por capas). Pasa con Staging y con Devel 11.23, así que parece un fallo del controlador de Mac de Wine que no es de una sola compilación. CrossOver 26 y el Wine del GPTK llevan parches propios para esto.

## Decisión

Pendiente. Ver el mensaje al dueño del proyecto.
