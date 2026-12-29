# CAD.68K: dibujo 2D al estilo de AutoCAD Release 10

Programa de dibujo para CP/M-68K en el Sinclair QL, en C con las partes críticas en
ensamblador. Dibuja con el GSX-68K del BIOS y usa los controladores de ratón de GEM
(`gem/src/mouse`). Los comandos, sus preguntas y sus opciones son los de AutoCAD 10,
en inglés. No es código de Autodesk ni tiene relación con esa empresa.

    make cad                              # build/cad/cad.img, un disco para B:
    python3 extras/cad/test/test_cad.py   # pruebas en el emulador

    B:
    CAD              menú principal
    CAD COLUMBIA     abre COLUMBIA.DXF o, si no existe, COLUMBIA.DWG

Hace falta arrancar con el `build/cpm68k_boot.img` actual (`make cad` lo hace también): con un
BIOS anterior a los controladores de ratón cargables sale *CAD needs a newer BIOS*. No funciona
dentro de GEM. Si al arrancar hay otro ratón que no sea el QIMI, se copia su
controlador una vez: `PIP B:MOUSE.SYS=B:SER1MICR.MOU` (también `QIMSI`, `SER2MICR`,
`SER1MSYS`, `SER2MSYS`).

## El disco

| Fichero | |
|---|---|
| `CAD.68K` | el programa |
| `MOUSE.SYS`, `*.MOU` | controladores de ratón |
| `SIMPLEX.SHX`, `COMPLEX.SHX` | letras vectoriales: palo seco y con remates |
| `COLUMBIA.DXF`, `PLATE.DXF`, `HOUSE.DXF` | dibujos de prueba; los `.SCR` son los comandos que los hacen (`SCRIPT`) |

`COLUMBIA.DXF` es el orbitador visto desde arriba, con la cabina a la derecha: un homenaje al
dibujo de las primeras versiones de AutoCAD. **No es una copia ni un calco** de aquel: está
dibujado desde cero para este disco, con las medidas públicas del orbitador (largo 122,17 pies,
envergadura 78,06, bodega de 60) y los detalles a ojo. Se distribuye con la licencia del proyecto.

## Uso

- La letra 5x8 es `5X8.FNT`, un tipo de letra de GEM que el CAD carga en GSX (función 119) y quita
  al salir. Si falta el fichero, o GSX no sabe cargarlo, usa la letra de la consola: caben
  menos columnas y la zona de dibujo y el menú se ajustan (los menús largos acaban en `more...`).
  El menú principal siempre va con la letra de la consola.
- Abajo, dos líneas de comandos con letra de 5x8; a la derecha, el menú de pantalla; arriba,
  la capa, los modos y las coordenadas.
- Ratón: botón izquierdo, punto; derecho, ENTER. Sin ratón, los cursores mueven la cruz (con
  SHIFT, más deprisa) y ENTER marca.
- Puntos: `x,y`, `@dx,dy`, `@dist<ángulo`, `@`. Modos de referencia: `END MID CEN NOD QUA INT
  INS PER TAN NEA`, y `OSNAP` para dejarlos puestos.
- El espacio es ENTER, y ENTER solo repite el último comando. `^C` o ESC cancelan.
- F1 texto/dibujo, F2 coordenadas, F3 rejilla, F4 orto, F5 snap.
- `'ZOOM`, `'PAN`, `'REDRAW`, `'VIEW`, `'SETVAR` y `'HELP` valen dentro de otro comando.

**Dibujo:** POINT LINE CIRCLE ARC PLINE DONUT POLYGON ELLIPSE SOLID TRACE TEXT DTEXT HATCH
BLOCK INSERT MINSERT DIM DIM1 (HOR VER ALI ROT RAD DIA ANG LEA CEN).
**Edición:** ERASE OOPS MOVE COPY ROTATE SCALE MIRROR STRETCH ARRAY OFFSET FILLET CHAMFER TRIM
EXTEND BREAK EXPLODE CHANGE CHPROP PEDIT DIVIDE MEASURE U UNDO REDO.
**Vista:** ZOOM PAN REDRAW REGEN VIEW VPOINT PLAN FILL QTEXT.
**Ajustes:** LAYER COLOR LINETYPE STYLE LIMITS UNITS SNAP GRID ORTHO OSNAP APERTURE BLIPMODE SETVAR.
**Impresión:** PLOT.
**Consulta y ficheros:** LIST DBLIST DIST ID AREA STATUS HELP SAVE END QUIT NEW DXFIN DXFOUT
SCRIPT DELAY FILES.

