# Fase 5: D3DMetal y primer arranque

## Por qué

- *Monster Hunter Rise: Sunbreak Demo* se cierra a los 8 s de abrirse. El juego pide DirectX 12 (`D3D12CreateDevice`) y Unbound oculta `d3d12.dll` cuando usa DXVK, así que llama a una función que no existe.
- Mostrarle el DirectX 12 de Wine (vkd3d sobre MoltenVK) no basta: responde "Your GPU was not supported". Pedir DirectX 11 con `TargetPlatform=DirectX11` tampoco: lo ignora.
- D3DMetal ya estaba previsto para esta fase (diseño general, 5.2 y 7). Se hace primero; después, el asistente.

## Parte A: D3DMetal

**Hecho (núcleo)**
- El dueño lo descarga de Apple. Unbound nunca lo incluye ni lo descarga.
- `D3DMetal` guarda una copia de `redist/lib` en `Runtimes/d3dmetal`.
- Wine busca primero en su propia carpeta, antes que en `WINEDLLPATH`. Por eso las piezas van en un clon del Wine, `Runtimes/<wine>+d3dmetal`. El Wine original no cambia.
- "Automático" usa D3DMetal si está, si no DXVK, si no WineD3D. Un bottle puede pedir DXVK aunque D3DMetal esté.
- D3DMetal es solo de 64 bits: los juegos de 32 bits siguen con DXVK.
- Los juegos de Steam heredan el entorno de Steam. Un Steam abierto con la otra capa cuenta como ajeno y Unbound ofrece reiniciarlo.

**Vídeos**
- El juego se caía también con D3DMetal, al abrir el vídeo de los logos: nuestro Wine no tenía GStreamer. La compilación 4 lo trae (`packaging/video.sh`).
- Al cambiar la versión de Wine, la anterior sigue en uso hasta que la nueva está descargada y nada se ejecuta con la vieja; entonces se borra.

**Falta comprobar, con las piezas de Apple (punto de decisión)**
- Que el juego se juega. Ya abre y llega a su primer menú.
- Que Just Volleyball, Stardew Valley y Overcooked! 2 siguen yendo igual. Si alguno empeora, D3DMetal pasa a elegirse por juego en vez de ser el automático.

**Pantalla guiada**
1. Explica qué es y abre la página de Apple.
2. Busca el `.dmg` en Descargas y lo abre con macOS, no con `hdiutil`: si trae una licencia, la acepta el dueño.
3. Cuando el disco aparece en `/Volumes`, copia las piezas y lo expulsa.
4. Se puede saltar, y volver a ella desde el menú.

## Parte B: primer arranque

Una pantalla a pantalla completa, con mando o teclado, solo la primera vez:
1. Bienvenida. Comprueba Rosetta y, si falta, ofrece instalarla.
2. Wine y DXVK, con barra de progreso.
3. D3DMetal (parte A). Se puede saltar.
4. Steam de Windows, con el instalador que ya existe. Se puede saltar.
5. Listo: dice si encontró el Steam de Mac y entra en Inicio.

Quien ya tenga Steam o algún juego en Unbound no lo ve. Cerrar a mitad no pierde lo ya instalado.

## Fuera de esta fase

- Ajustes por juego (capa gráfica, variables, FPS), salvo que el punto de decisión obligue.
- DLSS y MetalFX (`nvapi64`, `nvngx`).
