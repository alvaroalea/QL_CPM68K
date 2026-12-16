# MicroEMACS para CP/M-68K

Fuentes de [`me68k.zip`](http://cpm.retropc.se/cpm/download/me68k.zip)
(port de ENIC a CP/M-68K, abril de 1997, sobre MicroEMACS de Dave Conroy),
con un único cambio: `ED.H` tiene `ANSI 0`, `VT52 1`, `VT100 0` (el original
venía con ANSI/VT100). Los nombres están en mayúsculas.

Construcción (con los discos 01 y 02; los comandos del `C.SUB` original):

```
cp68 -I C: X.C X.I ; c068 X.I X.1 X.2 X.3 -F ; c168 X.1 X.2 X.S ; as68 -L -U -S B: X.S
```
para cada uno de `ANSI BASIC BUFFER DISPLAY FILE FILEIO LINE MAIN RANDOM
REGION SEARCH SPAWN TCAP TERMIO VT52 WINDOW WORD`, `as68 -L -U -S B: BIOS.S`,
y después:

```
ar68 rv me.lib ansi.o vt52.o basic.o buffer.o display.o file.o fileio.o line.o
ar68 rv me.lib random.o region.o search.o spawn.o tcap.o termio.o
ar68 rv me.lib window.o word.o
lo68 -r -u_nofloat -o me.68k s.o main.o me.lib bios.o clib
```
