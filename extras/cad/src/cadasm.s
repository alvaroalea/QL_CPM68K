; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; cadasm.s - CAD.68K: what has to be fast, and what C cannot do
;
;   _xf_pt    point of the drawing (doubles) -> pixel (longs)
;   _v_seg    segment: clip it and put it in the polyline for GSX, or test it
;   _s_...    the screen without GSX: 5x8 text, cross hair, XOR lines, copies
;   _k_...    keyboard (BIOS 42)
;   _m_...    driver of the mouse (MOUSE.SYS, the ones of GEM: gem/src/mouse)
;   _gsx_go   call of GSX
; Everything keeps d2-d7/a2-a6.
; =============================================================================
        include "cpmdefs.inc"

SCREEN  equ     $20000
SBPL    equ     128
WX1     equ     463                     ; the drawing area (cad.h: the same)
WY0     equ     9
WY1     equ     238
WGRP    equ     58                      ; its width in words

; ---- int xf_pt(double *p, XF *x, long *out): 1 if it is too far away.
; XF: 6 coefficients (x->px, x->py, y->px ...), each one mantissa.l,
; 2076 - exponent.w, sign.w (0, -1); then the constant terms, 32.32 fixed
; point. The sum is done in 32.32, with 32 bit mantissas
_xf_pt:
        movem.l d2-d7/a2-a4,-(sp)
        move.l  40(sp),a0
        move.l  44(sp),a1
        lea     48(a1),a4
        lea     xf_acc,a2
        move.l  (a4)+,(a2)
        move.l  (a4)+,4(a2)
        move.l  (a4)+,8(a2)
        move.l  (a4),12(a2)
        move.w  #2,-(sp)
.coord  move.l  (a0)+,d0
        move.l  (a0)+,d1
        move.l  d0,d6
        swap    d6
        and.w   #$7FF0,d6
        bne.s   .nz
        lea     16(a1),a1               ; 0
        bra     .next
.nz     lsr.w   #4,d6                   ; exponent
        move.l  d0,a3                   ; (sign)
        lsl.l   #8,d0
        lsl.l   #3,d0
        bset    #31,d0
        rol.l   #8,d1
        rol.l   #3,d1
        and.w   #$7FF,d1
        or.w    d1,d0                   ; 32 bit mantissa
        lea     xf_acc,a2
        moveq   #1,d7
.row    move.l  (a1),d1
        beq     .skip
        move.l  d0,d2                   ; d2:d4 = d0 * d1
        swap    d2
        move.l  d1,d3
        swap    d3
        move.w  d2,d4
        mulu    d1,d4
        move.w  d3,d5
        mulu    d0,d5
        mulu    d3,d2
        add.l   d5,d4
        bcc.s   .nc
        add.l   #$10000,d2
.nc     moveq   #0,d5
        swap    d4
        move.w  d4,d5
        clr.w   d4
        add.l   d5,d2
        move.w  4(a1),d3
        sub.w   d6,d3
        ble     .far
        cmp.w   #32,d3
        blo.s   .s32
        cmp.w   #64,d3
        bhs.s   .skip
        move.l  d2,d4
        moveq   #0,d2
        sub.w   #32,d3
.s32    cmp.w   #16,d3
        blo.s   .s16
        move.w  d2,d4
        swap    d4
        clr.w   d2
        swap    d2
        sub.w   #16,d3
.s16    move.l  d2,d5
        lsr.l   d3,d2
        lsr.l   d3,d4
        ror.l   d3,d5
        eor.l   d2,d5
        or.l    d5,d4
        move.l  a3,d5
        swap    d5
        move.w  6(a1),d3
        eor.w   d3,d5
        bmi.s   .neg
        add.l   d4,4(a2)
        move.l  (a2),d5
        addx.l  d2,d5
        move.l  d5,(a2)
        bra.s   .skip
.neg    sub.l   d4,4(a2)
        move.l  (a2),d5
        subx.l  d2,d5
        move.l  d5,(a2)
.skip   addq.l  #8,a1
        addq.l  #8,a2
        dbra    d7,.row
