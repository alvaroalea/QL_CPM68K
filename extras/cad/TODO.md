# CAD: pendiente

## 1. Dibujar todo con GSX

Hecho: el CAD solo dibuja con GSX y no tiene ninguna dirección de la pantalla. Al arrancar
mira qué sabe hacer el GSX que haya (`what_gsx` en `src/view.c`) y se adapta.

- [x] Medir antes la velocidad actual de la cruz, del texto y del redibujado, para comparar.
- [x] Cruz del cursor, líneas elásticas y recuadros (`s_cross`, `s_xline`): líneas en modo XOR.
- [ ] El modo XOR (`vswr_mode`, 32) **no es obligatorio** en GSX. Si falta, ahora no hay cruz ni
  líneas elásticas, solo las coordenadas: usar el cursor del propio GSX (28, o escapes 18 y 19).
- [ ] En un GSX sin líneas rápidas la cruz grande va a tirones (unos 100 ms por movimiento):
  medirlo al arrancar y usar una cruz pequeña.
- [x] Borrado y marco: función 3 (toda la pantalla), barras y líneas.
- [x] Letra 5x8 (`s_text`): fuente 2 de GSX, cargada a demanda (ver el apartado siguiente).
- [x] Scroll y pantalla de texto (F1): se copia con la función 109 de GEM (`vro_cpyfm`), que ahora
  tiene el BIOS. Si no está, se redibuja al volver, y el texto sube media pantalla cada vez.
- [x] Tamaño de la pantalla, proporción del píxel y zona de dibujo según GSX y la letra
  (`v_open`, `v_font`, `v_layout` en `src/view.c`). El menú principal, con la fuente 1.
- [ ] Quedan fijos los 4 colores. Sin probar con otro tamaño de pantalla.
- [x] Volver a medir. Lo que iba lento se ha acelerado en el GSX: texto, líneas y rellenos sólidos.

Segundos en `qlemu`: el CAD con acceso directo, y todo por GSX con el BIOS actual:

| Script | Directo | GSX |
|---|---|---|
| 60 órdenes `ID` (solo texto) | 15,2 | 8,6 |
| `PLATE` | 34,8 | 24,2 |
| `COLUMBIA` | 85,5 | 47,3 |

### La fuente cargable

