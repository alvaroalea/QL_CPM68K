; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; qimi.s - QIMI.MOU: QJump QIMI and compatible bus mice
;
; Each step of the mouse is an external interrupt, that stays until QIMI_ACK is
; accessed. The first access enables the interrupts, and nothing disables them:
; that is why GH_ACK is left in the BIOS.
; =============================================================================
        include "mouse.inc"

QIMI_BUT        equ     $1BF9C          ; bit 5 left, bit 4 right (0 = pressed)
QIMI_MOVE       equ     $1BFBC          ; bit 2 x moved (bit 4 = right), bit 5
                                        ; y moved (bit 0 = up)
QIMI_ACK        equ     $1BFBE

m_init: move.l  #QIMI_ACK,GH_ACK(a0)
        move.l  #m_int,GH_INT(a0)
        tst.b   QIMI_ACK                ; enable it
        rts

m_int:  move.b  QIMI_MOVE,d1
        tst.b   QIMI_ACK                ; allow the next one
        moveq   #0,d2
        moveq   #0,d3
        btst    #2,d1
        beq.s   .y
        moveq   #-1,d2
        btst    #4,d1
        beq.s   .y
        moveq   #1,d2
.y      btst    #5,d1
        beq.s   .go
        moveq   #1,d3
        btst    #0,d1
        beq.s   .go
        moveq   #-1,d3
.go     bra     mv_call

m_tick: move.b  QIMI_BUT,d1
        not.b   d1
        moveq   #0,d0
        btst    #5,d1
        beq.s   .r
        moveq   #1,d0
.r      btst    #4,d1
        beq.s   .j
        bset    #1,d0
.j      bra     bt_call

__data:
__end_data:
__bss           equ     __end_data
                rsset   __bss
v_move          rs.l    1
v_but           rs.l    1
v_tick          rs.l    1
__bss_end       rs.b    0
