; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; appcpm.s - start of the DRI programs that are applications (Desktop, RCS)
; a5 = basepage, a4 = the stack of the loader: what is between the end of the
; program and it is the memory of dos_alloc
app_start:
        movem.l a0-a1,-(sp)
        lea     __bss_end.l,a0
        lea     -64(a4),a1
        bsr     cl_meminit
        movem.l (sp)+,a0-a1
        rts
; the end: BDOS 0, back to the AES
app_end:
        moveq   #0,d0
        trap    #2

_isdrive:
        jsr     _dos_gdrv.l
        move.w  d0,-(sp)
        jsr     _dos_sdrv.l
        addq.l  #2,sp
        rts
