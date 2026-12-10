# Unbound fase 3: diseño de biblioteca al estilo PS5

Fecha: 2026-12-10 · Rama: `fase-3` · Parte de la fase 2 ya integrada en `main` (`docs/superpowers/specs/2026-12-10-fase-2-interfaz-consola-design.md`).

Maquetas aprobadas por el dueño, en `.superpowers/brainstorm/41186-1796935301/content/`:
- `inicio-ps5.html` (opción A, portada vertical),
- `pagina-juego.html`,
- `pistas-botones.html`.

## 1. Qué es y por qué

Unbound pasa a ser una **biblioteca general de videojuegos**. Más adelante sumará Epic Games y `.exe` propios; por ahora sigue solo con Steam. Esta fase cambia **solo el diseño**:
- un Inicio como el de PS5;
- una página de juego con logros;
- pistas de botones con la forma del mando;
- pantalla completa siempre.

El dueño quiere que se sienta como una consola: arte grande, poco texto y todo al alcance del mando. Las demás tiendas llegan cuando el diseño esté cerrado.

### Criterio de éxito

Con su mando, el dueño:
1. abre Unbound (sale en pantalla completa);
2. cambia de género con LB/RB;
3. se queda quieto sobre un juego y a los 30 s ve su tráiler sin sonido;
4. abre la página del juego con Y y ve sus logros reales y el porcentaje;
5. vuelve con B y juega con A.

Todo sin tocar teclado ni ratón.

## 2. Objetivos

1. **Inicio al estilo PS5:**
   - arte del juego enfocado a pantalla completa;
   - pestañas de género arriba;
   - fila de portadas verticales abajo;
   - logo de la tienda bajo la portada enfocada.
2. **Tráiler en reposo:** a los 30 s sin tocar nada sobre un juego, su tráiler de Steam se reproduce sin sonido en lugar del arte.
3. **Página del juego con pestañas** Jugar · Logros · Gestionar, y a la derecha el arte con la barra de progreso de logros y "Jugar".
4. **Logros reales:** los conseguidos, con su fecha, y el progreso, leídos de los archivos que Steam ya guarda en el Mac.
5. **Menú (+)** con "Biblioteca" (la cuadrícula completa), "Abrir Steam" o "Instalar Steam", "Cerrar Steam" y "Salir de Unbound".
6. **Pistas de botones blancas** con la forma del botón del mando conectado.
7. **Pantalla completa siempre** al abrir.

## 3. No objetivos de esta fase

- Epic Games, `.exe` propios u otras tiendas. El diseño los admite: el logo de la tienda y las pestañas de género no dependen de Steam. Pero no se implementan.
- Pestañas por tienda.
- Tráiler con sonido, o elegir cuál tráiler.
- Desbloquear, editar o reiniciar logros. Solo se leen.
- Steam Web API, cuentas o claves.
- Estadísticas de juego que no sean logros (horas por día, rachas…).
- Rediseñar el flujo de jugar, el de salir o el de instalar Steam. No cambian (fase 2, secciones 6.5.1, 6.6 y 6.7).

## 4. Anti-objetivos

Si pasa algo de esto, la fase falla aunque todo "funcione":
1. **Datos inventados.** Si no hay logros, no se muestra barra ni pestaña Logros. Nunca "0 %" falso, ni un logro con fecha que el jugador no consiguió.
2. **La red bloquea la interfaz.** Sin internet, Inicio se ve completo, con "Todos" como única pestaña y el arte fijo. Nada espera a la red para mostrarse ni para responder al mando.
3. **Sonido sorpresa.** El tráiler nunca suena.
4. **El tráiler molesta.** Cualquier entrada lo detiene al instante, y nunca se reproduce:
   - con un panel abierto;
   - con la página del juego abierta;
   - con Unbound en segundo plano;
   - mientras un juego corre.
5. **Escribir en los archivos de Steam.** Solo se leen.
6. **El foco salta solo.** Cambiar de pestaña o que lleguen los géneros de la red no mueve el foco sin motivo (fase 2, anti-objetivo 2).