.next   subq.w  #1,(sp)
        bpl     .coord
        addq.l  #2,sp
        move.l  48(sp),a1
        move.l  xf_acc,d0
        move.l  d0,(a1)+
        move.l  xf_acc+8,d1
        move.l  d1,(a1)
        add.l   #$20000000,d0
        cmp.l   #$40000000,d0
        bhs.s   .ovf
        add.l   #$20000000,d1
        cmp.l   #$40000000,d1
        bhs.s   .ovf
        moveq   #0,d0
.x      movem.l (sp)+,d2-d7/a2-a4
        rts
.far    addq.l  #2,sp
.ovf    moveq   #1,d0
        bra.s   .x

; ---- void v_seg(long *a, long *b): a segment, in pixels
_v_seg:
        move.l  4(sp),a0
        move.l  8(sp),a1
        movem.l d2-d7/a2-a4,-(sp)
        movem.l (a0),d0-d1
        movem.l (a1),d2-d3
        lea     _vwin,a2
        move.w  _vmode,d4
        subq.w  #1,d4
        beq     v_hit                   ; 1
        subq.w  #1,d4
        beq     v_win                   ; 2
        subq.w  #1,d4
        beq     v_ext                   ; 3
        bsr     clip
        bmi     .x
        move.w  _vn,d4
        beq.s   .new
        lea     _vbuf,a1
        move.w  d4,d5
        lsl.w   #2,d5
        add.w   d5,a1
        cmp.w   -4(a1),d0
        bne.s   .brk
        cmp.w   -2(a1),d1
        bne.s   .brk
        cmp.w   d0,d2                   ; it goes on from the last point
        bne.s   .add
        cmp.w   d1,d3
        beq.s   .x
.add    cmp.w   #200,d4
        bhs.s   .brk
        move.w  d2,(a1)+
        move.w  d3,(a1)
        addq.w  #1,_vn
        bra.s   .x
.brk    movem.w d0-d3,-(sp)
        jsr     _v_flush
        movem.w (sp)+,d0-d3
.new    lea     _vbuf,a1
        move.w  d0,(a1)+
        move.w  d1,(a1)+
        move.w  d2,(a1)+
        move.w  d3,(a1)
        move.w  #2,_vn
.x      movem.l (sp)+,d2-d7/a2-a4
        rts
v_hit:  bsr     clip
        bmi.s   v_segx
        move.w  #1,_vhit
v_segx: movem.l (sp)+,d2-d7/a2-a4
        rts
v_win:  bsr     outcode
        tst.w   d4
        bne.s   .o
        exg     d0,d2
        exg     d1,d3
        bsr     outcode
        tst.w   d4
        beq.s   v_segx
.o      move.w  #1,_vhit
        bra.s   v_segx
v_ext:  lea     _vext,a2
        bsr.s   .p
        move.l  d2,d0
        move.l  d3,d1
        bsr.s   .p
        bra.s   v_segx
.p      cmp.l   (a2),d0
        bge.s   .a
        move.l  d0,(a2)
.a      cmp.l   4(a2),d1
        bge.s   .b
        move.l  d1,4(a2)
.b      cmp.l   8(a2),d0
        ble.s   .c
        move.l  d0,8(a2)
.c      cmp.l   12(a2),d1
        ble.s   .d
        move.l  d1,12(a2)
.d      rts

; d4 = 1 left 2 right 4 over 8 under the window (a2) of d0,d1
outcode:
        moveq   #0,d4
        cmp.l   (a2),d0
        bge.s   .a
        addq.w  #1,d4
.a      cmp.l   8(a2),d0
        ble.s   .b
        addq.w  #2,d4
.b      cmp.l   4(a2),d1
        bge.s   .c
        addq.w  #4,d4
.c      cmp.l   12(a2),d1
        ble.s   .d
        addq.w  #8,d4
.d      rts

; ---- clip d0,d1 - d2,d3 to the window (a2), by halves. N set: nothing left.
; _vclip = 1 if something was cut. Changes d4-d7/a3-a4
clip:   exg     d0,d2
        exg     d1,d3
        bsr.s   outcode
        move.w  d4,d5
        exg     d0,d2
        exg     d1,d3
        bsr.s   outcode
        move.w  d4,d6
        or.w    d5,d6
        beq     .ok
        move.w  #1,_vclip
        moveq   #0,d7                   ; bit 0: ends exchanged
