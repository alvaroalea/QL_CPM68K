# Discos de utilidades para CP/M-68K en el QL

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Cada carpeta `NN-nombre/` es **un disco** de 720K con formato CP/M (el de
`QLFMT`): todos los ficheros de la carpeta acaban en la raíz del disco.

```
make disks            # build/disks/NN-nombre.img  (tools/mkdisks.py)
```

Se graba cada imagen en un disquete DD de 3,5" igual que el disco de arranque
(ver el [README principal](../README.md)) y se usa en B:, C: o D: con el
disco de arranque en A:. **Un disco QL (como el de arranque) es de solo
lectura**; los discos de esta carpeta son discos CP/M, así que se pueden
escribir en cualquier unidad. Para compilar hay que situarse en una unidad
donde se pueda escribir (`C:`) y que contenga las fuentes.

| Disco | Contenido | Estado |
|-------|-----------|--------|
| [01-c-compiler-1](01-c-compiler-1/) | Compilador C Alcyon: CP68, C068, C168, AS68, LO68 | **probado** |
| [02-c-compiler-2](02-c-compiler-2/) | librería, cabeceras, AR68, NM68, SIZE68, LINK68... | **probado** |
| [03-games](03-games/) | Hunt the Wumpus, Go Fish, Arithmetic | **probado** (arranque y juego) |
| [04-basic-forth-tools](04-basic-forth-tools/) | MicroEMACS, LZSS, compilador CBASIC | **probado** |
| [05-te-editor](05-te-editor/) | editor TE, con su fuente (GPL 2) | **probado** |

Los ficheros `.68K` se ejecutan escribiendo el nombre sin extensión. Los
`.REL` de DRI se renombran a `.68K` (CP/M-68K los carga directamente).

## 1. Compilador C (discos 01 y 02)

