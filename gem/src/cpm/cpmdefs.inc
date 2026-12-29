; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; cpmdefs.inc - BIOS functions for GEM (src/gem.s of the BIOS)
        ifnd    B_GEMHOOK
NDRIVES         equ     4
B_SETEXC        equ     22
B_CFGADR        equ     40
B_CFGSET        equ     41
B_GEMHOOK       equ     42              ; address of the hook block
B_GEMKEY        equ     43              ; d1 = function:
GK_STAT         equ     0
GK_GET          equ     1
GK_SHIFT        equ     2
GK_MODE         equ     3
GK_TICKS        equ     4
GK_QIMI         equ     5
GK_IDLE         equ     6
GK_BELL         equ     7
; hook block
GH_GSX          equ     0
GH_MOVE         equ     4
GH_BUT          equ     8
GH_TICK         equ     12
GH_CONIN        equ     16
GH_CONST        equ     20
GH_CONOUT       equ     24
GH_WBOOT        equ     28
GH_CATCH        equ     32
GH_EXIT         equ     36
GH_LOCK         equ     40
GH_SIZE         equ     42
        endc
