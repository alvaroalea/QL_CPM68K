; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; term_rt.s - TERM.APP: the console of CP/M in a window (the C part: term.c)
;
; The AES loads this program at the top of the TPA. It lowers the TPA to its
; own start, puts itself in the console hooks of the BIOS (src/gem.s there)
; and ends in the CCP: the prompt and the programs run below it as always, and
; each BIOS call for the console comes to the window. While they run gh_lock is
; set (nothing else draws); inside a hook it is clear and the AES works.
; =============================================================================
        include "cpmdefs.inc"

; ---- void t_init(void): what must be put back at the end
_t_init:
        movem.l d2-d7/a2-a6,-(sp)
        lea     t_bp,a0
        move.w  #B_GEMHOOK,(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        move.l  d0,t_hook
        moveq   #25,d0
        trap    #2
        move.w  d0,_t_drv
        moveq   #32,d0
        moveq   #-1,d1
        trap    #2
        move.w  d0,t_user
        clr.w   t_tpa
        bsr     t_tpaset
        move.l  t_tpa+6,t_oldtpa
        movem.l (sp)+,d2-d7/a2-a6
        rts

t_tpaset:
        move.l  #t_tpa,d1
        moveq   #63,d0
        trap    #2
        rts

; ---- void t_run(char *basepage, char *cmd): to the CCP; does not return.
; cmd: length and text of the command to run first, or a 0
_t_run:
        move.l  4(sp),d7
        move.l  8(sp),d6
        moveq   #62,d0                  ; supervisor
        trap    #2
        lea     t_stk,sp
        move.l  d7,t_tpa+6
        move.w  #3,t_tpa
        bsr     t_tpaset
        move.l  t_hook,a0
        lea     GH_CONIN(a0),a0
        lea     t_old,a1
        move.l  (a0),(a1)+
        move.l  #h_conin,(a0)+
        move.l  (a0),(a1)+
        move.l  #h_const,(a0)+
        move.l  (a0),(a1)+
        move.l  #h_conout,(a0)+
        move.l  (a0),(a1)+              ; gh_wboot: the BIOS goes to the CCP
        clr.l   (a0)+
        move.l  t_hook,a0
        move.l  #h_exit,GH_EXIT(a0)
        moveq   #0,d2                   ; the keys of CP/M
        bsr     t_mode
        move.l  t_hook,a0
        move.w  #1,GH_LOCK(a0)
        move.l  d6,a0
        tst.b   (a0)
        beq.s   .none
        move.l  d6,d1
        moveq   #26,d0
        trap    #2
        moveq   #47,d0                  ; chain to it
        trap    #2
.none   moveq   #0,d0
        trap    #2

t_mode: moveq   #GK_MODE,d1
        moveq   #B_GEMKEY,d0
        trap    #3
        rts

; ---- void t_end(void): (in a hook, the window is closed) back to the AES
_t_end:
        move.w  #$2000,sr
        lea     t_stk,sp
        lea     t_old,a1
        move.l  t_hook,a0
        clr.l   GH_EXIT(a0)
        clr.w   GH_LOCK(a0)
        lea     GH_CONIN(a0),a0
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        moveq   #1,d2
        bsr     t_mode
        move.l  t_oldtpa,t_tpa+6
        move.w  #3,t_tpa
        bsr     t_tpaset
        moveq   #32,d0
        moveq   #0,d1
        move.w  t_user,d1
        trap    #2
        moveq   #14,d0
        moveq   #0,d1
        move.w  _t_drv,d1
        trap    #2
        moveq   #0,d0
        trap    #2

; ---- the hooks: own stacks (the AES saves registers in the user one)
h_conin:
        bsr.s   h_in
        jsr     _t_getc
        bra.s   h_out
h_const:
        bsr.s   h_in
        jsr     _t_stat
        bra.s   h_out
h_conout:
        bsr.s   h_in
        and.w   #$FF,d1
        move.w  d1,-(sp)
        jsr     _t_putc
        bra.s   h_out
h_exit:
        bsr.s   h_in
        jsr     _t_quit
h_out:  move.l  t_ssp,sp
        move.l  t_usp,a0
        move.l  a0,usp
        move.l  t_hook,a0
        move.w  #1,GH_LOCK(a0)
        ext.l   d0
        movem.l (sp)+,d1-d7/a0-a6
        addq.l  #4,sp                   ; (the return address of h_in)
        rts
h_in:   movem.l d1-d7/a0-a6,-(sp)
        move.l  56(sp),a1               ; return address
        move.l  usp,a0
        move.l  a0,t_usp
        lea     t_ustk,a0
        move.l  a0,usp
        move.l  sp,t_ssp
        lea     t_stk,sp
        move.l  t_hook,a0
        clr.w   GH_LOCK(a0)
        jmp     (a1)

; long t_ticks(void), int t_kstat(void)
_t_ticks:
        moveq   #GK_TICKS,d1
        bra.s   t_gk
_t_kstat:
        moveq   #GK_STAT,d1
        bra.s   t_gk
_t_bell:
        moveq   #GK_BELL,d1
t_gk:   movem.l d2-d7/a2-a6,-(sp)
        moveq   #B_GEMKEY,d0
        trap    #3
        movem.l (sp)+,d2-d7/a2-a6
        rts

        .sect .bss
t_hook:
        .space 4
t_ssp:
        .space 4
t_usp:
        .space 4
t_oldtpa:
        .space 4
_t_drv:
        .space 2
t_user:
        .space 2
t_tpa:
        .space 10
t_bp:
        .space 10
t_old:
        .space 16
        .space 1024
t_ustk:
        .space 4
        .space 8192
t_stk:
        .space 4