## 5. Restricciones

- **Hereda las de la fase 2:**
  - Swift 6 con aislamiento por defecto en MainActor, macOS 15+, sin sandbox;
  - Hugeicons para iconos de interfaz;
  - principios tactile, emil, apple-design y write-swift;
  - textos en español con traducción inglesa en `Localizable.xcstrings`;
  - nunca tocar los procesos de CrossOver;
  - nunca incluir ni descargar D3DMetal.
- **Red:** solo endpoints públicos de Steam, sin datos personales:
  - `store.steampowered.com/api/appdetails` (géneros, tráiler);
  - la CDN `shared.akamai.steamstatic.com` (iconos de logros);
  - la CDN `video.akamai.steamstatic.com` (tráiler).
  - Ninguna petición lleva el SteamID ni el nombre del usuario.
- **Probado con los datos reales** del bottle del dueño (sección 7.3).

## 6. La experiencia (decidida con el dueño)

### 6.1 Inicio

Copia `inicio-ps5.html`:
- **Fondo:** el arte héroe del juego enfocado a pantalla completa, con los degradados de lectura de la fase 2.
- **Arriba a la izquierda:** la hora. **Arriba a la derecha:** el icono de mando cuando hay uno conectado.
- **Pestañas de género** bajo la barra superior, entre las pistas de LB y RB:
  - "Todos" y después los géneros que tienen los juegos instalados;
  - la pestaña elegida lleva un aro azul (`#4aa3ff`); el resto, texto suave en mayúsculas;
  - si no caben, se recortan a la derecha como en PS5, y LB/RB las recorren;
  - **orden** *(mi decisión)*: por número de juegos de mayor a menor, y en empate alfabético. Así los géneros que más usa quedan cerca.
- **Fila de portadas verticales**, abajo:
  - la enfocada es más grande, con aro blanco, y va en **segunda posición**, con la anterior asomando a la izquierda como en PS5;
  - bajo la enfocada: **logo de la tienda** (Steam) y el nombre del juego;
  - el orden es el de `Library.homeRail` (favoritos, luego último jugado, luego alfabético), filtrado por la pestaña;
  - **límite de 10 juegos por pestaña** *(mi decisión)*: el resto está en Biblioteca (6.3).
- **Ya no hay** botones Jugar / "•••" ni datos en Inicio. **Ni tarjeta "Abrir Steam"** en la fila *(mi decisión)*: pasa al menú (+).
- **Sin Steam instalado:** un estado vacío centrado ("Steam no está instalado") con la pista **A · Instalar Steam**.
- **Steam instalado pero sin juegos:** "Instala juegos en Steam y aparecerán aquí", con **+ · Menú**.
- **Controles en Inicio:**
  - A juega directo (como en la fase 2, con el aviso de antitrampas si toca);
  - Y abre la página del juego;
  - LB/RB cambian de pestaña;
  - "+" abre el menú;
  - B no hace nada.
- **Al cambiar de género con LB/RB** *(mi decisión)*:
  - el foco va al **primer juego** de la pestaña nueva; es un cambio que pidió el jugador, no un salto sin motivo;
  - las pestañas no recuerdan su posición;
  - LB/RB **no dan la vuelta** en los extremos, igual que las secciones de la fase 2.
- **Cuando cambian los datos** (llegan los géneros, se instala o desinstala un juego):
  - se mantiene la pestaña por género y el foco por id de juego;
  - si la pestaña desaparece, se vuelve a "Todos" con el mismo juego enfocado.

#### Tráiler en reposo

- **Cuándo empieza:**
  - Inicio está a la vista, sin paneles, con un juego enfocado;
  - Unbound es la app activa;
  - no hay ningún juego corriendo;
  - han pasado **30 s sin entrada**: ni mando, ni teclado, ni clic, ni movimiento del ratón sobre la ventana.