.again  move.w  d4,d6
        and.w   d5,d6
        bne     .out
        tst.w   d4
        bne.s   .cut
        tst.w   d5
        beq     .done
        exg     d0,d2
        exg     d1,d3
        exg     d4,d5
        not.w   d7
.cut    movem.l d2-d3/d5/d7,-(sp)
        moveq   #3,d5                   ; d0,d1 outside, d2,d3 inside
        and.w   d4,d5
        beq.s   .ver
        move.l  (a2),d7                 ; the edge
        btst    #0,d4
        bne.s   .hl
        move.l  8(a2),d7
.hl     move.l  d2,d6
        sub.l   d0,d6
        addq.l  #1,d6
        cmp.l   #2,d6
        bls.s   .hx                     ; next to each other
        move.l  d0,a3
        move.l  d1,a4
        add.l   d2,d0
        asr.l   #1,d0
        add.l   d3,d1
        asr.l   #1,d1
        btst    #0,d4
        beq.s   .hr
        cmp.l   d7,d0
        blt.s   .hl                     ; still outside
        bra.s   .hin
.hr     cmp.l   d7,d0
        bgt.s   .hl
.hin    move.l  d0,d2
        move.l  d1,d3
        move.l  a3,d0
        move.l  a4,d1
        bra.s   .hl
.hx     move.l  d2,d0
        move.l  d3,d1
        bra.s   .cx
.ver    move.l  4(a2),d7
        btst    #2,d4
        bne.s   .vl
        move.l  12(a2),d7
.vl     move.l  d3,d6
        sub.l   d1,d6
        addq.l  #1,d6
        cmp.l   #2,d6
        bls.s   .hx
        move.l  d0,a3
        move.l  d1,a4
        add.l   d2,d0
        asr.l   #1,d0
        add.l   d3,d1
        asr.l   #1,d1
        btst    #2,d4
        beq.s   .vr
        cmp.l   d7,d1
        blt.s   .vl
        bra.s   .vin
.vr     cmp.l   d7,d1
        bgt.s   .vl
.vin    move.l  d0,d2
        move.l  d1,d3
        move.l  a3,d0
        move.l  a4,d1
        bra.s   .vl
.cx     movem.l (sp)+,d2-d3/d5/d7
        bsr     outcode
        bra     .again
.done   tst.w   d7
        beq.s   .ok
        exg     d0,d2
        exg     d1,d3
.ok     moveq   #0,d4
        rts
.out    moveq   #-1,d4
        rts

; ---- int v_clip(long *p): the segment p[0-3], to vwin. -1 = outside
_v_clip:
        move.l  4(sp),a0
        movem.l d2-d7/a2-a4,-(sp)
        movem.l (a0),d0-d3
        lea     _vwin,a2
        bsr     clip
        bmi.s   .no
        move.l  40(sp),a0
        movem.l d0-d3,(a0)
        moveq   #0,d0
        bra.s   .x
.no     moveq   #-1,d0
.x      movem.l (sp)+,d2-d7/a2-a4
        rts

; ---- int isin(unsigned a): 16384 * sin, 65536 = one turn
_isin:  move.w  4(sp),d0
        move.l  d2,-(sp)
        move.w  d0,d1
        btst    #14,d0
        beq.s   .q
        neg.w   d0
.q      and.w   #$7FFF,d0               ; 0-$4000
        moveq   #63,d2
        and.w   d0,d2
        lsr.w   #6,d0
        add.w   d0,d0
        lea     sintab(pc),a0
        add.w   d0,a0
        move.w  (a0)+,d0
        tst.w   d2
        beq.s   .e
        move.w  (a0),a1
        sub.w   d0,a1
        exg     a1,d2                   ; (difference)
        exg     d0,a1
        mulu    d0,d2
        add.w   #32,d2
        lsr.w   #6,d2
        move.w  a1,d0
        add.w   d2,d0
.e      tst.w   d1
        bpl.s   .x
        neg.w   d0
