; SPDX-License-Identifier: GPL-2.0-or-later
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; cpmlib.s - files, disks and memory for the GEM programs, on the CP/M-68K BDOS
;
; The dos_* functions of the DRI library with the same arguments and results
; (WORD = 2 bytes, LONG and pointers = 4, on the stack, result in d0), written
; directly on the BDOS: file control blocks, 128 byte records, the directory.
; It is linked into every program that needs it: AES, Desktop, applications
; and the GSX driver. Registers d2-d7/a2-a6 are kept.
;
; The names are "B:NAME.EXT"; "B:\NAME.EXT" is the same (CP/M has no folders,
; the root directory is the only one). Errors: _DOS_ERR = 1 and the reason in
; _DOS_AX (numbers of the DRI library):
;   2 no such file  5 cannot be done  8 no memory  15 disk error  18 no more
;
; CP/M keeps the size of a file in records: the last one is filled with ^Z.
;
; A disk error that the user cancels makes the BDOS end the program (warm
; boot). While GEM runs the AES gets it, and it comes back to cl_abort here
; (gh_catch, see gem.s in the BIOS): the call ends with error 15.
;
; Who includes this defines CLV (address of CL_SIZE bytes of zeroed memory)
; and CL_SUPER if it runs in supervisor mode with small stacks.
; =============================================================================

        include "cpmdefs.inc"

CL_NH           equ     6               ; files open at the same time
CL_ND           equ     256             ; directory entries
CL_STK          equ     3072            ; stack for the BDOS (supervisor)

; an open file
FH_USED         equ     0
FH_WR           equ     1               ; written
FH_DIRTY        equ     2               ; the record in the buffer has changes
FH_POS          equ     4
FH_SIZE         equ     8
FH_REC          equ     12              ; record in the buffer (-1 none)
FH_FCB          equ     16              ; 36 bytes
FH_BUF          equ     52
FH_LEN          equ     180

                rsset   CLV
cl_hook         rs.l    1               ; hook block of the BIOS (0: ask)
cl_rec          rs.l    2               ; what gh_catch points to: pc, sp
cl_mode         rs.w    1               ;   and 1 if supervisor
cl_bad          rs.w    1               ;   the last BDOS call was cancelled: 1,
;                                          or 2 (by the AES): it is read-only
cl_sp           rs.l    1
cl_when         rs.l    1               ; tick of the last disk access
cl_mem          rs.l    1               ; memory: start and end
cl_memend       rs.l    1
cl_tag          rs.l    1               ; mark of the new blocks
cl_dta          rs.l    1
cl_nent         rs.w    1               ; directory: entries, next, attributes
cl_ent          rs.w    1
cl_attr         rs.w    1
                rs.w    1
cl_bp           rs.w    6               ; BIOS parameter block
cl_fcb          rs.b    36
cl_fcb2         rs.b    36
cl_pat          rs.b    12
cl_dma          rs.b    128
cl_fh           rs.b    CL_NH*FH_LEN
cl_dir          rs.b    CL_ND*16        ; name (11), attributes, size
                ifd     CL_SUPER
cl_stk          rs.b    CL_STK
cl_stkend       rs.b    0
                endc
CL_END          rs.b    0
CL_SIZE         equ     CL_END-CLV

; ---- BDOS function d0, parameter d1 -> d0. Everything else is kept
cl_bdos:
        movem.l d1-d7/a0-a6,-(sp)
        clr.w   cl_bad.l
        tst.l   cl_hook.l
        bne.s   .have
        bsr     cl_init
.have
                ifd     CL_SUPER
        move.l  sp,cl_sp.l
        lea     cl_stkend.l,sp
        move.w  #1,cl_mode.l
                endc
        lea     cl_rec.l,a1
        lea     cl_abort(pc),a0
        move.l  a0,(a1)
        move.l  sp,4(a1)
        move.l  cl_hook.l,a0
        move.l  a1,GH_CATCH(a0)
        trap    #2
        move.l  cl_hook.l,a0
        clr.l   GH_CATCH(a0)
cl_back:
                ifd     CL_SUPER
        move.l  cl_sp.l,sp
                endc
        movem.l (sp)+,d1-d7/a0-a6
        rts
