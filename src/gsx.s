; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; gsx.s - GSX-68K: Digital Research Graphics System Extension for CP/M-68K
;         resident GDOS + QL screen driver (512 x 256, 4 colours, mode 4)
;
; Calling convention (as GSX-68K / the GEM VDI that grew out of it):
;       move.w  #115,d0
;       move.l  #pblock,d1      ; pblock: dc.l contrl,intin,ptsin,intout,ptsout
;       trap    #2
; contrl[0] opcode, [1] #ptsin, [2] #ptsout (returned), [3] #intin,
; [4] #intout (returned), [5..] sub function / extra parameters.
; Coordinates are NDC 0..32767, origin bottom left. As the GSX GDOS does,
; every PTSIN pair is scaled to device units before the driver sees it
; (x*512/32768, y*256/32768, y still pointing up) and every PTSOUT pair
; is scaled back afterwards. The driver flips y when it touches the screen.
;
; Device 1-10 = this screen. Colour indices 0-3 (0 black, 1 white, 2 red,
; 3 green by default; vs_color maps any RGB to the nearest QL colour).
; The text console keeps working on the same screen (escapes 1-15).
; Input: locator = cross hair moved with the cursor keys (SHIFT = fast),
; choice = keys 1-9 / F1-F5, string = keyboard, no valuator, no tablet.
; =============================================================================

GSX_FUNC        equ     115
MAXPTS          equ     256             ; points accepted per call
XMAX            equ     511
YMAX            equ     255
PIXW            equ     470             ; pixel size in micrometres (4:3 TV)
PIXH            equ     700

; ---- trap #2 front end: GSX calls here, everything else to the BDOS
gsx_trap2:
        cmp.w   #GSX_FUNC,d0
        beq     gsx_entry
        move.l  bdos_trap2,-(sp)
        rts

gsx_entry:
        tst.l   gh_gsx                  ; a loaded driver?
        bne.s   .drv
        bsr     gsx_vdi
        rte
.drv    tst.w   gh_lock
        bne.s   .no
        move.l  a0,-(sp)
        move.l  gh_gsx,a0
        jsr     (a0)
        move.l  (sp)+,a0
        rte
.no     move.w  #$2000,sr               ; a window system has the screen: the
        lea     gsx_nomsg(pc),a0        ; program ends
        move.l  a0,d1
        moveq   #9,d0
        trap    #2
        moveq   #0,d0
        trap    #2
gsx_nomsg:
        dc.b    13,10,"This program draws with GSX: run it without GEM.",13,10,"$"
        even

; VDI call as a subroutine: d1 = parameter block (GEMDOS: _GSX_ENT)
gsx_vdi:
        movem.l d1-d7/a0-a6,-(sp)
        move.l  d1,a0
        lea     g_contrl,a1
        moveq   #4,d0
.cp     move.l  (a0)+,(a1)+             ; contrl intin ptsin intout ptsout
        dbra    d0,.cp
        ; ---- GDOS: NDC -> device units
        move.l  g_contrl,a0
        moveq   #0,d0
        move.w  2(a0),d0                ; #ptsin
        cmp.w   #MAXPTS,d0
        bls     .n
        move.w  #MAXPTS,d0
.n      move.w  d0,g_npts
        move.l  g_contrl,a0
        move.w  (a0),d1                 ; sizes, not positions: 12 16 19
        moveq   #0,d3
        cmp.w   #12,d1
        beq     .sz
        cmp.w   #16,d1
        beq     .sz
        cmp.w   #19,d1
        bne     .nsz
.sz     st      d3
.nsz    move.l  g_ptsin,a0
        lea     g_pts,a1
        bra     .te
.tl     move.w  (a0)+,d1
        move.w  (a0)+,d2
        tst.b   g_rc                    ; raster coordinates: as they are
        bne     .st
        and.w   #$7FFF,d1               ; x: * 512 / 32768
        lsr.w   #6,d1
        and.w   #$7FFF,d2               ; y: * 256 / 32768, upside down
        lsr.w   #7,d2
        tst.b   d3                      ; (not for sizes)
        bne     .st
        neg.w   d2
        add.w   #YMAX,d2
.st     move.w  d1,(a1)+
        move.w  d2,(a1)+
.te     dbra    d0,.tl
        ; ---- driver
        move.l  g_contrl,a0
        clr.w   4(a0)                   ; nothing out unless set
        clr.w   8(a0)
        move.w  (a0),d0
        beq     .done
        cmp.w   #33,d0
        bhi     .done
        tst.b   g_open
        bne     .call
        cmp.w   #1,d0                   ; only open workstation when closed
        bne     .done
.call   add.w   d0,d0
        move.w  gsx_tab-2(pc,d0.w),d0
        jsr     gsx_tab(pc,d0.w)
        ; ---- GDOS: device units -> NDC for PTSOUT (positions only for 28)
        tst.b   g_rc
        bne     .done
        move.l  g_contrl,a0
        move.w  (a0),d2
        move.w  4(a0),d0
        move.l  g_ptsout,a0
        bra     .oe
.ol     move.w  (a0),d1
        cmp.w   #XMAX,d1
        bls     .ox
        move.w  #32767,(a0)+
        bra     .oy
.ox     lsl.w   #6,d1
        move.w  d1,(a0)+
.oy     move.w  (a0),d1
        cmp.w   #28,d2
        bne     .oyn
        neg.w   d1
        add.w   #YMAX,d1
.oyn    cmp.w   #YMAX,d1
        bls     .oy2
        move.w  #32767,(a0)+
        bra     .oe
.oy2    lsl.w   #7,d1
        move.w  d1,(a0)+
.oe     dbra    d0,.ol
.done   movem.l (sp)+,d1-d7/a0-a6
        moveq   #0,d0
        rts

gsx_tab:
        dc.w    v_opnwk-gsx_tab,v_clswk-gsx_tab,v_clrwk-gsx_tab
        dc.w    v_nop-gsx_tab,v_escape-gsx_tab,v_pline-gsx_tab
        dc.w    v_pmarker-gsx_tab,v_gtext-gsx_tab,v_fillarea-gsx_tab
        dc.w    v_cellarray-gsx_tab,v_gdp-gsx_tab,vst_height-gsx_tab
        dc.w    vst_rotation-gsx_tab,vs_color-gsx_tab,vsl_type-gsx_tab
        dc.w    vsl_width-gsx_tab,vsl_color-gsx_tab,vsm_type-gsx_tab
        dc.w    vsm_height-gsx_tab,vsm_color-gsx_tab,vst_font-gsx_tab
        dc.w    vst_color-gsx_tab,vsf_interior-gsx_tab,vsf_style-gsx_tab
        dc.w    vsf_color-gsx_tab,vq_color-gsx_tab,vq_cellarray-gsx_tab
        dc.w    vrq_locator-gsx_tab,vrq_valuator-gsx_tab
        dc.w    vrq_choice-gsx_tab,vrq_string-gsx_tab
        dc.w    vswr_mode-gsx_tab,vsin_mode-gsx_tab

v_nop:  rts

; ---- small helpers for the parameter arrays
; d0 = intin[d1]
intin:  move.l  a0,-(sp)
        move.l  g_intin,a0
        add.w   d1,d1
        move.w  0(a0,d1.w),d0
        lsr.w   #1,d1
        move.l  (sp)+,a0
        rts
