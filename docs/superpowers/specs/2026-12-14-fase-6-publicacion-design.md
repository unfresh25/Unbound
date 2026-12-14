# Fase 6: publicación

## Por qué

Hoy solo puede usar Unbound quien lo compila. Esta fase deja un `.dmg` en GitHub Releases y una app que se actualiza sola desde ahí.

## Cómo

**Versión.** `MARKETING_VERSION` en `project.yml` es la única que se cambia a mano, junto con `UnboundCore.version` (una prueba comprueba que coinciden). El número de compilación es el mismo.

**El `.dmg`.** `scripts/release.sh build` compila en Release para Apple Silicon, firma ad hoc, comprueba la firma, hace el disco (la app y un acceso a Aplicaciones) y firma el appcast. Todo queda en `.build/release/out`. `scripts/release.sh publish` lo sube; no hace nada sin estar en `main`, con el árbol limpio y con `main` ya en GitHub.

**Se publica desde el Mac del dueño, no desde Actions.** La clave privada que firma las actualizaciones se queda en su Llavero y no sale a GitHub. A cambio, cada versión la lanza una persona.

**Actualizaciones: Sparkle 2.11.0.**
- El appcast va en el propio release: `releases/latest/download/appcast.xml`. No hace falta GitHub Pages. Los releases de Wine se publican con `--latest=false` para que «latest» sea siempre la app.
- Sin cuenta de desarrollador de Apple, la firma EdDSA es lo único que garantiza que una actualización es nuestra. Por eso se exige también en el appcast (`SURequireSignedFeed`) y antes de descomprimir (`SUVerifyUpdateBeforeExtraction`). Si la clave se pierde, quien ya tenga Unbound no podrá actualizarse solo: hay que guardar una copia.
- Comprueba una vez al día. No envía datos del Mac.

**Interfaz.** Las ventanas de Sparkle necesitan ratón y romperían la pantalla completa, así que Unbound pone la suya:
1. Si hay versión nueva, un aviso breve y un botón «Actualizar» en el menú. No interrumpe.
2. El botón pide confirmar, porque Unbound se cierra y se vuelve a abrir.
3. El progreso sale en el aviso de abajo.
4. No empieza con un juego abierto, una instalación en marcha o Steam descargando.
5. En la barra de menús del Mac, «Buscar actualizaciones…».

Las compilaciones Debug no se actualizan.

## Alternativas descartadas

- **Publicar desde GitHub Actions:** un paso menos, pero obliga a guardar la clave privada en GitHub.
- **Appcast en GitHub Pages:** otro sitio que mantener y otro commit por versión.
- **Ventanas estándar de Sparkle:** menos código, pero no se pueden usar con el mando.

## Fuera de esta fase

- Notarización, hasta que haya cuenta de desarrollador.
- Homebrew Cask y página web propia.
