; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; gsxdemo.s - GSXDEMO.68K: exercises GSX-68K on the QL screen
;
; A little interpreter runs a script of GSX calls. Script entry (words):
;   opcode, sub function (contrl[5]), #ptsin, #intin, ptsin (in PIXELS,
;   converted here to NDC: x*64, y*128), intin
; opcode 0 ends, 254 = wait for a key, 253 = locator demo
; Position independent CP/M-68K command file (relocation table all zero).
; =============================================================================

        org     0
        dc.w    $601A
        dc.l    text_end-text,0,0,0,0,0
        dc.w    0

text:   lea     script(pc),a3
next_op move.w  (a3)+,d0
        beq     quit
        cmp.w   #254,d0
        beq     waitkey
        cmp.w   #253,d0
        beq     locdemo
        lea     contrl(pc),a0
        move.w  d0,(a0)
        move.w  (a3)+,10(a0)            ; sub function
        cmp.w   #10,d0
        bne.s   .nc
        move.w  (a3)+,12(a0)            ; cell array: used/row, rows, mode
        move.w  (a3)+,14(a0)
        move.w  (a3)+,16(a0)
.nc
        move.w  (a3)+,d1                ; #ptsin
        move.w  d1,2(a0)
        move.w  (a3)+,d2                ; #intin
        move.w  d2,6(a0)
        lea     ptsin(pc),a1
        bra.s   .pe
.pl     move.w  (a3)+,d0
        lsl.w   #6,d0                   ; x * 64
        move.w  d0,(a1)+
        move.w  (a3)+,d0
        lsl.w   #7,d0                   ; y * 128
        move.w  d0,(a1)+
.pe     dbra    d1,.pl
        lea     intin(pc),a1
        bra.s   .ie
.il     move.w  (a3)+,(a1)+
.ie     dbra    d2,.il
        bsr     gsx
        bra     next_op

gsx:    lea     pblock(pc),a0           ; fill the parameter block
        lea     contrl(pc),a1
        move.l  a1,(a0)+
        lea     intin(pc),a1
        move.l  a1,(a0)+
        lea     ptsin(pc),a1
        move.l  a1,(a0)+
        lea     intout(pc),a1
        move.l  a1,(a0)+
        lea     ptsout(pc),a1
        move.l  a1,(a0)+
        lea     pblock(pc),a0
        move.l  a0,d1
        move.w  #115,d0
        trap    #2
        rts

waitkey:
        moveq   #6,d0                   ; direct console input, no echo
        move.w  #$FF,d1
        trap    #2
        tst.b   d0
        beq.s   waitkey
        bra     next_op

; locator: move the cross hair with the cursor keys, ENTER puts a marker
; there and repeats, ESC ends
locdemo:
        lea     contrl(pc),a0
        move.w  #28,(a0)
        clr.w   10(a0)
        move.w  #1,2(a0)
        move.w  #1,6(a0)
        lea     intin(pc),a1
        move.w  #1,(a1)
        lea     ptsin(pc),a1
        move.w  #16384,(a1)
        move.w  #16384,2(a1)
        bsr     gsx
        lea     intout(pc),a1
        cmp.w   #$1B,(a1)
        beq     next_op
        lea     ptsout(pc),a1           ; marker at the chosen point
        lea     ptsin(pc),a2
        move.l  (a1),(a2)
        lea     contrl(pc),a0
        move.w  #7,(a0)
        move.w  #1,2(a0)
        clr.w   6(a0)
        bsr     gsx
        bra.s   locdemo

quit:   moveq   #0,d0
        trap    #2

        even
pblock: ds.l    5
contrl: ds.w    12
intin:  ds.w    128
ptsin:  ds.w    256
intout: ds.w    64
ptsout: ds.w    32

; ---- the script
OPNWK   macro
        dc.w    1,0,0,10, 1,1,7,3,7,1,7,0,1,7
        endm
