# Unbound — Diseño

Fecha: 2026-12-09
Estado: listo para aprobación

## 1. Qué es y por qué

Unbound es una app nativa de macOS, libre y gratuita, para correr juegos y programas de Windows en un Mac con Apple Silicon. Es una alternativa a CrossOver (CodeWeavers).

Por qué existe, en palabras del dueño del proyecto:
- **Precio.** No puede pagar la licencia de CrossOver.
- **Experiencia.** CrossOver le parece poco intuitivo. Quiere una interfaz moderna, con la presentación de una consola: portadas grandes y abrir un juego en uno o dos clics, o con el mando.
- **Principalmente juegos**, aunque debe servir para cualquier programa de Windows.
- **Para compartir.** Se publica en GitHub como "Unbound" para que otras personas la usen.

## 2. Objetivos

1. Una biblioteca estilo consola que muestre juntos tus juegos de Windows, tus apps de Windows y tus juegos nativos de Mac que estén en Steam, con su portada oficial. Las apps de Mac que no son de Steam no aparecen en la v1.
2. Manejo completo con mando, sin tocar teclado ni ratón (además de teclado y ratón).
3. Integración con Steam como fuente principal: los juegos instalados en Steam aparecen solos.
4. Instaladores .exe sueltos como fuente secundaria: arrastrar el .exe, se instala y aparece en la biblioteca.
5. Un primer arranque que deja todo listo sin pasos técnicos, salvo los que Apple obliga a hacer a mano (ver 5.4).
6. Todo lo técnico (versión de Wine, capa gráfica, bottles, variables) escondido en un nivel "Avanzado" que lo normal es no abrir nunca.

### Criterio de éxito

- **Just Volleyball** (Steam, app 5037200, solo Windows, OpenGL 3.3 mínimo y DX12 recomendado, con online y sin antitrampas declarado) se instala desde el Steam de Windows dentro de Unbound, aparece en la biblioteca con su portada, se abre desde ahí y se juega con mando, incluido el online.
- **Hollow Knight** (que tiene versión nativa de Mac en Steam) aparece en la misma biblioteca y se abre desde ella usando la versión nativa, sin Wine.
- Lo que funciona en CrossOver debería funcionar en Unbound. Es una meta orientativa, no un requisito duro, porque CrossOver incluye parches propios que no son públicos de inmediato.

## 3. No objetivos

- **Juegos con antitrampas a nivel del sistema** (Easy Anti-Cheat, BattlEye, Vanguard…), como Lost Ark, Valorant o Fortnite. No se pueden resolver desde el lado de Wine en Mac. El dueño aceptó dejar Lost Ark fuera.
- Macs Intel. Solo Apple Silicon.
- Windows o Linux como plataforma de la app.
- Escribir o mantener un fork propio de Wine. Usamos compilaciones existentes.
- Tienda propia, cuentas o servicios en la nube de Unbound.
- Epic, EA, GOG y otras tiendas en la primera versión. Se pueden instalar como cualquier .exe, pero no tienen integración de biblioteca. Quedan para después.

## 4. Anti-objetivos (fallaría aunque "funcione")

- Que se sienta tan técnico como CrossOver: diálogos de bottles, variables de entorno o rutas a la vista en el camino normal.
- Que un juego falle sin explicación. Si sabemos que no va a funcionar (antitrampas), se dice en su portada antes de intentarlo.
- Que haga falta teclado o ratón para algo del uso normal (elegir, abrir, volver, salir de un juego, opciones básicas). Excepción decidida por el dueño: instalar, comprar e iniciar sesión en Steam se hace en la ventana real de Steam con ratón y teclado.
- Meter dentro de la app software que no se puede redistribuir (D3DMetal de Apple).
- Que la app pese o gaste recursos mientras juegas: no se abre por encima del juego, se queda quieta en segundo plano.

## 5. Restricciones

### 5.1 Plataforma
- Apple Silicon. macOS 15 (Sequoia) o superior como mínimo. El equipo de desarrollo es un M4 con macOS 26.
- Swift 6 y SwiftUI. Mandos con el framework GameController de Apple (Xbox, DualShock/DualSense y Switch Pro de forma nativa).
- Hace falta instalar Xcode (gratis) en el equipo de desarrollo. Hoy solo están las Command Line Tools.

