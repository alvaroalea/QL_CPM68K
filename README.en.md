# CP/M-68K 1.3 for the Sinclair QL + Trump Card + QICT OS card

[![English](https://img.shields.io/badge/Language-English-blue)](README.en.md)
[![Español](https://img.shields.io/badge/Language-Español-red)](README.md)

A port of CP/M-68K 1.3 (Digital Research) to a QL fitted with:

- **Trump Card** (Miracle Systems): 768K of RAM (896K in total) and a WD1770
  disk controller.
- **QICT "OS MODULE ISS.C" card (1984)**, the one in this KiCad project:
  1 KB of RAM that overlays $000-$3FF (the 68008 vector table) when $3FE is
  written.

CP/M-68K needs to be able to write the exception vectors (trap #2 for the
BDOS, trap #3 for the BIOS, interrupts...) and on the QL they live in ROM.
That is exactly what the OS card is for.

## Usage

1. Write `build/cpm68k_boot.img` to a 3.5" DD floppy (720K, IBM MFM format,
   80 tracks, 2 sides, 9 sectors of 512 bytes, cylinder/side/sector sector
   order), for example with a Greaseweazle. It is a normal QDOS disk: the QL
   reads it with `DIR flp1_`.
2. Boot the QL with the disk in FLP1_. The `boot` file does:
   `a=RESPR(...): LBYTES flp1_cpm68k_bin,a: CALL a`
3. The `A>` prompt appears.

If the OS card is missing, the loader returns to BASIC with *not found* and
the `boot` program shows a warning.

### Drives

| CP/M | QDOS  | Accepted format |
|------|-------|-----------------|
| A:   | FLP1_ | CP/M or QL (read-only) |
| B:   | FLP2_ | CP/M or QL (read-only) |
| C:   | FLP3_ | CP/M |
| D:   | FLP4_ | CP/M |

- **QL disks (QDOS level 1, 'QL5A')**: the BIOS builds a CP/M directory in
  memory from the QDOS directory and reads files through the QDOS map.
  `cpm68k_bin` shows up as `CPM68K.BIN` and `pip_68k` as `PIP.68K` (the last
  `_` or `.` followed by 1-3 characters separates the extension). The drive is
  read-only (BDOS `ro_dsk`); if you try to write, CP/M-68K gives its standard
  *Disk change error* message. Level 2 subdirectories are not visible. QDOS
  text files end lines with LF, not CR+LF.
- **CP/M disks**: the same physical format as the QL. CP/M track =
  cylinder·2+side, 36 records per track, track 0 is reserved (sector 1 holds
  an identifier), 2K blocks, 128 directory entries, 714K in total and 594K
  free after formatting.
- The disk type is detected when entering the drive, and also when reading
  the directory if the drive has been stopped for more than 2 s. This lets you
  swap a QL disk for a CP/M one (or vice versa) without pressing ^C, as long
  as the motor has stopped.

### Preparing CP/M disks

```
A>QLFMT B:        formats all 160 track sides and initialises the directory
A>QLFMT B: /Q     only writes an empty directory (already formatted disk,
                  e.g. with FORMAT flp2_ from QDOS)
A>PIP B:=A:*.*    copies the whole QL boot disk to B:
```

From Linux: `tools/cpmdisk.py new|ls|get|put IMG ...` creates and reads CP/M
disk images in this format. `tools/mkqldisk.py` creates QDOS disks.

### Console

- 80×25 characters on the mode 4 screen, using the QL ROM font in 6×10
  cells.
- ADM-3A control codes with a VT52 subset:
  - BEL, BS, TAB, LF, CR.
  - ^K up, ^L right, ^Z clears the screen, ^^ cursor home.
  - `ESC = r c` and `ESC Y r c` position the cursor (row and column + 32).
  - `ESC A B C D` move the cursor; `ESC H` homes it.
  - `ESC E` / `ESC *` clear the screen; `ESC J` / `ESC K` / `ESC T` clear to
    the end.
  - `ESC L` / `ESC M` insert / delete a line.
  - `ESC p` / `ESC q` turn reverse video on / off.
  - Configure software as ADM-3A or Kaypro. There is one known quirk: ED
    echoes ^Z and that clears the screen.
- Keyboard read from the IPC in the frame interrupt, with auto-repeat and a
  64-character type-ahead buffer:
  - ENTER = CR, CTRL+SPACE = ^C.
  - Cursors = ^H ^L ^K ^J; with SHIFT, the WordStar ones ^S ^D ^E ^X.
  - CTRL+← = DEL.
  - F1-F5 = ESC P … ESC T.
  - ALT sets bit 7.
  - CAPS LOCK works.

### Serial ports: SER1 and SER2

The BIOS drives both RS-232 ports of the QL. Transmission goes through the
ZX8302 (registers `$18002` and `$18022`, with CTS/DTR handshake) and reception
through the IPC (8049), which buffers 23 bytes per port; the BIOS moves them
into a 256 byte ring per port from the frame interrupt (50 Hz, every frame
while a port is open). Format: 8 bits, no parity.

| CP/M device | Port | BIOS functions |
|-------------|------|----------------|
| `AUX:` (RDR:/PUN:) | SER1 (default) | 6 AUXOUT, 7 AUXIN, 17 input status |
| `LST:` (PRN:)     | SER2 (default) | 5 LIST, 15 status |

`AUXIN` waits for a byte; CTRL+C at the console interrupts it returning ^Z.
Speeds: 75, 300, 600, 1200, 2400, 4800, 9600 (default) and 19200 baud. At
19200 the IPC (23 bytes) overflows unless the program reads often (BIOS 37,
poll): up to 9600 is safe. **The receive speed is common to both ports** (an
IPC limitation); the transmit speed is independent. If the peer holds the
handshake for more than 2 s it is switched off for that port (until
`SERCFG port baud HS`), so that the system does not hang with no cable.

```
A>SERCFG                      show the configuration
A>SERCFG 1 4800               SER1 at 4800 baud (HS / NOHS: handshake)
A>SERCFG AUX=2 LST=1          swap the ports of AUX: and LST:
A>SERTERM                     dumb terminal console <-> AUX: (CTRL+] leaves)
A>^P                          echo the console to LST: (SER2)
```

New BIOS functions (through BDOS 50): 32 configure a port (`d1` = 0/1,
`d2` = baud, +$10000 no handshake, +$20000 handshake), 33 assign AUX/LST, 34
status (bytes waiting in `d0.w`, $10000 ready to send, $20000 held up by the
handshake, $40000 open), 35 empty the ring, 36 open/close the receiver, 37
poll the IPC now, 38 read the configuration. The code is in `src/ser.s`.

### Graphics: GSX-68K

The BIOS includes a resident GSX-68K: GDOS plus the driver for the QL screen
in mode 4, 512×256 with 4 colours. I have not found any original DRI GSX-68K
binary or source. This is a reimplementation that follows the semantics of
DRI's GDOS 1.3 and of the GSX-86 drivers (sources published by John Elliott
at seasip.info).

Call (the same convention inherited by GEM's VDI):

```
        move.w  #115,d0
        move.l  #pblock,d1      ; pblock: dc.l contrl,intin,ptsin,intout,ptsout
        trap    #2
```

- NDC coordinates 0..32767 with the origin at the bottom left. As GDOS does,
  PTSIN is scaled to pixels (x·512/32768, y·256/32768) and PTSOUT is returned
  in NDC.
- Workstation: devices 1-10 are the screen. Open Workstation returns the 45
  INTOUT words and the 6 standard PTSOUT points. Pixel size: 470×700 µm, so
  circles come out round on screen.
- Colours: index 0 black, 1 white, 2 red, 3 green. `vs_color` (14) converts
  any RGB to the nearest QL colour and `vq_color` (26) returns the requested
  or the actual RGB.
- Primitives:

  | Opcode | Function |
  |--------|----------|
  | 6 | Polyline: 7 line types, width 1 |
  | 7 | Markers: dot, +, *, square, x; 4 sizes |
  | 8 | Text: QL font, heights 7/14/21/28 px |
  | 9 | Filled area: hollow, solid, 6 patterns, 6 hatches |
  | 10 | Cell array |
  | 11 | GDP: 1 bar, 2 arc, 3 pie, 4 circle, 5 text |
  | 27 | Inquire cell array |

- Attributes: opcodes 12-25. Writing modes (32): replace, transparent, XOR
  and erase.
- Escapes 1-19: the text console coexists with graphics on the same screen.
  2/3 enter and leave graphics mode; 18/19 show and hide the graphic cursor.
- Input:
  - Locator (28): a crosshair moved with the cursor keys, 2 px per press or
    16 px with SHIFT; any other key ends it and is returned.
  - Choice (30): keys 1-9 and F1-F5.
  - String (31): keyboard, with optional graphic echo.
  - Request and sample modes (33).
  - No valuator or tablet.

`GSXDEMO.68K`, on the boot disk, draws all of the above and ends in the
locator: ENTER marks a point, ESC exits.

### Memory map with CP/M running

| Address         | Use |
|-----------------|-----|
| $000000-$0003FF | OS card RAM: vectors ($3FC-$3FF is never written) |
| $020000-$027FFF | screen (console) |
| $028000-$033B37 | BIOS buffers: 4 track caches, QL disk contexts, GSX |
| $040000-system  | TPA (expansion RAM) |
| top of RAM - 37K | DRI CCP+BDOS and BIOS with GSX-68K |

**Variable memory.** The loader looks for RAM in 16K blocks from $40000. It
tests each block without losing its contents and reads it back after another
access, so a floating bus does not look like RAM. The search stops at a ROM
(e.g. QSound with RAMTOP 1008K) and at the 1MB mirror of the 68008's 20-bit
bus; up to 16MB with a 24-bit bus. It then **relocates** the system to the
top of that RAM. To do so, the build generates the image at three addresses
and derives a relocation table from the differences (`tools/reloc.py`),
checking that it reproduces the other two images exactly.

- With 256K of expansion or more, the TPA runs from $40000 to the system.
- With less, it starts at the free internal RAM (≈$34000).
- Minimum: 128K + 64K of expansion (≈295K in total); with 320K the TPA is
  72K. Tested up to 4MB (3800K of TPA).
- If it does not fit, the loader returns to BASIC with *out of memory*
  without touching anything.

It is not possible with only the internal 128K. The code serving the WD1770
must deliver one byte every 32 µs with interrupts disabled, and the internal
RAM, slowed by the ZX8301's video contention, is too slow. That is why the
system is always placed in expansion RAM.

## Utility disks

[`disks/`](disks/README.en.md) holds disks with a **C compiler** (Alcyon, from
DRI), **games** (Unix V7), the **MicroEMACS** editor, an **LZSS** compressor
and the CBASIC compiler. `make disks` builds the images into `build/disks/`.

## How it is built

- `dri/CPMLIB`, `dri/CLIB`: **original** CCP+BDOS and C library from the
  binary distribution of CP/M-68K 1.3 (`dri/68kv1_3.zip`, from
  cpm.retropc.se). DRI's 1.2 C sources were used as a reference.
- `tools/drilink.py`: a linker for DRI's object/archive format written in
  Python, to avoid depending on LO68 under an emulator. Verified: linked at
  $400, it reproduces the official `CPM400.SR` byte for byte
  (`tools/verify400.py`); only the serial number and the placement of common
  blocks differ.
- `src/bios.s` (+ `con.s`, `kbd.s`, `disk.s`, `qlfs.s`): BIOS in assembly
  (vasm). It includes the standard BIOS functions 0-22 and these extensions
  (via BDOS 50): 29 information, 30 format, 31 initialise directory.
- `src/loader.s`: position-independent QDOS loader. It detects and pages in
  the OS card (copying the ROM vectors first; it works both with the original
  board, which toggles, and with a modified one that latches), copies to the
  screen a small stub that moves the image into place (handling overlap), and
  jumps to the CP/M cold start.
- `src/qlfmt.s`: QLFMT.68K.
- `tools/build.py`: ties everything together. The font is extracted from a QL
  ROM (Minerva 1.98 by default), which is not included.

```
make          # build/cpm68k_bin, build/boot, build/cpm68k_boot.img
make test     # test suite in the emulator
```

Requirements: python3, vasm (`vasmm68k_mot`), gcc (for the emulator) and,
optionally, binutils-m68k for disassembly.

## Sister project and emulation

- Sister project: [QL_GEM](https://github.com/alvaroalea/QL_GEM).
- To try it in an emulator you can use the `devel` branch of sQLux, at
  [alvaroalea/sQLux](https://github.com/alvaroalea/sQLux).

## Testing

`emu/qlemu` is a purpose-built test bench (Musashi 68000 core with address
errors enabled), not a general emulator. It emulates:

- QL ROM and RAM.
- ZX8302: frame interrupt, 65536 Hz bit, IPC link with keyboard and the two
  serial ports (transmit, receive through the IPC, handshake).
- Mode 4 screen: text OCR and PPM dump.
- Trump Card RAM, and its WD1770 + drive latch with 720K images (including
  *write track*).
- The OS card flip-flop.

`test/run_tests.sh` checks:

- Boot, DIR and TYPE of a QL disk.
- Running DRI's STAT, PIP and ED.
- That without the OS card it returns to BASIC with an error.
- The modified variant of the card (latching).
- Formatting and PIP, comparing files byte by byte.
- Hot disk swap, read-only and ^C.
- The full path: **Minerva ROM + real Trump Card 2.19 ROM** → autoboot of
  `flp1_boot` → LBYTES/CALL → CP/M.
- A disk formatted and written **by the Trump Card's own ROM**, read from
  CP/M and copied byte for byte.
- Serial ports: `SERCFG`, `SERTERM` (transmit through the ZX8302, receive
  through the IPC), `LST:` on SER2 with CTRL+P and the handshake time-out.
- Memory sizes, with the full boot (Minerva + Trump Card ROM): CP/M with 256K
  (back to BASIC), 320K, 1008K (ROM on top) and 4MB. The emulator's `ramtop K`
  command sets the RAM (20-bit bus up to 1MB, 24-bit above).

## Pending / risks on real hardware

- **It has not been tested on a real QL.**
- **Serial ports untested on a real QL.** The hardware model comes from the
  Minerva documentation and the IPC firmware, and was tested in `qlemu`
  (extended with the serial ZX8302 and IPC) but not in sQLux, whose emulator
  implements neither hardware transmission nor reception.
- WD1770 read/write loop timing: I estimate about 24 µs per byte in the worst
  case, against the 32 µs available; the TC ROM uses an equivalent loop.
- The beep (BEL) via the IPC is untested.
- Drive selection uses the TC's direct DS0-DS3 connection. The 4-drive
  adapter with a 74LS138 is not supported.
- OS card schematic: in the netlist, output U14.6 is on the same node as /Q
  of U12A, which would be a short between outputs; it should be reviewed. The
  loader works whether $3FE toggles (original board) or latches until reset.
- High-density QL disks (QL5B) and subdirectories: not supported.

### Pending: serial ports
- Test SER1/SER2 on a real QL (transmit, receive, handshake, BEL).
- Receive at 19200 baud: the IPC only keeps 23 bytes; the IPC interface
  interrupt (Hermes/Minerva) should be serviced instead of polling at 50 Hz.
- Configurable parity and stop bits (now fixed 8N).
- A different receive speed per port (the IPC has only one).
- Assign `AUX:`/`LST:` through CP/M's IOBYTE (BIOS 19/20) and support `PIP AUX:`.
- With a serial port, take up Kermit (`extras/kermit/`) again and test it.
- `SERTERM` busy-waits and does not convert CR/LF.

### Pending: utility disks
- A BASIC interpreter: link and run the CBASIC compiler (`CB68`) or find
  another BASIC for CP/M-68K with a clear licence.
- F83 Forth: regenerate it with its metacompiler for a valid TPA address
  (`extras/f83/`).
- More games (Unix V7 hangman, backgammon, quiz; CP/M-80 ones are useless).
- The games' random seed depends on `time()`: check that the BIOS clock runs.
- A compressor with more history than our own `LZSS` (Kevin Boone's LZ77 does
  not build with Alcyon).

### Pending: project
- Push to GitHub (`git push` to `alvaroalea/QL_CPM68K`): there are local commits.
- Add a `LICENSE` file (QL_FS has one).
- Say in the README where to put the ROMs for `make` and `make test`
  (`QLROM` and `TCROM`, by default in `~/kicad/QL_Ordago/ref/`).
- Test everything in sQLux (`devel` branch) and on a real QL.

## Source references

- CP/M-68K 1.3 (CCP+BDOS binaries and libraries, `dri/68kv1_3.zip`): Digital
  Research distribution hosted at [cpm.retropc.se](http://cpm.retropc.se/) and
  [cpm.z80.de](http://www.cpm.z80.de/) (The Unofficial CP/M Web site).
- DRI's CP/M-68K 1.2 C sources, used as a reference: the same sites.
- DRI GSX-86 drivers, the basis for the GSX-68K semantics (sources published by
  John Elliott): [seasip.info](http://www.seasip.info/).
- 68000 core: [Musashi](https://github.com/kstenerud/Musashi).
- QL ROM for the console font: Minerva (not included).

## Licences

CP/M-68K belongs to Digital Research; the binaries and sources are freely
distributed with permission from Caldera/Lineo (see cpm.z80.de /
cpm.retropc.se). Musashi is MIT licensed (see `emu/musashi/readme.txt`). The
keyboard table follows Minerva's (GPL).