## PLOT

Dibuja en un plotter **HPGL**, por `LST:` o en un fichero `.PLT`. Pregunta lo mismo que
AutoCAD 10: qué parte (Display, Extents, Limits, View, Window), fichero o no, unidades, origen,
tamaño, giro, ancho de pluma, número de plumas y escala (`1=50`, o `F` para que quepa). Las
respuestas valen para el siguiente PLOT, hasta salir del programa.

- `LST:` es SER2 a 9600 baudios. Se cambia con `SERCFG` antes de arrancar el CAD. Si el
  plotter para la transmisión se le espera; `^C` cancela y levanta la pluma.
- **Con el ratón serie en SER2** hay que plotear a fichero, o pasar `LST:` a SER1. Además, con un
  8049 (sin Hermes) un ratón serie en cualquier puerto deja la salida a 1200 baudios.
- Un fichero se manda después con `PIP LST:=PLATE.PLT`, o se abre en un PC con un visor de HPGL.
- El color 1 va con la pluma 1, el 2 con la 2, etc. Con una sola pluma, todo va con ella.
- Los tamaños (A4, A3, A y B) son aproximados a lo que alcanza un plotter de sobremesa. Se puede
  dar otro, hasta 800 mm. El origen es la esquina inferior izquierda del plotter; los grandes lo
  tienen en el centro.
- Las áreas se rellenan con líneas separadas el ancho de la pluma, y las tramas se dibujan con
  líneas parecidas a las de la pantalla. Solo usa IN, SP, PU, PD y LT.

## Formatos

- **DXF** ASCII: lee y escribe. Escribe como AutoCAD 10 (AC1006).
- **DWG** de Release 10 (AC1006): **solo lee**; SAVE lo graba como DXF. Los DWG de otras versiones
  se rechazan con un aviso.
- Lo que no se entiende se cuenta y se avisa al cargar.

El formato DWG no está publicado. Con un dibujo real de Release 10, que no se incluye, solo se
han podido comprobar las tablas, los bloques, INSERT, las líneas y las caras 3D. LINE, ARC,
CIRCLE, TEXT, POLYLINE y las demás entidades 2D están probadas solo con un DWG fabricado aquí
(`test/mkdwg.py`), no con uno de AutoCAD. Cada registro lleva su tamaño, y el que no cuadra
se salta.

## Diferencias con AutoCAD 10

- Solo dibuja y edita en 2D. El 3D de un fichero se conserva y se puede **ver** con VPOINT, sin
  ocultar líneas.
- Las cotas son líneas, flechas y texto sueltos, como con DIMASO en OFF.
- HATCH rellena con las tramas de GSX. En el DXF va como una polilínea cerrada con un comentario
  delante, que otros programas verán sin relleno.
- Los tipos de línea son los de GSX: sus trazos no cambian con la escala.
- No hay WBLOCK, ATTDEF, SHAPE, PRPLOT, SKETCH, AutoLISP, ni Spline en PEDIT.
- La pantalla tiene 4 colores: los demás se dibujan con el más parecido. El número se conserva.

## Velocidad (emulador)

Cargar `CAD.68K` lleva unos 20 segundos. Un dibujo 3D de 830 entidades tarda 11 en leerse como
DWG, 34 como DXF y 11 en redibujarse entero.

## Fuentes

- `src/view.c`: la vista y todo lo que va a la pantalla, siempre con GSX.
- `src/cadasm.s`: transformación de puntos, recorte, teclado y ratón.
  `src/cadfp.s`: coma flotante IEEE de doble precisión. `fonts/font5x8.inc` es la letra 5x8 de
  X Window (dominio público), con tres signos cambiados.
- `src/*.c`: `cmds` (comandos y menú), `ui` (diálogo), `view` (vista), `db` (dibujo y deshacer),
  `geom`, `draw`, `edit`, `dxf`, `dwg`, `util`.
- Letras: *The Hershey Fonts were originally created by Dr. A. V. Hershey while working at the
  U. S. National Bureau of Standards*, en el formato JHF de
  [hershey-fonts](https://github.com/kamalmostafa/hershey-fonts). `tools/mkshx.py` las pasa a SHX.