- **Qué hace:** el arte de fondo se funde (≈400 ms) con el tráiler, **sin sonido**. La fila, las pestañas y las pistas siguen encima.
- **Cuándo para:**
  - cualquier entrada lo corta al instante y el arte vuelve con un fundido corto (≈200 ms);
  - si la entrada mueve el foco, el contador de 30 s empieza de nuevo para el juego nuevo;
  - al terminar el tráiler, vuelve el arte y el contador se reinicia *(mi decisión: sin bucle, para no tener un video eterno en pantalla)*.
- **Sin tráiler, sin red o con error de carga:** no pasa nada visible. Se queda el arte.
- **Qué tráiler:** el marcado como `highlight` en la tienda, o el primero si ninguno lo está. Se usa su `hls_h264`.

### 6.2 Página del juego

Copia `pagina-juego.html`. Se abre con **Y**.

- **Izquierda** (≈64 % del ancho, fondo oscuro):
  - la hora;
  - las pestañas **Jugar · Logros · Gestionar** entre las pistas LB/RB;
  - debajo, el logo de la tienda con su nombre ("Steam") y el nombre del juego en grande.
- **Derecha** (≈36 %), igual en todas las pestañas:
  - el arte del juego;
  - la barra de progreso "Logros · N de M" con el porcentaje;
  - el botón grande **"Jugar"** con borde blanco.
  - Un juego sin logros no muestra la barra.
- **Pestaña Jugar:** "Jugado", "En disco" y "Última vez" en cifras grandes (los tres datos de la fase 2), y **"Últimos logros"**: los 3 más recientes conseguidos, con icono, nombre, descripción y fecha. Sin logros conseguidos no se muestra esa sección.
- **Cuándo hay logros que mostrar:** hacen falta los dos archivos de Steam (7.3), el esquema y las estadísticas del usuario.
  - Con esquema pero **sin archivo del usuario** (p. ej. el juego nunca se abrió en este Mac), el progreso es **desconocido**: no se muestra barra, ni "Últimos logros", ni pestaña Logros.
  - Nunca se muestra un "0 %" que podría ser falso.
- **Pestaña Logros:**
  - todos los logros en dos columnas, con filtros **Todos · Conseguidos · Pendientes** y su número;
  - **orden:** conseguidos primero, del más reciente al más antiguo; luego los pendientes en el orden de Steam;
  - **pendientes:** icono gris (el `icon_gray` de Steam) y nombre atenuado;
  - **ocultos sin conseguir:** "Logro oculto", sin descripción ni icono real;
  - un juego **sin logros** no tiene esta pestaña.
- **Pestaña Gestionar:** Favorito (Sí/No), Ver archivos y Desinstalar, con la misma conducta de la fase 2 (6.2).
- **Foco** *(mi decisión)*:
  - la página tiene dos zonas: la **columna izquierda** y **"Jugar"**; el foco empieza en "Jugar";
  - **pestaña Jugar:** a la izquierda no hay nada que enfocar, así que ← desde "Jugar" no hace nada;
  - **pestaña Logros:** la izquierda es una cuadrícula:
    - primera fila, los tres filtros;
    - después, los logros en dos columnas, y cada logro se puede enfocar;
    - ↑/↓ mueve por filas y desplaza la lista para que el foco se vea; ←/→ mueve por columnas;
    - → desde la última columna va a "Jugar", y ← desde "Jugar" vuelve al último elemento enfocado de la izquierda;
    - A sobre un filtro lo aplica, y el foco pasa al primer logro;
  - **pestaña Gestionar:** las tres opciones en columna; ↑/↓ las recorre, → va a "Jugar" y ← vuelve;
  - **LB/RB** cambia de pestaña desde cualquier sitio, sin dar la vuelta:
    - si el foco estaba en "Jugar", se queda ahí;
    - si estaba a la izquierda, va al primer elemento enfocable de la pestaña nueva, o a "Jugar" si no hay ninguno;
  - A elige;
  - B vuelve a Inicio con el mismo juego enfocado.
- **Idioma de logros** *(mi decisión)*: el nombre y la descripción en el idioma de la app (`spanish` o `latam` si existen y la app está en español; si no, `english`).
- **Fechas:** "hace N días" hasta 7 días; después, la fecha corta ("12 nov").

### 6.3 Menú (+) y Biblioteca

