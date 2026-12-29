; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; gem.s - what a window system needs from the BIOS (see gem/README.md)
;
; BIOS 42: d0 = address of the hook block below. A zero hook does nothing: the
;          BIOS works as always. The hooks are called in supervisor mode.
;   gh_gsx    GSX driver: takes all the GSX / VDI calls (trap #2, d0 = 115)
;             instead of the resident one. d1 = parameter block, ends with rts
;   gh_move   QIMI: one step of the mouse, d2 = dx, d3 = dy (-1 0 1, y down).
;             From the interrupt, as the next two; they may change any register
;   gh_but    every frame: d0 = buttons (bit 0 left, bit 1 right)
;   gh_tick   every frame (50 Hz)
;   gh_conin gh_const gh_conout  replace BIOS functions 3, 2 and 4
;   gh_wboot  instead of going back to the CCP (end of a program, disk error)
;   gh_catch  for the owner of gh_wboot; the BIOS only clears it
;   gh_exit   closes the terminal window that the program runs in (0: there is
;             none). For programs: called in supervisor mode, no return
;   gh_lock   (word) not zero: a program that calls GSX is ended
; BIOS 43: d1 = function
;   0  keys waiting?                 1  next key, scan << 8 | char (0: none)
;   2  shift keys: 2 SHIFT 4 CTRL 8 ALT
;   3  d2 = 1: cursor and function keys give only the scan code; 0: CP/M's
;   4  50 Hz counter                 5  let the QIMI interrupt go on
;   6  wait for the next interrupt   7  bell
; =============================================================================

f_gemhook:
        move.l  #gh_gsx,d0
        rts

f_gemkey:
        cmp.w   #7,d1
        bhi.s   .bad
        add.w   d1,d1
        move.w  .t(pc,d1.w),d1
        jmp     .t(pc,d1.w)
.bad    moveq   #-1,d0
        rts
.t      dc.w    .stat-.t,.get-.t,.shift-.t,.mode-.t
        dc.w    .ticks-.t,.qimi-.t,.idle-.t,.bell-.t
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
.qimi   tst.b   QIMI_ACK
        moveq   #0,d0
        rts
.idle   stop    #$2000
        moveq   #0,d0
        rts
.bell   bsr     beep
        moveq   #0,d0
        rts

; ---- level 2 interrupt, bit 4: one step of the QIMI mouse
; movement byte: bit 2 x moved (bit 4 = right), bit 5 y moved (bit 0 = up)
qimi_int:
        move.b  QIMI_MOVE,d1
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
.go     move.l  gh_move,a0
        jmp     (a0)

; ---- every frame: buttons (bit 5 left, bit 4 right, 0 = pressed) and tick
gem_frame:
        move.l  gh_but,d0
        beq.s   .tick
        move.l  d0,a0
        move.b  QIMI_BUT,d1
        not.b   d1
        moveq   #0,d0
        btst    #5,d1
        beq.s   .r
        moveq   #1,d0
.r      btst    #4,d1
        beq.s   .j
        bset    #1,d0
.j      jsr     (a0)
.tick   move.l  gh_tick,d0
        beq.s   .x
        move.l  d0,a0
        jmp     (a0)
.x      rts
