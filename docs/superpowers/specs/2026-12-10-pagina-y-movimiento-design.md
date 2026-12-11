# Página del juego nueva y movimiento en cada desplazamiento

Pedido por el dueño tras probar los ajustes de la fase 3. Prototipo aprobado ("del resto todo
estoy de acuerdo"): `.superpowers/brainstorm/12700-1796960292/content/pagina-movimiento.html`.
Referencia de la página: la página de juego de PS5 que envió el dueño.

## Por qué

- La página del juego con columna oscura no se parece a una consola; el dueño quiere la de PS5:
  el arte a toda pantalla y todo abajo.
- La app cambia de estado de golpe o con fundidos. El dueño quiere movimiento real en cada
  desplazamiento ("view transitions"), no solo fundidos.

## Qué se construye

1. **Un solo fondo.** El arte del juego enfocado vive en la raíz y no se mueve entre Inicio, la
   Biblioteca y la página; solo cambian sus degradados (Inicio, Biblioteca más oscura, página).
   Las pantallas son solo la interfaz encima.
2. **Página del juego, como la referencia.** Arte a toda pantalla (se acerca un 5 % al abrir).
   Abajo a la izquierda: pestañas (LB Jugar · Logros · Gestionar RB), "Steam", el nombre en grande
   y los datos (Jugado, En disco, Última vez). A la derecha: progreso de logros y la caja "Jugar".
   En Logros el bloque del título sube arriba y la lista sale debajo; en Gestionar las opciones van
   bajo el nombre. "Últimos logros" sale de la pestaña Jugar.
3. **Abrir un juego.** El fondo se queda tal cual. Toda la interfaz se desplaza hacia el borde más
   cercano: lo que está en la mitad de arriba sube y sale, lo de la mitad de abajo baja y sale.
   Queda el giro pequeño de carga abajo a la derecha. Si se cancela o falla, la interfaz vuelve
   por el mismo camino. (Sustituye al fondo opaco con zoom de `LaunchView`.)
4. **Movimiento.**
   - Fila de Inicio y Biblioteca: el arte nuevo entra desde el lado hacia el que te mueves
     (desplazamiento + escala 1.04 → 1) y el viejo sale hacia el contrario. La portada enfocada
     crece (Inicio) o se escala 1.05 (Biblioteca).
   - Pestañas de género y de la página: el aro azul se desliza hasta la nueva; el contenido se
     empuja hacia el lado del movimiento.
   - Abrir la página: la interfaz de Inicio baja y se va; la de la página sube por partes
     (pestañas, tienda, nombre, datos, caja Jugar), 45 ms entre cada una. Volver, al revés.
   - Inicio ↔ Biblioteca: Inicio sube y sale, la Biblioteca entra desde abajo por secciones; volver
     es el camino inverso.
   - Menú (+): la barra sube, los botones entran uno a uno y el recuadro blanco se desliza entre
     botones.
   - Paneles: escala 0.96 y subida de 8 pt. Logros: las filas entran escalonadas.
   - Todo dura menos de 0,5 s, con la curva fuerte de salida; las salidas son más rápidas que las
     entradas. Con "reducir movimiento": fundidos cortos, sin desplazamientos ni escalas.

## Enfoques considerados

- **Elegido: fondo compartido en la raíz y transiciones de SwiftUI** (`transition`,
  `matchedGeometryEffect`, `visualEffect`), con la dirección del último movimiento como dato del
  navegador (`lastDirection`), probado con `swift test`.
- Descartado: animar cada pantalla entera. Movería también el fondo, y el dueño quiere que el fondo
  se quede.
- Descartado: calcular la dirección en las vistas con estado propio. Se desincroniza al cambiar de
  pantalla y no se puede probar.

## Decisiones mías (corregibles)

- La dirección de las pestañas del género y de la página también decide hacia dónde se empuja el
  contenido (RB a la derecha, LB a la izquierda).
- El cambio de pistas de botones sube 6 pt mientras aparece.
- En la Biblioteca, con el foco en Steam, el fondo es el degradado neutro.

## Fuera de alcance

La portada que crece hasta llenar la pantalla al abrir un juego (descartada por el dueño); sonido.