Es el **Alcyon C** de la distribución binaria de Digital Research de
CP/M-68K 1.3 (`dri/68kv1_3.zip`, de [cpm.retropc.se](http://cpm.retropc.se/)):
dialecto K&R, `int` de 16 bits, `long` de 32, nombres externos de 8
caracteres, **sin prototipos ni `void`**.

Uso típico, con el disco 01 en B:, el 02 en C: (aquí se escribe) y el de
arranque en A:. Los programas se compilan en C:, para lo que conviene
copiar allí las fuentes con `PIP` o ponerlas en la imagen con
`tools/cpmdisk.py put`:

```
A>C:
C>B:CP68 -I C: HELLO.C HELLO.I              preprocesador
C>B:C068 HELLO.I HELLO.1 HELLO.2 HELLO.3 -F  parser  (-F: con coma flotante)
C>B:C168 HELLO.1 HELLO.2 HELLO.S             generador de código
C>B:AS68 -L -U -S B: HELLO.S                 ensamblador -> HELLO.O
C>B:LO68 -R -U_NOFLOAT -O HELLO.68K S.O HELLO.O CLIB
C>HELLO
```

- `-S B:` indica dónde está `AS68SYMB.DAT` (la tabla de símbolos del
  ensamblador; se generó con `AS68 -I AS68INIT` y se incluye ya hecha).
- Se pueden borrar los intermedios (`ERA HELLO.I`, `.1`, `.2`, `.3`, `.S`).
- **Coma flotante**: quita `-U_NOFLOAT` y añade `LIBF.A` (32 bits) o
  `LIBE.A` (64 bits) al enlazar.
- Cuidado con las limitaciones de Alcyon: declarar a mano las funciones que
  devuelven punteros o `long` (`FILE *fopen();`), porque el `STDIO.H` de DRI
  no tiene prototipos y un `int` de 16 bits truncaría el puntero.
  `fopenb()` abre en modo binario (`fopen` convierte `\n` en CR LF).
- El tamaño de los ficheros en CP/M es múltiplo de 128 bytes.

Desde Linux, `tools/qlcc.py` hace todo esto dentro del emulador de pruebas y
extrae los `.68K`:

```
python3 tools/qlcc.py -o salida programa.c           # un programa
python3 tools/qlcc.py -p NOMBRE -o salida a.c b.c    # varios ficheros, un programa
```

## 2. Juegos (disco 03)

Ver [03-games/README.md](03-games/README.md): tres juegos de la distribución
Unix V7 portados a Alcyon C.

## 3. BASIC, editor, compresor y utilidades (disco 04)

Ver [04-basic-forth-tools/README.md](04-basic-forth-tools/README.md).

## 4. Discos con programas de otros sitios (10 a 19)

`make soft` (`tools/mksoft.py`) los crea en `build/disks/`. Los programas **no
están en este repositorio**: se descargan de los sitios que los conservan y se
comprueba su SHA-256. Cada disco trae `README.TXT` (cómo se usa) y
`SOURCES.TXT` (de dónde sale cada fichero, licencia y cambios).

| Disco | Contenido | Licencia |
|-------|-----------|----------|
| 10-editors-basic | MicroEMACS 3.6, EhBASIC, ERAQ, COMP | EhBASIC: solo uso personal |
| 11-pascal-mt | Pascal/MT+ 3.3 (Digital Research) | propietario |
| 12-svs-fortran | SVS FORTRAN-77 | propietario |
| 13-svs-pascal | SVS Pascal 2.1 | propietario |
| 14-svs-work | enlazador, ejemplos y disco de trabajo de los dos SVS | propietario |
| 15-cpm80-basic-games | MBASIC + Creative Computing (COM) | propietario |
| 16-cpm80-infocom | Zork I-III, Enchanter (COM) | propietario |
| 17-cpm80-office | WordStar 3.0, dBASE II (COM) | propietario |
| 18-cpm80-languages | ALGOL-M, C/80, muLISP, LISP/80 (COM) | propietario |
| 19-cpm80-games | Adventure, Star Trek, Pac-Man, Othello... (COM) | varias |

Los marcados *propietario* son programas abandonados comercialmente, sin permiso
conocido para redistribuirlos: **las imágenes son para uso propio, no se deben
publicar**.

`COM` es un emulador de 8080 (no de Z80) que ejecuta programas de CP/M-80. Cada
uno lleva un lanzador con su nombre (`src/run80.s`): `ZORK1` hace `COM ZORK1`.

Con los compiladores SVS: arrancar CP/M, poner el 12 o el 13 en A: y el 14 en
B:, y desde `B:` hacer `SUBMIT F EXAMPLE` o `SUBMIT P EXAMPLEP`.

Se ha comprobado en el emulador que todos los programas principales arrancan, y
que EhBASIC, dBASE, Pascal/MT+, los SVS, ALGOL-M y C/80 hacen su trabajo.

## Qué no ha funcionado (y por qué)

- **Forth F83** (`extras/f83/`): el `F83.68K` público está enlazado a una
  dirección absoluta ($500) pensada para un TPA bajo; en este sistema el TPA
  empieza en $40000 y no se puede cargar ("bad file header"). Habría que
  regenerarlo con su metacompilador (`META68.BLK`).
- **LZ77 de Kevin Boone** ([lz77-cpm](https://github.com/kevinboone/lz77-cpm),
  GPL v3) no compila con Alcyon (`void`, nombres de miembros de `struct`...).
  Por eso el disco 04 lleva `LZSS`, una implementación propia.

## Origen y licencias

| Programa | Origen | Licencia |
|----------|--------|----------|
| Compilador C, CBASIC | [Digital Research](http://cpm.retropc.se/cpm/binary.html) (`68kv1_3.zip`, `cb68.zip`) | libre: usar, distribuir y modificar ([DRDOS, Inc., 2022](../LICENSE.cpm)) |
| MicroEMACS `ME` | port a CP/M-68K de ENIC (1997), [`me68k.zip`](http://cpm.retropc.se/cpm/download/me68k.zip); original de Dave Conroy | libre |
| Juegos | `wump.c`, `fish.c`, `arithmetic.c` de [Unix V7](https://retro11.de/ouxr/u7ed/usr/src/games/) | licencia BSD de Caldera para Unix V7 |
| TE | [github.com/MiguelVis/te](https://github.com/MiguelVis/te), en `third_party/te` | GPL 2 o posterior |
| `LZSS` | propio (`src/c/lzss.c`) | [GPL v3](../LICENSE) |