.x      move.l  (sp)+,d2
        rts
sintab: include "sintab.inc"

; =============================================================================
; the screen
; =============================================================================
; ---- void s_text(int x, int y, char *s, int n, int att): n characters of 5x8
; (blanks after the end of s). att 0 white, 1 inverse, 2 green, 3 red
_s_text:
        movem.l d2-d7/a2-a5,-(sp)
        movem.w 44(sp),d0-d1
        move.l  48(sp),a2
        move.w  52(sp),d7
        move.w  54(sp),d6
        lsl.w   #7,d1
        ext.l   d1
        add.l   #SCREEN,d1
        move.l  d1,a3                   ; first row
        moveq   #-1,d5                  ; planes: high byte green, low red
        subq.w  #2,d6
        blt.s   .c
        move.w  #$FF00,d5
        tst.w   d6
        beq.s   .c
        move.w  #$00FF,d5
.c      subq.w  #1,d7
        bmi     .x
.ch     moveq   #0,d1
        tst.b   (a2)
        beq.s   .sp
        move.b  (a2)+,d1
        sub.w   #32,d1
        bcs.s   .q
        cmp.w   #95,d1
        bls.s   .sp
.q      moveq   #'?'-32,d1
.sp     lsl.w   #3,d1
        lea     font5(pc),a1
        add.w   d1,a1
        move.w  d0,d2                   ; column
        lsr.w   #3,d2
        add.w   d2,d2
        lea     0(a3,d2.w),a0
        moveq   #7,d3
        and.w   d0,d3                   ; shift
        move.w  #$F800,d4
        lsr.w   d3,d4
        not.w   d4                      ; what stays
        move.w  d4,a4
        moveq   #7,d2
.row    moveq   #0,d1
        move.b  (a1)+,d1
        cmp.w   #-1,d6                  ; (1 - 2)
        bne.s   .ni
        eor.b   #$F8,d1
.ni     lsl.w   #8,d1
        lsr.w   d3,d1
        move.w  d1,a5
        lsr.w   #8,d1                   ; first group
        move.w  a4,d4
        lsr.w   #8,d4
        and.b   d4,(a0)
        and.b   d4,1(a0)
        tst.w   d5
        bpl.s   .n1
        or.b    d1,(a0)
.n1     tst.b   d5
        beq.s   .n2
        or.b    d1,1(a0)
.n2     cmp.w   #3,d3                   ; second one?
        bls.s   .nr
        move.w  a4,d4
        move.w  a5,d1
        and.b   d4,2(a0)
        and.b   d4,3(a0)
        tst.w   d5
        bpl.s   .n3
        or.b    d1,2(a0)
.n3     tst.b   d5
        beq.s   .nr
        or.b    d1,3(a0)
.nr     lea     SBPL(a0),a0
        dbra    d2,.row
        addq.w  #5,d0
        dbra    d7,.ch
.x      movem.l (sp)+,d2-d7/a2-a5
        rts
font5:  include "font5x8.inc"
        even

; ---- void s_clr(int y, int rows, int groups, int v): rows from the left edge
_s_clr: movem.w 4(sp),d0-d1
        move.l  d2,-(sp)
        lsl.w   #7,d0
        ext.l   d0
        add.l   #SCREEN,d0
        move.l  d0,a0
        bra.s   .e
.r      move.l  a0,a1
        move.w  12(sp),d0
        move.w  14(sp),d2
        bra.s   .ge
.g      move.w  d2,(a1)+
.ge     dbra    d0,.g
        lea     SBPL(a0),a0
.e      dbra    d1,.r
        move.l  (sp)+,d2
        rts

; ---- void s_copy(long *to, long *from): 32K, to or from the screen
_s_copy:
        move.l  4(sp),a0
        move.l  8(sp),a1
        movem.l d2-d7/a2-a4,-(sp)
        move.w  #32768/40-1,d0
.l      movem.l (a1)+,d1-d7/a2-a4
        movem.l d1-d7/a2-a4,(a0)
        lea     40(a0),a0
        dbra    d0,.l
        moveq   #1,d0                   ; (the 8 bytes left)