; intout[d1] = d0, and #intout = d1+1 if larger
intout: movem.l d1/a0,-(sp)
        move.l  g_intout,a0
        add.w   d1,d1
        move.w  d0,0(a0,d1.w)
        lsr.w   #1,d1
        addq.w  #1,d1
        move.l  g_contrl,a0
        cmp.w   8(a0),d1
        bls     .x
        move.w  d1,8(a0)
.x      movem.l (sp)+,d1/a0
        rts
; ptsout point d2 = (d0,d1), and #ptsout = d2+1 if larger
ptsout: movem.l d2/a0,-(sp)
        move.l  g_ptsout,a0
        lsl.w   #2,d2
        move.w  d0,0(a0,d2.w)
        move.w  d1,2(a0,d2.w)
        lsr.w   #2,d2
        addq.w  #1,d2
        move.l  g_contrl,a0
        cmp.w   4(a0),d2
        bls     .x
        move.w  d2,4(a0)
.x      movem.l (sp)+,d2/a0
        rts
; d0 = number of intin words
nintin: move.l  g_contrl,a0
        move.w  6(a0),d0
        rts

; colour index d0 -> valid index (out of range -> 1)
colidx: cmp.w   #3,d0
        bls     .x
        moveq   #1,d0
.x      rts

; =============================================================================
; control
; =============================================================================
v_opnwk:
        moveq   #0,d1
        bsr     intin                   ; device id
        tst.w   d0
        beq     .bad
        cmp.w   #10,d0
        bhi     .bad
        st      g_open
        lea     g_rgb,a1                ; default palette
        lea     def_rgb(pc),a0
        moveq   #12-1,d0
.p      move.w  (a0)+,(a1)+
        dbra    d0,.p
        lea     g_pal,a1
        move.l  #$00030102,(a1)         ; black white red green
        move.w  #1,g_wmode
        move.w  #1,g_tscale
        move.w  #1,g_mscale
        clr.w   g_inmode                ; all request mode
        clr.l   g_inmode+2
        move.w  #256,g_locx
        move.w  #128,g_locy
        clr.b   g_gcur
        ; attributes from intin[1..9]
        moveq   #1,d1
        bsr     intin
        bsr     set_ltype
        moveq   #2,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_lcol
        moveq   #3,d1
        bsr     intin
        bsr     set_mtype
        moveq   #4,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_mcol
        moveq   #6,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_tcol
        moveq   #7,d1
        bsr     intin
        bsr     set_interior
        moveq   #8,d1
        bsr     intin
        bsr     set_style
        moveq   #9,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_fcol
        bsr     gclear
        ; device description
        lea     dev_tab(pc),a2
        moveq   #0,d1
.dt     move.w  (a2)+,d0
        bsr     intout
        addq.w  #1,d1
        cmp.w   #45,d1
        blo     .dt
        lea     siz_tab(pc),a2
        moveq   #0,d2
.st     move.w  (a2)+,d0
        move.w  (a2)+,d1
        bsr     ptsout
        addq.w  #1,d2
        cmp.w   #6,d2
        blo     .st
        rts
.bad    clr.b   g_open
        rts

v_clswk:
        clr.b   g_open
        bsr     gclear
        bsr     cls                     ; in the colours of the console
        clr.w   cur_x
        clr.w   cur_y
        rts

v_clrwk:
gclear: bsr     cursor_off
        clr.b   g_gcur
        bra     cls_black

; ---- escapes (contrl[5])
v_escape:
        move.l  g_contrl,a0
        move.w  10(a0),d0
        cmp.w   #1,d0
        bne     .e2
        moveq   #ROWS,d0                ; 1: text cells
        moveq   #0,d1
        bsr     intout
        moveq   #COLS,d0
        moveq   #1,d1
        bra     intout
.e2     cmp.w   #2,d0
        beq     gclear                  ; 2: enter graphics mode
        cmp.w   #3,d0
        bne     .e4
        bra     v_clswk_text            ; 3: exit graphics mode
.e4     cmp.w   #10,d0
        bhi     .e11
        sub.w   #4,d0                   ; 4-10: cursor control codes
        bcs     .x
        lea     esc_codes(pc),a0
        move.b  0(a0,d0.w),d0
        move.w  d0,-(sp)
        moveq   #$1B,d0
        bsr     conout
        move.w  (sp)+,d0
        bra     conout
.e11    cmp.w   #11,d0
        bne     .e12
        moveq   #0,d1                   ; 11: cursor to row, column (1..)
        bsr     intin
        subq.w  #1,d0
        bmi     .x
        cmp.w   #ROWS-1,d0
        bhi     .x
        move.w  d0,d2
        moveq   #1,d1
        bsr     intin
        subq.w  #1,d0
        bmi     .x
        cmp.w   #COLS-1,d0
        bhi     .x
        move.w  d0,cur_x
        move.w  d2,cur_y
.x      rts
.e12    cmp.w   #12,d0
        bne     .e13
        bsr     nintin                  ; 12: text at the cursor
        move.w  d0,d2
        moveq   #0,d1
        bra     .te
.tl     bsr     intin
        bsr     conout
        addq.w  #1,d1
.te     dbra    d2,.tl
        rts
.e13    cmp.w   #13,d0
        bne     .e14
        st      inverse
        rts
.e14    cmp.w   #14,d0
        bne     .e15
        clr.b   inverse
        rts
.e15    cmp.w   #15,d0
        bne     .e16
        move.w  cur_y,d0                ; 15: cursor position
        addq.w  #1,d0
        moveq   #0,d1
        bsr     intout
        move.w  cur_x,d0
        cmp.w   #COLS,d0
        blo     .c15
        moveq   #COLS-1,d0
.c15    addq.w  #1,d0
        moveq   #1,d1
        bra     intout
.e16    cmp.w   #16,d0
        bne     .e18
        moveq   #0,d0                   ; 16: no tablet
        moveq   #0,d1
        bra     intout
.e18    cmp.w   #18,d0                  ; 18: show graphic cursor
        bne     .e19
        bsr     gcur_off
        move.w  g_pts,g_locx
        move.w  g_pts+2,g_locy
        bra     gcur_on
.e19    cmp.w   #19,d0                  ; 19: hide graphic cursor
        bne     .x2
        bra     gcur_off
.x2     rts                             ; 17 hardcopy: not available
esc_codes:
        dc.b    'A','B','C','D','H','J','K'
        even

v_clswk_text:
        bsr     gclear
        bsr     cls
        clr.w   cur_x
        clr.w   cur_y
        rts

; =============================================================================
; attributes
; =============================================================================
vsl_type:
        moveq   #0,d1
        bsr     intin
        bsr     set_ltype
        move.w  g_ltype,d0
        moveq   #0,d1
        bra     intout
set_ltype:
        subq.w  #1,d0
        cmp.w   #6,d0
        bls     .ok
        moveq   #0,d0
.ok     addq.w  #1,d0
        move.w  d0,g_ltype
        rts

vsl_width:
        moveq   #1,d0                   ; only 1 pixel lines
        moveq   #0,d1
        moveq   #0,d2
        bra     ptsout

