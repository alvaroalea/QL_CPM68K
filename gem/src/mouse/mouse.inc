; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; mouse.inc - start of a mouse driver (MOUSE.SYS, *.MOU)
;
; GEM.68K loads it at the top of the TPA after DDQL.SYS and calls its first
; address in supervisor mode, a0 = hook block of the BIOS (src/gem.s). The end
; of GEM clears the hooks and frees the memory. If something has to be put back,
; the driver sets GH_END: it is called before that, a0 = hook block.
;
; The file includes this one first and has:
;   m_init   a0 = hook block. Sets GH_INT if the mouse makes interrupts, and
;            then also GH_ACK: the address to read to take one when the driver
;            is no longer there. Keeps a0
;   m_tick   every frame (50 Hz), from the interrupt. Ends with rts
; and calls, from the interrupt (any register may change):
;   mv_call  d2 = dx, d3 = dy in pixels, any size, y down
;   bt_call  d0 = buttons, bit 0 left, bit 1 right (all the times it likes)
; =============================================================================
        include "cpmdefs.inc"

        ifnd    BASE
BASE    equ     0
        endc
        org     BASE

__start:
        move.l  GH_MOVE(a0),v_move
        move.l  GH_BUT(a0),v_but
        move.l  GH_TICK(a0),v_tick      ; the one of the VDI goes after ours
        bsr     m_init
        move.l  #.tick,GH_TICK(a0)
        rts
.tick   bsr     m_tick
        move.l  v_tick,a0
        jmp     (a0)

mv_call:
        move.l  v_move,a0
        jmp     (a0)
bt_call:
        move.l  v_but,a0
        jmp     (a0)
