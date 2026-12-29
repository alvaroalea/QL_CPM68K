; =============================================================================
; run80.s - run a CP/M-80 program under COM, the 8080 emulator
;
; tools/mksoft.py puts a copy of this program on the disk for each CP/M-80
; program, with its name written into "name" below: ZORK1.68K runs
; COM ZORK1 (and the command tail). COM.68K must be on the same drive.
; It loads COM.68K with BDOS 59, as the CCP would, above itself.
;
; From run80.s of cpm68kmac (see LICENSE.cpm68kmac), as a position
; independent command file with an all zero relocation table for vasm.
; =============================================================================
        org     0
        dc.w    $601A
        dc.l    text_end-start
        dc.l    0,0,0,0,0
        dc.w    0

start:  move.l  4(sp),a5                ; our base page
        lea     tail(pc),a3
        lea     1(a3),a1                ; the tail COM gets: name and our tail
        lea     name(pc),a2
        moveq   #7,d0
.nm     move.b  (a2)+,d1
        beq.s   .nmx
        move.b  d1,(a1)+
        dbra    d0,.nm
.nmx    lea     $80(a5),a2              ; ours: count, characters
        moveq   #0,d0
        move.b  (a2)+,d0
        beq.s   .t1
        move.b  #' ',(a1)+
        bra.s   .t1
.t      move.b  (a2)+,(a1)+
.t1     dbra    d0,.t
        clr.b   (a1)
        move.l  a1,d0
        sub.l   a3,d0
        subq.l  #1,d0
        move.b  d0,(a3)
        lea     comfcb(pc),a4           ; open COM.68K, load it above us
        move.l  a4,d1
        moveq   #15,d0
        trap    #2
        cmp.b   #$FF,d0
        beq     nocom
        lea     lpb(pc),a3
        move.l  a4,(a3)
        lea     text_end(pc),a0         ; the end of this program
        move.l  a0,d0
        addq.l  #1,d0
        and.l   #$FFFFFFFE,d0
        move.l  d0,4(a3)
        move.l  4(a5),d0                ; top of the TPA, less our stack
        sub.l   #512,d0
        move.l  d0,8(a3)
        move.l  a3,d1
        moveq   #59,d0                  ; program load
        trap    #2
        tst.w   d0
        bne     nocom
        move.l  12(a3),a4               ; COM's base page
        lea     tail(pc),a2
        lea     $80(a4),a1
        moveq   #127,d0
.cp     move.b  (a2)+,(a1)+
        dbra    d0,.cp
        moveq   #25,d0                  ; current drive: the CCP writes it, 1
        trap    #2                      ; for A:, here and in the FCBs
        addq.b  #1,d0
        move.b  d0,d7
        move.b  d0,$24(a4)
        lea     tail+1(pc),a0
        lea     $5C(a4),a1
        bsr.s   parse
        lea     $38(a4),a1
        bsr.s   parse
        lea     $80(a4),a0              ; its DMA address: the tail
        move.l  a0,d1
        moveq   #26,d0
        trap    #2
        move.l  16(a3),sp               ; its stack
        move.l  a4,-(sp)
        move.l  8(a4),a0
        jsr     (a0)                    ; and go
        moveq   #0,d0
        trap    #2

nocom:  lea     msg(pc),a0
        move.l  a0,d1
        moveq   #9,d0
        trap    #2
        moveq   #0,d0
        trap    #2

; the next word at a0 into the FCB at a1, upper case; a0 ends past it
parse:  move.l  a1,a2
        move.b  d7,(a2)+
        moveq   #10,d0
.b      move.b  #' ',(a2)+
        dbra    d0,.b
        moveq   #23,d0
.c      clr.b   (a2)+
        dbra    d0,.c
.sp     cmp.b   #' ',(a0)
        bne.s   .w
        addq.l  #1,a0
        bra.s   .sp
.w      tst.b   (a0)
        beq.s   .x
        cmp.b   #':',1(a0)
        bne.s   .n
        move.b  (a0),d0
        and.b   #$1F,d0
        move.b  d0,(a1)
        addq.l  #2,a0
.n      lea     1(a1),a2
        moveq   #8,d1
        bsr.s   pword
        cmp.b   #'.',(a0)
        bne.s   .e
        addq.l  #1,a0
        lea     9(a1),a2
        moveq   #3,d1
        bsr.s   pword
.e      tst.b   (a0)
        beq.s   .x
        cmp.b   #' ',(a0)
        beq.s   .x
        addq.l  #1,a0
        bra.s   .e
.x      rts

; up to d1 characters of the word at a0 into a2
pword:  move.b  (a0),d0
        beq.s   .x
        cmp.b   #' ',d0
        beq.s   .x
        cmp.b   #'.',d0
        beq.s   .x
        cmp.b   #'a',d0
        blo.s   .u
        cmp.b   #'z',d0
        bhi.s   .u
        sub.b   #32,d0
.u      addq.l  #1,a0
        tst.w   d1
        beq.s   pword
        move.b  d0,(a2)+
        subq.w  #1,d1
        bra.s   pword
.x      rts

name:   dc.b    "@NAME80@",0            ; mksoft.py writes the name here
msg:    dc.b    "COM.68K is not on this drive",13,10,"$"
        even
comfcb: dc.b    0,"COM     68K"
        dcb.b   24,0
lpb:    dcb.b   22,0                    ; load parameters: FCB, lowest,
                                        ; highest, base page, stack, flags
tail:   dcb.b   160,0
        even
text_end:
        dcb.b   text_end-start,0
