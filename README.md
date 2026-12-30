# CP/M-68K 1.3 para Sinclair QL + Trump Card + tarjeta OS de QICT

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Port de CP/M-68K 1.3 (Digital Research) a un QL con:

- **Trump Card** (Miracle Systems): 768K de RAM (896K en total) y controladora
  de disco WD1770.
- **Tarjeta "OS MODULE ISS.C" de QICT (1984)**, la de este proyecto KiCad:
  1 KB de RAM que se superpone a $000-$3FF (la tabla de vectores del 68008)
  cuando se escribe en $3FE.

CP/M-68K necesita poder escribir los vectores de excepción (trap #2 para el
BDOS, trap #3 para el BIOS, interrupciones...) y en el QL están en ROM. Esa es
precisamente la función de la tarjeta OS.

## Uso

1. Grabar `build/cpm68k_boot.img` en un disquete DD de 3,5" (720K, formato
   IBM MFM 80 pistas, 2 caras, 9 sectores de 512 bytes, orden de sectores
   cilindro/cara/sector), por ejemplo con una Greaseweazle. Es un disco QDOS
   normal: el QL lo lee con `DIR flp1_`.
2. Arrancar el QL con el disco en FLP1_. El fichero `boot` hace:
   `a=RESPR(...): LBYTES flp1_cpm68k_bin,a: CALL a`
3. Aparece `A>`.

Si la tarjeta OS no está, el cargador vuelve a BASIC con *not found* y el
programa `boot` muestra un aviso.

### Unidades

| CP/M | QDOS  | Formato aceptado |
|------|-------|------------------|
| A:   | FLP1_ | CP/M o QL (solo lectura) |
| B:   | FLP2_ | CP/M o QL (solo lectura) |
| C:   | FLP3_ | CP/M |
| D:   | FLP4_ | CP/M |

Al arrancar, el BIOS busca el adaptador de cuatro unidades (un 74LS138) igual que
la ROM de la Trump Card. Sin él, D: usa la línea DS2, que la tarjeta no trae conectada.

- **Discos QL (QDOS nivel 1, 'QL5A')**: el BIOS construye en memoria un
  directorio CP/M a partir del directorio QDOS y lee los ficheros a través del
  mapa QDOS. `cpm68k_bin` aparece como `CPM68K.BIN` y `pip_68k` como
  `PIP.68K` (el último `_` o `.` seguido de 1-3 caracteres separa la
  extensión). La unidad queda en solo lectura (BDOS `ro_dsk`); si se intenta
  escribir, CP/M-68K da su mensaje estándar *Disk change error*. No se ven
  subdirectorios de nivel 2. Los textos QDOS terminan las líneas con LF, no
  con CR+LF.
- **Discos CP/M**: el mismo formato físico que el QL. Pista CP/M =
  cilindro·2+cara, 36 registros por pista, la pista 0 está reservada (el
  sector 1 lleva un identificador), bloques de 2K, 128 entradas de
  directorio, 714K en total y 594K libres al formatear.
- El tipo de disco se detecta al entrar en la unidad, y también al leer el
  directorio si la unidad lleva más de 2 s parada. Así se puede cambiar un
  disco QL por uno CP/M (o al revés) sin pulsar ^C, siempre que el motor se
  haya parado.

### Preparar discos CP/M

```
A>QLFMT B:        formatea las 160 caras de pista e inicializa el directorio
A>QLFMT B: /Q     solo escribe un directorio vacío (disco ya formateado,
                  p. ej. con FORMAT flp2_ desde QDOS)
A>PIP B:=A:*.*    copia todo el disco QL de arranque a B:
```

Desde Linux: `tools/cpmdisk.py new|ls|get|put IMG ...` crea y lee imágenes
de disco CP/M de este formato. `tools/mkqldisk.py` crea discos QDOS.

### Consola

- 80×25 caracteres sobre la pantalla en modo 4, con la fuente de la ROM del
  QL en celdas de 6×10.
