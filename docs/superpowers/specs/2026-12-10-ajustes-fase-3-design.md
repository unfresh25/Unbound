# Ajustes de la fase 3: abrir juego, menú y Steam en la Biblioteca

Cambio pequeño sobre la fase 3, pedido por el dueño tras probarla. Maqueta aprobada:
`.superpowers/brainstorm/12700-1796960292/content/ajustes-fase3.html` (escenas 1b, 2, 3 y 3b).

## Por qué

- El panel "Abriendo…" tapa el juego con una ventana. El dueño quiere que al abrir un juego
  solo quede su fondo, como en una consola.
- El menú (+) actual (lista vertical en un panel) "está horrible", y mezcla navegar
  (Biblioteca, Salir) con controlar Steam.
- Steam es una tienda: debe vivir en la Biblioteca con su logo donde va la portada de un juego,
  igual que Epic y los .exe cuando lleguen.

## Qué se construye

1. **Abrir un juego.** Mientras se abre, en vez del panel: el fondo (hero) del juego a pantalla
   completa, sin logo, sin barra, pestañas, fila ni pistas. Un zoom muy lento (6 s) y un giro
   pequeño de carga abajo a la derecha. B (o confirmar) sigue cancelando como hoy, sin pista
   visible. Si falla, sale el aviso de error de siempre. Con "reducir movimiento", sin zoom.
2. **Menú (+), estilo centro de control.** Sobre el arte oscurecido sube desde abajo una barra:
   a la izquierda "Unbound" y "Mando conectado" (o "Teclado"); a la derecha tres botones
   cuadrados grandes: **Inicio**, **Biblioteca**, **Salir de Unbound**. El enfocado es blanco
   con el icono oscuro y un poco más grande, con su nombre debajo. ← → mueven el foco.
   Pistas: Ⓐ Volver, Ⓑ Elegir (según el mando). Abrir, Cerrar e Instalar Steam salen del menú.
3. **Steam en la Biblioteca.** Arriba, sección "Tiendas" con una portada de Steam del mismo
   tamaño que las de los juegos: degradado de la marca y el logo de Steam en blanco, y "Steam"
   debajo. Sin estado ("Abierto"/"Cerrado"), por decisión del dueño. Debajo, "Juegos · N" y la
   cuadrícula de siempre.
   - Confirmar sobre Steam: lo abre; si no está instalado, lo instala.
   - Opciones sobre Steam (solo si está instalado): un menú pequeño junto a la portada con
     "Abrir Steam" y "Cerrar Steam".

## Enfoques considerados

- **Elegido: cambiar solo cómo se dibujan los diálogos `.opening` y `.menu`**, y añadir la tienda
  como un foco más de la Biblioteca en `ConsoleNavigator`. El flujo de abrir un juego
  (`PlayTracker`, `.dismissOpening`, `.openFailed`) no cambia.
- Descartado: un estado nuevo "lanzando" fuera de los diálogos. Duplicaría la lógica de cancelar
  y de error que ya funciona y está probada.
- Descartado: Steam como un "juego" falso en la lista `library`. Mezclaría tiendas con juegos en
  favoritos, páginas, logros y tráiler.

## Decisiones mías (corregibles)

- El menú abre con el foco en el otro sitio: en Inicio (sin página abierta) enfoca Biblioteca;
  en la Biblioteca o en una página enfoca Inicio.
- "Inicio" cierra la página abierta y vuelve a la fila de Inicio en el mismo juego.
- Sin Steam instalado no hay estado en la portada; la pista del botón dice "Instalar Steam".
- En la Biblioteca, ↑ desde la primera fila de juegos va a Steam; ↓ desde Steam va al primer juego.
  Con la Biblioteca vacía, el foco está en Steam.
- Con el foco en Steam, el fondo es el degradado neutro (no hay juego enfocado) y no hay tráiler.

## Fuera de alcance

Epic, .exe sueltos y cualquier otra tienda; cambiar el aviso de error al abrir.
