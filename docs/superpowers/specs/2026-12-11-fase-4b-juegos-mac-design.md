# Fase 4b: juegos de Mac instalados fuera de Steam

Va después de la 4a (Steam de Mac). Los instaladores `.exe` sueltos pasan a ser la **fase 4c**, con su propio diseño.

Cambia una decisión del diseño general (`2026-12-09-unbound-design.md`, §1): allí las apps de Mac que no son de Steam no aparecían en la v1. Ahora aparecen las que macOS marca como juegos (decidido con el dueño, 2026-12-11).

## Intención

El dueño tiene *League of Legends* instalado en su Mac y quiere que Unbound lo reconozca, como ya hace con los juegos de los dos Steam. La consola debe reunir todo a lo que juega, venga de donde venga.

Éxito: al abrir Unbound, *League of Legends* está en la Biblioteca sin configurar nada, con portada y marca "Mac". Al pulsar Jugar se abre, Unbound se aparta y no vuelve a ponerse delante mientras LoL arranca o se juega. Al cerrar LoL, Unbound vuelve con el juego enfocado y el tiempo jugado sumado.

## Objetivos

- Detectar solos los juegos instalados en las carpetas Aplicaciones, sin una lista de juegos admitidos.
- Mostrarlos mezclados con los demás en Inicio y en Biblioteca.
- Abrirlos y vigilarlos con el mismo flujo que los juegos de Mac de la 4a.
- Poder ocultar lo que no interese, y deshacerlo.
- Que los juegos que se instalan o se borran aparezcan o desaparezcan solos.

## No objetivos

- Instaladores `.exe` (fase 4c).
- Leer la biblioteca de launchers (Epic, GOG Galaxy, Battle.net). Sus juegos solo salen si se instalan como app en Aplicaciones con la marca de juego.
- Juegos de iPhone o iPad instalados en el Mac, y los que trae macOS (Ajedrez).
- Añadir a mano una app sin la marca de juego, y elegir la portada.
- Logros, tráiler y género de estos juegos: no hay de dónde leerlos.
- Que LoL se juegue con mando. Se abre con él; se juega con ratón y teclado.

## Anti-objetivos (sería un fracaso aunque funcione)

- Que Unbound salte al frente en mitad del arranque o de una partida.
- Que Unbound no vuelva nunca porque quedó abierto un proceso auxiliar.
- Que Unbound cierre, modifique o borre un juego o el cliente de Riot.
- Leer, guardar o registrar los argumentos de los procesos de Riot: llevan claves de la sesión. De ellos solo se mira la ruta del ejecutable, y nunca se escriben en un registro.
- Que cambie algo de los juegos de Steam.

## Restricciones

Las de la 4a: Swift 6, macOS 15, núcleo en `UnboundCore` con Swift Testing, iconos de Hugeicons, textos en `App/Localizable.xcstrings` con su inglés, Reduce Motion. En las pruebas no se cierra LoL, el cliente de Riot, Steam ni CrossOver.

## Enfoques considerados

1. **Detectar los juegos de Aplicaciones por su marca (elegido por el dueño).** Cada app declara su categoría (`LSApplicationCategoryType`). Sirve para cualquier juego. A cambio, puede colarse algo que no sea un juego, y un juego sin la marca no sale.
2. **Reconocer solo LoL.** Más simple, pero cada juego nuevo exige programarlo.
3. **Añadirlos a mano.** Sirve para cualquier app, pero no reconoce nada sola.

## Lo que se comprobó en el Mac del dueño

- De 86 apps en `/Applications`, solo dos llevan la marca de juego: `com.riotgames.leagueoflegends` y `com.epicgames.eglv2` (el launcher de Epic).
- `~/Applications/Hollow Knight.app` es un acceso directo creado por Steam y no lleva la marca ni identificador: no duplica el juego.
- El cliente y la partida de LoL corren desde dentro de `League of Legends.app`. El cliente de Riot vive fuera, en `/Users/Shared/Riot Games`, y puede quedarse abierto.
- **LoL se reinicia al arrancar:** el 11-12 su cliente se abrió a las 12:59:06, se cerró, y otro se abrió a las 12:59:36.
- **LoL deja auxiliares abiertos:** el proceso de informes de fallos (`LeagueCrashHandler`) del primer cliente seguía vivo horas después de que este se cerrara. Está dentro de la app, así que hoy contaría como "el juego sigue abierto".

## Cómo funciona (lo decidido)

### Qué cuenta como juego
- Se miran `/Applications` y `~/Applications`, y las carpetas que haya dentro de ellas, un solo nivel.
- Entra toda app cuya categoría sea `public.app-category.games` o una de sus variantes (`…-games`, como `role-playing-games`).
- Quedan fuera, por identificador: las apps sin identificador (como los accesos directos que crea Steam), Unbound, Steam (`com.valvesoftware.*`), CrossOver y sus lanzadores (`com.codeweavers.*`), y los launchers que solo son tiendas: Epic, Riot, GOG Galaxy, Battle.net, EA y Heroic. *(Mi decisión: lista corta en un solo sitio; lo que se escape se oculta a mano.)*
- Su identificador en Unbound es `mac-app:<bundle id>`. Favoritos, sesiones y ocultos van por él. Si la misma app está dos veces, gana la de `/Applications`.
- El nombre es el que muestra Finder.