- Códigos de control ADM-3A con un subconjunto de VT52:
  - BEL, BS, TAB, LF, CR.
  - ^K arriba, ^L derecha, ^Z borra la pantalla, ^^ cursor a inicio.
  - `ESC = f c` y `ESC Y f c` posicionan el cursor (fila y columna + 32).
  - `ESC A B C D` mueven el cursor; `ESC H` lo lleva a inicio.
  - `ESC E` / `ESC *` borran la pantalla; `ESC J` / `ESC K` / `ESC T` borran
    hasta el final.
  - `ESC L` / `ESC M` insertan / borran una línea.
  - `ESC p` / `ESC q` activan / desactivan el vídeo inverso; `ESC )` /
    `ESC (` el color resaltado.
  - Del Heath H19: `ESC I` línea arriba con scroll, `ESC l` borra la línea,
    `ESC o` y `ESC b` borran hasta el principio de línea / pantalla, `ESC j` /
    `ESC k` guardan y recuperan el cursor; `ESC x n` / `ESC y n` se aceptan y
    se ignoran.
  - Caracteres $80-$BF: letras acentuadas del QL o alfabeto griego.
  - Configurar el software como ADM-3A o Kaypro. Hay un efecto conocido:
    ED hace eco de ^Z y eso borra la pantalla.
- Teclado leído del IPC en la interrupción de cuadro, con autorepetición y
  64 caracteres de *type-ahead*:
  - ENTER = CR, CTRL+SPACE = ^C.
  - Cursores = ^H ^L ^K ^J; con SHIFT, los de WordStar ^S ^D ^E ^X.
  - CTRL+← = DEL.
  - F1-F5 = ESC P … ESC T.
  - ALT pone a 1 el bit 7.
  - CAPS LOCK funciona; CTRL+CAPS LOCK cambia al segundo alfabeto (griego).
  - Teclados nacionales y teclas muertas: ver SETUP.

### Configuración: SETUP

`SETUP` cambia al momento el teclado, los colores y los puertos serie, y
**puede guardarlo** para los próximos arranques. Sin argumentos es un menú;
también acepta órdenes:

```
A>SETUP                       menú (K teclado, N colores, T probar, ...)
A>SETUP SPANISH NIGHT         cambia ahora
A>SETUP SPANISH NIGHT SAVE    y lo graba en el disco de arranque
```

- **Teclados** (13): `UK US GERMAN FRENCH SPANISH ITALIAN SWEDISH SWEDISHB
  FINNISH DANISH NORWEGN GREEK MGCUSTOM`. Están en `tools/keyboards.txt`, un
  texto que se puede editar para hacer otros; `make` crea `SETUP.DAT`.
  `NORWEGN` se ha deducido del danés y no está comprobado con una ROM;
  `MGCUSTOM` es la "distribución a medida" de las ROM MG.
- **Colores** (fondo, normal, resaltado): `NORMAL` (negro, verde, blanco),
  `NIGHT` o `NOCTURNO` (negro, rojo, verde) y `DAY` o `DIURNO` (blanco,
  negro, rojo).
- **Guardar** escribe el bloque de configuración (1040 bytes, `src/cfg.inc`)
  dentro del fichero `cpm68k_bin` del disco QDOS de arranque, de donde lo toma
  el cargador. El disco no puede estar protegido contra escritura.

### Ficheros QDOS desde CP/M

Los programas leen y escriben discos QDOS de 720K sin pasar por el BDOS:

```
A>QDOSDIR -L B:                   directorio (-R: también subdirectorios)
A>QDOSREAD -T A:BOOT C:BOOT.TXT   de QDOS a CP/M (-T: texto, LF -> CR LF)
A>QDOSWRIT -T C:CARTA.TXT B:carta_txt    de CP/M a QDOS
A>QDOSWRIT -X 1024 PROG.BIN B:prog_exe   programa QDOS con espacio de datos
```

