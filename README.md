# Unbound

App libre para jugar juegos de Windows en Macs con Apple Silicon, con una biblioteca estilo consola que también reúne tus juegos de Mac.

> **En desarrollo.** Todavía no hay una versión para descargar: por ahora hay que compilarla.

## Qué hace

- **Juegos de Steam para Windows.** Instala el Steam de Windows y muestra tus juegos con su arte, su tráiler y tus logros.
- **Juegos con instalador**, como los instaladores sin conexión de GOG. En la Biblioteca, «Instalador» lista los de tu carpeta Descargas; también puedes soltar uno sobre la ventana. Cada juego va en su propio bottle, separado de los demás.
- **Juegos nativos de Mac:** los de tu Steam de Mac y los que tengas en Aplicaciones, como *League of Legends*.
- **Pantalla completa, con mando o teclado.**

## Requisitos

- Mac con Apple Silicon y macOS 15 o posterior.
- Rosetta 2.

Unbound instala por su cuenta Wine y DXVK, y Rosetta si falta.

## Qué juegos funcionan

Depende de cada juego. A grandes rasgos:

| El juego usa | Cómo se ejecuta |
|---|---|
| DirectX 9 | DXVK |
| DirectX 10 y 11 | DXVK. Los de DirectX 11 de 64 bits usan D3DMetal si lo añades |
| DirectX 12 | Necesita D3DMetal |

Los vídeos de los juegos (logos, escenas) se reproducen con GStreamer y FFmpeg, incluidos en el Wine de Unbound a partir de la compilación 4. Los juegos con antitrampas a nivel de kernel no funcionan con Wine.

### D3DMetal, para DirectX 12

D3DMetal es de Apple. Unbound no lo incluye ni lo descarga: lo bajas tú y aceptas su licencia. Unbound te guía la primera vez que lo abres, y también desde el menú, en «DirectX 12»:

1. Abre la [página de Apple](https://developer.apple.com/games/game-porting-toolkit/) y descarga «Evaluation environment for Windows games». Hace falta un Apple Account.
2. Cuando termina, Unbound abre el disco y macOS te muestra la licencia.
3. Si la aceptas, Unbound copia D3DMetal y expulsa el disco.

Si Steam estaba abierto, Unbound te pide reiniciarlo al jugar. Para quitar D3DMetal: `swift run unbound d3dmetal remove`; los juegos vuelven a DXVK.

La licencia de Apple permite usar D3DMetal para desarrollar, probar o evaluar videojuegos, y no permite redistribuirlo. Léela antes de instalarlo.

## Compilar

Necesitas Xcode y [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/unfresh25/Unbound.git
cd Unbound
xcodegen generate
xcodebuild -project Unbound.xcodeproj -scheme Unbound -derivedDataPath .build/app build
open .build/app/Build/Products/Debug/Unbound.app
```

Las pruebas se ejecutan con `swift test`.

## El Wine de Unbound

Se compila en GitHub Actions con el código fuente que CodeWeavers publica de CrossOver, más los parches de [`patches/wine`](patches/wine). La receta está en [`build-wine.yml`](.github/workflows/build-wine.yml) y los resultados, con su código fuente, en [Releases](https://github.com/unfresh25/Unbound/releases). Para apoyar el desarrollo de Wine, considera comprar [CrossOver](https://www.codeweavers.com/crossover).

## Licencias

El código de Unbound tiene [licencia MIT](LICENSE). Wine y las bibliotecas que lo acompañan conservan las suyas, sobre todo LGPL: están en [THIRD_PARTY_LICENSES.md](packaging/THIRD_PARTY_LICENSES.md).

## Avisos

Unbound no tiene relación con Apple, Valve, CodeWeavers ni GOG. Sus nombres y marcas pertenecen a sus dueños.

Unbound no está respaldado por Riot Games y no refleja las opiniones de Riot Games ni de nadie involucrado oficialmente en la producción o gestión de sus propiedades. Riot Games y todas las propiedades asociadas son marcas comerciales o marcas registradas de Riot Games, Inc. La portada de *League of Legends* se descarga de su web pública de imágenes; Unbound no la incluye.