cl_abort:                               ; (from the AES: sp as above)
        tst.w   cl_bad.l
        bne.s   .set
        move.w  #1,cl_bad.l
.set    moveq   #-1,d0
        bra.s   cl_back

; ---- BIOS function d0, parameters d1, d2 (through BDOS 50) -> d0
cl_bios:
        movem.l d1/a0,-(sp)
        lea     cl_bp.l,a0
        move.w  d0,(a0)
        move.l  d1,2(a0)
        move.l  d2,6(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        movem.l (sp)+,d1/a0
        rts

cl_init:
        movem.l d0-d2,-(sp)
        moveq   #B_GEMHOOK,d0
        bsr     cl_bios
        move.l  d0,cl_hook.l
        movem.l (sp)+,d0-d2
        rts

; ---- 50 Hz counter -> d0
_dos_ticks:
cl_ticks:
        movem.l d1-d2,-(sp)
        moveq   #B_GEMKEY,d0
        moveq   #GK_TICKS,d1
        bsr     cl_bios
        movem.l (sp)+,d1-d2
        rts

; ---- a disk may have been changed: if nothing has been read for a while and
; no file is open, forget the drive of the FCB a0 (it is logged in again)
cl_login:
        movem.l d0-d2/a0-a1,-(sp)
        lea     cl_fh.l,a1
        moveq   #CL_NH-1,d2
.f      tst.b   (a1)
        bne.s   .x
        lea     FH_LEN(a1),a1
        dbra    d2,.f
        bsr     cl_ticks
        move.l  d0,d1
        sub.l   cl_when.l,d1
        move.l  d0,cl_when.l
        cmp.l   #100,d1                 ; 2 seconds
        blo.s   .x
        bsr     cl_drive
        moveq   #1,d1
        lsl.w   d0,d1
        moveq   #37,d0                  ; reset drive
        bsr     cl_bdos
.x      movem.l (sp)+,d0-d2/a0-a1
        rts

; drive (0 = A:) of the FCB a0 -> d0
cl_drive:
        moveq   #0,d0
        move.b  (a0),d0
        beq.s   .cur
        subq.w  #1,d0
        rts
.cur    moveq   #25,d0
        bsr     cl_bdos
        and.l   #15,d0
        rts

; ---- name a0 -> FCB a1 (36 bytes). d0 = 0, or 2 if it is not a file name
cl_parse:
        movem.l d1-d3/a0-a3,-(sp)
        move.l  a1,a2
        moveq   #8,d0
.z      clr.l   (a2)+
        dbra    d0,.z
        lea     1(a1),a2
        moveq   #10,d0
.b      move.b  #' ',(a2)+
        dbra    d0,.b
        moveq   #0,d0
        move.b  (a0),d0                 ; drive
        beq     .bad
        cmp.b   #':',1(a0)
        bne.s   .nod
        and.w   #$1F,d0
        move.b  d0,(a1)
        addq.l  #2,a0
.nod    move.l  a0,a3                   ; after the last "\"
.l      move.b  (a3)+,d0
        beq.s   .n
        cmp.b   #'\',d0
        bne.s   .l
        move.l  a3,a0
        bra.s   .l
.n      lea     1(a1),a2
        moveq   #7,d2
        moveq   #0,d3                   ; characters seen
.c      move.b  (a0)+,d0
        beq.s   .end
        cmp.b   #' ',d0
        beq.s   .c
        cmp.b   #'.',d0
        bne.s   .star
        lea     9(a1),a2
        moveq   #2,d2
        bra.s   .c
.star   cmp.b   #'*',d0
        bne.s   .up
        moveq   #1,d3
.sl     tst.w   d2
        bmi.s   .c
        move.b  #'?',(a2)+
        subq.w  #1,d2
        bra.s   .sl
.up     cmp.b   #'a',d0
        blo.s   .put
        cmp.b   #'z',d0
        bhi.s   .put
        sub.b   #32,d0
.put    moveq   #1,d3
        tst.w   d2
        bmi.s   .c                      ; too long: cut
        move.b  d0,(a2)+
        subq.w  #1,d2
        bra.s   .c
.end    moveq   #0,d0
        tst.w   d3
        bne.s   .x
.bad    moveq   #2,d0
.x      movem.l (sp)+,d1-d3/a0-a3
        tst.w   d0
        rts

; ---- results: d0 = value, no error / error number
cl_ok:  clr.w   _DOS_ERR.l
        rts
cl_err: move.w  #1,_DOS_ERR.l
        move.w  d0,_DOS_AX.l
        rts
; error d0, unless the call was cancelled (15, or 5 if it is read-only)
cl_errc:
        tst.w   cl_bad.l
        beq.s   cl_err
        moveq   #15,d0
        cmp.w   #2,cl_bad.l
        bne.s   cl_err
        moveq   #5,d0
        bra.s   cl_err

; name at 4(sp) of the caller's caller -> cl_fcb, a0 = it; Z if it is good
cl_name:
        clr.w   cl_bad.l
        lea     cl_fcb.l,a1
        bsr     cl_parse
        move.l  a1,a0
        tst.w   d0
        bne.s   .x
        bsr     cl_login
        moveq   #0,d0
.x      rts

; =============================================================================
; files
; =============================================================================
; handle d0 -> a2 = its FH, Z clear; Z set if it is not one
cl_handle:
        subq.w  #1,d0
        cmp.w   #CL_NH,d0
        bhs.s   .no
        mulu    #FH_LEN,d0
        lea     cl_fh.l,a2
        add.l   d0,a2
        tst.b   (a2)
        rts
.no     moveq   #0,d0
        rts

; a free one -> a2, d3 = handle; Z set if there is none
cl_new: lea     cl_fh.l,a2
        moveq   #1,d3
.l      tst.b   (a2)
        beq.s   .got
        lea     FH_LEN(a2),a2
        addq.w  #1,d3
        cmp.w   #CL_NH,d3
        bls.s   .l
        moveq   #0,d0
        rts
.got    move.l  a2,a0
        moveq   #FH_LEN/4-1,d0
.z      clr.l   (a0)+
        dbra    d0,.z
        moveq   #-1,d0
        move.l  d0,FH_REC(a2)
        move.l  a1,-(sp)
        lea     cl_fcb.l,a0
        lea     FH_FCB(a2),a1
        moveq   #8,d0
.c      move.l  (a0)+,(a1)+
        dbra    d0,.c
        move.l  (sp)+,a1
        moveq   #1,d0
        rts

; WORD dos_open(LONG pname, WORD access)
_dos_open:
        move.l  4(sp),a0
        movem.l d2-d3/a2,-(sp)
        bsr     cl_name
        bne.s   .nof
        bsr     cl_new
        beq.s   .no
        lea     FH_FCB(a2),a0
        move.l  a0,d1
        moveq   #15,d0                  ; open
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .nof
        moveq   #35,d0                  ; size -> random record
        bsr     cl_bdos
        move.l  FH_FCB+32(a2),d0
        and.l   #$FFFFFF,d0
        lsl.l   #7,d0
        move.l  d0,FH_SIZE(a2)
        clr.b   FH_FCB+32(a2)
        st      (a2)
        move.w  d3,d0
        ext.l   d0
        bsr     cl_ok
        bra.s   .x
.no     moveq   #4,d0
        bra.s   .e
.nof    moveq   #2,d0
.e      bsr     cl_errc
        moveq   #0,d0
.x      movem.l (sp)+,d2-d3/a2
        rts

; WORD dos_create(LONG pname, WORD attr): a new empty file
_dos_create:
        move.l  4(sp),a0
        movem.l d2-d3/a2,-(sp)
        bsr     cl_name
        bne.s   .bad
        bsr     cl_new
        beq.s   .bad
        lea     cl_fcb.l,a0
        move.l  a0,d1
        moveq   #19,d0                  ; delete
        bsr     cl_bdos
        tst.w   cl_bad.l
        bne.s   .bad
        lea     FH_FCB(a2),a0
        move.l  a0,d1
        moveq   #22,d0                  ; make
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .bad
        st      (a2)
        st      FH_WR(a2)
        move.w  d3,d0
        ext.l   d0
        bsr     cl_ok
        bra.s   .x
.bad    moveq   #5,d0
        bsr     cl_errc
        moveq   #-1,d0
.x      movem.l (sp)+,d2-d3/a2
        rts

; record d0 in the FCB of a2, d1 = its FCB
cl_setrec:
        move.l  d0,FH_FCB+32(a2)
        lea     FH_FCB(a2),a0
        move.l  a0,d1
        rts

; write the buffer of a2 if it has changes; d0 = 0 if all is well
cl_sync:
        moveq   #0,d0
        tst.b   FH_DIRTY(a2)
        beq.s   .x
        clr.b   FH_DIRTY(a2)
        lea     FH_BUF(a2),a0
        move.l  FH_REC(a2),d0
        bsr.s   cl_wrec
.x      rts

; write record d0 from a0 / read it. d0 = 0 if all is well
cl_wrec:
        move.w  #34,-(sp)
        bra.s   cl_rw
cl_rrec:
        move.w  #33,-(sp)
cl_rw:  movem.l d0/a0,-(sp)
        move.l  a0,d1
        moveq   #26,d0                  ; DMA address
        bsr     cl_bdos
        movem.l (sp)+,d0/a0
        bsr     cl_setrec
        move.w  (sp)+,d0
        bsr     cl_bdos
        tst.w   cl_bad.l
        bne.s   .bad
        and.l   #$FF,d0
        rts
.bad    moveq   #-1,d0
        rts

; get record d2 of a2 into its buffer (one after the end: ^Z)
cl_getrec:
        cmp.l   FH_REC(a2),d2
        beq.s   .ok
        bsr     cl_sync
        bne.s   .x
        move.l  d2,FH_REC(a2)
        lea     FH_BUF(a2),a0
        moveq   #31,d0
.z      move.l  #$1A1A1A1A,(a0)+
        dbra    d0,.z
        move.l  d2,d0
        lsl.l   #7,d0
        cmp.l   FH_SIZE(a2),d0
        bhs.s   .ok
        lea     FH_BUF(a2),a0
        move.l  d2,d0
        bsr     cl_rrec
        beq.s   .ok
        bpl.s   .ok                     ; (a hole in the file)
        moveq   #-1,d0
        move.l  d0,FH_REC(a2)
        rts
.ok     moveq   #0,d0
.x      rts

; LONG dos_read(WORD handle, WORD cnt, LONG pbuffer): bytes read
_dos_read:
        moveq   #0,d1
        bra.s   cl_io
; LONG dos_write(WORD handle, WORD cnt, LONG pbuffer): bytes written
_dos_write:
        moveq   #1,d1
cl_io:  move.l  8(sp),a1                ; buffer
        moveq   #0,d0
        move.w  6(sp),d0                ; bytes
        movem.l d2-d7/a2-a3,-(sp)
        move.l  a1,a3
        move.l  d0,d4
        move.w  d1,d5                   ; 0 read, 1 write
        moveq   #0,d6                   ; done
        move.w  36(sp),d0
        bsr     cl_handle
        beq     .bad
        tst.w   d5
        bne.s   .w0
        move.l  FH_SIZE(a2),d0          ; no more than there is
        sub.l   FH_POS(a2),d0
        bpl.s   .r1
        moveq   #0,d0
.r1     cmp.l   d0,d4
        bls.s   .loop
        move.l  d0,d4
        bra.s   .loop
.w0     st      FH_WR(a2)
.loop   tst.l   d4
        beq     .done
        move.l  FH_POS(a2),d2
        moveq   #127,d3
        and.l   d2,d3                   ; offset in the record
        lsr.l   #7,d2                   ; record
        tst.w   d3                      ; a whole record, to an even address:
        bne.s   .part                   ; without the buffer
        cmp.l   #128,d4
        blo.s   .part
        move.w  a3,d0
        btst    #0,d0
        bne.s   .part
        cmp.l   FH_REC(a2),d2
        bne.s   .dir
        tst.w   d5                      ; it is in the buffer: use it
        beq.s   .part
        moveq   #-1,d0                  ; (written over)
        move.l  d0,FH_REC(a2)
        clr.b   FH_DIRTY(a2)
.dir    move.l  a3,a0
        move.l  d2,d0
        tst.w   d5
        bne.s   .dw
        bsr     cl_rrec
        bmi     .fail
        bra.s   .d2
.dw     bsr     cl_wrec
        bne     .fail
.d2     move.l  #128,d7
        bra.s   .adv
.part   bsr     cl_getrec
        bne.s   .fail
        move.l  #128,d7
        sub.l   d3,d7                   ; bytes in this record
        cmp.l   d4,d7
        bls.s   .p1
        move.l  d4,d7
.p1     lea     FH_BUF(a2),a0
        add.l   d3,a0
        move.l  a3,a1
        move.w  d7,d0
        subq.w  #1,d0
        tst.w   d5
        bne.s   .pw
.pr     move.b  (a0)+,(a1)+
        dbra    d0,.pr
        bra.s   .adv
.pw     move.b  (a1)+,(a0)+
        dbra    d0,.pw
        st      FH_DIRTY(a2)
.adv    add.l   d7,a3
        add.l   d7,d6
        sub.l   d7,d4
        add.l   d7,FH_POS(a2)
        move.l  FH_POS(a2),d0
        cmp.l   FH_SIZE(a2),d0
        bls     .loop
        move.l  d0,FH_SIZE(a2)
        bra     .loop
.done   move.l  d6,d0
        bsr     cl_ok
        bra.s   .x
.bad    moveq   #6,d0
        bsr     cl_err
        moveq   #-1,d0
        bra.s   .x
.fail   moveq   #5,d0                   ; disk full, or cancelled
        bsr     cl_errc
        move.l  d6,d0
.x      movem.l (sp)+,d2-d7/a2-a3
        rts

; WORD dos_close(WORD handle)
_dos_close:
        move.w  4(sp),d0
        move.l  a2,-(sp)
        bsr     cl_handle
        beq.s   .bad
        clr.b   (a2)
        bsr     cl_sync
        move.w  d0,-(sp)
        lea     FH_FCB(a2),a0
        clr.b   32(a0)
        move.l  a0,d1
        moveq   #16,d0                  ; close
        bsr     cl_bdos
        tst.b   FH_WR(a2)
        beq.s   .nw
        moveq   #48,d0                  ; write the buffers of the BIOS
        bsr     cl_bdos
.nw     tst.w   (sp)+
        bne.s   .bad
        moveq   #0,d0
        bsr     cl_ok
        bra.s   .x
.bad    moveq   #6,d0
        bsr     cl_errc
        moveq   #-1,d0
.x      move.l  (sp)+,a2
        rts

; LONG dos_lseek(WORD handle, WORD smode, LONG sofst): new position
_dos_lseek:
        move.w  4(sp),d0
        move.l  a2,-(sp)
        bsr     cl_handle
        beq.s   .bad
        move.l  12(sp),d0
        move.w  10(sp),d1
        beq.s   .set
        subq.w  #1,d1
        beq.s   .cur
        add.l   FH_SIZE(a2),d0
        bra.s   .set
.cur    add.l   FH_POS(a2),d0
.set    tst.l   d0
        bmi.s   .bad
        move.l  d0,FH_POS(a2)
        bsr     cl_ok
        bra.s   .x
.bad    moveq   #6,d0
        bsr     cl_err
        moveq   #-1,d0
.x      move.l  (sp)+,a2
        rts

; WORD dos_delete(LONG pname)
_dos_delete:
        move.l  4(sp),a0
        bsr     cl_name
        bne.s   .no
        move.l  a0,d1
        moveq   #19,d0
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .no
        moveq   #0,d0
        bra     cl_ok
.no     moveq   #2,d0
        bsr     cl_errc
        moveq   #-1,d0
        rts

; WORD dos_rename(LONG poname, LONG pnname)
_dos_rename:
        move.l  8(sp),a0
        move.l  4(sp),-(sp)
        bsr     cl_name
        bne.s   .no
        lea     cl_dma.l,a1             ; is the new name free?
        move.l  a1,d1
        moveq   #26,d0
        bsr     cl_bdos
        move.l  a0,d1
        moveq   #17,d0
        bsr     cl_bdos
        tst.w   cl_bad.l
        bne.s   .no
        cmp.b   #$FF,d0
        bne.s   .no
        lea     cl_fcb2.l,a1
        move.l  (sp),a0
        bsr     cl_parse
        bne.s   .no
        lea     cl_fcb+1.l,a0
        lea     17(a1),a1
        moveq   #10,d0
.c      move.b  (a0)+,(a1)+
        dbra    d0,.c
        move.l  #cl_fcb2,d1
        moveq   #23,d0
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .no
        addq.l  #4,sp
        moveq   #0,d0
        bra     cl_ok
.no     addq.l  #4,sp
        moveq   #5,d0
        bsr     cl_errc
        moveq   #-1,d0
        rts

; WORD dos_chmod(LONG pname, WORD func, WORD attr): func 0 = get, 1 = set.
; bit 0 read only (T1'), bit 1 hidden (T2': system files)
_dos_chmod:
        move.l  4(sp),a0
        bsr     cl_name
        bne.s   .no
        tst.w   8(sp)
        bne.s   .set
        move.l  a0,-(sp)
        lea     cl_dma.l,a1
        move.l  a1,d1
        moveq   #26,d0
        bsr     cl_bdos
        move.l  (sp)+,d1
        moveq   #17,d0
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .no
        and.w   #3,d0
        lsl.w   #5,d0
        lea     0(a1,d0.w),a0
        bsr.s   cl_getat
        bra     cl_ok
.set    move.w  10(sp),d0
        btst    #0,d0
        beq.s   .a
        bset    #7,9(a0)
.a      btst    #1,d0
        beq.s   .b
        bset    #7,10(a0)
.b      move.l  a0,d1
        moveq   #30,d0
        bsr     cl_bdos
        cmp.b   #$FF,d0
        beq.s   .no
        moveq   #0,d0
        move.w  10(sp),d0
        bra     cl_ok
.no     moveq   #2,d0
        bsr     cl_errc
        moveq   #-1,d0
        rts
; attributes of the directory entry a0 -> d0
cl_getat:
        moveq   #0,d0
        tst.b   9(a0)
        bpl.s   .1
        moveq   #1,d0
.1      tst.b   10(a0)
        bpl.s   .2
        addq.w  #2,d0
.2      rts

; CP/M 1.3 has no dates in the directory
_dos_setdt:
        moveq   #0,d0
        bra     cl_ok

; =============================================================================
; directory
; =============================================================================
_dos_sdta:
        move.l  4(sp),cl_dta.l
        moveq   #0,d0
        bra     cl_ok

; WORD dos_sfirst(LONG pspec, WORD attr): 1 = there is one, in the DTA:
; 21 attributes, 22 time, 24 date, 26 size, 30 name. All the directory is
; read here (cl_dir), to add up the extents of each file
_dos_sfirst:
        move.l  4(sp),a0
        move.w  8(sp),d0
        movem.l d2-d7/a2-a4,-(sp)
        move.w  d0,cl_attr.l
        clr.w   cl_nent.l
        clr.w   cl_ent.l
        cmp.w   #8,d0                   ; the label of the disk: no
        beq     .none
        bsr     cl_name
        bne     .none
        move.b  #'?',12(a0)             ; all the extents
        lea     cl_dma.l,a3
        move.l  a3,d1
        moveq   #26,d0
        bsr     cl_bdos
        lea     cl_fcb.l,a2
        moveq   #17,d7                  ; first, then next (18)
.l      move.l  a2,d1
        move.w  d7,d0
        bsr     cl_bdos
        moveq   #18,d7
        tst.w   cl_bad.l
        bne     .dead
        cmp.b   #$FF,d0
        beq     .end
        and.w   #3,d0
        lsl.w   #5,d0
        lea     0(a3,d0.w),a4           ; the entry
        moveq   #31,d6                  ; size up to here
        and.b   12(a4),d6
        moveq   #63,d0
        and.b   14(a4),d0
        lsl.w   #5,d0
        add.w   d0,d6
        ext.l   d6
        lsl.l   #7,d6                   ; records
        moveq   #0,d0
        move.b  15(a4),d0
        add.l   d0,d6
        lsl.l   #7,d6
        lea     cl_dir.l,a1             ; already there?
        move.w  cl_nent.l,d5
        bra.s   .fe
.fl     lea     1(a4),a0
        moveq   #10,d4
        move.l  a1,d3
.fc     move.b  (a0)+,d0
        and.b   #$7F,d0
        cmp.b   (a1)+,d0
        dbne    d4,.fc
        move.l  d3,a1
        beq.s   .same
        lea     16(a1),a1
.fe     dbra    d5,.fl
        cmp.w   #CL_ND,cl_nent.l
        bhs     .l
        addq.w  #1,cl_nent.l
        move.l  a1,d3
        lea     1(a4),a0
        moveq   #10,d4
.cp     move.b  (a0)+,d0
        and.b   #$7F,d0
        move.b  d0,(a1)+
        dbra    d4,.cp
        move.l  a4,a0
        bsr     cl_getat
        move.b  d0,(a1)
        move.l  d3,a1
        clr.l   12(a1)
.same   cmp.l   12(a1),d6
        bls     .l
        move.l  d6,12(a1)
        bra     .l
.end    movem.l (sp)+,d2-d7/a2-a4
        bsr.s   _dos_snext
        tst.w   d0
        bne.s   .y
        move.w  #2,_DOS_AX.l            ; (nothing at all: no such file)
.y      rts
.dead   clr.w   cl_nent.l
        moveq   #15,d0
        bra.s   .e
.none   moveq   #2,d0
.e      bsr     cl_err
        moveq   #0,d0
        movem.l (sp)+,d2-d7/a2-a4
        rts

; WORD dos_snext()
_dos_snext:
        movem.l d2/a2,-(sp)
.l      move.w  cl_ent.l,d0
        cmp.w   cl_nent.l,d0
        bhs.s   .no
        addq.w  #1,cl_ent.l
        lsl.w   #4,d0
        lea     cl_dir.l,a0
        add.w   d0,a0
        move.b  11(a0),d0
        btst    #1,d0                   ; hidden: only if asked for
        beq.s   .ok
        btst    #1,cl_attr+1.l
        beq.s   .l
.ok     move.l  cl_dta.l,a2
        move.b  d0,21(a2)
        clr.l   22(a2)
        move.l  12(a0),26(a2)
        lea     30(a2),a1
        moveq   #7,d2
        move.l  a0,a2
        bsr.s   .part
        lea     8(a0),a2
        cmp.b   #' ',(a2)
        beq.s   .z
        move.b  #'.',(a1)+
        moveq   #2,d2
        bsr.s   .part
.z      clr.b   (a1)
        moveq   #1,d0
        bsr     cl_ok
        bra.s   .x
.no     moveq   #18,d0
        bsr     cl_err
        moveq   #0,d0
.x      movem.l (sp)+,d2/a2
        rts
.part   move.b  (a2)+,d0
        cmp.b   #' ',d0
        beq.s   .px
        move.b  d0,(a1)+
        dbra    d2,.part
.px     rts

; =============================================================================
; drives
; =============================================================================
_dos_gdrv:
        moveq   #25,d0
        bsr     cl_bdos
        and.l   #15,d0
        bra     cl_ok

; WORD dos_sdrv(WORD newdrv): the drives there are, one bit each
_dos_sdrv:
        moveq   #25,d0
        bsr     cl_bdos
        moveq   #0,d1
        move.w  4(sp),d1
        cmp.w   d0,d1
        beq.s   .x
        cmp.w   #NDRIVES,d1
        bhs.s   .x
        moveq   #14,d0
        bsr     cl_bdos
.x      moveq   #(1<<NDRIVES)-1,d0
        bra     cl_ok

; the root directory is the only one
_dos_gdir:
        move.l  6(sp),a0
        clr.b   (a0)
        moveq   #0,d0
        bra     cl_ok
_dos_chdir:
        moveq   #0,d0
        bra     cl_ok
_dos_mkdir:
_dos_rmdir:
        moveq   #5,d0
        bsr     cl_err
        moveq   #0,d0
        rts

; WORD dos_label(BYTE drive, LONG plabel): none
_dos_label:
        moveq   #0,d0
        bra     cl_ok

; WORD dos_space(WORD drv, LONG *ptotal, LONG *pavail): drv 1 = A:, 0 = current
_dos_space:
        movem.l d2-d4,-(sp)
        moveq   #25,d0
        bsr     cl_bdos
        move.w  d0,d3                   ; the current one
        move.w  16(sp),d4
        subq.w  #1,d4
        bpl.s   .1
        move.w  d3,d4
.1      moveq   #0,d1
        move.w  d4,d1
        moveq   #14,d0
        bsr     cl_bdos
        move.l  #cl_dma,d1
        moveq   #26,d0
        bsr     cl_bdos
        moveq   #0,d1
        move.w  d4,d1
        moveq   #46,d0                  ; free records -> DMA
        clr.l   cl_dma.l
        bsr     cl_bdos
        move.l  cl_dma.l,d2
        lsl.l   #7,d2
        move.l  22(sp),a0
        move.l  d2,(a0)
        move.l  #cl_dma,d1
        moveq   #31,d0                  ; disk parameter block
        clr.l   cl_dma.l
        clr.w   cl_dma+6.l
        bsr     cl_bdos
        moveq   #0,d0
        move.w  cl_dma+6.l,d0           ; last block
        addq.l  #1,d0
        moveq   #7,d1
        add.b   cl_dma+2.l,d1           ; block shift
        lsl.l   d1,d0
        move.l  18(sp),a0
        move.l  d0,(a0)
        moveq   #0,d1
        move.w  d3,d1
        moveq   #14,d0
        bsr     cl_bdos
        moveq   #1,d0
        bsr     cl_ok
        movem.l (sp)+,d2-d4
        rts

; =============================================================================
; memory: from cl_mem to cl_memend, blocks one after another:
; length.l (with these 8 bytes), mark.l (0 = free)
; =============================================================================
; a0 = start, a1 = end
cl_meminit:
        move.l  a0,d0
        addq.l  #3,d0
        and.l   #-4,d0
        move.l  d0,a0
        move.l  a1,d1
        and.l   #-4,d1
        sub.l   d0,d1
        cmp.l   #64,d1
        blt.s   .no
        move.l  d1,(a0)
        clr.l   4(a0)
        move.l  a0,cl_mem.l
        add.l   d1,a0
        move.l  a0,cl_memend.l
        moveq   #1,d0
        move.l  d0,cl_tag.l
        rts
.no     clr.l   cl_mem.l
        clr.l   cl_memend.l
        rts

; join the free blocks; d0 = length of the biggest (without its header), a0 = it
cl_join:
        movem.l d1-d2/a1,-(sp)
        moveq   #0,d0
        sub.l   a1,a1
        move.l  cl_mem.l,a0
.l      cmp.l   cl_memend.l,a0
        bhs.s   .x
        move.l  (a0),d1
        tst.l   4(a0)
        bne.s   .n
.j      lea     0(a0,d1.l),a1
        cmp.l   cl_memend.l,a1
        bhs.s   .m
        tst.l   4(a1)
        bne.s   .m
        add.l   (a1),d1
        move.l  d1,(a0)
        bra.s   .j
.m      cmp.l   d0,d1
        bls.s   .n
        move.l  d1,d0
        move.l  a0,d2
.n      add.l   d1,a0
        bra.s   .l
.x      tst.l   d0
        beq.s   .z
        move.l  d2,a0
        subq.l  #8,d0
.z      movem.l (sp)+,d1-d2/a1
        rts

_dos_avail:
        bsr.s   cl_join
        bra     cl_ok

; LONG dos_alloc(LONG nbytes): from the start of the biggest free block
_dos_alloc:
        bsr.s   cl_join
        move.l  4(sp),d1
        ble.s   .no
        addq.l  #3,d1
        and.l   #-4,d1
        cmp.l   d0,d1
        bhi.s   .no
        move.l  cl_tag.l,4(a0)
        sub.l   d1,d0                   ; the rest: another block
        cmp.l   #16,d0
        blo.s   .all
        addq.l  #8,d1
        move.l  d1,(a0)
        lea     0(a0,d1.l),a1
        move.l  d0,(a1)
        clr.l   4(a1)
.all    move.l  a0,d0
        addq.l  #8,d0
        bra     cl_ok
.no     moveq   #8,d0
        bsr     cl_err
        moveq   #0,d0
        rts

; WORD dos_free(LONG maddr)
_dos_free:
        move.l  4(sp),d0
        beq.s   .x
        move.l  d0,a0
        clr.l   -4(a0)
.x      moveq   #0,d0
        bra     cl_ok

; free all the blocks with the mark d0
cl_freetag:
        move.l  cl_mem.l,a0
.l      cmp.l   cl_memend.l,a0
        bhs.s   .x
        cmp.l   4(a0),d0
        bne.s   .n
        clr.l   4(a0)
.n      add.l   (a0),a0
        bra.s   .l
.x      rts
