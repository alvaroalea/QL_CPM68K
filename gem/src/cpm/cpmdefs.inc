; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; cpmdefs.inc - BIOS functions for GEM (src/gem.s of the BIOS)
        ifnd    B_GEMHOOK
NDRIVES         equ     4
B_SETEXC        equ     22
B_SERCFG        equ     32
B_SEROPEN       equ     36
B_SERGET        equ     38
B_CFGADR        equ     40
B_CFGSET        equ     41
B_GEMKEY        equ     42              ; d1 = function:
GK_STAT         equ     0
GK_GET          equ     1
GK_SHIFT        equ     2
GK_MODE         equ     3
GK_TICKS        equ     4
GK_IDLE         equ     5
GK_BELL         equ     6
B_GEMHOOK       equ     43              ; address of the hook block
B_SERGETC       equ     44
; hook block
GH_GSX          equ     0
GH_INT          equ     4
GH_TICK         equ     8
GH_MOVE         equ     12
GH_BUT          equ     16
GH_CONIN        equ     20
GH_CONST        equ     24
GH_CONOUT       equ     28
GH_WBOOT        equ     32
GH_CATCH        equ     36
GH_EXIT         equ     40
GH_LOCK         equ     44
GH_PORT         equ     46
GH_END          equ     48
GH_SIZE         equ     52              ; what the end of GEM clears
GH_ACK          equ     52              ; (not this: see src/gem.s)
        endc