Un fichero que viene de CP/M mide un múltiplo de 128 bytes. No se puede
escribir en subdirectorios.

### Puertos serie: SER1 y SER2

El BIOS maneja los dos puertos RS-232 del QL. La transmisión la hace el
ZX8302 (registros `$18002` y `$18022`, con el handshake de CTS/DTR) y la
recepción el IPC, un 8049 o un Hermes; el BIOS pasa los bytes a un
anillo de 256 bytes por puerto en la interrupción de cuadro (50 Hz, cada
cuadro mientras haya un puerto abierto). Formato: 8 bits, sin paridad.

| Dispositivo CP/M | Puerto | Funciones BIOS |
|------------------|--------|----------------|
| `AUX:` (RDR:/PUN:) | SER1 (por defecto) | 6 AUXOUT, 7 AUXIN, 17 estado de entrada |
| `LST:` (PRN:)     | SER2 (por defecto) | 5 LIST, 15 estado |

`AUXIN` espera al byte; CTRL+C en la consola la interrumpe devolviendo ^Z.
Velocidades: 75, 300, 600, 1200, 2400, 4800, 9600 (por defecto) y 19200
baudios. Hasta 9600 es seguro; a 19200 llegan más bytes de los que caben en el
IPC entre dos lecturas, y solo funciona si el otro extremo obedece el handshake
o el programa lee a menudo (BIOS 37). Cuando el anillo se llena, el BIOS deja
los bytes en el IPC, que para al otro extremo; sin handshake se pierden.

El BIOS detecta al arrancar qué IPC hay:

| | 8049 original | Hermes |
|---|---|---|
| Velocidad de recepción | una para los dos puertos | una por puerto |
| Enviar por un puerto mientras se recibe por otro | a la velocidad del que recibe | cada uno a la suya |
| Recibir por los dos a la vez | por turnos: hace falta handshake | sí |
| Bytes que guarda por puerto | 23 | 31 |

El 8049 recibe con el reloj que el ZX8302 genera para enviar. Por eso, mientras
haya un receptor abierto, todo va a la velocidad del último puerto abierto o
configurado; `SERCFG` y `SETUP` avisan si los puertos tienen velocidades
distintas. Con los receptores cerrados cada puerto envía a la suya. Al terminar
un programa (arranque en caliente) se cierran los receptores.

Si el otro extremo mantiene parado el handshake, el envío
**espera** sin perder datos; con CTRL+C se abandona (los caracteres se descartan
hasta que el otro extremo esté listo o hasta el siguiente arranque en caliente).
Para un cable sin handshake: `SERCFG puerto NOHS`.

Con `PIP`, los dispositivos se llaman `AXO:` (salida) y `AXI:` (entrada):
`PIP AXO:=FICHERO.TXT`.

```
A>SERCFG                      muestra la configuración
A>SERCFG 1 4800               SER1 a 4800 baudios (HS / NOHS: handshake)
A>SERCFG AUX=2 LST=1          intercambia los puertos de AUX: y LST:
A>SERTERM                     terminal tonto consola <-> AUX: (CTRL+] sale)
A>^P                          eco de la consola a LST: (SER2)
```

Funciones de BIOS nuevas (por BDOS 50): 32 configurar puerto (`d1`=0/1,
`d2`=baudios, +$10000 sin handshake, +$20000 con handshake), 33 asignar
AUX/LST, 34 estado (bytes pendientes en `d0.w`, $10000 listo para enviar,
$20000 parado por handshake, $40000 abierto), 35 vaciar el anillo, 36
abrir/cerrar el receptor, 37 leer el IPC ahora, 38 leer la configuración (`d1`=0/1 puerto, 2 AUX/LST, 3
IPC: 1 = Hermes, 0 = 8049).
La función 15 (LISTST) devuelve el estado real de la impresora. Otras: 39 acceso
directo a sectores, 40 dirección del bloque de configuración, 41 aplicarlo,
44 byte recibido por el puerto `d1` (-1: ninguno).
El código está en `src/ser.s`.