### 5.2 Wine y capas gráficas
- **Wine:** compilaciones de "wine-crossover" (el código abierto de CodeWeavers) de Gcenx, que son LGPL y se pueden redistribuir. Unbound las descarga en el primer arranque, no van dentro del .app.
- **D3DMetal** (del Game Porting Toolkit de Apple): para DirectX 11/12. Su licencia **no permite redistribuirlo**. Cada usuario lo descarga de Apple con su Apple ID gratuito, y Unbound lo detecta y lo instala en su sitio. **Es opcional (decisión del dueño):** Unbound nunca lo incluye ni lo descarga por el usuario. Sin él, la app funciona entera con DXVK/WineD3D, y solo se pierde el soporte de casi todos los juegos DirectX 12. El README explica la zona gris de la licencia del Game Porting Toolkit. Just Volleyball debe cumplir el criterio de éxito también sin D3DMetal (por su ruta OpenGL o DXVK).
- **DXVK + MoltenVK:** respaldo para DirectX 9/10/11 y para cuando D3DMetal falle con un juego. Ambos son redistribuibles.
- OpenGL y Vulkan los cubre Wine con MoltenVK.

### 5.3 Licencia de Unbound
- Código propio bajo **MIT** (mi decisión: permite el máximo uso y no copiamos código GPL). Wine y DXVK se usan como procesos o archivos externos, así que su licencia no contagia a la app.
- De Whisky (GPL-3) se pueden tomar ideas, pero **no se copia código**.

### 5.4 Distribución
- Repositorio público en GitHub: `Unbound`.
- Releases como .dmg en GitHub Releases.
- **Firma:** el Apple Developer Program cuesta 99 USD al año y el dueño no puede pagarlo. Mi decisión: distribuir con firma ad-hoc y sin notarizar, y explicar en el README y en la página de descarga cómo abrirla la primera vez (Ajustes del Sistema → Privacidad y seguridad → "Abrir igualmente"). Si más adelante hay cuenta, se añade la notarización sin cambiar nada más.
- Actualizaciones de la app: Sparkle, con un appcast alojado en GitHub Pages o en Releases.

### 5.5 Idioma
- Interfaz en español e inglés desde el principio, con String Catalogs de Xcode (mi decisión: el dueño habla español y el público de GitHub es mayoritariamente inglés).

## 6. Enfoques considerados

| | Enfoque | A favor | En contra |
|---|---|---|---|
| **1 (elegido)** | App nativa en Swift/SwiftUI, desde cero | Control total sobre la experiencia de consola. Mando nativo. Ligera. | Hay que construir la gestión de Wine y bottles |
| 2 | Fork de Whisky con interfaz nueva | Lo difícil ya hecho, se llega antes | Código abandonado (2025), interfaz a rehacer casi entera, obliga a GPL-3 |
| 3 | Interfaz web (Tauri/Electron) | Interfaz rápida de iterar | Menos de Mac, más memoria mientras juegas, mandos peor soportados. Sus ventajas multiplataforma no aplican |

El dueño eligió el 1 porque lo que quiere distinto de CrossOver es la experiencia, y eso sale mejor nativo.

## 7. Diseño de la experiencia (decidido con el dueño)

Maqueta de referencia: diseño "C + mando" (inicio con lo último jugado en grande y estantes debajo, manejado como una consola).

```
┌───────────────────────────────────────────────┐
│ ● ● ●     [LB] Inicio  Juegos  Apps  Añadir [RB]│
│                                               │
│  (fondo: arte del juego enfocado)             │
│  [Jugado hace 2 h]                            │
│  Costa Ámbar                                  │
│  Steam · Mundo abierto                        │
│  ( ▶ Continuar )   ← foco                     │
│                                               │
│  Seguir jugando                               │
│  [juego][juego][juego][juego][juego]          │
│  Apps                                         │
│  [app][app][app][app]                         │
│                                               │
│  Ⓐ Jugar  Ⓑ Atrás  Ⓨ Opciones  LB/RB Sección   │
└───────────────────────────────────────────────┘
```