vsl_color:
        moveq   #0,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_lcol
        moveq   #0,d1
        bra     intout

vsm_type:
        moveq   #0,d1
        bsr     intin
        bsr     set_mtype
        move.w  g_mtype,d0
        moveq   #0,d1
        bra     intout
set_mtype:
        subq.w  #1,d0
        cmp.w   #4,d0
        bls     .ok
        moveq   #2,d0                   ; out of range -> 3
.ok     addq.w  #1,d0
        move.w  d0,g_mtype
        rts

vsm_height:
        move.w  g_pts+2,d0              ; (0, height)
        divu    #7,d0
        tst.w   d0
        bne     .a
        moveq   #1,d0
.a      cmp.w   #4,d0
        bls     .b
        moveq   #4,d0
.b      move.w  d0,g_mscale
        mulu    #7,d0
        move.w  d0,d1
        moveq   #0,d0
        moveq   #0,d2
        bra     ptsout

vsm_color:
        moveq   #0,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_mcol
        moveq   #0,d1
        bra     intout

; text height: 7*k pixels (k = 1..4), cell 6k x 10k
vst_height:
        move.w  g_pts+2,d0
        divu    #7,d0
        tst.w   d0
        bne     .a
        moveq   #1,d0
.a      cmp.w   #4,d0
        bls     .b
        moveq   #4,d0
.b      move.w  d0,g_tscale
        move.w  d0,d3
        moveq   #0,d2
        move.w  d3,d0
        mulu    #5,d0                   ; char width
        move.w  d3,d1
        mulu    #7,d1                   ; char height
        bsr     ptsout
        moveq   #1,d2
        move.w  d3,d0
        mulu    #6,d0                   ; cell width
        move.w  d3,d1
        mulu    #10,d1                  ; cell height
        bra     ptsout

vst_rotation:
        moveq   #0,d0                   ; no text rotation
        moveq   #0,d1
        bra     intout

vst_font:
        moveq   #1,d0
        moveq   #0,d1
        bra     intout

vst_color:
        moveq   #0,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_tcol
        moveq   #0,d1
        bra     intout

vsf_interior:
        moveq   #0,d1
        bsr     intin
        bsr     set_interior
        move.w  g_fint,d0
        moveq   #0,d1
        bra     intout
set_interior:
        cmp.w   #3,d0
        bls     .ok
        moveq   #0,d0
.ok     move.w  d0,g_fint
        rts

vsf_style:
        moveq   #0,d1
        bsr     intin
        bsr     set_style
        move.w  g_fstyle,d0
        moveq   #0,d1
        bra     intout
set_style:
        subq.w  #1,d0
        cmp.w   #5,d0
        bls     .ok
        moveq   #0,d0
.ok     addq.w  #1,d0
        move.w  d0,g_fstyle
        rts

vsf_color:
        moveq   #0,d1
        bsr     intin
        bsr     colidx
        move.w  d0,g_fcol
        moveq   #0,d1
        bra     intout

vswr_mode:
        moveq   #0,d1
        bsr     intin
        subq.w  #1,d0
        cmp.w   #3,d0
        bls     .ok
        moveq   #0,d0
.ok     addq.w  #1,d0
        move.w  d0,g_wmode
        moveq   #0,d1
        bra     intout

vsin_mode:
        moveq   #0,d1
        bsr     intin                   ; device 1..4
        move.w  d0,d2
        moveq   #1,d1
        bsr     intin                   ; 1 request, 2 sample
        subq.w  #1,d2
        cmp.w   #3,d2
        bhi     .x
        cmp.w   #2,d0
        seq     d0
        and.w   #1,d0                   ; 0 request, 1 sample
        lea     g_inmode,a0
        add.w   d2,d2
        move.w  d0,0(a0,d2.w)
        addq.w  #1,d0
        moveq   #0,d1
        bra     intout
.x      rts

; set colour representation: index, R, G, B (0..1000) -> nearest QL colour
vs_color:
        moveq   #0,d1
        bsr     intin
        cmp.w   #3,d0
        bhi     .x
        move.w  d0,d3
        lea     g_rgb,a1
        move.w  d3,d0
        mulu    #6,d0
        add.w   d0,a1
        moveq   #0,d4                   ; QL colour bits: 2 = green, 1 = red
        moveq   #1,d1
        bsr     intin
        move.w  d0,(a1)+
        cmp.w   #500,d0
        blo     .g
        or.w    #1,d4
.g      moveq   #2,d1
        bsr     intin
        move.w  d0,(a1)+
        cmp.w   #500,d0
        blo     .b
        or.w    #2,d4
.b      moveq   #3,d1
        bsr     intin
        move.w  d0,(a1)+
        tst.w   d4                      ; pure blue/cyan/magenta: keep
        bne     .set                    ; something visible
        cmp.w   #500,d0
        blo     .set
        moveq   #3,d4
.set    lea     g_pal,a0
        move.b  d4,0(a0,d3.w)
.x      rts

; inquire colour: index, 0 = as set / 1 = as shown
vq_color:
        moveq   #0,d1
        bsr     intin
        bsr     colidx
        move.w  d0,d3
        moveq   #0,d1
        bsr     intout
        moveq   #1,d1
        bsr     intin
        tst.w   d0
        bne     .real
        lea     g_rgb,a1
        move.w  d3,d0
        mulu    #6,d0
        add.w   d0,a1
        moveq   #1,d1
.l      move.w  (a1)+,d0
        bsr     intout
        addq.w  #1,d1
        cmp.w   #4,d1
        blo     .l
        rts
.real   lea     g_pal,a0
        moveq   #0,d4
        move.b  0(a0,d3.w),d4
        moveq   #0,d0
        btst    #0,d4
        beq     .r
        move.w  #1000,d0
.r      moveq   #1,d1
        bsr     intout
        moveq   #0,d0
        btst    #1,d4
        beq     .gg
        move.w  #1000,d0
.gg     moveq   #2,d1
        bsr     intout
        moveq   #0,d0
        moveq   #3,d1
        bra     intout

; =============================================================================
; pixel level. Coordinates: x 0..511, y 0..255 upwards (screen row 255-y)
; g_c = QL colour bits of the current primitive, g_wmode 1..4
; =============================================================================

; select colour index d0 as current drawing colour
use_col:
        move.l  a0,-(sp)
        lea     g_pal,a0
        move.b  0(a0,d0.w),g_c
        move.l  (sp)+,a0
        rts

; plot d0 = x, d1 = y; d2.b <> 0: pattern bit on
pset:   cmp.w   #XMAX,d0
        bhi     .x
        cmp.w   #YMAX,d1
        bhi     .x
        movem.l d0-d4/a0,-(sp)
        move.w  d1,d3
        lsl.w   #7,d3
        lea     SCREEN,a0
        add.w   d3,a0                   ; (word add, sign issue avoided:
        move.w  d0,d3                   ;  d3 < $8000)
        lsr.w   #3,d3
        add.w   d3,d3
        add.w   d3,a0
        not.w   d0
        and.w   #7,d0                   ; bit 7 - x&7
        move.w  g_wmode,d3
        cmp.w   #1,d3
        beq     .rep
        cmp.w   #4,d3
        bne     .nerase
        not.b   d2                      ; erase: draw where the pattern is 0
        moveq   #2,d3