.r      move.l  (a1)+,(a0)+
        dbra    d0,.r
        movem.l (sp)+,d2-d7/a2-a4
        rts

; ---- void s_scroll(void): all the screen, 8 lines up
_s_scroll:
        pea     SCREEN+8*SBPL
        pea     SCREEN
        bsr     _s_copy
        addq.l  #8,sp
        clr.w   -(sp)
        move.w  #64,-(sp)
        move.w  #8,-(sp)
        move.w  #248,-(sp)
        bsr     _s_clr
        addq.l  #8,sp
        rts

; ---- void s_cross(int x, int y): cross hair of the size of the drawing area,
; XOR (twice: nothing)
_s_cross:
        movem.w 4(sp),d0-d1
        lsl.w   #7,d1
        ext.l   d1
        add.l   #SCREEN,d1
        move.l  d1,a0
        moveq   #WGRP/2-1,d1
.h      not.l   (a0)+
        dbra    d1,.h
        move.l  d2,-(sp)
        move.w  d0,d1
        lsr.w   #3,d1
        add.w   d1,d1
        lea     SCREEN+WY0*SBPL,a0
        add.w   d1,a0
        and.w   #7,d0
        move.w  #$8080,d1
        lsr.w   d0,d1
        moveq   #127,d0
        addq.l  #1,d0
        move.w  #WY1-WY0,d2
.v      eor.w   d1,(a0)
        add.l   d0,a0
        dbra    d2,.v
        move.l  (sp)+,d2
        rts

; ---- void s_xline(int x0, int y0, int x1, int y1): XOR, inside the screen
_s_xline:
        movem.w 4(sp),d0-d1/a0-a1       ; (x1 and y1 in a0, a1)
        movem.l d2-d7,-(sp)
        move.w  a0,d2
        move.w  a1,d3
        moveq   #2,d6                   ; step in x: a group
        sub.w   d0,d2                   ; dx
        bpl.s   .xp
        neg.w   d2
        moveq   #-2,d6
.xp     move.w  #SBPL,a1
        sub.w   d1,d3                   ; dy
        bpl.s   .yp
        neg.w   d3
        move.w  #-SBPL,a1
.yp     lsl.w   #7,d1
        ext.l   d1
        add.l   #SCREEN,d1
        move.l  d1,a0
        move.w  d0,d1
        lsr.w   #3,d1
        add.w   d1,d1
        add.w   d1,a0
        and.w   #7,d0
        move.w  #$8080,d1               ; the pixel
        lsr.w   d0,d1
        cmp.w   d3,d2
        blo.s   .steep
        move.w  d2,d4                   ; error
        lsr.w   #1,d4
        move.w  d2,d5
.xl     eor.w   d1,(a0)
        bsr.s   .step
        sub.w   d3,d4
        bpl.s   .xn
        add.w   d2,d4
        add.l   a1,a0
.xn     dbra    d5,.xl
        bra.s   .x
.steep  move.w  d3,d4
        lsr.w   #1,d4
        move.w  d3,d5
.yl     eor.w   d1,(a0)
        sub.w   d2,d4
        bpl.s   .yn
        add.w   d3,d4
        bsr.s   .step
.yn     add.l   a1,a0
        dbra    d5,.yl
.x      movem.l (sp)+,d2-d7
        rts
.step   tst.w   d6
        bmi.s   .left
        ror.w   #1,d1                   ; both bytes are equal
        bcc.s   .same
        addq.l  #2,a0
.same   rts
.left   rol.w   #1,d1
        bcc.s   .same
        subq.l  #2,a0
        rts

; =============================================================================
; GSX, keyboard, mouse
; =============================================================================
; void gsx_go(long *pblock)
_gsx_go:
        move.l  4(sp),d1
        movem.l d2-d7/a2-a6,-(sp)
        moveq   #115,d0
        trap    #2
        movem.l (sp)+,d2-d7/a2-a6
        rts

; int k_get(void): scan << 8 | character, 0 if there is no key
_k_get: moveq   #GK_GET,d1
        bra.s   k_fn
; int k_shift(void): 2 SHIFT, 4 CTRL, 8 ALT
_k_shift:
        moveq   #GK_SHIFT,d1
        bra.s   k_fn
