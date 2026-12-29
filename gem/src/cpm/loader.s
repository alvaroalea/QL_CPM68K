; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; loader.s - GEM.68K: starts GEM from the CP/M-68K prompt
;
; Loads DDQL.SYS (the GSX driver), MOUSE.SYS (the driver of the mouse, a copy of
; one of the .MOU files) and GEM.SYS (the AES) with the program
; loader of the BDOS (function 59) at the top of the TPA, lowers the TPA below
; them, so that the applications are loaded where any CP/M program is, and
; jumps to the AES. The end of the AES (gem.s, aescpm.s) puts all this back.
; The files are read from the drive GEM.68K was read from (B:GEM works from A:).
; =============================================================================

        include "cpmdefs.inc"
        ifnd    BASE
BASE    equ     0
        endc
        org     BASE

__start:
        move.l  4(sp),a5                ; basepage
        lea     stk,sp                  ; (ours is at the top of the TPA)
        moveq   #B_GEMHOOK,d3           ; is this the BIOS for it?
        moveq   #0,d4
        bsr     bios
        cmp.l   #-1,d0
        beq     .old
        cmp.l   #$400,d0                ; (the BIOS that had the QIMI inside)
        blo     .old
        move.l  d0,a4
        tst.l   (a4)
        bne     .twice                  ; (from the terminal of GEM)
        move.b  $24(a5),d1              ; drive it comes from
        beq.s   .same
        subq.b  #1,d1
        and.l   #15,d1
        moveq   #14,d0
        trap    #2
.same   lea     m_load(pc),a0
        bsr     print
        move.l  #tpa,d1                 ; TPA now
        moveq   #63,d0
        clr.w   tpa
        trap    #2
        move.l  tpa+6,oldtop
        lea     f_drv(pc),a2
        bsr     load
        bne     .bad
        move.l  a3,drv
        lea     f_mou(pc),a2
        bsr     load
        bne     .bad
        move.l  a3,mou
        lea     f_aes(pc),a2
        bsr     load
        bne     .bad
        move.l  a3,a6
        move.l  #tpa,d1                 ; the TPA ends below them
        move.w  #3,tpa
        moveq   #63,d0
        trap    #2
        moveq   #62,d0                  ; supervisor
        trap    #2
        move.l  drv,a0
        move.l  8(a0),a0
        jsr     (a0)                    ; the driver takes the screen
        move.l  mou,a1
        move.l  8(a1),a1
        move.l  a4,a0
        jsr     (a1)                    ; and then the one of the mouse
        lea     $80(a5),a0              ; our command line
        lea     $80(a6),a1
        moveq   #31,d0
.c      move.l  (a0)+,(a1)+
        dbra    d0,.c
        move.l  a6,-(sp)
        move.l  oldtop,-(sp)            ; for the end of GEM
        move.l  8(a6),a0
        jmp     (a0)

.old    lea     m_old(pc),a0
        bra.s   .msg
.twice  lea     m_twice(pc),a0
        bra.s   .msg
.bad    lea     m_bad(pc),a0
.msg    bsr     print
        moveq   #0,d0
        trap    #2

print:  move.l  a0,d1
        moveq   #9,d0
        trap    #2
        rts

; BIOS function d3 (parameter d4) -> d0
bios:   lea     bpb,a0
        move.w  d3,(a0)
        move.l  d4,2(a0)
        clr.l   6(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        rts

; load the program a2 (name of a FCB) at the top of the TPA -> a3 = its
; basepage, tpa+6 = the new end of the TPA. d0 = 0 if all is well
load:   lea     fcb,a0
        moveq   #8,d0
.z      clr.l   (a0)+
        dbra    d0,.z
        lea     fcb+1,a0
        moveq   #10,d0
.n      move.b  (a2)+,(a0)+
        dbra    d0,.n
        move.l  #fcb,d1
        moveq   #15,d0
        trap    #2
        cmp.b   #$FF,d0
        beq.s   .err
        lea     lpb,a0
        move.l  #fcb,(a0)
        move.l  #__bss_end,4(a0)
        move.l  tpa+6,8(a0)
        clr.l   12(a0)
        clr.l   16(a0)
        move.w  #1,20(a0)               ; at the top
        move.l  a0,d1
        moveq   #59,d0
        trap    #2
        tst.w   d0
        bne.s   .err
        move.l  lpb+12,a3
        move.l  a3,d0                   ; the lowest of basepage and code
        move.l  8(a3),d1
        cmp.l   d1,d0
        bls.s   .low
        move.l  d1,d0
.low    and.l   #-4,d0
        move.l  d0,tpa+6
        moveq   #0,d0
        rts
.err    moveq   #1,d0
        rts

f_drv:  dc.b    "DDQL    SYS"
f_mou:  dc.b    "MOUSE   SYS"
f_aes:  dc.b    "GEM     SYS"
m_load: dc.b    13,10,"GEM for CP/M-68K: loading...",13,10,"$"
m_old:  dc.b    13,10,"GEM needs a newer BIOS (CP/M-68K for the Sinclair QL).",13,10,"$"
m_twice: dc.b   13,10,"GEM is already running.",13,10,"$"
m_bad:  dc.b    13,10,"DDQL.SYS, MOUSE.SYS or GEM.SYS missing on this drive, or not enough memory.",13,10,"$"
        even
__data:
__end_data:
__bss           equ     __end_data
                rsset   __bss
drv             rs.l    1
mou             rs.l    1
oldtop          rs.l    1
tpa             rs.w    1               ; BDOS 63: flags, low, high
                rs.l    2
lpb             rs.w    11
bpb             rs.w    5
fcb             rs.b    36
                rs.b    512
stk             rs.b    0
__bss_end       rs.b    0