.nerase tst.b   d2
        beq     .done
        move.b  g_c,d4
        cmp.w   #3,d3
        beq     .xor
        bra     .setc
.rep    move.b  g_c,d4                  ; replace: colour or background
        tst.b   d2
        bne     .setc
        move.b  g_pal,d4
.setc   btst    #1,d4
        beq     .g0
        bset    d0,(a0)
        bra     .r
.g0     bclr    d0,(a0)
.r      btst    #0,d4
        beq     .r0
        bset    d0,1(a0)
        bra     .done
.r0     bclr    d0,1(a0)
        bra     .done
.xor    btst    #1,d4
        beq     .xr
        bchg    d0,(a0)
.xr     btst    #0,d4
        beq     .done
        bchg    d0,1(a0)
.done   movem.l (sp)+,d0-d4/a0
.x      rts

; read the QL colour of pixel d0,d1 -> d2 (0..3)
pget:   moveq   #0,d2
        cmp.w   #XMAX,d0
        bhi     .x
        cmp.w   #YMAX,d1
        bhi     .x
        movem.l d0/d3/a0,-(sp)
        move.w  d1,d3
        lsl.w   #7,d3
        lea     SCREEN,a0
        add.w   d3,a0
        move.w  d0,d3
        lsr.w   #3,d3
        add.w   d3,d3
        add.w   d3,a0
        not.w   d0
        and.w   #7,d0
        btst    d0,(a0)
        beq     .g
        moveq   #2,d2
.g      btst    d0,1(a0)
        beq     .r
        addq.w  #1,d2
.r      movem.l (sp)+,d0/d3/a0
.x      rts


; horizontal span x d0..d1 at y d2 (any order, clipped), filled with the
; current pattern (g_patp: 8 bytes, row = screen line & 7), colour g_c, g_wmode
hspan:  movem.l d0-d7/a0-a1,-(sp)
        cmp.w   d0,d1
        bge     .o
        exg     d0,d1
.o      tst.w   d1
        bmi     .x
        cmp.w   #XMAX,d0
        bgt     .x
        tst.w   d0
        bpl     .c1
        moveq   #0,d0
.c1     cmp.w   #XMAX,d1
        ble     .c2
        move.w  #XMAX,d1
.c2     cmp.w   #YMAX,d2
        bhi     .x
        move.w  d2,d3                   ; screen line
        move.l  g_patp,a1
        moveq   #7,d4
        and.w   d3,d4
        move.b  0(a1,d4.w),d6           ; pattern byte of this line
        lsl.w   #7,d3
        lea     SCREEN,a0
        add.w   d3,a0
        move.w  d0,d3
        lsr.w   #3,d3                   ; first column
        move.w  d3,d7
        move.w  d1,d4
        lsr.w   #3,d4                   ; last column
        add.w   d3,a0
        add.w   d3,a0
.col    moveq   #-1,d5
        cmp.w   d7,d3
        bne     .nf
        moveq   #7,d2
        and.w   d0,d2
        lsr.b   d2,d5                   ; first column: from x0
.nf     cmp.w   d4,d3
        bne     .nl
        moveq   #7,d2
        and.w   d1,d2
        neg.w   d2
        addq.w  #7,d2
        moveq   #-1,d0
        lsl.b   d2,d0                   ; last column: up to x1
        and.b   d0,d5
.nl     bsr     span_byte
        addq.l  #2,a0
        addq.w  #1,d3
        cmp.w   d4,d3
        bls     .col
.x      movem.l (sp)+,d0-d7/a0-a1
        rts

; apply pattern d6 under mask d5 to the green/red bytes at a0
span_byte:
        movem.l d0-d2,-(sp)
        move.b  g_c,d2
        move.w  g_wmode,d0
        cmp.w   #1,d0
        bne     .nrep
        move.b  d6,d1                   ; replace: 1 -> colour, 0 -> paper
        and.b   d5,d1
        bsr     .put
        move.b  d6,d1
        not.b   d1
        and.b   d5,d1
        move.b  g_pal,d2
        bsr     .put
        bra     .x
.nrep   move.b  d6,d1
        cmp.w   #4,d0
        bne     .ner
        not.b   d1                      ; erase: where the pattern is 0
.ner    and.b   d5,d1
        cmp.w   #3,d0
        beq     .xor
        bsr     .put
        bra     .x
.xor    btst    #1,d2
        beq     .xr
        eor.b   d1,(a0)
.xr     btst    #0,d2
        beq     .x
        eor.b   d1,1(a0)
.x      movem.l (sp)+,d0-d2
        rts
.put    move.b  d1,d0                   ; pixels d1 of a0 := colour d2
        not.b   d0
        and.b   d0,(a0)
        and.b   d0,1(a0)
        btst    #1,d2
        beq     .p1
        or.b    d1,(a0)
.p1     btst    #0,d2
        beq     .p2
        or.b    d1,1(a0)
.p2     rts

; line d0,d1 -> d2,d3, style bits rotate through g_lpat
line:   movem.l d0-d7/a0-a1,-(sp)
        move.w  d2,d4
        sub.w   d0,d4
        move.w  #1,a0                   ; sx
        bpl     .a
        neg.w   d4
        move.w  #-1,a0
.a      move.w  d3,d5
        sub.w   d1,d5
        move.w  #1,a1                   ; sy
        bpl     .b
        neg.w   d5
        move.w  #-1,a1
.b      cmp.w   d5,d4
        blt     .steep
        move.w  d4,d6                   ; error
        lsr.w   #1,d6
        move.w  d4,d7                   ; pixels - 1
.xl     bsr     .plot
        sub.w   d5,d6
        bpl     .xn
        add.w   d4,d6
        add.w   a1,d1
.xn     add.w   a0,d0
        dbra    d7,.xl
        bra     .x
.steep  move.w  d5,d6
        lsr.w   #1,d6
        move.w  d5,d7
.yl     bsr     .plot
        sub.w   d4,d6
        bpl     .yn
        add.w   d5,d6
        add.w   a0,d0
.yn     add.w   a1,d1
        dbra    d7,.yl
.x      movem.l (sp)+,d0-d7/a0-a1
        rts
.plot   move.w  g_lpat,d2
        rol.w   #1,d2
        move.w  d2,g_lpat
        and.b   #1,d2
        bra     pset

; open polyline through d4 points at (a2)
polyline:
        movem.l d0-d4/a2,-(sp)
        subq.w  #2,d4
        bmi     .x
.l      movem.w (a2),d0-d3
        bsr     line
        addq.l  #4,a2
        dbra    d4,.l
.x      movem.l (sp)+,d0-d4/a2
        rts

; closed outline of d4 points at (a2)
poly_border:
        movem.l d0-d4/a2,-(sp)
        bsr     polyline
        subq.w  #1,d4
        ble     .x
        lsl.w   #2,d4
        movem.w 0(a2,d4.w),d0-d1        ; last
        movem.w (a2),d2-d3              ; first
        bsr     line
.x      movem.l (sp)+,d0-d4/a2
        rts

