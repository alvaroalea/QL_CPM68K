; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; cfg.inc - the configuration block of the BIOS (CFG_SIZE bytes, inside the
; image: SETUP changes it in memory through BIOS 40/41 and writes it over the
; one in the file cpm68k_bin of the boot disk, found by its signature).
; It has no addresses, so the loader does not relocate anything in it.
; tools/mkkeys.py makes cfgkeys.bin and cfgfont.bin. The offsets are also in
; src/c/setup.c.
; =============================================================================
        cnop    0,4
cfg_block:
        dc.b    "QLCPM68K-CONFIG",0     ;   0 signature
        dc.w    1                       ;  16 version
        dc.w    CFG_SIZE                ;  18
cfg_ink:        dc.b    2               ;  20 colours: bit 1 green, bit 0 red
cfg_paper:      dc.b    0               ;  21
cfg_greek:      dc.b    0               ;  22 font: 0 QL, 1 Greek QL
cfg_hi:         dc.b    3               ;  23 highlight colour
ser_baud:       dc.b    1,1             ;  24 per port: 0 = 19200, 1 = 9600 ... 7 = 75
ser_hsoff:      dc.b    0,0             ;  26 per port: 1 = no handshake
ser_aux:        dc.b    0               ;  28 port of AUX: (0 = SER1)
ser_lst:        dc.b    1               ;  29 port of LST:
                dc.b    0,0
kb_layout:      incbin  "cfgkeys.bin"   ;  32 layout: name[8] flags.w dead[2] spare[4]
kb_flags        equ     kb_layout+9     ;     flags bit 0: second alphabet
kb_deadch       equ     kb_layout+10    ;     the accents alone ($FE, $FF)
kb_planes       equ     kb_layout+16    ;     6 planes of 64 keys
kb_comp         equ     kb_layout+400   ;     2 lists of 8 pairs
font_hi:        incbin  "cfgfont.bin"   ; 464 characters $80-$BF, 9 bytes each
cfg_end:
CFG_SIZE        equ     cfg_end-cfg_block
        even