### Transferencia de ficheros: KERMIT

```
A>KERMIT S -B 4800 *.TXT      envía
A>KERMIT R                    recibe
A>KERMIT G carta.txt          pide un fichero a un servidor Kermit
A>KERMIT X                    hace de servidor
A>KERMIT F                    termina el servidor del otro lado
A>KERMIT C                    terminal (CTRL+] sale)
```

Opciones: `-1`/`-2` puerto, `-B` velocidad, `-T` texto (acaba en ^Z), `-P E|O|M|S`
7 bits con paridad, `-O` sustituye los ficheros que existan (si no, les cambia el
nombre) y `-D` muestra los paquetes. Ficheros binarios por defecto; en el otro
extremo hay que ponerlo también (`set file type binary`). `G` pide los nombres en
minúsculas, porque CP/M no distingue cómo se escribieron. Es una implementación
propia (`src/c/KERMIT.C`).

### Gráficos: GSX-68K

El BIOS incluye un GSX-68K residente: GDOS más el driver de la pantalla del
QL en modo 4, 512×256 con 4 colores. No he encontrado ningún binario ni
fuente original de GSX-68K de DRI. Es una reimplementación que sigue la
semántica del GDOS 1.3 de DRI y de los drivers GSX-86 (fuentes publicadas
por John Elliott en seasip.info).

Llamada (la misma convención que heredó el VDI de GEM):

```
        move.w  #115,d0
        move.l  #pblock,d1      ; pblock: dc.l contrl,intin,ptsin,intout,ptsout
        trap    #2
```

- Coordenadas NDC 0..32767 con el origen abajo a la izquierda. Como hace el
  GDOS, PTSIN se escala a píxeles (x·512/32768, y·256/32768) y PTSOUT se
  devuelve a NDC.
- Workstation: los dispositivos 1-10 son la pantalla. Open Workstation
  devuelve las 45 palabras de INTOUT y los 6 puntos de PTSOUT estándar.
  Tamaño de píxel: 470×700 µm, para que los círculos salgan redondos en
  pantalla.
- Colores: 8 índices, los del manual de GSX: 0 negro, 1 rojo, 2 verde, 3 azul, 4 cian,
  5 amarillo, 6 magenta y 7 blanco. El QL solo tiene el 0, 1, 2 y 7; los demás salen con el más
  parecido (el azul y el amarillo, blancos; el cian, verde; el magenta, rojo). Un índice mayor es
  el 7. `vs_color` (14) convierte cualquier RGB al color del QL más cercano y `vq_color` (26)
  devuelve el RGB pedido o el real.
- Primitivas:

  | Opcode | Función |
  |--------|---------|
  | 6 | Polilínea: 7 tipos de línea, ancho 1 |
  | 7 | Marcadores: punto, +, *, cuadrado, x; 4 tamaños |
  | 8 | Texto: fuente del QL, alturas 7/14/21/28 px, o una cargada |
  | 9 | Área rellena: hueca, sólida, 6 tramas, 6 rayados |
  | 10 | Cell array |
  | 11 | GDP: 1 barra, 2 arco, 3 sector, 4 círculo, 5 texto |
  | 27 | Inquire cell array |

- Atributos: opcodes 12-25. Modos de escritura (32): reemplazar,
  transparente, XOR y borrar.
- Fuentes (21): la 1 es la de la consola; la 2, una que carga el programa. GSX no tiene
  función para eso, así que se usan los números del VDI de GEM: con `vst_load_fonts`
  (119) el programa pasa en `contrl[7-8]` la dirección de un `.FNT` de GEM que tiene en
  su memoria (orden 68000, ancho fijo de hasta 8 píxeles y hasta 16 filas) y recibe en
  `intout[0]` cuántas fuentes se añaden, 0 o 1. `vst_unload_fonts` (120) la quita, y
  también se quita al abrir y cerrar la pantalla y al terminar el programa.
