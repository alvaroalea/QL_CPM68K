; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; serboth.s - SERBOTH.68K: test of the serial ports (test/t24*, t25*)
;
;   SERBOTH [1|2] [W] [E]
; Receives on SER1 and SER2 (or on one) until a key is pressed, and shows how
; many bytes came and how many are not the next one of the row A-Z A-Z ...
;   W  wait for a key after opening the ports before reading anything
;   E  send a '.' to the other port for every byte received
; Position independent command file with an all zero relocation table.
; =============================================================================
        org     0
        dc.w    $601A
        dc.l    text_end-text
        dc.l    0,0,0,0,0
        dc.w    0

text:   move.l  4(sp),a5
        lea     $80(a5),a0
        moveq   #0,d0
        move.b  (a0)+,d0
        moveq   #0,d7                   ; bits 0/1 ports, 2 W, 3 E
.arg    subq.w  #1,d0
        bmi.s   .go
        move.b  (a0)+,d1
        cmp.b   #'1',d1
        bne.s   .a2
        bset    #0,d7
.a2     cmp.b   #'2',d1
        bne.s   .aw
        bset    #1,d7
.aw     cmp.b   #'W',d1
        bne.s   .ae
        bset    #2,d7
.ae     cmp.b   #'E',d1
        bne.s   .arg
        bset    #3,d7
        bra.s   .arg
.go     moveq   #3,d0
        and.w   d7,d0
        bne.s   .open
        or.w    #3,d7
.open   moveq   #38,d0                  ; the devices as they are now
        moveq   #2,d1
        bsr     bios
        lea     vars(pc),a6
        move.l  d0,(a6)
        moveq   #0,d6
.o      btst    d6,d7
        beq.s   .on
        moveq   #36,d0                  ; open
        move.l  d6,d1
        moveq   #1,d2
        bsr     bios
.on     addq.w  #1,d6
        cmp.w   #2,d6
        blo.s   .o
        lea     m_go(pc),a0
        bsr     print
        btst    #2,d7
        beq.s   loop
        moveq   #3,d0
        bsr     bios

loop:   moveq   #0,d6
.p      btst    d6,d7
        beq.s   .n
        moveq   #33,d0                  ; AUX: = this port, LST: = the other
        move.l  d6,d1
        moveq   #1,d2
        sub.l   d6,d2
        bsr     bios
        moveq   #17,d0
        bsr     bios
        tst.w   d0
        beq.s   .n
        moveq   #7,d0
        bsr     bios
        move.w  d6,d1
        lsl.w   #3,d1
        lea     vars+4(pc),a6
        add.w   d1,a6                   ; count.l errors.w last.w
        move.w  6(a6),d1
        addq.w  #1,d1
        cmp.w   #26,d1
        blo.s   .w
        moveq   #0,d1
.w      tst.l   (a6)
        bne.s   .c
        moveq   #0,d1
.c      addq.l  #1,(a6)
        and.w   #$FF,d0
        sub.w   #'A',d0
        move.w  d0,6(a6)
        cmp.w   d0,d1
        beq.s   .ok
        addq.w  #1,4(a6)
.ok     btst    #3,d7
        beq.s   .p
        moveq   #5,d0
        moveq   #'.',d1
        bsr     bios
        bra.s   .p
.n      addq.w  #1,d6
        cmp.w   #2,d6
        blo.s   .p
        moveq   #2,d0                   ; a key?
        bsr     bios
        tst.w   d0
        beq.s   loop
        moveq   #3,d0
        bsr     bios

        moveq   #33,d0                  ; the devices as they were
        lea     vars(pc),a6
        moveq   #0,d1
        move.b  3(a6),d1
        moveq   #0,d2
        move.b  2(a6),d2
        bsr     bios
        moveq   #0,d6
.r      lea     m_ser(pc),a0
        move.b  #'1',d0
        add.b   d6,d0
        move.b  d0,3(a0)
        bsr     print
        lea     vars+4(pc),a6
        move.w  d6,d1
        lsl.w   #3,d1
        add.w   d1,a6
        move.l  (a6),d0
        bsr     putdec
        lea     m_err(pc),a0
        bsr     print
        moveq   #0,d0
        move.w  4(a6),d0
        bsr     putdec
        lea     m_end(pc),a0
        bsr     print
        addq.w  #1,d6
        cmp.w   #2,d6
        blo.s   .r
        moveq   #0,d0
        trap    #2

bios:   lea     cpb(pc),a0
        move.w  d0,(a0)
        move.l  d1,2(a0)
        move.l  d2,6(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        rts
print:  move.l  a0,d1
        moveq   #9,d0
        trap    #2
        rts
putdec: lea     numbuf+8(pc),a0
        move.b  #'$',(a0)
.d      divu    #10,d0
        move.l  d0,d1
        swap    d1
        add.b   #'0',d1
        move.b  d1,-(a0)
        and.l   #$FFFF,d0
        bne.s   .d
        bra.s   print
        even
cpb:    dc.w    0
        dc.l    0,0
vars:   dc.l    0
        dc.l    0,0
        dc.l    0,0
numbuf: ds.b    10
m_go:   dc.b    "SERBOTH: open",13,10,"$"
m_ser:  dc.b    "SER? $"
m_err:  dc.b    " bytes, errors: $"
m_end:  dc.b    " end",13,10,"$"
        even
text_end:
        dcb.w   (text_end-text)/2,0
