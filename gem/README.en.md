# GEM for CP/M-68K on the Sinclair QL

A port of [QL_GEM](https://github.com/alvaroalea/QL_GEM) (Digital Research's AES
and Desktop, and our own VDI for the QL) to CP/M-68K. There are no QDOS calls and no
layers that imitate GEMDOS or another system: files, memory and programs use BDOS
functions, and drawing uses GSX (`trap #2`, d0 = 115).

It works in the `qlemu` emulator. **It has not been tried on a real QL.**

## Usage

`make gem` (`make gem GEMLANG=es` for the games and the notepad in Spanish)
makes two native CP/M disks in `build/gem/`:

- **`gem.img`**, for B: (any drive will do): GEM, Desktop, terminal, NOTEPAD, FONDO,
  DOODLE, MINES and KLONDIKE.
- **`gemapps.img`**: RCS, FREECELL and HELLO.

It needs the BIOS of this repository (`make`), because it uses functions 42 and 43,
and a **QIMI**, **QIMSI** or **serial** mouse.

| Command | What it does |
|---------|--------------|
| `B:GEM` | starts the Desktop |
| `B:GEM MINES.APP` | starts only that application; its end goes back to the CCP |

**File > Quit** goes back to the CP/M prompt.

### The mouse

`MOUSE.SYS` is the driver of the mouse, at first the one of the QIMI. To change it, copy
another one over it, once:

```
A>PIP B:MOUSE.SYS=B:QIMSI.MOU
```

| Driver | Mouse |
|--------|-------|
| `QIMI.MOU` | QIMI and compatible |
| `QIMSI.MOU` | QIMSI (PS/2). Written from the emulation of sQLux, not tried on a real one |
| `SER1MICR.MOU`, `SER2MICR.MOU` | Microsoft serial (2 buttons) in SER1 or SER2 |
| `SER1MSYS.MOU`, `SER2MSYS.MOU` | Mouse Systems serial (3 buttons; the middle one is not used) in SER1 or SER2 |

The serial ones run at 1200 baud and have only been tried in `qlemu`. While GEM runs:

- The port of the mouse is its own: no program should use it, and its speed must not be
  changed, nor the settings saved with `SETUP` from the terminal (it would save 1200). At
  the end of GEM it is closed and gets its speed back. Remember that `AUX:` is SER1 and
  `LST:` SER2.
- With an **8049** there is only one speed: the mouse stops if a program opens the other port,
  until it ends, and all that is sent (the printer) goes at 1200 baud. With a **Hermes** each
  port has its own.
- The cable has to power the mouse from the lines of the port. The QL gives very little
  current (10 mA according to the manual of SERMouse, which has the wiring).

### The terminal

**Options > CP/M Terminal** opens a window with the CP/M prompt: the usual CCP,
with its commands and programs. It is the same terminal as the console (80×25,
the same control codes, highlight and reverse video).

- `EXIT` closes it (it is on the GEM disk: `B:EXIT` from another drive), and
  so does the close box. Both go back to the Desktop.
- A double click on a `.68K` in the Desktop asks for the parameters and runs it
  there. **File > Format** runs `QLFMT` there too.
- Programs that draw with GSX are ended with a message, and GEM programs have to
  be opened from the Desktop. Those that write directly to the screen memory spoil the picture.
- While a program computes without using the console, the window gets no
  attention until it uses it again.

### What CP/M does not have

- No folders: "New Folder" gives an alert.
- No file dates: all the files show the same one.
- Sizes are multiples of 128 bytes. Texts end in ^Z.
- "To Output" needs `OUTPUT.APP`, which is not here.
- Only one application is in memory. `shel_write` runs the next one when the current
  one ends, never on top of it, and there are no desk accessories.

## How it is built

| File on the disk | Source | What it is |
|------------------|--------|------------|
| `GEM.68K` | `src/cpm/loader.s` | loads the next three at the top of the TPA (BDOS 59), lowers its limit (BDOS 63) and jumps to the AES |
| `DDQL.SYS` | `src/cpm/ddql.s`, `src/vdi/` | loadable GSX driver: the VDI |
| `MOUSE.SYS` | `src/mouse/` | driver of the mouse |
| `GEM.SYS` | `src/dri/gem.s`, `src/cpm/aescpm.s` | the AES |
| `DESKTOP.APP` | `src/dri/desktop.s`, `src/cpm/appcpm.s` | the Desktop |
| `TERM.APP` | `src/apps/term.c`, `term_rt.s` | the terminal |
| `EXIT.68K` | `src/apps/exit.s` | closes the terminal |

- **`src/cpm/cpmlib.s`**: the `dos_*` functions of DRI's library, written on the BDOS
  (FCBs, records, directory). The AES, the Desktop, the driver and the applications
  link it.
- **`trap #2`** is at the same time the BDOS (0-63), GSX (115) and the AES (200 and
  201). The AES gets in front with BIOS function 22.
- **Applications** are ordinary CP/M-68K programs and end with BDOS 0. They are
  loaded one at a time at the bottom of the TPA.
- **Disk errors** of the BDOS (Abort, Retry...) become the alerts of the AES.
- **The BIOS** (`src/gem.s` of the repository) has two more functions. 42 gives the
  keyboard with scan codes, the 50 Hz counter and the bell. 43 gives the address of a
  block of hooks: GSX driver, interrupts, console and warm boot. With the hooks at zero the BIOS works as always.
- **The mouse** is not in the BIOS, which only passes on the external and the 50 Hz
  interrupts. Another mouse takes one file in `src/mouse/` with `m_init` and `m_tick`
  (see `mouse.inc`) and its name in `MICE` of `tools/build.py`. The QIMI cannot stop asking
  for interrupts after its first use. So its driver leaves in the BIOS (`gh_ack`) the
  address to read to take them, and GEM can be left and started again.
- **TERM.APP** is loaded at the top of the TPA and puts its routines in the console
  hooks. The CCP and the programs run below it unmodified.

`src/libgem` is the library to write programs in C with c68; `tools/mkgem.py`
compiles and links (`python3 gem/tools/mkgem.py -o X.APP x.c`).

### Changes to the original code

Besides the port itself, these faults of the sources it starts from are fixed:

- Mouse movements filled the AES queue while the application was busy, and the
  last ones were lost.
- The disk alerts showed rubbish after the drive letter, and the format one did not show
  the letter.
- `argv` reached the C programs wrong: NOTEPAD did not open the document.
- NOTEPAD and the games took the click that chose a menu item as one in the window.

## Licences

The AES, the Desktop, RCS, DOODLE, HELLO, the resources and the fonts are Digital
Research's, released by Caldera under the GPL v2:
[`LICENSE.gemport`](LICENSE.gemport). The new code in this folder is **GPL 2 or
later**, so that it can be linked with them. The games and NOTEPAD come from QL_Mac (GPL 3).