- **Secciones** (barra superior, se cambian con LB/RB):
  - **Inicio:** lo último jugado en grande arriba, más los estantes "Seguir jugando" (orden por última vez jugado) y "Apps".
  - **Juegos:** todos los juegos en cuadrícula (portada 3:4).
  - **Apps:** programas de Windows que no son juegos.
  - **Añadir:** soltar o elegir un instalador .exe/.msi, o un juego ya instalado (.exe suelto).
- **Foco:** siempre hay exactamente un elemento enfocado, marcado con un aro blanco y una leve ampliación. El fondo grande cambia al arte del elemento enfocado.
- **Botones:** A abrir/jugar, B atrás, Y opciones del elemento, LB/RB cambiar sección y Menú para los ajustes de Unbound. Equivalentes en teclado: flechas, Enter, Esc, O, Q/E. El ratón funciona con clic. La barra inferior muestra los glifos del mando conectado (Xbox, PlayStation o Nintendo) y los del teclado si no hay mando.
- **Opciones de un juego (Y):** lo básico (Ajustes del juego, Ver archivos, Favorito, Desinstalar). Dentro de "Ajustes del juego" está "Avanzado": capa gráfica (Automático / D3DMetal / DXVK / WineD3D), versión de Wine, variables y mostrar FPS.
- **Juegos con antitrampas:** si se detecta (sección 8.5), la portada lleva una etiqueta y, al pulsar A, sale un aviso claro de que probablemente no funcionará en Mac, con opción de intentarlo igualmente.
- **Estilo visual:** oscuro estilo consola. Un único botón principal (blanco) por pantalla, bordes de 0,5 px, sombras nítidas, presión con `scale(0.97)`, movimiento del foco corto y sin rebote (es lo que más se repite) y transiciones más largas solo al abrir un juego. Hay versión con movimiento reducido. La app sigue la configuración de accesibilidad del sistema.
- **Al jugar:** Unbound se oculta o pasa a segundo plano y vuelve al frente cuando el juego se cierra, enfocando ese juego.
- **Salir de un juego con el mando:** mientras hay un juego abierto, Unbound escucha en segundo plano solo un gesto: mantener pulsado el botón Home/Guía/PS durante 1 s (`GCController.shouldMonitorBackgroundEvents`). Eso trae un panel pequeño con "Volver a Unbound" y "Cerrar juego". "Cerrar juego" pide confirmar y termina el bottle (`wineserver -k`) o el proceso nativo. No se escucha ninguna otra entrada para no chocar con el juego. (Mi decisión.)
- **Primer arranque:** un asistente de pocos pasos manejable con mando: (1) descargar Wine y DXVK automáticamente con barra de progreso; (2) guiar la descarga de D3DMetal desde Apple, detectar el archivo descargado e instalarlo (se puede saltar y añadir después, avisando de que los juegos DX11/12 rendirán peor); (3) instalar Steam de Windows e iniciar sesión (ventana de Steam real, una sola vez); (4) detectar el Steam nativo de Mac si existe.

## 8. Arquitectura (decidido a grandes rasgos)

### 8.1 Módulos
- **UnboundApp:** interfaz SwiftUI, navegación por foco y mando.
- **Runtime:** descarga, versiona y verifica Wine, DXVK, MoltenVK y D3DMetal. Vive en `~/Library/Application Support/Unbound/Runtimes/`.
- **Bottles:** crear, configurar y borrar prefijos de Wine en `~/Library/Application Support/Unbound/Bottles/<id>/`. El usuario normal no los ve.
- **Launcher:** arma el entorno (`WINEPREFIX`, capa gráfica, DLL overrides, `WINEESYNC`/`MSYNC`) y lanza procesos. Vigila cuándo terminan y guarda los registros.
- **Library:** modelo unificado de "elemento" (juego o app) con su origen (Steam Windows, Steam Mac, manual), arte, última vez jugado, tiempo y bottle.
- **Sources:** proveedores que alimentan Library: `SteamWindowsSource`, `SteamMacSource` y `ManualSource`.
- **Artwork:** descarga y caché de portadas.
- **Input:** capa sobre GameController que traduce mando y teclado a acciones (arriba, abajo, A, B…).