; =============================================================================
; output primitives
; =============================================================================
v_pline:
        bsr     gcur_hide
        move.w  g_lcol,d0
        bsr     use_col
        move.w  g_ltype,d0
        add.w   d0,d0
        lea     line_styles-2(pc),a0
        move.w  0(a0,d0.w),g_lpat
        lea     g_pts,a2
        move.w  g_npts,d4
        bsr     polyline
        bra     gcur_show
line_styles:
        dc.w    $FFFF,$FFF0,$CCCC,$FE38,$FF00,$F888,$F0F0

v_pmarker:
        bsr     gcur_hide
        move.w  g_mcol,d0
        bsr     use_col
        move.w  #$FFFF,g_lpat
        lea     g_pts,a3
        move.w  g_npts,d5
        bra     .e
.l      move.w  (a3)+,d6
        move.w  (a3)+,d7
        bsr     marker
.e      dbra    d5,.l
        bra     gcur_show

; marker g_mtype centred on d6,d7, arms of 3 * g_mscale pixels
marker: move.w  g_mtype,d0
        cmp.w   #1,d0
        bne     .shape
        move.w  d6,d0
        move.w  d7,d1
        st      d2
        bra     pset
.shape  lea     mk_shapes(pc),a2
        subq.w  #2,d0
        add.w   d0,d0
        move.w  0(a2,d0.w),d0
        add.w   d0,a2
.seg    move.b  (a2)+,d0
        cmp.b   #$7F,d0
        beq     .x
        ext.w   d0
        move.b  (a2)+,d1
        ext.w   d1
        move.b  (a2)+,d2
        ext.w   d2
        move.b  (a2)+,d3
        ext.w   d3
        muls    g_mscale,d0
        muls    g_mscale,d1
        muls    g_mscale,d2
        muls    g_mscale,d3
        add.w   d6,d0
        add.w   d7,d1
        add.w   d6,d2
        add.w   d7,d3
        bsr     line
        bra     .seg
.x      rts
mk_shapes:
        dc.w    mk_plus-mk_shapes,mk_star-mk_shapes,mk_square-mk_shapes
        dc.w    mk_cross-mk_shapes
mk_plus:        dc.b    -3,0,3,0, 0,-3,0,3, $7F
mk_star:        dc.b    -3,0,3,0, 0,-3,0,3, -2,-2,2,2, -2,2,2,-2, $7F
mk_square:      dc.b    -3,-3,3,-3, 3,-3,3,3, 3,3,-3,3, -3,3,-3,-3, $7F
mk_cross:       dc.b    -3,-3,3,3, -3,3,3,-3, $7F
        even

; ---- text: intin = characters, ptsin[0] = left end of the base line
v_gtext:
        bsr     gcur_hide
        move.w  g_tcol,d0
        bsr     use_col
        move.w  g_pts,d6
        move.w  g_pts+2,d7
        bsr     nintin
        move.w  d0,d5
        moveq   #0,d1
        bra     .e
.l      bsr     intin
        bsr     gchar
        move.w  g_tscale,d0
        mulu    #6,d0
        add.w   d0,d6
        addq.w  #1,d1
.e      dbra    d5,.l
        bra     gcur_show

; character d0, base line at d6,d7, scale k = g_tscale. Cell 6k x 10k:
; 1 blank row, 7 rows above the base line, 2 for descenders.
gchar:  movem.l d0-d7/a0-a1,-(sp)
        and.w   #$FF,d0
        sub.w   #$1F,d0
        bcs     .sp
        cmp.w   #$60,d0
        bls     .ok
.sp     moveq   #1,d0
.ok     lea     font,a1
        mulu    #9,d0
        add.w   d0,a1
        move.w  g_tscale,d5
        move.w  d5,d0
        lsl.w   #3,d0
        subq.w  #1,d0
        sub.w   d0,d7                   ; top pixel line of the cell
        moveq   #-1,d4                  ; cell row (-1 = blank)
.row    moveq   #0,d3
        tst.w   d4
        bmi     .blank
        move.b  (a1)+,d3
.blank  move.w  d5,a0
.rep    move.w  d6,d0
        moveq   #5,d2
.col    move.w  d5,d1
        subq.w  #1,d1
.px     movem.w d1-d2,-(sp)
        addq.w  #2,d2
        btst    d2,d3                   ; columns are bits 7..2
        sne     d2
        move.w  d7,d1
        bsr     pset
        movem.w (sp)+,d1-d2
        addq.w  #1,d0
        dbra    d1,.px
        dbra    d2,.col
        addq.w  #1,d7
        subq.w  #1,a0
        cmp.w   #0,a0
        bne     .rep
        addq.w  #1,d4
        cmp.w   #9,d4
        blt     .row
        movem.l (sp)+,d0-d7/a0-a1
        rts

; ---- filled area
v_fillarea:
        bsr     gcur_hide
        lea     g_pts,a2
        move.w  g_npts,d4
        bsr     fill_poly
        bra     gcur_show

; g_patp := pattern for the fill interior/style
set_pattern:
        move.l  a0,-(sp)
        lea     pat_solid(pc),a0
        move.w  g_fint,d0
        cmp.w   #2,d0
        blo     .x
        bne     .h
        lea     pat_fill-8(pc),a0
        bra     .s
.h      lea     pat_hatch-8(pc),a0
.s      move.w  g_fstyle,d0
        lsl.w   #3,d0
        add.w   d0,a0
.x      move.l  a0,g_patp
        move.l  (sp)+,a0
        rts

; fill the polygon of d4 points at (a2) (even-odd), then draw its border
fill_poly:
        movem.l d0-d7/a0-a4,-(sp)
        cmp.w   #2,d4
        blt     .x
        move.w  g_fcol,d0
        bsr     use_col
        bsr     set_pattern
        tst.w   g_fint
        beq     .border
        move.w  d4,d0
        lsl.w   #2,d0
        lea     0(a2,d0.w),a1           ; end of the vertex list
        move.w  2(a2),d6                ; y min / max
        move.w  d6,d7
        move.l  a2,a3
.yr     move.w  2(a3),d1
        cmp.w   d6,d1
        bge     .y1
        move.w  d1,d6
.y1     cmp.w   d7,d1
        ble     .y2
        move.w  d1,d7
.y2     addq.l  #4,a3
        cmp.l   a1,a3
        blo     .yr
.scan   lea     g_xs,a4
        moveq   #0,d5                   ; crossings
        move.l  a2,a3
.edge   movem.w (a3),d0-d1
        lea     4(a3),a0
        cmp.l   a1,a0
        blo     .nw
        move.l  a2,a0                   ; closing edge
.nw     movem.w (a0),d2-d3
        cmp.w   d1,d3
        beq     .next                   ; horizontal
        bgt     .ord
        exg     d0,d2
        exg     d1,d3
.ord    cmp.w   d1,d6                   ; d1 <= y < d3 ?
        blt     .next
        cmp.w   d3,d6
        bge     .next
        sub.w   d1,d3                   ; dy
        sub.w   d0,d2                   ; dx
        move.w  d6,d4
        sub.w   d1,d4                   ; y - y0
        muls    d2,d4
        divs    d3,d4
        add.w   d0,d4
        cmp.w   #MAXPTS,d5
        bhs     .next
        move.w  d4,(a4)+
        addq.w  #1,d5
