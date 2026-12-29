; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; qimsi.s - QIMSI.MOU: PS/2 mouse of the QIMSI, in the ROM port
;
; The registers are only read. Written from the emulation of sQLux (qimsi.c),
; not tried on the real thing. There are no interrupts: one packet is read in
; each frame, and what moves meanwhile is added up by the mouse. The bytes of a
; packet come 0.9 ms apart, so a moving mouse takes some 3 ms of every 20.
; =============================================================================
        include "mouse.inc"

MS_CODE         equ     $FEDD           ; the byte
MS_NEXT         equ     $FEDE           ; reading it takes the byte
MS_STAT         equ     $FEDF           ; bit 0 a byte is there, bit 4 it has a
                                        ; wheel: packets of 4 bytes, not 3
SPIN            equ     300             ; wait for a byte: over 1 ms on a QL

m_init: clr.w   m_n
        clr.w   m_late
        moveq   #15,d1                  ; throw away what is waiting
.l      bsr.s   m_byte
        dbmi    d1,.l
        rts

; d0.l = next byte, or -1 if none comes (N set)
m_byte: move.w  #SPIN,d0
.w      btst    #0,MS_STAT
        dbne    d0,.w
        beq.s   .no
        moveq   #0,d0
        move.b  MS_CODE,d0
        tst.b   MS_NEXT
        tst.l   d0
        rts
.no     moveq   #-1,d0
        rts

m_tick: tst.w   m_n                     ; in the middle of a packet?
        bne.s   .l
        btst    #0,MS_STAT
        beq     .x
.l      bsr.s   m_byte
        bmi.s   .late
        clr.w   m_late
        lea     m_pkt,a1
        move.w  m_n,d1
        bne.s   .put
        btst    #3,d0                   ; always set in the first one
        beq     .x                      ; out of step: skip it
.put    move.b  d0,0(a1,d1.w)
        addq.w  #1,d1
        move.w  d1,m_n
        moveq   #3,d2
        btst    #4,MS_STAT
        beq.s   .n3
        moveq   #4,d2
.n3     cmp.w   d2,d1
        blo.s   .l
        clr.w   m_n
        moveq   #0,d2                   ; 9 bits each, the sign in the first
        moveq   #0,d3
        move.b  1(a1),d2
        move.b  2(a1),d3
        btst    #4,(a1)
        beq.s   .xp
        sub.w   #256,d2
.xp     btst    #5,(a1)
        beq.s   .yp
        sub.w   #256,d3
.yp     neg.w   d3                      ; (up is +)
        move.w  d2,d0
        or.w    d3,d0
        beq.s   .but
        bsr     mv_call
.but    moveq   #3,d0                   ; bit 0 left, bit 1 right, as ours
        and.b   m_pkt,d0
        bra     bt_call
.late   addq.w  #1,m_late               ; the rest does not come: start again
        cmp.w   #5,m_late
        blo.s   .x
        clr.w   m_n
        clr.w   m_late
.x      rts

__data:
__end_data:
__bss           equ     __end_data
                rsset   __bss
v_move          rs.l    1
v_but           rs.l    1
v_tick          rs.l    1
m_n             rs.w    1               ; bytes of the packet so far
m_late          rs.w    1
m_pkt           rs.b    4
__bss_end       rs.b    0
