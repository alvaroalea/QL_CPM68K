; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; aescpm.s - what the AES asks from CP/M-68K (included by dri/gem.s)
;
; The AES runs in supervisor mode with a stack for each process, as in the
; Atari ST version. It shares trap #2 with the BDOS and GSX, as the DRI
; numbers allow: 0-63 BDOS, 115 GSX, 200 / 201 AES. It gets in the chain with
; the BIOS function for that (22, set exception vector), not writing vectors.
;
; Programs are loaded with BDOS 59 and end as any CP/M-68K program (BDOS 0):
; the BDOS makes a warm boot, and the hook gh_wboot of the BIOS brings it here
; instead of to the CCP. The console hooks turn the questions of the BDOS
; about disk errors into the alerts of the AES.
; =============================================================================

AES_POOL        equ     64*1024         ; memory of the AES: resources, menus

; ---- (gem.s, __start) a5 = basepage, d7 = the end of the TPA before GEM
cpm_start:
        move.l  (sp)+,a4
        lea     app_ssp.l,sp            ; (a big enough one for the BDOS)
        move.l  a5,d0
        add.l   #$80,d0
        move.l  d0,_ad_ctai.l
        move.l  d7,old_tpa.l
        bsr     cl_init
        clr.w   tpa_pb.l
        bsr     tpa_call
        move.l  tpa_pb+6.l,a1           ; the pool, from the end of the TPA
        move.l  a1,a0
        sub.l   #AES_POOL,a0
        move.l  a0,tpa_pb+6.l
        bsr     cl_meminit
        move.w  #3,tpa_pb.l
        bsr     tpa_call
        jsr     _dos_gdrv.l             ; environment: PATH = the boot drive
        lea     env_buf.l,a0
        move.l  a0,_ad_envrn.l
        lea     env_path(pc),a1
.e      move.b  (a1)+,(a0)+
        bne.s   .e
        add.b   #'A',d0
        move.b  d0,-1(a0)
        move.b  #':',(a0)+
        move.b  #'\',(a0)+
        clr.w   cap_n.l
        moveq   #GK_MODE,d1             ; keys with scan codes
        moveq   #1,d2
        moveq   #B_GEMKEY,d0
        bsr     cl_bios
        lea     __bss+$90.l,sp
        jmp     (a4)

env_path:       dc.b    "PATH=",0
        even

tpa_call:
        move.l  #tpa_pb,d1
        moveq   #63,d0
        trap    #2
        rts

; ---- the end of GEM: all as it was, back to the CCP
cpm_end:
        lea     app_ssp.l,sp
        move.l  cl_hook.l,a0
        move.l  GH_END(a0),d0           ; the driver of the mouse
        beq.s   .noend
        move.w  #$2000,sr
        move.l  d0,a1
        jsr     (a1)
.noend  move.w  #$2700,sr
        move.l  cl_hook.l,a0
        moveq   #GH_SIZE/2-1,d0
.z      clr.w   (a0)+
        dbra    d0,.z
        tst.l   B_0322.l
        beq.s   .nv
        bsr     _givecpm
.nv     move.w  #$2000,sr
        moveq   #GK_MODE,d1
        moveq   #0,d2
        moveq   #B_GEMKEY,d0
        bsr     cl_bios
        moveq   #B_CFGSET,d0            ; the text screen again
        moveq   #1,d1
        bsr     cl_bios
        clr.w   tpa_pb.l
        bsr     tpa_call
        move.l  old_tpa.l,tpa_pb+6.l
        move.w  #3,tpa_pb.l
        bsr     tpa_call
        moveq   #0,d0
        trap    #2

; ---- trap #2 (interrupts are off)
_takecpm:
        move.l  #L_2102,d2
        bsr.s   L_vec
        move.l  d0,B_0322.l
        rts
_givecpm:
        move.l  B_0322.l,d2
        bsr.s   L_vec                   ; (this call still goes through the AES)
        clr.l   B_0322.l
        rts
