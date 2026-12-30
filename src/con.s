; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; con.s - console output: 80x25 characters on the QL mode 4 screen
;
; Cell 6x10 pixels (font 9 rows from the QL ROM + 1 blank), 480x250 used.
; Mode 4 memory: each word = 8 pixels, even byte green, odd byte red.
; White = green+red. MOVEP reaches the green (or red) bytes of two
; consecutive words at once, which is what a 6 pixel cell needs.
;
; Control codes (ADM-3A + VT52 subset, what most CP/M software can use):
;   07 BEL  08 BS/left  09 TAB  0A LF  0B up  0C right  0D CR  1A clear
;   1E home  ESC = r c / ESC Y r c (row/col + 32)  ESC A B C D (up down
;   right left)  ESC H home  ESC E / ESC * clear  ESC J clear to end of
;   screen  ESC K / ESC T clear to end of line  ESC L insert line
;   ESC M delete line  ESC p / ESC q reverse video on / off
;   ESC ) / ESC ( highlight colour on / off (ADM-31, Televideo)
;   and the rest of the Heath H19's: ESC I up, scrolling down at the top
;   ESC l clear line  ESC o clear line up to the cursor  ESC b clear screen up
;   to the cursor  ESC j / ESC k save / restore cursor  ESC x n / ESC y n modes
;   (ignored)
; Characters $80-$BF are the QL's (accented letters, or Greek), in the font of
; the configuration block. The three colours (paper, ink, highlight; reverse
; video uses the highlight one) come from there too.
; =============================================================================

COLS            equ     80
ROWS            equ     25
CELLH           equ     10
LINEB           equ     128             ; bytes per pixel line
ROWB            equ     LINEB*CELLH     ; bytes per text row (1280)

con_init:
        move.b  #0,MC_STAT              ; mode 4, screen 0, display on
        clr.w   cur_x
        clr.w   cur_y
        clr.w   esc_state
        clr.b   inverse
        clr.b   cur_vis
        bsr     set_colours
        bra     cls

; ---- work out the plane masks of the configured ink, highlight and paper
; (colours: bit 1 = green, bit 0 = red)
set_colours:
        movem.l d0-d3/a0,-(sp)
        move.b  cfg_paper,d1
        moveq   #1,d3
        bsr     .bit                    ; red
        move.w  d2,col_br
        moveq   #2,d3
        bsr     .bit                    ; green
        move.w  d2,col_bg
        clr.b   d2                      ; green byte, red byte
        move.b  col_br,d0
        move.b  d0,d2
        move.w  d2,col_fill
        move.w  d2,col_fill+2
        lea     col_ag,a0
        move.b  cfg_ink,d1
        bsr     .ink
        move.b  cfg_hi,d1
        bsr     .ink
        movem.l (sp)+,d0-d3/a0
        rts
.ink    move.b  cfg_paper,d0            ; (glyph & ag ^ bg: the difference)
        eor.b   d0,d1
        moveq   #2,d3
        bsr     .bit
        move.w  d2,(a0)+
        moveq   #1,d3
        bsr     .bit
        move.w  d2,(a0)+
        rts
.bit    and.b   d1,d3                   ; d2 = $FFFF if the colour has it
        sne     d2
        ext.w   d2
        rts

; ---- BIOS 2: console status
f_const:
        move.l  gh_const,d0
        beq.s   f_const1
        move.l  d0,a0
        jmp     (a0)
f_const1:
        moveq   #0,d0
        move.w  kb_head,d1
        cmp.w   kb_tail,d1
        beq.s   .x
        moveq   #-1,d0
        and.l   #$FF,d0
.x      rts

; ---- BIOS 3: console input (waits; dirty disk buffers are written while idle)
f_conin:
        move.l  gh_conin,d0
        beq.s   f_conin1
        move.l  d0,a0
        jmp     (a0)
f_conin1:
        bsr     flush_idle
        beq.s   .nofl
        lea     msg_werr(pc),a0
        bsr     puts
.nofl   bsr     cursor_on
.wait   move.w  kb_head,d1
        cmp.w   kb_tail,d1
        bne.s   .got
        stop    #$2000                  ; sleep until the next interrupt
        bra.s   .wait
.got    bsr     cursor_off
        bsr     kb_get
        and.l   #$FF,d0
        rts

; ---- BIOS 4: console output, d1.b = character
f_conout:
        move.l  gh_conout,d0
        beq.s   f_conout1
        move.l  d0,a0
        jmp     (a0)
f_conout1:
        move.b  d1,d0
; conout with character in d0 (used by the BIOS itself too)
conout:
        movem.l d0-d7/a0-a3,-(sp)
        bsr     cursor_off
        and.w   #$FF,d0
        move.w  esc_state,d1
        bne     esc_seq
        cmp.b   #$20,d0
        blo.s   .ctrl
        cmp.b   #$7F,d0
        beq     .done
        cmp.b   #$C0,d0
        bhs     .done
        bsr     put_printable
        bra     .done
.ctrl   cmp.b   #$0D,d0
        bne.s   .nl
        clr.w   cur_x
        bra     .done
.nl     cmp.b   #$0A,d0
        bne.s   .bs
        bsr     linefeed
        bra     .done
.bs     cmp.b   #$08,d0
        bne.s   .tab
        bsr     clamp_x
        tst.w   cur_x
        beq     .done
        subq.w  #1,cur_x
        bra     .done
.tab    cmp.b   #$09,d0
        bne.s   .bel
        bsr     clamp_x
        move.w  cur_x,d1
        addq.w  #8,d1
        and.w   #-8,d1
        cmp.w   #COLS-1,d1
        bls.s   .tab1
        moveq   #COLS-1,d1
.tab1   move.w  d1,cur_x
        bra     .done
.bel    cmp.b   #$07,d0
        bne.s   .up
        bsr     beep
        bra     .done
.up     cmp.b   #$0B,d0
        bne.s   .right
        bsr     cur_up
        bra     .done
.right  cmp.b   #$0C,d0
        bne.s   .clr
        bsr     cur_right
        bra     .done
.clr    cmp.b   #$1A,d0
        bne.s   .home
        bsr     cls
        bra     .done
.home   cmp.b   #$1E,d0
        bne.s   .esc
        clr.w   cur_x
        clr.w   cur_y
        bra     .done
.esc    cmp.b   #$1B,d0
        bne     .done
        move.w  #1,esc_state
.done   movem.l (sp)+,d0-d7/a0-a3
        rts

; ---- escape sequences (state in esc_state, d1 = state, d0 = char)
esc_seq:
        cmp.w   #1,d1
        bne     .args
        clr.w   esc_state
        cmp.b   #'Y',d0
        beq.s   .addr
        cmp.b   #'=',d0
        bne.s   .a
.addr   move.w  #2,esc_state
        bra     .x
.a      cmp.b   #'A',d0
        bne.s   .bbx
        bsr     cur_up
        bra     .x
.bbx      cmp.b   #'B',d0
        bne.s   .c
        cmp.w   #ROWS-1,cur_y
        bhs     .x
        addq.w  #1,cur_y
        bra     .x
.c      cmp.b   #'C',d0
        bne.s   .d
        bsr     cur_right
        bra     .x
.d      cmp.b   #'D',d0
        bne.s   .h
        bsr     clamp_x
        tst.w   cur_x
        beq     .x
        subq.w  #1,cur_x
        bra     .x
.h      cmp.b   #'H',d0
        bne.s   .e
        clr.w   cur_x
        clr.w   cur_y
        bra     .x
.e      cmp.b   #'E',d0
        beq.s   .cls
        cmp.b   #'*',d0
        bne.s   .j
.cls    bsr     cls
        bra     .x
.j      cmp.b   #'J',d0
        bne.s   .k
        bsr     clr_eol
        move.w  cur_y,d1
.jl     addq.w  #1,d1
        cmp.w   #ROWS,d1
        bhs     .x
        bsr     clr_row
        bra.s   .jl
.k      cmp.b   #'K',d0
        beq.s   .eol
        cmp.b   #'T',d0
        bne.s   .llx
.eol    bsr     clr_eol
        bra     .x
.llx      cmp.b   #'L',d0
        bne.s   .m
        bsr     ins_line
        bra     .x
.m      cmp.b   #'M',d0
        bne.s   .p
        bsr     del_line
        bra     .x
.p      cmp.b   #'p',d0
        bne.s   .q
        bset    #0,inverse
        bra     .x
.q      cmp.b   #'q',d0
        bne.s   .hi
        bclr    #0,inverse
        bra     .x
.hi     cmp.b   #')',d0
        bne.s   .hio
        bset    #1,inverse
        bra     .x
.hio    cmp.b   #'(',d0
        bne.s   .i
        bclr    #1,inverse
        bra     .x
.i      cmp.b   #'I',d0
        bne.s   .el
        tst.w   cur_y
        beq.s   .rsc
        subq.w  #1,cur_y
        bra     .x
.rsc    move.w  cur_x,-(sp)
        bsr     ins_line
        move.w  (sp)+,cur_x
        bra     .x
.el     cmp.b   #'l',d0
        bne.s   .o
        move.w  cur_y,d1
        bsr     clr_row
        clr.w   cur_x
        bra     .x
.o      cmp.b   #'o',d0
        bne.s   .b
        bsr     clr_bol
        bra     .x
.b      cmp.b   #'b',d0
        bne.s   .sv
        bsr     clr_bol
        move.w  cur_y,d1
.bl     subq.w  #1,d1
        bmi     .x
        bsr     clr_row
        bra.s   .bl
.sv     cmp.b   #'j',d0
        bne.s   .rs
        move.w  cur_x,sav_x
        move.w  cur_y,sav_y
        bra     .x
.rs     cmp.b   #'k',d0
        bne.s   .md
        move.w  sav_x,cur_x
        move.w  sav_y,cur_y
        bra     .x
.md     cmp.b   #'x',d0
        beq.s   .md1
        cmp.b   #'y',d0
        bne     .x
.md1    move.w  #4,esc_state
        bra     .x
.args   cmp.w   #4,d1                   ; ESC x n / ESC y n: ignore n
        bne.s   .row
        clr.w   esc_state
        bra     .x
.row    cmp.w   #2,d1                   ; row
        bne.s   .col
        sub.w   #32,d0
        bpl.s   .r1
        moveq   #0,d0
.r1     cmp.w   #ROWS-1,d0
        bls.s   .r2
        moveq   #ROWS-1,d0
.r2     move.w  d0,esc_row
        move.w  #3,esc_state
        bra.s   .x
.col    clr.w   esc_state               ; column
        sub.w   #32,d0
        bpl.s   .c1
        moveq   #0,d0
.c1     cmp.w   #COLS-1,d0
        bls.s   .c2
        moveq   #COLS-1,d0
.c2     move.w  d0,cur_x
        move.w  esc_row,cur_y
.x      movem.l (sp)+,d0-d7/a0-a3
        rts

; ---- printable character d0 at the cursor, with deferred wrap
put_printable:
        cmp.w   #COLS,cur_x
        blo.s   .ok
        clr.w   cur_x
        bsr     linefeed
.ok     move.w  cur_x,d1
        move.w  cur_y,d2
        move.b  inverse,d3
        bsr     draw_char
        addq.w  #1,cur_x
        rts

clamp_x:
        cmp.w   #COLS,cur_x
        blo.s   .x
        move.w  #COLS-1,cur_x
.x      rts

cur_up: tst.w   cur_y
        beq.s   .x
        subq.w  #1,cur_y
.x      rts

cur_right:
        bsr     clamp_x
        cmp.w   #COLS-1,cur_x
        bhs.s   .x
        addq.w  #1,cur_x
.x      rts

linefeed:
        cmp.w   #ROWS-1,cur_y
        bhs.s   .scroll
        addq.w  #1,cur_y
        rts
.scroll moveq   #0,d1                   ; scroll from row 0
        bra     scroll_up_from

; ---- draw character d0 at column d1, row d2; d3.b = attributes: bit 0
; reverse video, bit 1 highlight. Both use the highlight colour.
draw_char:
        cmp.w   #$80,d0
        blo.s   .low
        cmp.w   #$C0,d0
        bhs.s   .low
        sub.w   #$80,d0
        lea     font_hi,a1
        bra.s   .gl
.low    lea     font,a1
        sub.w   #$1F,d0
        bcs.s   .blank
        cmp.w   #$60,d0
        bls.s   .gl
.blank  moveq   #1,d0                   ; space
.gl     mulu    #9,d0
        add.w   d0,a1
        move.w  d1,d4
        mulu    #6,d4                   ; pixel x
        moveq   #7,d5
        and.w   d4,d5                   ; shift 0,2,4,6
        lsr.w   #3,d4
        add.w   d4,d4                   ; byte offset of the word
        mulu    #ROWB,d2
        lea     SCREEN,a0
        add.l   d2,a0
        add.w   d4,a0
        move.w  #$FC00,d6
        lsr.w   d5,d6
        not.w   d6                      ; keep mask
        moveq   #CELLH-1,d7
        lea     col_ag,a2
        tst.b   d3
        beq.s   .nohi
        addq.l  #4,a2
.nohi   move.w  (a2)+,d0                ; green mask
        move.w  (a2),d4                 ; red mask
        tst.w   col_fill
        bne     draw_col
        ; paper black
.row    moveq   #0,d1
        cmp.w   #CELLH-1,d7
        beq.s   .last                   ; first row blank (font has no gap)
        move.b  (a1)+,d1
.last   btst    #0,d3
        beq.s   .norm
        not.b   d1
.norm   and.w   #$FC,d1
        lsl.w   #8,d1
        lsr.w   d5,d1
        move.w  d1,a2
        and.w   d0,d1
        movep.w 0(a0),d2
        and.w   d6,d2
        or.w    d1,d2
        movep.w d2,0(a0)                ; green
        move.w  a2,d1
        and.w   d4,d1
        movep.w 1(a0),d2
        and.w   d6,d2
        or.w    d1,d2
        movep.w d2,1(a0)                ; red
        lea     LINEB(a0),a0
        dbra    d7,.row
        rts

; the same with any paper
draw_col:
        not.w   d6                      ; the pixels of the cell
.row    moveq   #0,d1
        cmp.w   #CELLH-1,d7
        beq.s   .last
        move.b  (a1)+,d1
.last   btst    #0,d3
        beq.s   .norm
        not.b   d1
.norm   and.w   #$FC,d1
        lsl.w   #8,d1
        lsr.w   d5,d1
        move.w  d1,a2
        and.w   d0,d1
        move.w  col_bg,d2
        eor.w   d2,d1
        movep.w 0(a0),d2                ; the cell bits of d1, the rest of d2
        eor.w   d2,d1
        and.w   d6,d1
        eor.w   d2,d1
        movep.w d1,0(a0)                ; green
        move.w  a2,d1
        and.w   d4,d1
        move.w  col_br,d2
        eor.w   d2,d1
        movep.w 1(a0),d2
        eor.w   d2,d1
        and.w   d6,d1
        eor.w   d2,d1
        movep.w d1,1(a0)                ; red
        lea     LINEB(a0),a0
        dbra    d7,.row
        rts

; ---- cursor: reverse the cell (only shown while waiting for a key)
cursor_on:
        tst.b   cur_vis
        bne.s   .x
        st      cur_vis
        bra.s   cursor_xor
.x      rts
cursor_off:
        tst.b   cur_vis
        beq.s   .x
        clr.b   cur_vis
        bra.s   cursor_xor
.x      rts
cursor_xor:
        movem.l d0-d3/a0,-(sp)
        move.w  cur_x,d1
        cmp.w   #COLS,d1
        blo.s   .ok
        moveq   #COLS-1,d1
.ok     mulu    #6,d1
        moveq   #7,d2
        and.w   d1,d2
        lsr.w   #3,d1
        add.w   d1,d1
        move.w  cur_y,d0
        mulu    #ROWB,d0
        lea     SCREEN,a0
        add.l   d0,a0
        add.w   d1,a0
        move.w  #$FC00,d3
        lsr.w   d2,d3
        moveq   #CELLH-1,d0
.row    movep.w 0(a0),d1
        eor.w   d3,d1
        movep.w d1,0(a0)
        movep.w 1(a0),d1
        eor.w   d3,d1
        movep.w d1,1(a0)
        lea     LINEB(a0),a0
        dbra    d0,.row
        movem.l (sp)+,d0-d3/a0
        rts

; ---- clear screen and home
cls_black:                              ; (graphics: colour 0 is black)
        moveq   #0,d1
        bra.s   clsc
cls:    move.l  col_fill,d1
clsc:   lea     SCREEN,a0
        move.w  #$8000/16-1,d0
.c      move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        dbra    d0,.c
        clr.w   cur_x
        clr.w   cur_y
        rts

; ---- clear text row d1
clr_row:
        movem.l d0-d1/a0,-(sp)
        mulu    #ROWB,d1
        lea     SCREEN,a0
        add.l   d1,a0
        move.w  #ROWB/16-1,d0
        move.l  col_fill,d1
.c      move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        move.l  d1,(a0)+
        dbra    d0,.c
        movem.l (sp)+,d0-d1/a0
        rts

; ---- clear from the cursor to the end of the line
clr_eol:
        bsr     clamp_x
        move.w  cur_x,d4
.llx      move.w  d4,d1
        move.w  cur_y,d2
        moveq   #' ',d0
        moveq   #0,d3
        movem.l d4,-(sp)
        bsr     draw_char
        movem.l (sp)+,d4
        addq.w  #1,d4
        cmp.w   #COLS,d4
        blo.s   .llx
        rts

; ---- clear from the start of the line to the cursor, included
clr_bol:
        bsr     clamp_x
        move.w  cur_x,d4
.llx    move.w  d4,d1
        move.w  cur_y,d2
        moveq   #' ',d0
        moveq   #0,d3
        move.w  d4,-(sp)
        bsr     draw_char
        move.w  (sp)+,d4
        dbra    d4,.llx
        rts

; ---- scroll rows d1+1..24 up one row, clear row 24
scroll_up_from:
        move.w  #ROWS-1,d2
        sub.w   d1,d2                   ; rows to move
        mulu    #ROWB,d1
        lea     SCREEN,a0
        add.l   d1,a0                   ; destination
        lea     ROWB(a0),a1             ; source
        mulu    #ROWB/32,d2
        bra.s   .e
.m      movem.l (a1)+,d0/d3-d7/a2/a3    ; 32 bytes (a2/a3 saved by conout)
        movem.l d0/d3-d7/a2/a3,(a0)
        lea     32(a0),a0
.e      dbra    d2,.m
        moveq   #ROWS-1,d1
        bra     clr_row

; ---- ESC M: delete cursor line (rows below move up)
del_line:
        move.w  cur_y,d1
        bsr     scroll_up_from
        clr.w   cur_x
        rts

; ---- ESC L: insert a blank line at the cursor row
ins_line:
        move.w  #ROWS-1,d2
        sub.w   cur_y,d2                ; rows to move down
        lea     SCREEN+ROWS*ROWB,a1     ; end of row 24 (source end)
        lea     -ROWB(a1),a1
        lea     ROWB(a1),a0             ; destination end
        mulu    #ROWB/32,d2
        bra.s   .e
.m      lea     -32(a1),a1
        movem.l (a1),d0/d3-d7/a2/a3
        movem.l d0/d3-d7/a2/a3,-(a0)
.e      dbra    d2,.m
        move.w  cur_y,d1
        bsr     clr_row
        clr.w   cur_x
        rts

; ---- BIOS output helpers
puts:   move.b  (a0)+,d0
        beq.s   .x
        bsr.s   putc
        bra.s   puts
.x      rts

; message character d0: to the console, or to who has replaced it
putc:   tst.l   gh_conout
        beq     conout
        movem.l d0-d2/a0-a2,-(sp)
        move.b  d0,d1
        move.l  gh_conout,a0
        jsr     (a0)
        movem.l (sp)+,d0-d2/a0-a2
        rts

putdec: movem.l d0-d2,-(sp)             ; d0.l unsigned < 655360
        moveq   #0,d2
.div    divu    #10,d0
        swap    d0
        move.w  d0,-(sp)
        clr.w   d0
        swap    d0
        addq.w  #1,d2
        tst.l   d0
        bne.s   .div
.out    move.w  (sp)+,d0
        add.b   #'0',d0
        bsr     conout
        subq.w  #1,d2
        bne.s   .out
        movem.l (sp)+,d0-d2
        rts

puthex6:
        movem.l d0-d2,-(sp)
        move.l  d0,d1
        moveq   #5,d2
        lsl.l   #8,d1
.llx      rol.l   #4,d1
        moveq   #15,d0
        and.b   d1,d0
        move.b  hexd(pc,d0.w),d0
        bsr     conout
        dbra    d2,.llx
        movem.l (sp)+,d0-d2
        rts
hexd:   dc.b    "0123456789ABCDEF"

; ---- short delay, used after WD1770 command writes: its status is not valid
; before some tens of us. 4 edges of the 65536 Hz bit are 46 to 61 us with any
; CPU; the limit of reads is for emulators without that bit. Only d0 is lost
delay_short:
        movem.l d1-d4/a0,-(sp)
        lea     PC_INTR,a0
        moveq   #$20,d3
        moveq   #4-1,d4
        move.b  (a0),d2                 ; bit 5 = the value before the edge
.edge   moveq   #64-1,d0
.d      move.b  (a0),d1
        eor.b   d2,d1
        and.b   d3,d1
        dbne    d0,.d
        eor.b   d1,d2                   ; (unchanged if the limit was reached)
        dbra    d4,.edge
        movem.l (sp)+,d1-d4/a0
        rts

; ---- delay d0.w milliseconds using the ZX8302 65536 Hz bit (PC_INTR bit 5)
delay_ms:
        movem.l d0-d3,-(sp)
        mulu    #66,d0                  ; ~65.5 edges per ms
        move.b  PC_INTR,d1
        and.b   #$20,d1
        move.l  #$100000,d3             ; safety
.llx      subq.l  #1,d3
        beq.s   .x
        move.b  PC_INTR,d2
        and.b   #$20,d2
        cmp.b   d1,d2
        beq.s   .llx
        move.b  d2,d1
        subq.l  #1,d0
        bne.s   .llx
.x      movem.l (sp)+,d0-d3
        rts
