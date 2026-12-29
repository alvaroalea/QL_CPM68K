; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; qlfmt.s - QLFMT.68K: prepare a CP/M disk on the QL (CP/M-68K command file)
;
;   QLFMT B:      format every track (80 cyl, 2 sides, 9x512) and initialise
;   QLFMT B: /Q   only write an empty CP/M directory (quick), e.g. on a disk
;                 already formatted with FORMAT flp2_ under QDOS
;
; Uses the QL BIOS extension functions 30 (format) and 31 (init directory)
; through BDOS 50 (direct BIOS call). Position independent code, written
; as a relocatable command file with an all zero relocation table.
; =============================================================================

        org     0
        dc.w    $601A                   ; contiguous command file
        dc.l    text_end-text           ; text size
        dc.l    0,0,0,0,0               ; data, bss, symbols, -, entry
        dc.w    0                       ; relocation info follows

text:   move.l  4(sp),a5                ; base page
        lea     $80(a5),a0              ; command tail: look for /Q
        moveq   #0,d0
        move.b  (a0)+,d0
        moveq   #30,d6                  ; full format
        bra.s   .te
.tl     cmp.b   #'/',(a0)+
        bne.s   .te
        move.b  (a0),d1
        or.b    #$20,d1
        cmp.b   #'q',d1
        bne.s   .te
        moveq   #31,d6
.te     dbra    d0,.tl
        moveq   #0,d7
        move.b  $5C(a5),d7              ; first FCB: drive (1 = A)
        beq     usage
        move.b  d7,d0
        add.b   #'@',d0
        lea     m_drv(pc),a0
        move.b  d0,(a0)
        lea     m_ask(pc),a0
        cmp.w   #31,d6
        bne.s   .ask
        lea     m_askq(pc),a0
.ask    bsr     print
        lea     m_drvs(pc),a0
        bsr     print
        moveq   #1,d0                   ; console input
        trap    #2
        or.b    #$20,d0
        cmp.b   #'y',d0
        bne     quit
        lea     m_work(pc),a0
        bsr     print
        lea     cpb(pc),a0              ; BDOS 50: direct BIOS call
        move.w  d6,(a0)
        subq.l  #1,d7
        move.l  d7,2(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        lea     m_ok(pc),a0
        tst.w   d0
        beq.s   .r
        lea     m_err(pc),a0
.r      bsr     print
        moveq   #13,d0                  ; reset the disk system
        trap    #2
quit:   moveq   #0,d0
        trap    #2

usage:  lea     m_use(pc),a0
        bsr     print
        bra.s   quit

print:  move.l  a0,d1                   ; BDOS 9, '$' terminated
        moveq   #9,d0
        trap    #2
        rts

        even
cpb:    dc.w    0
        dc.l    0,0
m_use:  dc.b    "QLFMT d: [/Q]   prepare a CP/M disk in drive d:",13,10
        dc.b    "  /Q  only write an empty directory (disk already formatted)",13,10,"$"
m_ask:  dc.b    "Format and initialise drive $"
m_askq: dc.b    "Write an empty CP/M directory on drive $"
m_drvs: dc.b    "?: ?  All data on it will be lost (Y/N) $"
m_work: dc.b    13,10,"Working...$"
m_ok:   dc.b    " done.",13,10,"$"
m_err:  dc.b    " ERROR (write protected, no disk or bad disk?)",13,10,"$"
        even
text_end:
        dcb.w   (text_end-text)/2,0     ; relocation words: nothing to fix
m_drv   equ     m_drvs