L_vec:  moveq   #34,d1
        moveq   #B_SETEXC,d0
        bra     cl_bios
_retake:
        rts

; ---- console and program end
_takeerr:
        movem.l d0/a0,-(sp)
        move.l  cl_hook.l,a0
        move.l  #hk_conin,GH_CONIN(a0)
        move.l  #hk_const,GH_CONST(a0)
        move.l  #hk_conout,GH_CONOUT(a0)
        move.l  #hk_wboot,GH_WBOOT(a0)
        movem.l (sp)+,d0/a0
        rts
_giveerr:
        movem.l d0/a0,-(sp)
        move.l  cl_hook.l,a0
        clr.l   GH_CONIN(a0)
        clr.l   GH_CONST(a0)
        clr.l   GH_CONOUT(a0)
        movem.l (sp)+,d0/a0
        rts

hk_const:
        moveq   #0,d0
        rts

; text of the BDOS: kept, to know what it asks later
hk_conout:
        lea     cap_buf.l,a0
        move.w  cap_n.l,d0
        cmp.w   #CAP_LEN,d0
        bhs.s   .x
        move.b  d1,0(a0,d0.w)
        addq.w  #1,cap_n.l
.x      moveq   #0,d0
        rts

; is the string a1 in the text? Z = no; a0 = after it
cap_find:
        movem.l d0-d1/a1-a3,-(sp)
        lea     cap_buf.l,a2
        move.w  cap_n.l,d1
.n      subq.w  #1,d1
        bmi.s   .no
        move.l  a2,a0
        addq.l  #1,a2
        move.l  a1,a3
.c      move.b  (a3)+,d0
        beq.s   .yes
        cmp.b   (a0)+,d0
        beq.s   .c
        bra.s   .n
.no     moveq   #0,d0
        bra.s   .x
.yes    moveq   #1,d0
.x      movem.l (sp)+,d0-d1/a1-a3       ; (the flags stay)
        rts

; the BDOS waits for a key: is it "Abort, Retry or Continue"?
hk_conin:
        movem.l d1-d7/a0-a6,-(sp)
        lea     s_drive(pc),a1
        bsr     cap_find
        beq.s   .other
        moveq   #0,d1
        move.b  (a0),d1
        sub.b   #'A',d1
        moveq   #0,d2                   ; alert 0: it cannot be written
        lea     s_write(pc),a1
        bsr     cap_find
        bne.s   .go
        moveq   #1,d2                   ; alert 1: it does not answer
.go     clr.w   cap_n.l
        move.w  d1,-(sp)
        move.w  d2,-(sp)
        jsr     _eralert.l              ; 0 cancel, 1 retry
        addq.l  #4,sp
        tst.w   d0
        beq.s   .abort
        moveq   #'R',d0
        bra.s   .x
.other  lea     s_ronly(pc),a1          ; "file ... is read-only": abort
        bsr     cap_find
        beq.s   .key
        move.l  cl_hook.l,a0
        move.l  GH_CATCH(a0),d0
        beq.s   .abort
        move.l  d0,a0
        move.w  #2,10(a0)               ; (its cl_bad)
.abort  moveq   #'A',d0
.x      movem.l (sp)+,d1-d7/a0-a6
        rts
.key    moveq   #B_GEMKEY,d0            ; a program that reads a key
        moveq   #GK_GET,d1
        trap    #3
        and.l   #$FF,d0
        bne.s   .x
        moveq   #B_GEMKEY,d0
        moveq   #GK_IDLE,d1
        trap    #3
        bra.s   .key

s_drive:        dc.b    "error on drive ",0
s_write:        dc.b    "write error",0
s_change:       dc.b    "change error",0
s_ronly:        dc.b    "read-only",0
        even