; long k_ticks(void): 50 Hz
_k_ticks:
        moveq   #GK_TICKS,d1
        bra.s   k_fn
; void digs8(char *b, long v): the 8 digits of v, less than 100000000
_digs8: move.l  8(sp),d1
        move.l  4(sp),a0
        addq.l  #8,a0
        divu    #10000,d1               ; high.w = the last 4, low.w = the first 4
        move.l  d1,d0
        swap    d0
        bsr.s   .four
        move.w  d1,d0
.four   moveq   #3,d2
.d      and.l   #$FFFF,d0
        divu    #10,d0
        swap    d0
        add.b   #'0',d0
        move.b  d0,-(a0)
        swap    d0
        dbra    d2,.d
        rts
; void con_puts(char *s): the console of CP/M, s ends with $
_con_puts:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),d1
        moveq   #9,d0
        trap    #2
        movem.l (sp)+,d2-d7/a2-a6
        rts
; void k_idle(void): wait for the next interrupt
_k_idle:
        moveq   #GK_IDLE,d1
        bra.s   k_fn
_k_bell:
        moveq   #GK_BELL,d1
        bra.s   k_fn
; int lst_ok(void): not 0 = LST: takes a character. void lst_out(int c)
_lst_ok:
        moveq   #15,d0
        bra.s   k_bios
_lst_out:
        move.w  4(sp),d1
        moveq   #5,d0
        bra.s   k_bios
k_fn:   moveq   #B_GEMKEY,d0
k_bios: movem.l d2-d7/a2-a6,-(sp)
        bsr     cl_bios
        movem.l (sp)+,d2-d7/a2-a6
        rts
; void k_mode(int on): cursor and function keys as scan codes
_k_mode:
        move.l  d2,-(sp)
        move.w  8(sp),d2
        moveq   #GK_MODE,d1
        bsr.s   k_fn
        move.l  (sp)+,d2
        rts
; void con_reset(void): the text screen of the BIOS, clear
_con_reset:
        move.l  d2,-(sp)
        moveq   #1,d1
        moveq   #0,d2
        moveq   #B_CFGSET,d0
        bsr.s   k_bios
        move.l  (sp)+,d2
        rts

; int m_ok(void): 0 the BIOS has no hooks, 1 good, 2 GEM is running
_m_ok:  moveq   #0,d1
        moveq   #B_GEMHOOK,d0
        bsr.s   k_bios
        cmp.l   #-1,d0
        beq.s   .no
        cmp.l   #$400,d0
        blo.s   .no
        move.l  d0,m_hook
        move.l  d0,a0
        tst.l   (a0)
        bne.s   .gem
        moveq   #1,d0
        rts
.gem    moveq   #2,d0
        rts
.no     moveq   #0,d0
        rts

; void m_guard(void): a program that ends without m_end (disk error, Abort)
; comes here first
_m_guard:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  m_hook,a0
        lea     .set(pc),a1
        bsr     m_super                 ; (this sets m_ssp too)
        movem.l (sp)+,d2-d7/a2-a6
        rts
.set    move.l  #m_wboot,GH_WBOOT(a0)
        rts
m_wboot:                                ; supervisor, from the BIOS
        move.l  m_hook,a0
        move.l  GH_CATCH(a0),d0         ; a file was being used: that call
        beq.s   .end                    ; ends with an error (cpmlib.s)
        clr.l   GH_CATCH(a0)
        move.l  d0,a0
        move.l  4(a0),a1
        move.l  a1,usp
        move.l  (a0),a1
        move.l  m_ssp,sp
        and.w   #$DFFF,sr
        jmp     (a1)
.end    bsr     m_unhook
        moveq   #GK_MODE,d1
        moveq   #0,d2
        moveq   #B_GEMKEY,d0
        trap    #3
        moveq   #1,d1
        moveq   #B_CFGSET,d0
        trap    #3
        moveq   #0,d0
        trap    #2