.next   addq.l  #4,a3
        cmp.l   a1,a3
        blo     .edge
        ; sort the crossings (insertion sort)
        lea     g_xs,a4
        moveq   #1,d0
.is     cmp.w   d5,d0
        bge     .sorted
        move.w  d0,d1
.is2    tst.w   d1
        beq     .isn
        move.w  d1,d2
        add.w   d2,d2
        move.w  -2(a4,d2.w),d3
        cmp.w   0(a4,d2.w),d3
        ble     .isn
        move.w  0(a4,d2.w),-2(a4,d2.w)
        move.w  d3,0(a4,d2.w)
        subq.w  #1,d1
        bra     .is2
.isn    addq.w  #1,d0
        bra     .is
.sorted lsr.w   #1,d5                   ; spans
        bra     .se
.sp     move.w  (a4)+,d0
        move.w  (a4)+,d1
        move.w  d6,d2
        bsr     hspan
.se     dbra    d5,.sp
        addq.w  #1,d6
        cmp.w   d7,d6
        ble     .scan
        movem.l (sp),d0-d7/a0-a4        ; d4/a2 again
.border move.w  #$FFFF,g_lpat           ; border in the fill colour
        bsr     poly_border
.x      movem.l (sp)+,d0-d7/a0-a4
        rts

; ---- cell array: ptsin lower left / upper right, contrl[5] row length,
; [6] used per row, [7] rows, [8] writing mode; intin colours, top row first
v_cellarray:
        bsr     corners
        bsr     gcur_hide
        move.w  g_wmode,-(sp)
        move.l  g_patp,-(sp)
        move.l  g_contrl,a0
        move.w  16(a0),d0               ; writing mode
        subq.w  #1,d0
        cmp.w   #3,d0
        bls     .wm
        moveq   #0,d0
.wm     addq.w  #1,d0
        move.w  d0,g_wmode
        move.w  12(a0),d5               ; used per row
        move.w  14(a0),d6               ; rows
        ble     .x
        tst.w   d5
        ble     .x
        lea     pat_solid(pc),a1
        move.l  a1,g_patp
        moveq   #0,d7                   ; row
.row    moveq   #0,d4                   ; column
.cell   move.l  g_contrl,a0
        move.w  d7,d1
        mulu    10(a0),d1               ; row * row length
        add.w   d4,d1
        bsr     intin
        bsr     colidx
        bsr     use_col
        ; x range: x1 + c*w/n .. x1 + (c+1)*w/n - 1
        move.w  g_pts+4,d2
        sub.w   g_pts,d2
        addq.w  #1,d2                   ; width
        move.w  d4,d0
        mulu    d2,d0
        divu    d5,d0
        add.w   g_pts,d0
        move.w  d4,d1
        addq.w  #1,d1
        mulu    d2,d1
        divu    d5,d1
        add.w   g_pts,d1
        subq.w  #1,d1
        ; y range: top + r*h/rows .. top + (r+1)*h/rows - 1
        move.w  g_pts+6,d2
        sub.w   g_pts+2,d2
        addq.w  #1,d2                   ; height
        move.w  d7,d3
        addq.w  #1,d3
        mulu    d2,d3
        divu    d6,d3
        add.w   g_pts+2,d3
        subq.w  #1,d3
        move.w  d3,a1                   ; bottom y
        move.w  d7,d3
        mulu    d2,d3
        divu    d6,d3
        add.w   g_pts+2,d3
        move.w  d3,d2                   ; top y
.ln     cmp.w   a1,d2
        bgt     .cn
        bsr     hspan
        addq.w  #1,d2
        bra     .ln
.cn     addq.w  #1,d4
        cmp.w   d5,d4
        blo     .cell
        addq.w  #1,d7
        cmp.w   d6,d7
        blo     .row
.x      move.l  (sp)+,g_patp
        move.w  (sp)+,g_wmode
        bra     gcur_show

; g_pts[0] := top left, g_pts[1] := bottom right of the two corners
corners:
        movem.w g_pts,d0-d3
        cmp.w   d0,d2
        bge     .x
        exg     d0,d2
.x      cmp.w   d1,d3
        bge     .y
        exg     d1,d3
.y      movem.w d0-d3,g_pts
        rts

; ---- inquire cell array: colours at the cell centres
vq_cellarray:
        bsr     corners
        move.l  g_contrl,a0
        move.w  10(a0),d5               ; row length (columns)
        move.w  12(a0),d6               ; rows
        ble     .x
        tst.w   d5
        ble     .x
        moveq   #0,d7
        moveq   #0,d3                   ; intout index
.row    moveq   #0,d4
.cell   move.w  g_pts+4,d2              ; centre x
        sub.w   g_pts,d2
        move.w  d4,d0
        add.w   d0,d0
        addq.w  #1,d0
        mulu    d2,d0
        divu    d5,d0
        lsr.w   #1,d0
        add.w   g_pts,d0
        move.w  g_pts+6,d2              ; centre y from the top
        sub.w   g_pts+2,d2
        move.w  d7,d1
        add.w   d1,d1
        addq.w  #1,d1
        mulu    d2,d1
        divu    d6,d1
        lsr.w   #1,d1
        add.w   g_pts+2,d1
        bsr     pget                    ; d2 = QL colour
        lea     g_pal,a1                ; first index with that colour
        moveq   #-1,d0
        moveq   #0,d1
.f      cmp.b   0(a1,d1.w),d2
        bne     .fn
        move.w  d1,d0
        bra     .ff
.fn     addq.w  #1,d1
        cmp.w   #4,d1
        blo     .f
.ff     move.w  d3,d1
        bsr     intout
        addq.w  #1,d3
        addq.w  #1,d4
        cmp.w   d5,d4
        blo     .cell
        addq.w  #1,d7
        cmp.w   d6,d7
        blo     .row
        move.l  g_contrl,a0
        move.w  d5,14(a0)               ; used per row
        move.w  d6,16(a0)               ; rows used
        clr.w   18(a0)                  ; no invalid values
.x      rts

; =============================================================================
; GDP: 1 bar, 2 arc, 3 pie slice, 4 circle, 5 graphic characters
; =============================================================================
v_gdp:  move.l  g_contrl,a0
        move.w  10(a0),d0
        cmp.w   #5,d0
        beq     v_gtext                 ; graphic characters = text
        bsr     gcur_hide
        cmp.w   #1,d0
        bne     .arc
        lea     g_tmp,a2                ; bar: 4 corners
        move.w  g_pts,(a2)
        move.w  g_pts+2,2(a2)
        move.w  g_pts+4,4(a2)
        move.w  g_pts+2,6(a2)
        move.w  g_pts+4,8(a2)
        move.w  g_pts+6,10(a2)
        move.w  g_pts,12(a2)
        move.w  g_pts+6,14(a2)
        moveq   #4,d4
        bsr     fill_poly
        bra     gcur_show
.arc    cmp.w   #2,d0
        bne     .pie
        move.w  g_pts+12,d5             ; radius = ptsin[3].x
        moveq   #0,d1
        bsr     intin
        move.w  d0,d6
        moveq   #1,d1
        bsr     intin
        move.w  d0,d7
        lea     g_tmp,a2
        bsr     arc_points
        move.w  g_lcol,d0
        bsr     use_col
        move.w  g_ltype,d0
        add.w   d0,d0
        lea     line_styles-2(pc),a0
        move.w  0(a0,d0.w),g_lpat
        bsr     polyline
        bra     gcur_show