; the end of a program, or of a call of the BDOS that was cancelled
hk_wboot:
        lea     s_change(pc),a1         ; writing to a read only disk: the BDOS
        bsr     cap_find                ; says this and does not ask
        sne     d1
        clr.w   cap_n.l
        move.l  cl_hook.l,a0
        move.l  GH_CATCH(a0),d0
        beq.s   .end
        clr.l   GH_CATCH(a0)            ; back to its cl_abort (cpmlib.s)
        move.l  d0,a0
        tst.b   d1
        beq.s   .ro
        move.w  #2,10(a0)
.ro
        tst.w   8(a0)
        beq.s   .user
        move.l  4(a0),sp
        move.l  (a0),a1
        jmp     (a1)
.user   move.l  4(a0),a1
        move.l  a1,usp
        lea     app_ssp.l,sp
        move.l  (a0),-(sp)
        clr.w   -(sp)
        rte
.end    move.l  ex_sp.l,d0
        beq     cpm_end                 ; (it was GEM itself)
        move.l  d0,sp
        bra     ex_end

; -----------------------------------------------------------------------------
; VOID dos_exec(LONG pcspec, WORD segenv, LONG pcmdln, ...): runs a program
; pcmdln: length and text. _DOS_ERR = 1 if it could not be loaded
; -----------------------------------------------------------------------------
_dos_exec:
        movem.l d2-d7/a2-a6,-(sp)       ; (44 bytes)
        move.l  48(sp),a0
        lea     ex_fcb.l,a1
        bsr     cl_parse
        bne     ex_nof
        move.l  a1,a0
        bsr     cl_login
        move.l  a0,d1
        moveq   #15,d0
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq     ex_nof
        clr.w   tpa_pb.l
        bsr     tpa_call
        lea     ex_lpb.l,a0
        move.l  #ex_fcb,(a0)
        move.l  tpa_pb+2.l,4(a0)
        move.l  tpa_pb+6.l,8(a0)
        clr.l   12(a0)
        clr.l   16(a0)
        clr.w   20(a0)
        move.l  a0,a1
        lea     ex_fcb.l,a0
        bsr     ex_isterm
        bne.s   .low
        move.w  #1,20(a1)
.low    move.l  a1,d1
        moveq   #59,d0
        bsr     cl_bdos
        tst.w   d0
        bne     ex_nom
        move.l  ex_lpb+12.l,a5          ; basepage
        lea     B_45D2.l,a0             ; the two FCB of the command line
        lea     $5C(a5),a1
        moveq   #8,d0
.f1     move.l  (a0)+,(a1)+
        dbra    d0,.f1
        lea     B_45F6.l,a0
        lea     $38(a5),a1
        moveq   #8,d0
.f2     move.l  (a0)+,(a1)+
        dbra    d0,.f2
        move.l  54(sp),a0               ; the command line
        lea     $80(a5),a1
        moveq   #0,d0
        move.b  (a0)+,d0
        cmp.w   #126,d0
        bls.s   .t0
        moveq   #126,d0
.t0     move.b  d0,(a1)+
        bra.s   .t2
.t1     move.b  (a0)+,(a1)+
.t2     dbra    d0,.t1
        clr.b   (a1)
        lea     $80(a5),a0
        move.l  a0,d1
        moveq   #26,d0
        bsr     cl_bdos
        moveq   #2,d0                   ; its memory in the pool has a mark
        move.l  d0,cl_tag.l
        jsr     _cli.l                   ; the stack for its AES calls
        movea.l _rlr.l,a0
        movea.l 8(a0),a0
        move.l  $3e(a0),_savsup.l
        lea     -$40(sp),a1
        move.l  a1,$3e(a0)
        jsr     _sti.l
        move.l  sp,ex_sp.l
        move.l  ex_lpb+16.l,a0          ; user stack: basepage, return
        tst.w   ex_lpb+20.l
        beq.s   .ust
        move.l  tpa_pb+2.l,a0           ; (TERM.APP: the bottom of the TPA)
        lea     1024(a0),a0
.ust
        move.l  a5,-(a0)
        move.l  #ex_ret,-(a0)
        move.l  a0,usp
        lea     app_ssp.l,sp
        move.l  8(a5),-(sp)
        clr.w   -(sp)
        rte