- **"+" abre el menú** en cualquier pantalla sin panel:
  - **Biblioteca**;
  - **Abrir Steam** (o **Instalar Steam** si no está);
  - **Cerrar Steam**;
  - **Salir de Unbound**.
- **Biblioteca:** la cuadrícula de la fase 2 (6.3) a pantalla completa, con todos los juegos, favoritos primero y luego alfabético.
  - A juega; Y abre la página; B vuelve a Inicio.
  - No tiene pestañas de género *(mi decisión: es el sitio para encontrar cualquier juego sin filtrar)*.
- **La sección "Añadir" desaparece** de la barra superior. Volverá como "Añadir juego" en el menú cuando lleguen Epic y los `.exe`.

### 6.4 Pistas de botones

Copia `pistas-botones.html`:
- **Forma:** blancas y rellenas, con el símbolo calado, como los botones del mando.
- **Dónde:** abajo a la derecha, en mayúsculas; solo las acciones disponibles en esa pantalla.
- **Por mando:**

  | Mando | Elegir / Jugar | Detalles | Menú | Hombros |
  |---|---|---|---|---|
  | Switch (incluido el genérico HID con nombre "Switch") | **b** | **x** | **+** | L / R |
  | Xbox | **A** | **Y** | **≡** | LB / RB |
  | PlayStation | **✕** | **△** | píldora de Options | L1 / R1 |

- **Símbolos:** la variante `.fill` del símbolo SF que da GameController (`sfSymbolsName`) cuando existe, o la equivalente rellena de la tabla de respaldo de la fase 2.
- **Sin mando:** teclas blancas tipo tecla (Enter, O, M, Q/E).
- **Hombros** junto a las pestañas: forma de gatillo blanco rellena (`l.rectangle.roundedbottom.fill` o equivalente).

### 6.5 Logo de la tienda (decisión del dueño)

- El dueño pidió el **logo de Steam** donde PS5 pone "PS5". Esto sustituye la regla de la fase 2 (7.8), que usaba un icono genérico de tienda de Hugeicons.
- Se usa la marca de Steam de **Simple Icons** (SVG con licencia CC0; la marca es de Valve).
- Se usa solo para indicar de qué tienda viene el juego.
- Se anota en `THIRD_PARTY_LICENSES.md`.
- El resto de iconos de la interfaz sigue siendo de Hugeicons.

### 6.6 Pantalla completa

- **Siempre** al abrir, sin ajuste. La preferencia de la fase 2 (`console.fullScreen`) desaparece.
- Si el jugador sale de pantalla completa con el atajo del sistema, funciona. La próxima vez vuelve a abrir en pantalla completa.
- La ventana de desarrollo no se ve afectada.

## 7. Cómo se construye

### 7.1 Enfoques considerados

| Pieza | Elegido | Descartado y por qué |
|---|---|---|
| Logros conseguidos | Leer los archivos binarios locales de Steam (7.3) | Steam Web API: necesita clave y perfil público. Solo tienda: da el total, no lo conseguido. |
| Géneros y tráiler | `appdetails` de la tienda, guardado en disco por juego | Leer la caché de la biblioteca de Steam: no trae géneros fiables y su formato es privado. |
| Reproducir tráiler | `AVPlayer` + `AVPlayerLayer` con la URL HLS H.264, `isMuted = true` | DASH/AV1: AVFoundation no reproduce DASH, y AV1 no va en todos los Mac. |
| Navegación | Extender `ConsoleNavigator` (núcleo puro y probado) | Un segundo motor solo para esta pantalla: duplicaría reglas de foco. |

### 7.2 Piezas

**Núcleo (UnboundCore, con pruebas):**
- `BinaryKeyValues`: lector del formato binario KV de Steam. Tipos:
  - `0x00` objeto;
  - `0x01` cadena;
  - `0x02` int32;
  - `0x03` float32;
  - `0x07` uint64;
  - `0x08` fin.
  - Un archivo truncado o con un tipo desconocido lanza un error y no se cae (como el VDF de texto en la fase 2).