.pie    cmp.w   #3,d0
        bne     .circ
        move.w  g_pts+12,d5
        moveq   #0,d1
        bsr     intin
        move.w  d0,d6
        moveq   #1,d1
        bsr     intin
        move.w  d0,d7
        lea     g_tmp+4,a2              ; centre first, then the arc
        bsr     arc_points
        lea     g_tmp,a2
        move.w  g_pts,(a2)
        move.w  g_pts+2,2(a2)
        addq.w  #1,d4
        bsr     fill_poly
        bra     gcur_show
.circ   cmp.w   #4,d0
        bne     gcur_show
        move.w  g_pts+8,d5              ; radius = ptsin[2].x
        moveq   #0,d6
        move.w  #3600,d7
        lea     g_tmp,a2
        bsr     arc_points
        subq.w  #1,d4                   ; last = first
        bsr     fill_poly
        bra     gcur_show

; points of an arc around g_pts (centre), x radius d5, from angle d6 to d7
; (tenths of a degree, anticlockwise) -> (a2), d4 = number of points.
; The y radius is corrected for the QL pixel shape.
arc_points:
        movem.l d0-d3/d5-d7/a2,-(sp)
        cmp.w   d6,d7
        bgt     .ok
        add.w   #3600,d7
.ok     move.w  d5,d0
        mulu    #PIXW,d0
        divu    #PIXH,d0
        move.w  d0,a0                   ; y radius
        moveq   #0,d4
.l      move.w  d6,d0
        bsr     .pt
        addq.w  #1,d4
        cmp.w   #MAXPTS-2,d4
        bhs     .x
        add.w   #50,d6                  ; 5 degree steps
        cmp.w   d7,d6
        blt     .l
        move.w  d7,d0                   ; exact end point
        bsr     .pt
        addq.w  #1,d4
.x      movem.l (sp)+,d0-d3/d5-d7/a2
        rts
.pt     ext.l   d0
        divs    #10,d0                  ; degrees
        move.w  d0,d3
        add.w   #90,d0                  ; cos = sin(a + 90)
        bsr     sin16
        muls    d5,d0
        asr.l   #7,d0
        asr.l   #7,d0
        add.w   g_pts,d0
        move.w  d0,(a2)+
        move.w  d3,d0
        bsr     sin16
        move.w  a0,d1
        muls    d1,d0
        asr.l   #7,d0
        asr.l   #7,d0
        neg.w   d0
        add.w   g_pts+2,d0
        move.w  d0,(a2)+
        rts

; d0 = 16384 * sin(d0 degrees), any angle
sin16:  movem.l d1-d2/a0,-(sp)
        ext.l   d0
        divs    #360,d0
        swap    d0                      ; remainder -359..359
        tst.w   d0
        bpl     .p
        add.w   #360,d0
.p      moveq   #0,d2                   ; sign
        cmp.w   #180,d0
        blo     .h
        sub.w   #180,d0
        moveq   #1,d2
.h      cmp.w   #90,d0
        bls     .q
        neg.w   d0
        add.w   #180,d0
.q      lea     sintab(pc),a0
        add.w   d0,d0
        move.w  0(a0,d0.w),d0
        tst.w   d2
        beq     .x
        neg.w   d0
.x      movem.l (sp)+,d1-d2/a0
        rts

; =============================================================================
; input
; =============================================================================

; wait for a key -> d0 (no text cursor)
gkey:   move.w  kb_head,d1
        cmp.w   kb_tail,d1
        bne     .got
        stop    #$2000
        bra     gkey
.got    bsr     kb_get
        and.l   #$FF,d0
        rts
; Z set if no key is waiting
gkeyp:  move.w  kb_head,d1
        cmp.w   kb_tail,d1
        rts

; cross hair at g_locx,g_locy (XOR, so drawing it twice removes it)
gcur_xor:
        movem.l d0-d3,-(sp)
        move.w  g_wmode,-(sp)
        move.b  g_c,-(sp)
        move.w  g_lpat,-(sp)
        move.w  #3,g_wmode
        move.b  #3,g_c
        move.w  #$FFFF,g_lpat
        move.w  g_locx,d0               ; horizontal arm
        move.w  g_locy,d1
        move.w  d0,d2
        move.w  d1,d3
        subq.w  #7,d0
        addq.w  #7,d2
        bsr     line
        move.w  g_locx,d0               ; vertical arms (not the centre)
        move.w  d0,d2
        move.w  g_locy,d1
        move.w  d1,d3
        subq.w  #4,d1
        subq.w  #1,d3
        bsr     line
        move.w  g_locy,d1
        move.w  d1,d3
        addq.w  #1,d1
        addq.w  #4,d3
        bsr     line
        move.w  (sp)+,g_lpat
        move.b  (sp)+,g_c
        move.w  (sp)+,g_wmode
        movem.l (sp)+,d0-d3
        rts
gcur_on:
        tst.b   g_gcur
        bne     .x
        st      g_gcur
        bra     gcur_xor
.x      rts
gcur_off:
        tst.b   g_gcur
        beq     .x
        clr.b   g_gcur
        bra     gcur_xor
.x      rts
gcur_hide:
        tst.b   g_gcur
        bne     gcur_xor
        rts
gcur_show       equ     gcur_hide

; ---- 28: locator (cross hair + cursor keys; SHIFT moves 16 pixels)
vrq_locator:
        tst.w   g_inmode
        bne     .sample
        tst.w   g_npts
        beq     .pos
        move.w  g_pts,d0                ; initial position
        cmp.w   #XMAX,d0
        bhi     .pos
        move.w  g_pts+2,d1
        cmp.w   #YMAX,d1
        bhi     .pos
        move.b  g_gcur,-(sp)
        bsr     gcur_off
        move.w  d0,g_locx
        move.w  d1,g_locy
        bra     .go
.pos    move.b  g_gcur,-(sp)
        bsr     gcur_off
.go     bsr     gcur_on
.key    bsr     gkey
        moveq   #0,d2                   ; dx
        moveq   #0,d3                   ; dy
        lea     loc_keys(pc),a0
.kl     move.b  (a0)+,d1
        beq     .term
        move.b  (a0)+,d4
        ext.w   d4
        move.b  (a0)+,d5
        ext.w   d5
        cmp.b   d1,d0
        bne     .kl
        move.w  d4,d2
        move.w  d5,d3
        bsr     gcur_xor
        add.w   d2,g_locx
        bpl     .h1
        clr.w   g_locx
.h1     cmp.w   #XMAX,g_locx
        ble     .h2
        move.w  #XMAX,g_locx
.h2     add.w   d3,g_locy
        bpl     .v1
        clr.w   g_locy
.v1     cmp.w   #YMAX,g_locy
        ble     .v2
        move.w  #YMAX,g_locy
.v2     bsr     gcur_xor
        bra     .key
.term   move.w  d0,-(sp)                ; any other key ends the input
        bsr     gcur_off
        move.w  (sp)+,d0
        moveq   #0,d1
        bsr     intout
        move.b  (sp)+,d0                ; was the cursor shown (escape 18)?
        beq     .out
        bsr     gcur_on
