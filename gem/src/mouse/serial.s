; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; serial.s - SERnMSYS.MOU, SERnMICR.MOU: serial mouse, 1200 baud
;
; PORT = 0 SER1, 1 SER2. MSYS = 1 Mouse Systems (three buttons, 8 bits), 0
; Microsoft (two buttons, 7 bits: bit 7 is the stop bit here and is ignored).
; The BIOS receives the bytes (src/ser.s). It is told in GH_PORT that the port
; is ours, so that it stays open when a program ends.
;
; With an 8049 there is one receive speed: when a program opens the other port
; the mouse stops until it is closed (its bytes are thrown away). A Hermes has
; a speed for each.
;
; Mouse Systems: 10000LMR (0 = pressed), dx, dy, dx, dy (signed, y up)
; Microsoft:     .1LRyyxx, .0xxxxxx, .0yyyyyy (1 = pressed, y down; the first
;                byte has the two high bits of dx and dy)
; =============================================================================
        include "mouse.inc"

BAUD            equ     1200
GAP             equ     3               ; frames with nothing: a new packet

m_init:
        clr.w   m_n
        moveq   #B_SERGET,d0            ; the speed it had
        moveq   #PORT,d1
        trap    #3
        move.w  d0,m_old
        moveq   #B_SERCFG,d0
        moveq   #PORT,d1
        move.l  #BAUD,d2
        trap    #3
        moveq   #B_SEROPEN,d0
        moveq   #PORT,d1
        moveq   #1,d2
        trap    #3
        moveq   #B_SERGET,d0            ; which IPC?
        moveq   #3,d1
        trap    #3
        move.w  d0,m_herm
        move.l  #m_end,GH_END(a0)
        move.w  #PORT+1,GH_PORT(a0)
        rts

; the end of GEM, interrupts on: close it, with its old speed
m_end:  clr.w   GH_PORT(a0)
        moveq   #B_SEROPEN,d0
        moveq   #PORT,d1
        moveq   #0,d2
        trap    #3
        moveq   #B_SERCFG,d0
        moveq   #PORT,d1
        moveq   #0,d2
        move.w  m_old,d2
        trap    #3
        rts

m_tick: clr.b   m_bad
        tst.w   m_herm
        bne.s   .l
        moveq   #B_SERGET,d0
        moveq   #1-PORT,d1
        trap    #3
        btst    #17,d0                  ; 8049 and the other port is open
        sne     m_bad
.l      moveq   #B_SERGETC,d0
        moveq   #PORT,d1
        trap    #3
        tst.l   d0
        bmi.s   .none
        clr.w   m_gap
        tst.b   m_bad
        bne.s   .l
        bsr.s   m_byte
        bra.s   .l
.none   addq.w  #1,m_gap
        cmp.w   #GAP,m_gap
        blo.s   .x
        clr.w   m_n
        clr.w   m_gap
.x      rts

; one byte, d0
m_byte: lea     m_pkt,a1
        move.w  m_n,d1
        ifne    MSYS
        bne.s   .put
        move.b  d0,d2                   ; the first one is 10000xxx
        and.b   #$F8,d2
        cmp.b   #$80,d2
        bne.s   .x
.put    move.b  d0,0(a1,d1.w)
        addq.w  #1,d1
        move.w  d1,m_n
        cmp.w   #5,d1
        blo.s   .x
        clr.w   m_n
        move.b  1(a1),d2
        ext.w   d2
        move.b  3(a1),d0
        ext.w   d0
        add.w   d0,d2
        move.b  2(a1),d3
        ext.w   d3
        move.b  4(a1),d0
        ext.w   d0
        add.w   d0,d3
        neg.w   d3
        bsr     mv_call
        move.b  m_pkt,d1
        not.b   d1
        moveq   #0,d0
        btst    #2,d1                   ; left
        beq.s   .r
        moveq   #1,d0
.r      btst    #0,d1                   ; right
        beq.s   .b
        else
        btst    #6,d0                   ; only the first one has bit 6
        beq.s   .more
        moveq   #0,d1
        bra.s   .put
.more   tst.w   d1
        beq.s   .x
.put    move.b  d0,0(a1,d1.w)
        addq.w  #1,d1
        move.w  d1,m_n
        cmp.w   #3,d1
        blo.s   .x
        clr.w   m_n
        move.b  (a1),d1
        move.b  d1,d2                   ; xx, then six bits
        lsl.b   #6,d2
        moveq   #$3F,d0
        and.b   1(a1),d0
        or.b    d0,d2
        ext.w   d2
        move.b  d1,d3
        lsl.b   #4,d3
        and.b   #$C0,d3
        moveq   #$3F,d0
        and.b   2(a1),d0
        or.b    d0,d3
        ext.w   d3
        bsr     mv_call
        move.b  m_pkt,d1
        moveq   #0,d0
        btst    #5,d1                   ; left
        beq.s   .r
        moveq   #1,d0
.r      btst    #4,d1                   ; right
        beq.s   .b
        endc
        bset    #1,d0
.b      bra     bt_call
.x      rts

__data:
__end_data:
__bss           equ     __end_data
                rsset   __bss
v_move          rs.l    1
v_but           rs.l    1
v_tick          rs.l    1
m_old           rs.w    1               ; speed of the port before
m_herm          rs.w    1               ; 1 = Hermes
m_n             rs.w    1               ; bytes of the packet so far
m_gap           rs.w    1               ; frames without bytes
m_pkt           rs.b    5
m_bad           rs.b    1               ; the bytes are not good now
__bss_end       rs.b    0