- Copias: `vro_cpyfm` (109, también del VDI de GEM) copia un rectángulo entre la pantalla y
  la memoria, o dentro de la pantalla. Solo el modo 3 (reemplazar), entre posiciones con
  el mismo resto de x entre 8 y sin salirse. Las coordenadas son NDC, como en todo GSX; en
  memoria, la esquina superior izquierda equivale a la de la pantalla.
- Escapes 1-19: la consola de texto convive con los gráficos en la misma
  pantalla. 2/3 entran y salen del modo gráfico; 18/19 muestran y ocultan
  el cursor gráfico.
- Entrada:
  - Locator (28): una cruz que se mueve con los cursores, 2 px por pulsación
    o 16 px con SHIFT; cualquier otra tecla termina y se devuelve.
  - Choice (30): teclas 1-9 y F1-F5.
  - String (31): teclado, con eco gráfico opcional.
  - Modos petición y muestreo (33).
  - No hay valuator ni tableta.

`GSXDEMO.68K`, en el disco de arranque, dibuja todo lo anterior y termina en
el locator: ENTER marca un punto, ESC sale.

### Entorno de ventanas: GEM

`make gem` crea `build/gem/gem.img`, un disco nativo de CP/M para B: con
**GEM** (AES, Desktop, bloc de notas, juegos...). Se arranca con `B:GEM` y necesita un ratón (QIMI, QIMSI o serie). **Options
\> CP/M Terminal** abre una ventana con el prompt de CP/M. Detalles en
[`gem/README.md`](gem/README.md).

### Dibujo: CAD.68K

`make cad` crea `build/cad/cad.img`, un disco para B: con un programa de dibujo
2D con los comandos de AutoCAD 10. Lee DXF y DWG de Release 10, graba DXF e
imprime en plotter HPGL.
Detalles en [`extras/cad/README.md`](extras/cad/README.md).

