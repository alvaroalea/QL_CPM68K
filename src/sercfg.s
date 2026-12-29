; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; sercfg.s - SERCFG.68K: configure the two QL serial ports (BIOS ext. 32-38)
;
;   SERCFG                      show the configuration
;   SERCFG 1 9600               SER1 at 9600 baud (75 300 600 1200 2400 4800
;                               9600 19200); add HS / NOHS to switch the
;                               hardware handshake on / off
;   SERCFG AUX=2 LST=1          AUX: (BIOS punch/reader) on SER2, LST: on SER1
;   Several items can be combined:  SERCFG 1 4800 NOHS AUX=1 LST=2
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
        lea     0(a0,d0.w),a1
        clr.b   (a1)                    ; terminate the command tail
        moveq   #0,d6                   ; d6 = port + 1 (0: none)
        moveq   #0,d5                   ; baud
        moveq   #0,d4                   ; handshake flags
        moveq   #0,d3                   ; got something to do
        moveq   #-1,d7                  ; AUX port (-1: unchanged)
        moveq   #-1,d2                  ; LST port
        move.l  d2,a4                   ; a4 = LST
.tok    move.b  (a0),d0
        beq     .done
        cmp.b   #' ',d0
        bne.s   .t1
        addq.l  #1,a0
        bra.s   .tok
.t1     or.b    #$20,d0
        cmp.b   #'a',d0
        bne.s   .nota
        cmp.b   #'u',1(a0)
        beq.s   .isaux
        cmp.b   #'U',1(a0)
        bne     usage
.isaux  cmp.b   #'=',3(a0)
        bne     usage
        moveq   #0,d7
        move.b  4(a0),d7
        sub.b   #'1',d7
        cmp.b   #1,d7
        bhi     usage
        addq.l  #5,a0
        moveq   #1,d3
        bra     .tok
.nota   cmp.b   #'l',d0
        bne.s   .notl
        cmp.b   #'=',3(a0)
        bne     usage
        moveq   #0,d0
        move.b  4(a0),d0
        sub.b   #'1',d0
        cmp.b   #1,d0
        bhi     usage
        move.l  d0,a4
        addq.l  #5,a0
        moveq   #1,d3
        bra     .tok
.notl   cmp.b   #'h',d0
        bne.s   .noth
        moveq   #2,d4                   ; HS
        addq.l  #2,a0
        bra     .tok
.noth   cmp.b   #'n',d0
        bne.s   .num
        moveq   #1,d4                   ; NOHS
        addq.l  #4,a0
        bra     .tok
.num    cmp.b   #'0',d0                 ; ('0'..'9' are not changed by or.b #$20)
        blo     usage
        cmp.b   #'9',d0
        bhi     usage
        moveq   #0,d1                   ; decimal number
.dig    moveq   #0,d0
        move.b  (a0),d0
        sub.b   #'0',d0
        cmp.b   #9,d0
        bhi.s   .endnum
        mulu    #10,d1
        add.l   d0,d1
        addq.l  #1,a0
        bra.s   .dig
.endnum tst.w   d6
        bne.s   .isbaud
        cmp.l   #2,d1                   ; first number: the port
        bhi     usage
        tst.l   d1
        beq     usage
        move.w  d1,d6
        moveq   #1,d3
        bra     .tok
.isbaud move.l  d1,d5
        bra     .tok

.done   tst.w   d3
        beq     show
        tst.w   d6
        beq.s   .nopt
        tst.l   d5
        beq     usage
        swap    d4
        clr.w   d4
        or.l    d4,d5                   ; flags in bits 16/17 of the baud
        move.w  d6,d1
        subq.w  #1,d1
        move.l  d5,d2
        moveq   #32,d0
        bsr     bios
        tst.l   d0
        bne     badbaud
