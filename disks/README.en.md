# Utility disks for CP/M-68K on the QL

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

Each `NN-name/` folder is **one 720K disk** in the CP/M format used by
`QLFMT`: every file in the folder ends up in the root of the disk.

```
make disks            # build/disks/NN-name.img  (tools/mkdisks.py)
```

Write each image to a 3.5" DD floppy like the boot disk (see the
[main README](../README.en.md)) and use it as B:, C: or D: with the boot disk
in A:. **A QL disk (such as the boot disk) is read-only**; the disks in this
folder are CP/M disks, so they are writable in any drive. To compile, log
onto a writable drive (`C:`) that holds the sources.

| Disk | Contents | Status |
|------|----------|--------|
| [01-c-compiler-1](01-c-compiler-1/) | Alcyon C compiler: CP68, C068, C168, AS68, LO68 | **tested** |
| [02-c-compiler-2](02-c-compiler-2/) | library, headers, AR68, NM68, SIZE68, LINK68... | **tested** |
| [03-games](03-games/) | Hunt the Wumpus, Go Fish, Arithmetic | **tested** (boot and play) |
| [04-basic-forth-tools](04-basic-forth-tools/) | MicroEMACS, LZSS, CBASIC compiler | ME and LZSS **tested**; CBASIC only compiles |

`.68K` files run by typing the name without extension. DRI's `.REL` files are
renamed to `.68K` (CP/M-68K loads them directly).

## 1. C compiler (disks 01 and 02)

This is **Alcyon C** from Digital Research's binary distribution of CP/M-68K
1.3 (`dri/68kv1_3.zip`, from [cpm.retropc.se](http://cpm.retropc.se/)): K&R
dialect, 16-bit `int`, 32-bit `long`, 8-character external names, **no
prototypes and no `void`**.

Typical use, with disk 01 in B:, disk 02 in C: (writable) and the boot disk
in A:. Programs are built in C:, so copy the sources there with `PIP` or put
them in the image with `tools/cpmdisk.py put`:

```
A>C:
C>B:CP68 -I C: HELLO.C HELLO.I              preprocessor
C>B:C068 HELLO.I HELLO.1 HELLO.2 HELLO.3 -F  parser  (-F: with floating point)
C>B:C168 HELLO.1 HELLO.2 HELLO.S             code generator
C>B:AS68 -L -U -S B: HELLO.S                 assembler -> HELLO.O
C>B:LO68 -R -U_NOFLOAT -O HELLO.68K S.O HELLO.O CLIB
C>HELLO
```

- `-S B:` says where `AS68SYMB.DAT` is (the assembler's symbol table; it was
  generated with `AS68 -I AS68INIT` and is included, ready-made).
- Intermediate files can be erased (`ERA HELLO.I`, `.1`, `.2`, `.3`, `.S`).
- **Floating point**: drop `-U_NOFLOAT` and add `LIBF.A` (32 bit) or
  `LIBE.A` (64 bit) when linking.
- Watch out for Alcyon's limits: declare by hand any function returning a
  pointer or `long` (`FILE *fopen();`), because DRI's `STDIO.H` has no
  prototypes and a 16-bit `int` would truncate the pointer. `fopenb()` opens
  in binary mode (`fopen` turns `\n` into CR LF).
- File sizes on CP/M are a multiple of 128 bytes.

From Linux, `tools/qlcc.py` does all of this inside the test emulator and
extracts the `.68K` files:

```
python3 tools/qlcc.py -o out program.c           # one program
python3 tools/qlcc.py -p NAME -o out a.c b.c     # several files, one program
```

## 2. Games (disk 03)

See [03-games/README.md](03-games/README.md) (in Spanish): three games from
Unix V7 ported to Alcyon C — `WUMP` (Hunt the Wumpus), `FISH` (Go Fish) and
`ARITH` (mental arithmetic). Changes made to the sources are listed there.

## 3. BASIC, editor, compressor and utilities (disk 04)

See [04-basic-forth-tools/README.md](04-basic-forth-tools/README.md) (in
Spanish): `ME` (MicroEMACS screen editor), `LZSS` (compressor,
`LZSS E in out` / `LZSS D in out`) and `CB68` (DRI's CBASIC compiler).

## What did not work (and why)

- **A BASIC interpreter.** I found no BASIC interpreter for CP/M-68K with a
  clear licence. The only BASIC available is DRI's **CBASIC compiler
  (CB68)**, which compiles (produces `.O`) but I could not link or run its
  output: the manual is unavailable. It is on disk 04 for anyone who wants
  to continue. The interpreters in circulation (MBASIC and others) are for
  CP/M-80 or CP/M-86.
- **F83 Forth** (`extras/f83/`): the public `F83.68K` is linked at the
  absolute address $500, meant for a low TPA; here the TPA starts at $40000
  and it cannot be loaded ("bad file header"). It would have to be
  regenerated with its metacompiler (`META68.BLK`).
- **Kermit** (`extras/kermit/`): it starts, but the BIOS has no serial port,
  so it is useless for now.
- **Kevin Boone's LZ77** ([lz77-cpm](https://github.com/kevinboone/lz77-cpm),
  GPL v3) does not build with Alcyon (`void`, `struct` member names...), so
  disk 04 carries `LZSS`, an implementation of my own.
- **More games**: almost everything available for CP/M is for CP/M-80 (Z80)
  and does not run here.

## Sources and licences

| Program | Source | Licence |
|---------|--------|---------|
| C compiler, CBASIC | [Digital Research](http://cpm.retropc.se/cpm/binary.html) (`68kv1_3.zip`, `cb68.zip`) | freely distributable (Caldera/Lineo permission) |
| MicroEMACS `ME` | ENIC's CP/M-68K port (1997), [`me68k.zip`](http://cpm.retropc.se/cpm/download/me68k.zip); original by Dave Conroy | free |
| Games | `wump.c`, `fish.c`, `arithmetic.c` from [Unix V7](https://retro11.de/ouxr/u7ed/usr/src/games/) | Caldera's BSD-style Unix V7 licence |
| `LZSS` | own (`src/c/lzss.c`) | public domain |