- `AchievementReader`: combina el esquema y las estadísticas del usuario. Devuelve **nil** si falta cualquiera de los dos archivos o no se pueden leer (progreso desconocido), y si no, `[Achievement]` con:
  - `apiName`, `name`, `description`, `hidden`;
  - `icon`, `iconGray`;
  - `unlockedAt: Date?`.
  - Calcula `AchievementProgress` (conseguidos / total).
- `StoreInfo`: modelo de `appdetails` (`genres`, `movies`) con su lector JSON.
- `StoreInfoCache`: guarda una copia por juego e idioma, con su fecha:
  - se refresca a los 7 días *(mi decisión)*;
  - una respuesta `success: false` también se guarda, para no repetirla.
- `ConsoleNavigator`:
  - pestañas de género en Inicio, que filtran la fila;
  - pestañas en la página del juego, con foco izquierda/derecha;
  - el menú con "Biblioteca";
  - la Biblioteca como pantalla, en lugar de sección.
  - Mantiene foco por id de juego al cambiar datos.
- `IdleTimer` (lógica pura): decide cuándo empieza y para el tráiler a partir de los eventos de entrada y el estado de pantalla, con el tiempo inyectado para poder probarlo.

**App:**
- `HomeView` nuevo (pestañas, fila, estado vacío);
- `GamePageView` con pestañas;
- `TrailerView` (envoltorio de `AVPlayerLayer`);
- `MenuView` con Biblioteca;
- `HintBar` con glifos rellenos;
- `AchievementIcon` (descarga y caché de iconos en disco, como `ArtworkImage`);
- pantalla completa forzada en `AppDelegate`.

### 7.3 Datos verificados en el bottle real

**Archivos de logros:** en `<Steam>/appcache/stats/`.
- **Esquema** `UserGameStatsSchema_<appid>.bin`:
  ```
  <appid> { stats { <statID> { type, bits { <bit> { name, display { name { english, spanish… }, desc { … }, hidden, icon, icon_gray } } } } } }
  ```
  - Hollow Knight: 63 logros.
  - Los stats sin `bits` son estadísticas, no logros.
- **Usuario** `UserGameStats_<accountID>_<appid>.bin`:
  ```
  cache { crc, PendingChanges, <statID> { data: int32, AchievementTimes { <bit>: unixTime } } }
  ```
  - El logro `bit` de `statID` está conseguido si el bit `bit` de `data` vale 1.
  - Su fecha está en `AchievementTimes[bit]` (si falta, conseguido sin fecha).
  - `accountID` = SteamID64 − 76561197960265728, el mismo cálculo que `localconfig.vdf` en la fase 2.
  - Existe para juegos jugados (p. ej. 5037200 tiene stats 1–3 con fechas de 2026).
  - Hollow Knight tiene el archivo pero sin stats: 0 conseguidos, un dato real.
  - Si el archivo no existe, el progreso es desconocido (6.2).
- **Sin archivo de esquema:** el juego no tiene logros o Steam aún no lo descargó. Se trata como "sin logros".
- **Iconos:** `https://shared.akamai.steamstatic.com/community_assets/images/apps/<appid>/<icon>`.

**Tienda:** `https://store.steampowered.com/api/appdetails?appids=<id>&filters=genres,movies&l=<idioma>`.
- `genres: [{id, description}]`.
- `movies: [{id, name, thumbnail, hls_h264, dash_h264, dash_av1, highlight}]`.
  - Verificado con 5037200: un tráiler con `hls_h264` `.m3u8`.
  - Las antiguas URL `mp4`/`webm` ya no vienen.
- **Una petición por juego.** La tienda limita (≈200 peticiones cada 5 min), así que:
  - se piden en serie y solo para juegos sin copia vigente;
  - un error de red se reintenta en la siguiente apertura, no en bucle.

### 7.4 Cuándo se leen los logros

- Al abrir la página del juego. Leer dos archivos pequeños; el trabajo va fuera del hilo principal con `@concurrent`.
- Al volver de jugar ese juego. Steam escribe las estadísticas al cerrar, así que se usa la segunda lectura de la fase 2, ≈5 s después del `.ended`.
- El vigilante de la fase 2 no observa `appcache/stats`. No hace falta: la página se lee al abrirse.