; int m_load(char *fcb): loads the driver of the mouse at the top of the TPA,
; and starts it. _memtop = the end of the free memory, with or without it
_m_load:
        movem.l d2-d7/a2-a6,-(sp)
        move.l  48(sp),a3
        clr.w   m_tpa                   ; what TPA there is
        move.l  #m_tpa,d1
        moveq   #63,d0
        trap    #2
        move.l  m_tpa+6,_memtop
        tst.b   (a3)
        bmi     .err                    ; (only the end of the memory)
        move.l  a3,d1
        moveq   #15,d0                  ; open
        trap    #2
        cmp.b   #$FF,d0
        beq     .err
        lea     m_lpb,a0
        move.l  a3,(a0)
        move.l  sp,d0                   ; free: from the end of this program
        move.l  #prog_end,4(a0)
        move.l  m_tpa+6,8(a0)
        clr.l   12(a0)
        clr.l   16(a0)
        move.w  #1,20(a0)               ; at the top
        move.l  a0,d1
        moveq   #59,d0
        trap    #2
        tst.w   d0
        bne     .err
        move.l  m_lpb+12,a3             ; the lowest of basepage and code
        move.l  a3,d0
        cmp.l   8(a3),d0
        bls.s   .low
        move.l  8(a3),d0
.low    and.l   #-4,d0
        move.l  d0,_memtop
        move.l  m_hook,a0
        move.l  #h_move,GH_MOVE(a0)
        move.l  #h_but,GH_BUT(a0)
        move.l  #h_tick,GH_TICK(a0)
        move.l  8(a3),a1
        bsr     m_super                 ; jsr (a1) in supervisor mode
        moveq   #1,d0
        bra.s   .x
.err    moveq   #0,d0
.x      movem.l (sp)+,d2-d7/a2-a6
        rts

; calls a1 in supervisor mode with a0 = hook block, and back to user mode
m_super:
        movem.l a0-a1,-(sp)
        move.l  sp,m_usp
        moveq   #62,d0
        trap    #2
        move.l  sp,m_ssp
        move.l  m_usp,a2
        movem.l (a2),a0-a1
        jsr     (a1)
        move.l  m_ssp,sp
        move.l  m_usp,a0
        move.l  a0,usp
        and.w   #$DFFF,sr
        addq.l  #8,sp
        rts

; void m_end(void): the mouse is no longer ours
_m_end: movem.l d2-d7/a2-a6,-(sp)
        move.l  m_hook,a0
        lea     m_unhook(pc),a1
        bsr.s   m_super
        movem.l (sp)+,d2-d7/a2-a6
        rts
m_unhook:                               ; supervisor
        move.l  m_hook,a0
        move.l  GH_END(a0),d0
        beq.s   .n
        move.l  d0,a1
        jsr     (a1)
.n      move.w  sr,-(sp)
        or.w    #$0700,sr
        move.l  m_hook,a0
        moveq   #GH_SIZE/2-1,d0
.z      clr.w   (a0)+
        dbra    d0,.z
        move.w  (sp)+,sr
        rts

; ---- the hooks: from the interrupt
h_move: add.w   _mx,d2
        bpl.s   .a
        moveq   #0,d2
.a      cmp.w   #511,d2
        ble.s   .b
        move.w  #511,d2
.b      move.w  d2,_mx
        add.w   _my,d3
        bpl.s   .c
        moveq   #0,d3
.c      cmp.w   #255,d3
        ble.s   .d
        move.w  #255,d3
.d      move.w  d3,_my
        rts
h_but:  move.w  m_butold,d1             ; only when they go down
        move.w  d0,m_butold
        not.w   d1
        and.w   d0,d1
        or.w    d1,_mbut
h_tick: rts

        .sect .bss
_vwin:
        .space 16
_vext:
        .space 16
_vmode:
        .space 2
_vhit:
        .space 2
_vclip:
        .space 2
_vn:
        .space 2
_vbuf:
        .space 1024
_mx:
        .space 2
_my:
        .space 2
_mbut:
        .space 2
_memtop:
        .space 4
xf_acc:
        .space 16
m_hook:
        .space 4
m_usp:
        .space 4
m_ssp:
        .space 4
m_butold:
        .space 2
m_tpa:
        .space 10
m_lpb:
        .space 22
        .align 2