### 8.2 Bottles
- **Un bottle compartido para Steam de Windows** y todos sus juegos (así funciona Steam).
- **Un bottle por instalación manual** (.exe suelto), para aislar.
- El bottle de Steam se crea en el primer arranque.

### 8.3 Steam de Windows
- Se instala `SteamSetup.exe` dentro del bottle de Steam.
- Juegos instalados: leer `steamapps/libraryfolders.vdf` y `steamapps/appmanifest_*.acf` (formato VDF/KeyValues) dentro del bottle.
- Abrir un juego: `steam.exe -silent -applaunch <appid>` en el bottle. Steam queda minimizado.
- Detectar cambios: vigilar la carpeta `steamapps` (FSEvents) para que un juego recién instalado aparezca solo.
- Instalar o comprar juegos se hace en el Steam real: desde "Añadir" hay una entrada "Abrir Steam" que muestra su ventana.

### 8.4 Steam de Mac (juegos nativos)
- Si existe `~/Library/Application Support/Steam/steamapps/`, se leen sus manifiestos igual que en Windows.
- Abrir: `open steam://rungameid/<appid>`.
- Si un mismo appid está en los dos Steam, gana la versión nativa de Mac (mi decisión: mejor rendimiento), con opción en Avanzado para forzar la de Windows.

### 8.5 Antitrampas
- Heurística al leer un juego instalado: la presencia de `EasyAntiCheat/`, `BattlEye/`, `EasyAntiCheat_EOS_Setup.exe` o similares en su carpeta lo marca como "probable antitrampas".

### 8.6 Arte
- Juegos de Steam: CDN público de Steam por appid (`library_600x900`, `library_hero`, `logo`, `header`), con caché local.
- Juegos y apps manuales: icono extraído del .exe y portada generada (color dominante del icono + nombre). El usuario puede cambiar la portada eligiendo una imagen.

## 9. Fases sugeridas

1. **Base (prueba de viabilidad con tiempo acotado y punto de decisión):** proyecto en Xcode, Runtime (descargar Wine), crear un bottle y abrir un .exe desde un botón. Probar a mano Steam de Windows (login, tienda, descarga) y Just Volleyball (con mando y online). Si no funciona con la compilación de Gcenx, se prueban otras compilaciones públicas de Wine antes de relajar el criterio de éxito. La interfaz no se empieza hasta pasar este punto. (Mi decisión.)
2. **Steam Windows:** fuente, biblioteca básica y lanzar por appid.
3. **Interfaz consola + mando:** el diseño de la sección 7.
4. **Steam Mac + instaladores sueltos.**
5. **Primer arranque** (asistente completo, D3DMetal guiado).
6. **Publicación:** README, .dmg, Sparkle, GitHub Releases y licencia MIT.

## 10. Decisiones que tomé yo (revisables)

- macOS 15 como mínimo.
- Licencia MIT.
- Distribución sin notarizar por el coste de la cuenta de Apple.
- Español e inglés desde el principio.
- Ante duplicados gana la versión nativa de Mac.
- Un bottle para Steam y uno por instalación manual.
- Epic y otras tiendas fuera de la primera versión.
- Solo los juegos de Steam Mac aparecen como nativos de Mac en la v1.
- Gesto de mantener Home para salir de un juego.
- La fase 1 es una prueba con punto de decisión antes de hacer la interfaz.

## 11. Lo que queda a criterio de quien lo construya

- Estructura interna del proyecto Xcode, nombres de tipos y si usar Swift Package Manager por módulos.
- El parser de VDF (propio o una librería pequeña).
- La elección concreta de la versión de Wine (la estable más reciente de Gcenx que funcione con Just Volleyball) y los flags por defecto.
- Formato de los registros y una opción "Copiar registro" para reportar problemas.
- Valores exactos de animación dentro de las reglas de la sección 7.
- Tests: lógica de Sources, parser VDF y armado del entorno del Launcher con pruebas unitarias. La interfaz se prueba a mano con mando.