### En la consola
- Salen mezclados con los demás, con la marca "Mac" de la 4a. En la página, la línea de la tienda dice "Mac", sin el logo de Steam.
- En Inicio salen en "Todos", sin pestaña de género. El orden es el de siempre, así que un juego que nunca abriste con Unbound queda al final, y puede no caber en las 10 portadas de Inicio hasta la primera partida. En Biblioteca está siempre.
- Tiempo jugado y última vez: solo lo que se juegue desde Unbound. Antes de la primera partida se ve "–".
- Tamaño en disco: se calcula en segundo plano. Mientras no se sepa, se ve "–".
- Sin Steam instalado, la consola funciona igual con estos juegos. Los textos de "no hay juegos" solo salen si de verdad no hay ninguno.

### Portada
- Para cualquier app: portada generada con su icono grande, el nombre y un degradado del color dominante del icono. El mismo color llena el fondo de Inicio y de la página. *(Es lo que el diseño general preveía para los juegos manuales.)*
- Para *League of Legends*: imágenes oficiales públicas de Riot (Data Dragon), vertical para la portada y apaisada para el fondo. Se descargan y se guardan como las de Steam, no van dentro de Unbound. Sin conexión se usa la portada generada. *(Mi decisión: una tabla pequeña de identificador → imágenes, hoy con una sola entrada.)*
- **Imágenes propias** *(añadido el 2026-12-11, a petición del dueño)*: si existe `Artwork/custom/<identificador o número de Steam>/capsule.png` o `hero.png` (también `.jpg`) en la carpeta de datos de Unbound, esa imagen gana a cualquier otra. Portada 600 × 900, fondo 3840 × 2160. Sobre una portada propia no se escribe el nombre, y la marca "Mac" va abajo a la izquierda para no tapar el logo. Son del Mac de cada uno: no van en el repositorio.
- El README añade el aviso que pide Riot a los proyectos de fans: Unbound no está respaldado por Riot Games.

### Abrir y vigilar
- Jugar abre la app, como un doble clic en Finder. Si ya estaba abierta, pasa al frente y cuenta como partida desde ese momento, igual que en la 4a.
- El juego corre mientras haya un proceso con su ejecutable dentro de la app, **sin contar los de informes de fallos** (ejecutables cuyo nombre contiene "crashhandler", "crashpad" o "crashreport", sin distinguir mayúsculas; "crash" a secas dejaría fuera a *Crash Bandicoot*).
- **Arranque con reinicio:** durante los 2 primeros minutos, Unbound solo da el juego por cerrado si lleva 60 s sin ningún proceso. Después, vuelve en la primera comprobación, como hoy (unos 5 s). Coste: si abres LoL y lo cierras enseguida, Unbound tarda hasta un minuto en volver solo. *(Mi decisión. Solo para estos juegos; los de Steam no cambian.)*
- La sesión acaba cuando se vio el juego por última vez, sin sumar esa espera.
- Si no se abre en 60 s, el aviso ofrece solo "Volver", porque aquí no hay un Steam que abrir.
- Un cliente como el de LoL puede quedarse abierto mucho rato. Si pulsas Jugar en otro juego, hoy no pasa nada y no se explica. Ahora sale una línea: "*League of Legends* sigue abierto". Si pulsas Jugar en el mismo juego, pasa al frente y Unbound se aparta otra vez. *(Mi decisión; vale para todos los juegos, porque el silencio confunde igual.)*

### Gestionar
- Opciones: Favorito, Ver archivos y **Ocultar**. No hay Desinstalar: Unbound no borra apps.
- Un juego oculto desaparece de Inicio. En Biblioteca pasa al final de la cuadrícula, atenuado y con la marca "Oculto". Su página sigue abriéndose, y ahí la opción dice **Mostrar**. *(Mi decisión: así se recupera sin una pantalla nueva.)*
- Solo se ocultan estos juegos; los de Steam se desinstalan desde su Steam.

### Vigilar cambios
- Se vigilan las dos carpetas Aplicaciones, pero solo interesa que una app aparezca, desaparezca o cambie su `Info.plist`. LoL escribe registros sin parar dentro de su propia app, y eso no debe releer la biblioteca.

### Salir de Unbound
- Uno de estos juegos abierto no bloquea la salida ni se cierra, como los de Mac de la 4a.

## Lo que queda a criterio de quien lo construya

- Cómo se representa un juego sin número de Steam. Hoy `LibraryItem.appID` es obligatorio y arte, logros, género y tráiler dependen de él.
- Dónde vive la espera del arranque (`PlayTracker` u otra pieza), siempre que se pruebe sin relojes reales.
- Cómo se calcula el tamaño sin bloquear la app.
- El dibujo de la portada generada y de la marca "Oculto", con los estilos que ya existen.

## Pruebas a mano del dueño

1. LoL aparece solo en Biblioteca con su portada; el launcher de Epic no.
2. Jugar LoL con su cliente cerrado: Unbound no salta al frente durante el arranque.
3. Jugar una partida y cerrar LoL: Unbound vuelve y suma el tiempo.
4. Ocultar LoL y volver a mostrarlo.
5. Con LoL abierto, pulsar Jugar en *Hollow Knight*: sale el aviso.
