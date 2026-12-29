; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; exit.s - EXIT.68K: closes the CP/M terminal of GEM and goes back to the Desktop
        include "cpmdefs.inc"
                org     BASE
        lea     bp(pc),a0
        move.w  #B_GEMHOOK,(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        move.l  d0,a3
        addq.l  #1,d0                   ; (-1: a BIOS without it)
        beq.s   .no
        tst.l   GH_EXIT(a3)
        beq.s   .no
        moveq   #62,d0                  ; supervisor
        trap    #2
        move.l  GH_EXIT(a3),a0
        jsr     (a0)
.no     lea     msg(pc),a0
        move.l  a0,d1
        moveq   #9,d0
        trap    #2
        moveq   #0,d0
        trap    #2
__data:
msg:    dc.b    "EXIT closes the CP/M terminal of GEM; this is not one.",13,10,"$"
        even
bp:     dc.w    0,0,0,0,0
__end_data:
__bss_end:
