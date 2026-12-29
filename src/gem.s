; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; gem.s - what a window system needs from the BIOS (see gem/README.md)
;
; BIOS 43: d0 = address of the hook block below. A zero hook does nothing: the
;          BIOS works as always. The hooks are called in supervisor mode.
;   gh_gsx    GSX driver: takes all the GSX / VDI calls (trap #2, d0 = 115)
;             instead of the resident one. d1 = parameter block, ends with rts
;   gh_int    external interrupt (EXTINT), from the interrupt as the next ones;
;             they may change any register. For the driver of a mouse
;   gh_tick   every frame (50 Hz)
;   gh_move   not used by the BIOS: the driver of the mouse calls it when it
;             moves, d2 = dx, d3 = dy (y down)
;   gh_but    the same, for the buttons: d0 bit 0 left, bit 1 right
;   gh_conin gh_const gh_conout  replace BIOS functions 3, 2 and 4
;   gh_wboot  instead of going back to the CCP (end of a program, disk error)
;   gh_catch  for the owner of gh_wboot; the BIOS only clears it
;   gh_exit   closes the terminal window that the program runs in (0: there is
;             none). For programs: called in supervisor mode, no return
;   gh_lock   (word) not zero: a program that calls GSX is ended
;   gh_port   (word) 1 or 2: SER1 or SER2 has the mouse. No program closes it
;   gh_end    not used by the BIOS: the end of GEM calls it, for the driver of
;             the mouse to put things back
;   gh_ack    not a hook: address that is read to take an external interrupt
;             while gh_int = 0. A mouse such as the QIMI cannot stop asking
;             for it once it is in use, and the system would hang when its
;             driver goes. So the driver leaves this set when it goes. At
;             the start it is that of the QIMI (QDOS may have had it in use)
; BIOS 42: d1 = function
;   0  keys waiting?                 1  next key, scan << 8 | char (0: none)
;   2  shift keys: 2 SHIFT 4 CTRL 8 ALT
;   3  d2 = 1: cursor and function keys give only the scan code; 0: CP/M's
;   4  50 Hz counter                 5  wait for the next interrupt
;   6  bell
; =============================================================================

f_gemhook:
        move.l  #gh_gsx,d0
        rts

f_gemkey:
        cmp.w   #6,d1
        bhi.s   .bad
        add.w   d1,d1
        move.w  .t(pc,d1.w),d1
        jmp     .t(pc,d1.w)
.bad    moveq   #-1,d0
        rts
.t      dc.w    .stat-.t,.get-.t,.shift-.t,.mode-.t
        dc.w    .ticks-.t,.idle-.t,.bell-.t
.stat   moveq   #0,d0
        move.w  kb_head,d1
        cmp.w   kb_tail,d1
        sne     d0
        rts
.get    moveq   #0,d0
        move.w  kb_head,d1
        cmp.w   kb_tail,d1
        beq.s   .x
        bra     kb_get
.shift  move.l  ticks,d0                ; asked at most once in a frame
        cmp.l   gk_when,d0
        beq.s   .shx
        move.l  d0,gk_when
        move.w  sr,-(sp)                ; KEYROW 7: bit 0 shift 1 ctrl 2 alt
        or.w    #$0700,sr
        moveq   #IPC_KROW,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #7,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        move.b  #PC_INTRI,PC_INTR
        move.w  (sp)+,sr
        and.w   #7,d1
        add.w   d1,d1
        move.w  d1,gk_shift
.shx    moveq   #0,d0
        move.w  gk_shift,d0
.x      rts
.mode   move.b  d2,kb_gem
        moveq   #0,d0
        rts
.ticks  move.l  ticks,d0
        rts
.idle   stop    #$2000
        moveq   #0,d0
        rts
.bell   bsr     beep
        moveq   #0,d0
        rts