script:
        OPNWK
        ; frame
        dc.w    6,0,5,0, 0,0, 511,0, 511,255, 0,255, 0,0
        ; line types 1-7, in white, red and green
        dc.w    17,0,0,1, 7
        dc.w    15,0,0,1, 1
        dc.w    6,0,2,0, 10,240, 160,240
        dc.w    15,0,0,1, 2
        dc.w    6,0,2,0, 10,234, 160,234
        dc.w    17,0,0,1, 1
        dc.w    15,0,0,1, 3
        dc.w    6,0,2,0, 10,228, 160,228
        dc.w    15,0,0,1, 4
        dc.w    6,0,2,0, 10,222, 160,222
        dc.w    17,0,0,1, 2
        dc.w    15,0,0,1, 5
        dc.w    6,0,2,0, 10,216, 160,216
        dc.w    15,0,0,1, 6
        dc.w    6,0,2,0, 10,210, 160,210
        dc.w    15,0,0,1, 7
        dc.w    6,0,2,0, 10,204, 160,204
        ; a star (lines in all directions)
        dc.w    17,0,0,1, 7
        dc.w    15,0,0,1, 1
        dc.w    6,0,2,0, 45,160, 125,160
        dc.w    6,0,2,0, 85,120, 85,200
        dc.w    6,0,2,0, 57,132, 113,188
        dc.w    6,0,2,0, 57,188, 113,132
        ; filled triangle (red, solid) with a white text label
        dc.w    25,0,0,1, 1
        dc.w    23,0,0,1, 1
        dc.w    9,0,3,0, 180,200, 260,245, 250,170
        ; pattern bars 1-6 (green) and hatch bars 1-6 (white)
        dc.w    25,0,0,1, 2
        dc.w    23,0,0,1, 2
        dc.w    24,0,0,1, 1
        dc.w    11,1,2,0, 280,215, 310,245
        dc.w    24,0,0,1, 2
        dc.w    11,1,2,0, 315,215, 345,245
        dc.w    24,0,0,1, 3
        dc.w    11,1,2,0, 350,215, 380,245
        dc.w    24,0,0,1, 4
        dc.w    11,1,2,0, 385,215, 415,245
        dc.w    24,0,0,1, 5
        dc.w    11,1,2,0, 420,215, 450,245
        dc.w    24,0,0,1, 6
        dc.w    11,1,2,0, 455,215, 485,245
        dc.w    25,0,0,1, 7
        dc.w    23,0,0,1, 3
        dc.w    24,0,0,1, 1
        dc.w    11,1,2,0, 280,175, 310,205
        dc.w    24,0,0,1, 2
        dc.w    11,1,2,0, 315,175, 345,205
        dc.w    24,0,0,1, 3
        dc.w    11,1,2,0, 350,175, 380,205
        dc.w    24,0,0,1, 4
        dc.w    11,1,2,0, 385,175, 415,205
        dc.w    24,0,0,1, 5
        dc.w    11,1,2,0, 420,175, 450,205
        dc.w    24,0,0,1, 6
        dc.w    11,1,2,0, 455,175, 485,205
        ; circle (green), pie (red), arc (white), hollow bar
        dc.w    25,0,0,1, 2
        dc.w    23,0,0,1, 1
        dc.w    11,4,3,0, 200,110, 240,110, 40,0
        dc.w    25,0,0,1, 1
        dc.w    11,3,4,2, 320,110, 0,0, 0,0, 45,0, 300,1500
        dc.w    17,0,0,1, 7
        dc.w    15,0,0,1, 1
        dc.w    11,2,4,2, 320,110, 0,0, 0,0, 55,0, 1600,3300
        dc.w    23,0,0,1, 0
        dc.w    25,0,0,1, 7
        dc.w    11,1,2,0, 390,80, 490,140
        ; markers 1-5 in the hollow bar
        dc.w    20,0,0,1, 2
        dc.w    19,0,1,0, 0,14
        dc.w    18,0,0,1, 1
        dc.w    7,0,1,0, 405,110
        dc.w    18,0,0,1, 2
        dc.w    7,0,1,0, 425,110
        dc.w    18,0,0,1, 3
        dc.w    7,0,1,0, 445,110
        dc.w    18,0,0,1, 4
        dc.w    7,0,1,0, 465,110
        dc.w    18,0,0,1, 5
        dc.w    7,0,1,0, 483,110
        ; text in 4 sizes and 3 colours, XOR mode over the circle
        dc.w    22,0,0,1, 7
        dc.w    12,0,1,0, 0,7
        dc.w    8,0,1,18, 20,60
        dc.w    'G','S','X','-','6','8','K',' ','o','n',' ','t','h','e',' ','Q','L',':'
        dc.w    22,0,0,1, 1
        dc.w    12,0,1,0, 0,14
        dc.w    8,0,1,7, 20,35, '5','1','2','x','2','5','6'
        dc.w    22,0,0,1, 2
        dc.w    12,0,1,0, 0,21
        dc.w    8,0,1,2, 200,35, '4','c'
        dc.w    32,0,0,1, 3
        dc.w    22,0,0,1, 7
        dc.w    12,0,1,0, 0,28
        dc.w    8,0,1,3, 150,95, 'X','O','R'
        dc.w    32,0,0,1, 1
        ; cell array: 4x2 colours
        dc.w    10,4, 4,2,1, 2,8, 300,20, 380,60, 7,1,2,0, 2,0,7,1
        ; console text through escape 11/12
        dc.w    12,0,1,0, 0,7
        dc.w    5,11,0,2, 25,2
        dc.w    5,12,0,39, 'C','u','r','s','o','r',' ','k','e','y','s',' '
        dc.w    'm','o','v','e',',',' ','E','N','T','E','R',' ','m','a','r','k'
        dc.w    's',',',' ','E','S','C',' ','e','n','d','s'
        dc.w    253
        dc.w    2,0,0,0
        dc.w    0
        even
text_end:
        dcb.w   (text_end-text)/2,0