.out    move.w  g_locx,d0
        move.w  g_locy,d1
        moveq   #0,d2
        bra     ptsout
.sample move.w  g_locx,d0
        move.w  g_locy,d1
        moveq   #0,d2
        bra     ptsout

; key, dx, dy: cursor keys 2 pixels, SHIFT (WordStar codes) 16 pixels
loc_keys:
        dc.b    $08,-2,0, $0C,2,0, $0B,0,-2, $0A,0,2
        dc.b    $13,-16,0, $04,16,0, $05,0,-16, $18,0,16, 0
        even

; ---- 29: valuator (none): request returns the initial value
vrq_valuator:
        tst.w   g_inmode+2
        bne     .x
        moveq   #0,d1
        bsr     intin
        moveq   #0,d1
        bra     intout
.x      rts

; ---- 30: choice: keys 1-9, F1-F5
vrq_choice:
        tst.w   g_inmode+4
        bne     .sample
.wait   bsr     gkey
        bsr     .conv
        beq     .wait
        moveq   #0,d1
        bra     intout
.sample bsr     gkeyp
        beq     .x
        bsr     gkey
        bsr     .conv
        beq     .x
        moveq   #0,d1
        bra     intout
.x      rts
.conv   cmp.b   #$1B,d0                 ; F1-F5 send ESC P..T
        bne     .dig
        bsr     gkey
        sub.b   #'P'-1,d0
        bls     .no
        cmp.b   #5,d0
        bhi     .no
        rts
.dig    sub.b   #'0',d0
        bls     .no
        cmp.b   #9,d0
        bhi     .no
        rts
.no     moveq   #0,d0
        rts

; ---- 31: string: intin[0] max length, intin[1] echo, ptsin[0] echo place
vrq_string:
        moveq   #0,d3                   ; count
        moveq   #0,d1
        bsr     intin
        move.w  d0,d5                   ; max
        ble     .x
        moveq   #1,d1
        bsr     intin
        move.w  d0,d4                   ; echo flag
        move.w  g_pts,d6
        move.w  g_pts+2,d7
        move.w  g_tcol,d0
        bsr     use_col
        tst.w   g_inmode+6
        bne     .sample
.key    bsr     gkey
        cmp.b   #$0D,d0
        beq     .x
        cmp.b   #$08,d0
        beq     .bs
        cmp.b   #$7F,d0
        beq     .bs
        cmp.w   d5,d3
        bhs     .key
        move.w  d3,d1
        bsr     intout
        addq.w  #1,d3
        tst.w   d4
        beq     .key
        bsr     gchar
        move.w  g_tscale,d0
        mulu    #6,d0
        add.w   d0,d6
        bra     .key
.bs     tst.w   d3
        beq     .key
        subq.w  #1,d3
        tst.w   d4
        beq     .key
        move.w  g_tscale,d0
        mulu    #6,d0
        sub.w   d0,d6
        moveq   #' ',d0
        move.w  g_wmode,-(sp)
        move.w  #1,g_wmode
        bsr     gchar
        move.w  (sp)+,g_wmode
        bra     .key
.sample bsr     gkeyp
        beq     .x
        cmp.w   d5,d3
        bhs     .x
        bsr     gkey
        move.w  d3,d1
        bsr     intout
        addq.w  #1,d3
        bra     .sample
.x      move.l  g_contrl,a0
        move.w  d3,8(a0)
        rts

; =============================================================================
; tables
; =============================================================================
dev_tab:
        dc.w    XMAX,YMAX               ; 0-1 addressable size
        dc.w    0                       ; 2 precise scaling
        dc.w    PIXW,PIXH               ; 3-4 pixel size (um)
        dc.w    4                       ; 5 character heights
        dc.w    7                       ; 6 line types
        dc.w    1                       ; 7 line widths
        dc.w    5                       ; 8 marker types
        dc.w    4                       ; 9 marker sizes
        dc.w    1                       ; 10 fonts
        dc.w    6                       ; 11 patterns
        dc.w    6                       ; 12 hatch styles
        dc.w    4                       ; 13 colours at once
        dc.w    5                       ; 14 GDPs
        dc.w    1,2,3,4,5,-1,-1,-1,-1,-1        ; 15-24 GDP list
        dc.w    3,0,3,3,2,-1,-1,-1,-1,-1        ; 25-34 their attributes
        dc.w    1                       ; 35 colour
        dc.w    0                       ; 36 text rotation
        dc.w    1                       ; 37 fill area
        dc.w    1                       ; 38 cell array
        dc.w    4                       ; 39 palette
        dc.w    1                       ; 40 locators
        dc.w    0                       ; 41 valuators
        dc.w    1                       ; 42 choice devices
        dc.w    1                       ; 43 string devices
        dc.w    2                       ; 44 input/output workstation
siz_tab:
        dc.w    0,7, 0,28               ; char height min/max
        dc.w    1,0, 1,0                ; line width min/max
        dc.w    0,7, 0,28               ; marker height min/max
def_rgb:
        dc.w    0,0,0, 1000,1000,1000, 1000,0,0, 0,1000,0
pat_solid:
        dc.b    $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
pat_fill:
        dc.b    $80,$00,$08,$00,$80,$00,$08,$00   ; 1 sparse dots
        dc.b    $88,$22,$88,$22,$88,$22,$88,$22   ; 2 light
        dc.b    $AA,$55,$AA,$55,$AA,$55,$AA,$55   ; 3 half
        dc.b    $77,$DD,$77,$DD,$77,$DD,$77,$DD   ; 4 dense
        dc.b    $FF,$80,$80,$80,$FF,$08,$08,$08   ; 5 bricks
        dc.b    $81,$42,$24,$18,$18,$24,$42,$81   ; 6 weave
pat_hatch:
        dc.b    $88,$88,$88,$88,$88,$88,$88,$88   ; 1 vertical
        dc.b    $FF,$00,$00,$00,$FF,$00,$00,$00   ; 2 horizontal
        dc.b    $01,$02,$04,$08,$10,$20,$40,$80   ; 3 /
        dc.b    $80,$40,$20,$10,$08,$04,$02,$01   ; 4 \
        dc.b    $FF,$88,$88,$88,$FF,$88,$88,$88   ; 5 cross
        dc.b    $81,$42,$24,$18,$18,$24,$42,$81   ; 6 diagonal cross
sintab:
        dc.w    0,286,572,857,1143,1428,1713,1997,2280,2563
        dc.w    2845,3126,3406,3686,3964,4240,4516,4790,5063,5334
        dc.w    5604,5872,6138,6402,6664,6924,7182,7438,7692,7943
        dc.w    8192,8438,8682,8923,9162,9397,9630,9860,10087,10311
        dc.w    10531,10749,10963,11174,11381,11585,11786,11982,12176,12365
        dc.w    12551,12733,12911,13085,13255,13421,13583,13741,13894,14044
        dc.w    14189,14330,14466,14598,14726,14849,14968,15082,15191,15296
        dc.w    15396,15491,15582,15668,15749,15826,15897,15964,16026,16083
        dc.w    16135,16182,16225,16262,16294,16322,16344,16362,16374,16382
        dc.w    16384
        even