El GSX original (*GSX Programmer's Guide*, 1983, <http://z80.eu/downloads/gsx-pgr.pdf>) elige
fuentes con `vst_font` (21), pero no las carga: vienen en el driver. Se usan los números de GEM,
`vst_load_fonts` (119) y `vst_unload_fonts` (120), que ya tiene el VDI de `gem/`. No se ofrece como
un tamaño más de `vst_height`: GSX empieza con la altura mínima, y los programas que no eligen
tamaño saldrían con la letra pequeña.

- [x] BIOS, 119: el programa lee el fichero en su memoria y pasa la dirección en `contrl[7-8]`
  (añadido nuestro: en GEM los ficheros los lee el driver, según `ASSIGN.SYS`). Devuelve en
  `intout[0]` cuántas fuentes ha añadido.
- [x] BIOS, 120: la descarga. También se vuelve a la fuente 1 al abrir la pantalla y al regresar al
  CCP, porque la memoria del programa ya es de otro.
- [x] BIOS, `vst_font`: aceptar la 2 si está cargada; `vst_height` devuelve el tamaño de su celda.
- [x] BIOS: rutina rápida de texto para x1, por bytes y no píxel a píxel. Vale también para la 6x10.
- [x] Fichero `5X8.FNT`, en el formato de GEM. El BIOS solo acepta ancho fijo de hasta 8 píxeles.
- [x] CAD: poner `intout[0]` a 0 antes de llamar a la 119. Si sigue a 0 (otro GSX, o un BIOS
  anterior), usar la fuente 1 y adaptarse a su celda.
  El manual (pág. C-3) lo garantiza: «If an opcode is out of range then no action is performed».
  Llamar con `contrl[1]` a 0 (sin coordenadas) y mirar `intout[0]`, no `contrl[4]`.
- [x] Probar el CAD con un GSX sin 119 y 120: el BIOS actual sirve para eso.
- [x] Comprobar que el sistema, que crece, sigue cabiendo en el disco de arranque.
- [x] Colores iniciales de GSX como en el manual: 0 negro, 1 rojo, 2 verde, 7 blanco, y del 3 al 6
  el más parecido. El CAD pide 7, 1 y 2.
- [ ] Con un GSX de más colores, el CAD sigue usando solo cuatro: aprovechar los demás (azul, cian,
  amarillo, magenta). En la lista de lo dibujado el color ocupa 2 bits; está libre el 14.

## 2. Llevarlo a otro CP/M-68K

La pantalla ya no lo impide. Faltan el teclado y el ratón: el CAD usa las funciones 42 y 43 del BIOS,
que son nuestras, y sin ellas sale con *CAD needs a newer BIOS*. Hay dos caminos, que se pueden
combinar: que el CAD funcione sin ellas, o añadirlas al otro BIOS.

### El CAD con CP/M estándar

Como con GSX: mirar al arrancar si están, y si no, usar solo lo normal de CP/M-68K. Así el
mismo `CAD.68K` valdría para el QL y para otros.

- [ ] Sin la 42: teclas con la consola del BDOS. Teclas alternativas para F1 y los cursores,
  y sustituir SHIFT, el reloj de 50 Hz (`k_ticks`), la espera (`k_idle`) y el pitido (carácter 7).
- [ ] Sin la 43: sin ratón, mover la cruz con el teclado. Un error de disco cierra el programa:
  avisar, o buscar cómo recuperarse.
- [ ] `con_reset` (al salir) y `lst_ok`: comprobar qué es propio nuestro y sustituirlo.
- [ ] Probarlo aquí con un BIOS del QL sin la 42 ni la 43. No equivale a otro ordenador.
- [ ] Probar otra resolución y otro número de colores (hoy, 4 fijos).
- [ ] Probar en monocromo. Según el manual hay dos índices, 0 negro y 1 blanco (en impresora, al
  revés), y `intout(14)` = 2 al abrir. Un índice mayor es el 1, así que todo saldría blanco sin
  tratarlo aparte. Falta:
  - Distinguir las capas y los objetos: solo quedan los tipos de línea.
  - La opción resaltada del menú si además falta el modo transparente (32): hoy va en rojo, que
    saldría blanco como las demás. Marcarla de otra forma, por ejemplo con `>`.
- [ ] Probar con un GSX-68K original, si aparece alguno.
- [ ] Memoria: pide 440K libres. Ver si se puede bajar, porque muchos equipos tenían menos.

### Las funciones 42 y 43 en el otro BIOS

- [ ] Especificación de los ganchos, sin nada del QL, con un número de versión para que un
  programa sepa si los tiene. Hoy están descritos en `src/gem.s` del BIOS.
- [ ] `gem/src/mouse/serial.s`: separar el protocolo (Microsoft, Mouse Systems) del puerto (abrir,
  velocidad, el caso del 8049).
- [ ] `MOUSETST.68K`: enseña en la consola la posición y los botones, para probar un ratón sin
  tener gráficos.
- [ ] Si no hay fuentes del otro BIOS: estudiar un residente que intercepte `trap #3` y el vector
  del reloj.
- [ ] Elegir la máquina: qué ratón y pantalla tiene, y si hay fuentes de su BIOS.

## 3. Lo que falta respecto a AutoCAD 10

- [ ] `WBLOCK`, e insertar otro fichero como bloque.
- [ ] `PRPLOT` (impresora matricial).
- [ ] `PURGE`, `RENAME`, `TIME`, `SKETCH`, `SHAPE`, atributos (`ATTDEF`), Spline en `PEDIT`, AutoLISP.
- [ ] Cotas que se actualicen al estirar la pieza (hoy son como con DIMASO en OFF).
- [ ] Tramas con los patrones de AutoCAD (hoy son las de GSX).
- [ ] Grabar DWG (hoy solo los lee).

## 4. Sin comprobar

- [ ] En un QL real.
- [ ] `PLOT` con un plotter real.
- [ ] Entidades 2D de un DWG grabado por AutoCAD: solo se han probado con uno fabricado aquí.
- [ ] El aviso de poca memoria al arrancar: no se ha visto salir. Con `RAMTOP` 640, CP/M avisa antes.

## 5. Cuelgue al mover el ratón en sQLux

Es un fallo de sQLux, no del CAD: si al ejecutar `STOP` ya había una interrupción pendiente, la CPU
se queda parada dentro del manejador.

- [ ] Aplicar en sQLux `build/sqlux-fix/stop-mouse.patch`. `build/` no está en git: guardar el
  parche y `stoptest.s` en otro sitio.
- [ ] Probar la parte del ratón THOR del parche, que solo se ha compilado.