## 8. Riesgos

| Riesgo | Mitigación |
|---|---|
| Steam cambia el formato de `appdetails` (ya pasó de mp4 a HLS/DASH) | Si no hay `hls_h264`, no hay tráiler. Los géneros son opcionales. Nada se rompe. |
| Steam cambia el formato binario de estadísticas | Error del lector = "sin logros". Prueba con archivos reales en la integración (opt-in, como en la fase 2). |
| La tienda limita peticiones con muchos juegos | Serie, caché de 7 días, se piden solo los instalados. |
| Un juego de la región no existe en la tienda (`success: false`) | Se guarda y se trata como sin géneros ni tráiler. |
| El tráiler gasta datos o batería | Solo en reposo, en primer plano, sin sonido, sin bucle. Se libera el `AVPlayer` al parar. |
| Pantalla completa en un segundo monitor o al abrir con la ventana en otro Space | Se entra en pantalla completa en la pantalla donde se abre la ventana. Prueba manual del dueño. |

## 9. Pruebas

**Unitarias en el núcleo:**
- `BinaryKeyValues`: cada tipo; anidado; archivo truncado; tipo desconocido.
- `AchievementReader` con archivos de muestra:
  - logros conseguidos y pendientes por bit;
  - fecha presente o ausente;
  - ocultos;
  - idioma con caída a inglés;
  - stats sin `bits` ignorados;
  - archivo de usuario sin stats = 0 conseguidos (juego abierto, nada conseguido);
  - sin archivo de usuario = desconocido (nil);
  - sin esquema = desconocido (nil).
- `StoreInfo` con el JSON real de 5037200 guardado como fixture:
  - géneros;
  - tráiler `highlight`;
  - `success: false`.
- `StoreInfoCache`: vigente, caducada a los 7 días, idioma distinto.
- `ConsoleNavigator`:
  - pestañas de género y filtro;
  - foco por id al llegar los géneros;
  - pestañas de la página y foco;
  - menú → Biblioteca → B;
  - estado vacío.
- `IdleTimer`:
  - 30 s exactos;
  - una entrada corta y reinicia;
  - no empieza con panel, en segundo plano ni jugando.

**Comprobaciones del dueño:**
1. Pantalla completa al abrir.
2. Géneros reales y LB/RB.
3. Tráiler a los 30 s, sin sonido, que para con cualquier botón.
4. Logros reales de Just Volleyball (número y fechas) en la página.
5. Pistas blancas con su mando.
6. Biblioteca desde el menú.

## 10. Decisiones que tomé yo (revisables)

1. Pestañas ordenadas por número de juegos y en empate alfabético.
2. 10 juegos por pestaña en Inicio; el resto en Biblioteca.
3. Sin tarjeta "Abrir Steam" en la fila; pasa al menú. Estado vacío propio sin Steam.
4. El tráiler no se repite: al terminar vuelve el arte y el contador se reinicia.
5. Logros en el idioma de la app con caída a inglés; fechas relativas hasta 7 días.
6. Biblioteca sin pestañas de género.
7. Copia de la tienda refrescada cada 7 días.
8. B no hace nada en Inicio.
9. Foco de la página: dos zonas (izquierda y "Jugar"), empieza en "Jugar", y cada logro y cada filtro se pueden enfocar.
10. LB/RB en Inicio llevan al primer juego del género, sin recordar posición y sin dar la vuelta.
11. Con esquema pero sin estadísticas del usuario, los logros son "desconocidos" y no se muestran.

## 11. Lo que queda a criterio de quien lo construya

- Tamaños exactos, tipografía y espaciado, siempre fieles a las maquetas aprobadas.
- Cómo se desplaza la lista de logros y cuántos caben.
- Dónde se guardan en disco la copia de la tienda y los iconos de logros, dentro de `AppPaths`.
- Los textos de los estados vacíos y de error, si hace falta alguno más, en el tono de la fase 2.