.nopt   moveq   #0,d1                   ; unchanged: read the current mapping
        moveq   #2,d1
        moveq   #38,d0
        bsr     bios
        move.l  d0,d1
        and.l   #$FF,d1                 ; AUX
        lsr.w   #8,d0
        and.l   #$FF,d0                 ; LST
        tst.b   d7
        bmi.s   .a
        move.l  d7,d1
.a      move.l  a4,d2
        tst.l   d2
        bmi.s   .l
        bra.s   .m
.l      move.l  d0,d2
.m      moveq   #33,d0
        bsr     bios
        bra     show

badbaud lea     m_baud(pc),a0
        bsr     print
        bra     quit

; -- show the configuration
show:   moveq   #0,d6
.p      lea     m_ser(pc),a0
        move.b  #'1',d0
        add.b   d6,d0
        move.b  d0,3(a0)
        bsr     print
        move.l  d6,d1
        moveq   #38,d0
        bsr     bios
        move.l  d0,d4
        and.l   #$FFFF,d0
        bsr     putdec
        lea     m_bd(pc),a0
        bsr     print
        btst    #16,d4
        beq.s   .hs
        lea     m_nohs(pc),a0
        bsr     print
.hs     btst    #17,d4
        beq.s   .nc
        lea     m_open(pc),a0
        bsr     print
.nc     lea     m_crlf(pc),a0
        bsr     print
        addq.w  #1,d6
        cmp.w   #2,d6
        blo.s   .p
        moveq   #2,d1
        moveq   #38,d0
        bsr     bios
        move.l  d0,d4
        lea     m_aux(pc),a0
        bsr     print
        moveq   #0,d0
        move.b  d4,d0
        addq.b  #1,d0
        bsr     putdec
        lea     m_lst(pc),a0
        bsr     print
        lsr.w   #8,d4
        moveq   #0,d0
        move.b  d4,d0
        addq.b  #1,d0
        bsr     putdec
        lea     m_crlf(pc),a0
        bsr     print
        ; -- an 8049 has one speed: say so if the ports want two
        moveq   #3,d1
        moveq   #38,d0
        bsr     bios
        tst.l   d0
        bne.s   quit                    ; Hermes (or an older BIOS)
        moveq   #0,d1
        moveq   #38,d0
        bsr     bios
        move.w  d0,d4
        moveq   #1,d1
        moveq   #38,d0
        bsr     bios
        cmp.w   d0,d4
        beq.s   quit
        lea     m_one(pc),a0
        bsr     print
        bra.s   quit

usage:  lea     m_use(pc),a0
        bsr     print
quit:   moveq   #0,d0
        trap    #2

; d0 = BIOS function, d1/d2 = parameters -> d0 (BDOS 50)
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

; print d0.l in decimal
putdec: lea     numbuf+8(pc),a0
        move.b  #'$',(a0)
        moveq   #10,d2
.d      divu    d2,d0                   ; (d0 < 65536 * 10 is enough here)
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
numbuf: ds.b    10
m_use:  dc.b    "SERCFG [port baud [HS|NOHS]] [AUX=n] [LST=n]    ports 1 and 2",13,10
        dc.b    "  baud: 75 300 600 1200 2400 4800 9600 19200",13,10
        dc.b    "  HS / NOHS: hardware handshake on / off     AUX=n LST=n: device to port",13,10,"$"
m_ser:  dc.b    "SER? $"
m_bd:   dc.b    " baud $"
m_nohs: dc.b    ", no handshake$"
m_open: dc.b    ", receiver open$"
m_aux:  dc.b    "AUX: = SER$"
m_lst:  dc.b    ", LST: = SER$"
m_baud: dc.b    "Bad baud rate",13,10,"$"
m_one:  dc.b    "Note: this QL has an 8049 IPC, not a Hermes. While a port receives,",13,10
        dc.b    "both ports work at the speed of that port.",13,10,"$"
m_crlf: dc.b    13,10,"$"
        even
text_end:
        dcb.w   (text_end-text)/2,0