Se desarrolla en su propio proyecto, [QL_ACad](https://github.com/alvaroalea/QL_ACad);
`extras/cad` es una copia (`git subtree`). `make` trae lo nuevo y, si lo hay, crea un
commit de merge; sin red, o con cambios sin commit, avisa y sigue con lo que hay.
`make CADPULL=0` no lo hace, y `make cad-pull` solo hace eso.

### Mapa de memoria con CP/M en marcha

| Dirección       | Uso |
|-----------------|-----|
| $000000-$0003FF | RAM de la tarjeta OS: vectores (nunca se escribe $3FC-$3FF) |
| $020000-$027FFF | pantalla (consola) |
| $028000-$033B37 | búferes del BIOS: 4 pistas de caché, contextos de discos QL, GSX |
| $040000-sistema | TPA (RAM de expansión) |
| tope de la RAM - 44K | CCP+BDOS de DRI y BIOS con GSX-68K |

**Memoria variable.** El cargador busca la RAM en bloques de 16K desde
$40000. Prueba cada bloque sin perder su contenido y vuelve a leerlo después
de otro acceso, para que un bus flotante no parezca RAM. La búsqueda se
detiene en una ROM (p. ej. QSound con RAMTOP 1008K) y en el espejo de 1MB
del bus de 20 bits del 68008; hasta 16MB con bus de 24 bits. Después
**reubica** el sistema en lo alto de esa RAM. Para ello el build genera la
imagen en tres direcciones y saca de las diferencias una tabla de
reubicación (`tools/reloc.py`), comprobando que reproduce exactamente las
otras dos imágenes.

- Con 256K de expansión o más, la TPA va de $40000 al sistema.
- Con menos, empieza en la RAM interna libre (≈$34000).
- Mínimo: 128K + 64K de expansión (≈295K en total); con 320K queda una TPA
  de 72K. Probado hasta 4MB (3800K de TPA).
- Si no cabe, el cargador vuelve a BASIC con *out of memory* sin tocar
  nada.

Con solo los 128K internos no es posible. El código que atiende al WD1770
debe servir un byte cada 32 µs con las interrupciones desactivadas, y la RAM
interna, frenada por la contención de vídeo del ZX8301, es demasiado lenta.
Por eso el sistema siempre se coloca en RAM de expansión.

## Discos de utilidades

En [`disks/`](disks/README.md) hay discos con un **compilador de C** (Alcyon,
de DRI), **juegos** (Unix V7), los editores **MicroEMACS** y **TE**, un compresor **LZSS**
y el compilador CBASIC. `make disks` genera las imágenes en `build/disks/`.

`make soft` crea otros diez discos con programas que **no están en este
repositorio**: el script los descarga, comprueba su SHA-256 y hace las imágenes
(EhBASIC, Pascal/MT+, FORTRAN-77, WordStar, dBASE II, Zork, MBASIC...).

## Cómo está hecho

- `dri/CPMLIB`, `dri/CLIB`: CCP+BDOS y librería C **originales** de la
  distribución binaria de CP/M-68K 1.3 (`dri/68kv1_3.zip`, de
  cpm.retropc.se). Las fuentes C de la 1.2 de DRI se usaron como referencia.
- `tools/drilink.py`: enlazador del formato objeto/archivo de DRI escrito en
  Python, para no depender de LO68 bajo un emulador. Verificado: enlazado a
  $400, reproduce byte a byte el `CPM400.SR` oficial
  (`tools/verify400.py`); solo cambian el número de serie y la colocación de
  los bloques comunes.
- `src/bios.s` (+ `con.s`, `kbd.s`, `disk.s`, `qlfs.s`): BIOS en ensamblador
  (vasm). Incluye las funciones BIOS estándar 0-22 y estas extensiones (vía
  BDOS 50): 29 información, 30 formatear, 31 inicializar directorio.
- `src/loader.s`: cargador QDOS independiente de la posición. Detecta y
  pagina la tarjeta OS (copia antes los vectores de la ROM; vale tanto para
  la placa original, que conmuta, como para una modificada que enclava),
  copia a la pantalla un pequeño stub que mueve la imagen a su sitio (con
  solapamiento), y salta al arranque en frío de CP/M.
- `src/qlfmt.s`: QLFMT.68K.
- `tools/build.py`: lo une todo. La fuente se extrae de una ROM del QL
  (por defecto Minerva 1.98), que no se incluye.

```
make          # build/cpm68k_bin, build/bin/*.68K, build/cpm68k_boot.img
make test     # batería de pruebas en el emulador
```

`make` compila los programas en C (`src/c`: SETUP, KERMIT, utilidades QDOS) con
Alcyon C dentro del emulador; solo los que hayan cambiado.

Requisitos: python3, vasm (`vasmm68k_mot`), gcc (para el emulador) y,
opcionalmente, binutils-m68k para desensamblar.

## Proyecto hermano y emulación

- Proyecto hermano: [QL_GEM](https://github.com/alvaroalea/QL_GEM).
- Para probarlo en un emulador se puede usar la rama `devel` de sQLux, en
  [alvaroalea/sQLux](https://github.com/alvaroalea/sQLux).

## Pruebas

`emu/qlemu` es un banco de pruebas propio (núcleo Musashi 68000 con errores
de dirección activos), no un emulador general. Emula:

- ROM y RAM del QL.
- ZX8302: interrupción de cuadro, bit de 65536 Hz, enlace IPC con teclado y
  los dos puertos serie (transmisión, recepción por el IPC, handshake). El IPC
  puede ser un 8049, con su reloj y su receptor compartidos, o un Hermes.
- Pantalla en modo 4: OCR del texto y volcado PPM.
- RAM de la Trump Card, y su WD1770 + latch de unidades con imágenes de 720K
  (incluido *write track*).
- El biestable de la tarjeta OS.

`test/run_tests.sh` comprueba:

- Arranque, DIR y TYPE de un disco QL.
- Ejecución de STAT, PIP y ED de DRI.
- Que sin tarjeta OS se vuelve a BASIC con error.
- La variante modificada de la tarjeta (enclavamiento).
- Formateo y PIP, comparando los ficheros byte a byte.
- Cambio de disco en caliente, solo lectura y ^C.
- El camino completo: **ROM Minerva + ROM real de la Trump Card 2.19** →
  autoboot de `flp1_boot` → LBYTES/CALL → CP/M.
- Un disco formateado y escrito **por la propia ROM de la Trump Card**, leído
  desde CP/M y copiado byte a byte.
- Puertos serie: `SERCFG`, `SERTERM` (envío por el ZX8302 y recepción por el
  IPC), `LST:` en SER2 con CTRL+P y la espera del handshake. Con un 8049 y con un
  Hermes: los dos puertos a la vez, velocidades distintas, enviar mientras se
  recibe y un programa que no lee (`test/serboth.s`).
- Errores de escritura: reintentar vuelve a escribir y abandonar avisa de los
  datos perdidos.
- `SETUP` (teclados, teclas muertas, colores, guardar y volver a arrancar) y
  `QDOSDIR`, `QDOSREAD` y `QDOSWRIT`, comparando los ficheros byte a byte.
- `KERMIT` en los dos sentidos contra `test/kermit_peer.py`: línea limpia, con uno
  de cada siete paquetes dañado o perdido, 7 bits con paridad, cliente y servidor.
- GEM: Desktop, terminal, `EXIT`, salida al CCP y guardar un texto con NOTEPAD (si está `qcc`).
- Tamaños de memoria, con el arranque completo (Minerva + ROM de la Trump
  Card): CP/M con 256K (vuelta a BASIC), 320K, 1008K (ROM encima) y 4MB. La orden
  `ramtop K` del emulador fija la RAM (bus de 20 bits hasta 1MB, de 24
  bits por encima).

## Pendiente / riesgos en hardware real

- **No se ha probado en un QL real.**
- **Puertos serie sin probar en un QL real.** El modelo del hardware sale de la
  documentación de Minerva y del firmware del IPC, y se ha probado en `qlemu`
  (que se ha ampliado con el ZX8302 serie y el IPC) pero no en sQLux, cuyo
  emulador no implementa ni la transmisión ni la recepción por hardware.
- Temporización del bucle de lectura/escritura del WD1770: estimo unos 24 µs
  por byte en el peor caso, frente a los 32 µs disponibles; la ROM de la TC
  usa un bucle equivalente.
- El pitido (BEL) por el IPC no está probado.
- La selección de unidades usa la conexión directa DS0-DS3 de la TC. El
  adaptador de 4 unidades con 74LS138 no está soportado.
- Esquema de la tarjeta OS: en el netlist, la salida U14.6 está en el mismo
  nodo que /Q de U12A, lo que sería un cortocircuito entre salidas; conviene
  revisarlo. El cargador funciona tanto si $3FE conmuta (placa original)
  como si enclava hasta el reset.
- Discos QL de alta densidad (QL5B) y subdirectorios: no soportados.

### Pendiente: puertos serie
- Probar SER1/SER2 en un QL real (transmisión, recepción, handshake, BEL).
- Probar los dos IPC en un QL (8049 y Hermes). La detección está probada en sQLux
  con el firmware real de los dos (`IPC_ROM`, a `SPEED = 1`); las velocidades por
  puerto y los turnos del 8049 salen de leer ese firmware.
- Recepción a 19200 baudios sin handshake: haría falta atender la interrupción
  de interfaz del IPC en vez de sondear a 50 Hz.
- Paridad y bits de parada configurables (ahora 8N fijo).
- Asignar `AUX:`/`LST:` con el IOBYTE de CP/M (BIOS 19/20 solo lo guardan).
- Probar `KERMIT` contra otro Kermit (C-Kermit, G-Kermit) y con cable real.
- `SERTERM` hace espera activa y no convierte CR/LF.

### Pendiente: discos de utilidades
- Forth F83: regenerarlo con su metacompilador para una dirección de TPA válida
  (`extras/f83/`).
- Más juegos nativos (hangman, backgammon, quiz de Unix V7).
- La semilla aleatoria de los juegos depende de `time()`: comprobar que el reloj
  del BIOS avanza.
- Un compresor con más historial que el `LZSS` propio (LZ77 de Kevin Boone no
  compila con Alcyon).

### Pendiente: proyecto
- Subir a GitHub (`git push` a `alvaroalea/QL_CPM68K`): hay commits locales.
- Comprobar el teclado noruego y buscar la segunda ROM griega.
- Decir en el README dónde poner las ROM para `make` y `make test`
  (`QLROM` y `TCROM`, por defecto en `~/kicad/QL_Ordago/ref/`).
- Probar el conjunto en sQLux (rama `devel`) y en un QL real.

## Origen de los fuentes

- CP/M-68K 1.3 (binarios CCP+BDOS y librerías, `dri/68kv1_3.zip`): distribución
  de Digital Research alojada en [cpm.retropc.se](http://cpm.retropc.se/) y
  [cpm.z80.de](http://www.cpm.z80.de/) (The Unofficial CP/M Web site).
- Fuentes C de CP/M-68K 1.2 de DRI, usados como referencia: los mismos sitios.
- Drivers GSX-86 de DRI, base de la semántica de GSX-68K (fuentes publicadas por
  John Elliott): [seasip.info](http://www.seasip.info/).
- Teclados nacionales: [ROM del QL](https://sinclairql.net/djw/qlrom/index.html)
  y la lista de versiones del
  [manual de SuperBASIC](https://github.com/NormanDunbar/SuperBASIC-Manual/blob/working/sphinx/source/V/ver-dlr.rst).
- Núcleo 68000: [Musashi](https://github.com/kstenerud/Musashi).
- ROM del QL para la fuente de la consola: Minerva (no incluida).

## Licencias

**El código propio de este proyecto** (BIOS, cargador, GSX-68K, SETUP, KERMIT,
utilidades QDOS, LZSS, herramientas, emulador `qlemu`, pruebas y documentación)
tiene licencia **GNU GPL v3** (ver [`LICENSE`](LICENSE)). Lo ajeno conserva la suya:

| Qué | Licencia |
|-----|----------|
| CP/M-68K, compilador C, CBASIC (`dri/`, `disks/01`, `02`, `04`) | de Digital Research; permiso de DRDOS, Inc. de julio de 2022 para usar, distribuir y modificar: [`LICENSE.cpm`](LICENSE.cpm) |
| `src/run80.s`, `tools/ehbasic.py` y tablas de `tools/mksoft.py`, de [cpm68kmac](https://github.com/ivanizag/cpm68kmac) | MIT: [`LICENSE.cpm68kmac`](LICENSE.cpm68kmac) |
| Editor TE: original (`third_party/te`), adaptación (`src/te`, `tools/te.py`) y `disks/05` | GPL 2 o posterior: [`copying.txt`](third_party/te/copying.txt) |
| GEM (`gem/`): AES, Desktop, RCS y ejemplos de Digital Research | GPL 2: [`gem/LICENSE.gemport`](gem/LICENSE.gemport); el código nuevo, GPL 2 o posterior. Ver [`gem/README.md`](gem/README.md) |
| Musashi (`emu/musashi`) | MIT, ver `emu/musashi/readme.txt` |
| Juegos (`src/games`), MicroEMACS (`src/microemacs`), `extras/` | ver [`disks/README.md`](disks/README.md) y [`extras/README.md`](extras/README.md) |
