; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; ddql.s - DDQL.SYS, the loadable GSX driver of GEM for the QL screen
;
; GSX-68K for CP/M-68K has its driver in the BIOS (src/gsx.s): the GSX 1.x
; functions, NDC coordinates. GEM needs those of its VDI: raster coordinates,
; virtual workstations, raster copies, mouse, fonts. This driver has them
; (gem/src/vdi) and is called in the same way: trap #2, d0 = 115.
;
; GEM.68K loads it at the top of the TPA and calls its first address (in
; supervisor mode): it registers itself in the hook block of the BIOS, for the
; GSX calls and for the interrupts of the QIMI mouse. Who takes it away clears
; the hook block.
; =============================================================================

        ifnd    BASE
BASE    equ     0
        endc
        org     BASE

SCREEN          equ     $20000
COLS            equ     85              ; text cells of the escapes (6 x 10)
ROWS            equ     25
CL_SUPER        equ     1
CLV             equ     __bss

__start:
        movem.l d1-d2/a0-a1,-(sp)
        move.l  #ff_done,ff_done_p
        move.l  #ff_stack,ff_stack_p
        move.l  #ff_stkend,ff_stack_end_p
        move.l  #trn_big,trn_p
        move.l  #TRN_BIG,trn_max
        move.l  #font_pool,font_pool_p
        move.l  #FONT_POOL,font_pool_len
        bsr     _dos_gdrv               ; fonts and wallpaper: the boot drive
        add.b   #'A',d0
        move.b  d0,name_gem
        bsr     font_init
        bsr     mouse_init
        bsr     cl_init
        moveq   #B_CFGADR,d0            ; $80-$BF: the characters of the BIOS
        bsr     cl_bios                 ; (accents or Greek), at the end of its
        move.l  d0,a0                   ; configuration block, 9 bytes each
        add.w   18(a0),a0
        lea     -64*9(a0),a0
        lea     sysfont+$80*10,a1
        moveq   #63,d0
.f      clr.b   (a1)+
        moveq   #8,d1
.f1     move.b  (a0)+,(a1)+
        dbra    d1,.f1
        dbra    d0,.f
        move.l  cl_hook,a0
        move.l  #drv_gsx,GH_GSX(a0)
        move.l  #vdi_buttons,GH_BUT(a0)
        move.l  #vdi_tick,GH_TICK(a0)
        move.l  #vdi_mouse_move,GH_MOVE(a0)
        moveq   #GK_QIMI,d1
        bsr     key_fn
        movem.l (sp)+,d1-d2/a0-a1
        rts

; ---- GSX call: d1 = parameter block. On a stack of its own
drv_gsx:
        move.l  sp,drv_sp
        lea     drv_stkend,sp
        bsr     gsx_vdi
        move.l  drv_sp,sp
        rts

; ---- keyboard (BIOS 43): function d1, d2 -> d0
key_fn: moveq   #B_GEMKEY,d0
        bra     cl_bios
key_stat:                               ; Z = no key waiting
        move.l  d1,-(sp)
        moveq   #GK_STAT,d1
        bsr     key_fn
        move.l  (sp)+,d1
        tst.b   d0
        rts
kb_get: move.l  d1,-(sp)
        moveq   #GK_GET,d1
        bsr     key_fn
        move.l  (sp)+,d1
        rts
q_idle: movem.l d0-d1,-(sp)
        moveq   #GK_IDLE,d1
        bsr     key_fn
        movem.l (sp)+,d0-d1
        rts
vq_key_s:
        moveq   #GK_SHIFT,d1
        bsr     key_fn
        bra     ret1

; ---- files (fonts, wallpaper): a0 = path / d0 = handle, d1 = bytes, a0 = buffer
gd_open:
        move.l  d1,-(sp)
        clr.w   -(sp)
        move.l  a0,-(sp)
        bsr     _dos_open
        addq.l  #6,sp
        move.l  (sp)+,d1
        tst.w   _DOS_ERR
        beq.s   .x
        moveq   #-1,d0
.x      tst.l   d0
        rts
gd_read:                                ; (64K at most in one call)
        movem.l d2-d4/a2,-(sp)
        move.l  a0,a2
        move.l  d1,d2
        move.w  d0,d3
        moveq   #0,d4
.l      move.l  #$8000,d0
        cmp.l   d0,d2
        bhs.s   .n
        move.l  d2,d0
.n      tst.l   d0
        beq.s   .x
        move.l  a2,-(sp)
        move.w  d0,-(sp)
        move.w  d3,-(sp)
        bsr     _dos_read
        addq.l  #8,sp
        tst.l   d0
        ble.s   .x
        add.l   d0,a2
        add.l   d0,d4
        sub.l   d0,d2
        cmp.l   #$8000,d0
        beq.s   .l
.x      move.l  d4,d0
        movem.l (sp)+,d2-d4/a2
        rts
gd_close:
        move.w  d0,-(sp)
        bsr     _dos_close
        addq.l  #2,sp
        rts

        include "gemvdi.s"
        even
        include "cpmlib.s"
        even
__data:
__end_data:
__bss           equ     __end_data

FF_DONE_SIZE    equ     (VXMAX+1)*(VYMAX+1)/8
FF_STACK_SIZE   equ     8192
TRN_BIG         equ     8192
FONT_POOL       equ     64*1024

                rsset   CL_END
_DOS_ERR        rs.w    1
_DOS_AX         rs.w    1
drv_sp          rs.l    1
ff_done_p       rs.l    1
ff_stack_p      rs.l    1
ff_stack_end_p  rs.l    1
trn_p           rs.l    1
trn_max         rs.l    1
        include "gemvdi.inc"
        include "gemvdibuf.inc"
name_gem        rs.b    2
drv_stk         rs.b    2048
drv_stkend      rs.b    0
ff_done         rs.b    FF_DONE_SIZE
ff_stack        rs.b    FF_STACK_SIZE
ff_stkend       rs.b    0
trn_big         rs.b    TRN_BIG
font_pool       rs.b    FONT_POOL
__bss_end       rs.b    0