ex_ret: moveq   #0,d0
        trap    #2

ex_end: clr.l   ex_sp.l                 ; (from hk_wboot)
        jsr     _cli.l
        movea.l _rlr.l,a0
        movea.l 8(a0),a0
        clr.w   (a0)
        move.l  _savsup.l,$3e(a0)
        jsr     _sti.l
        moveq   #2,d0
        bsr     cl_freetag
        moveq   #1,d0
        move.l  d0,cl_tag.l
        clr.w   _DOS_ERR.l
        bra.s   ex_x
ex_nom: moveq   #8,d0
        bra.s   ex_err
ex_nof: moveq   #2,d0
ex_err: bsr     cl_err
ex_x:   movem.l (sp)+,d2-d7/a2-a6
        rts

; (trap #2) a GEM program that has been run in the terminal
cpm_nogem:
        move.w  #$2000,sr
        lea     s_nogem(pc),a0
        move.l  a0,d1
        moveq   #9,d0
        trap    #2
        moveq   #0,d0
        trap    #2
s_nogem:        dc.b    13,10,"This program needs GEM: open it from the Desktop.",13,10,"$"
        even

; is the FCB a0 that of TERM.APP? Z = yes. It goes to the top of the TPA and
; stays there while the CP/M programs run below
ex_isterm:
        movem.l a0-a1,-(sp)
        lea     s_tfcb(pc),a1
        addq.l  #1,a0
        moveq   #10,d0
.c      cmpm.b  (a0)+,(a1)+
        dbne    d0,.c
        movem.l (sp)+,a0-a1
        rts
s_tfcb: dc.b    "TERM    APP"
        even

; bell
_chrout:
        moveq   #GK_BELL,d1
        moveq   #B_GEMKEY,d0
        bra     cl_bios

_isdrive:
        jsr     _dos_gdrv.l
        move.w  d0,-(sp)
        jsr     _dos_sdrv.l
        addq.l  #2,sp
        rts

; (sh_write) a program that is not of GEM: TERM.APP runs it, with the CCP.
; "PROG.68K" "args" -> "TERM.APP" "PROG.68K args"
cpm_term:
        movem.l d0-d2/a0-a2,-(sp)
        lea     term_buf.l,a2
        move.l  _ad_shcm.l,a0
        moveq   #0,d0                   ; length
        tst.b   (a0)
        beq.s   .none
        move.b  #' ',(a2)+
        moveq   #1,d0
        cmp.b   #':',1(a0)              ; no drive: the one of GEM
        beq.s   .c
        move.b  env_buf+5.l,(a2)+
        move.b  #':',(a2)+
        moveq   #3,d0
.c      move.b  (a0)+,d1
        beq.s   .t
        move.b  d1,(a2)+
        addq.w  #1,d0
        cmp.w   #60,d0
        blo.s   .c
.t      move.l  _ad_shta.l,a0
        moveq   #0,d2
        move.b  (a0)+,d2
        beq.s   .none
        move.b  #' ',(a2)+
        addq.w  #1,d0
.a      subq.w  #1,d2
        bmi.s   .none
        cmp.w   #120,d0
        bhs.s   .none
        move.b  (a0)+,(a2)+
        addq.w  #1,d0
        bra.s   .a
.none   move.l  _ad_shta.l,a0
        move.b  d0,(a0)+
        lea     term_buf.l,a2
        bra.s   .e
.w      move.b  (a2)+,(a0)+
.e      dbra    d0,.w
        clr.b   (a0)
        move.l  _ad_shcm.l,a0
        move.b  env_buf+5.l,(a0)+       ; from the drive of GEM ("PATH=B:\")
        lea     s_term(pc),a2
.n      move.b  (a2)+,(a0)+
        bne.s   .n
        movem.l (sp)+,d0-d2/a0-a2
        rts
s_term: dc.b    ":\TERM.APP",0
        even
