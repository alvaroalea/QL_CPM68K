# Disco 04 – Editor, compresor y compilador BASIC

| Fichero | Función | Estado |
|---------|---------|--------|
| `ME.68K` | **MicroEMACS**, editor de pantalla (VT52/ADM-3A) | probado (abre, edita y sale) |
| `ME.TXT` | lista de teclas (en serbio, del port original) | |
| `LZSS.68K` | compresor/descompresor LZSS | probado: ida y vuelta idéntica, también con Linux |
| `CB68.68K`, `CB68.L68`, `CB68.DOC` | compilador **CBASIC** de DRI y su librería | compila; **no se ha conseguido enlazar** (falta el manual) |

Además, en el disco de arranque están `ED`, `PIP`, `STAT`, `DUMP` y `DDT`
de DRI.

## MicroEMACS (`ME`)

`ME fichero` edita un fichero (se crea si no existe). Es el Emacs de Dave
Conroy en el port a CP/M-68K de ENIC (1997, [`me68k.zip`](http://cpm.retropc.se/cpm/download/me68k.zip)).
Cambio para este sistema: en `ED.H` se activó el terminal VT52 (`VT52 1`,
`ANSI 0`, `VT100 0`) porque la consola del BIOS entiende `ESC Y`, `ESC J` y
`ESC K`. Las fuentes (`src/microemacs/`) se compilan con `tools/qlcc.py`
(ver abajo).

Teclas básicas: `^F ^B ^N ^P` mueven el cursor, `^A ^E` inicio/fin de línea,
`^D` borra, `^K` corta la línea, `^Y` pega, `^S` busca, `^X ^S` guarda,
`^X ^C` sale.

## LZSS

```
LZSS E original comprimido        comprime
LZSS D comprimido restaurado      descomprime
```

Fuente propia en `src/c/lzss.c` (ventana de 4096 bytes, coincidencias de 3 a
18; formato "LZS1" + longitud + datos). Compila también en Linux
(`cc -DHOST`). Como CP/M guarda los ficheros en bloques de 128 bytes, el
original restaurado puede traer hasta 127 bytes de relleno (`^Z`) al final.
Compresión típica: alrededor del 40 % de reducción en texto y en programas.

## CBASIC (`CB68`)

`CB68 PROG` compila `PROG.BAS` y genera `PROG.O`. El fichero `CB68.DOC` solo
trae notas de la versión; el *CBASIC Compiler (CB68) Programmer's Guide* no
está disponible. Probé `LO68 -R -O PROG.68K PROG.O CB68.L68` (se enlaza pero
la ejecución falla con *Exception $03*) y con `S.O` y `CLIB` (símbolos sin
resolver: faltan módulos del runtime). Si alguien tiene el manual, el
procedimiento de enlace correcto es lo que falta.

## Reconstruir los programas

```
python3 tools/qlcc.py -o salida src/c/lzss.c
```

`ME` son 17 ficheros C más `BIOS.S`: se compilaron uno a uno como en el
README de la carpeta `disks`, se reunieron con `AR68 RV ME.LIB ...` y se
enlazó con `LO68 -R -U_NOFLOAT -O ME.68K S.O MAIN.O ME.LIB BIOS.O CLIB`
(ver `src/microemacs/README.md`).
