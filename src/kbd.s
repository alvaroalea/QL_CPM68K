; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; kbd.s - QL keyboard through the IPC (8049), polled from the frame interrupt
;
; IPC link protocol (see Minerva inc/ipcmd): every bit is a write of
; %000011x0 to PC_IPCWR (x = bit to send, 1 when reading), then wait until
; bit 6 of PC_IPCRD is 0; bit 7 is then the bit sent back by the IPC.
;
; Key mapping for CP/M (ADM-3A cursor keys):
;   ENTER=CR  ESC=ESC  TAB=TAB  CTRL+SPACE=^C  LEFT=^H  RIGHT=^L  UP=^K
;   DOWN=^J  SHIFT+cursor = WordStar ^S ^D ^E ^X  CTRL+LEFT=DEL  ALT+x=x|$80
;   F1-F5 = ESC P .. ESC T   CAPSLOCK toggles caps
; The other keys come from the layout table in the configuration block
; (kb_layout, see cfg.inc and tools/mkkeys.py), one for every national QL.
; Dead keys: $FE / $FF in the table, composed with the pairs in kb_comp.
; CTRL+CAPSLOCK switches to the second alphabet of the layout (Greek).
; =============================================================================

KBUFSZ          equ     64              ; power of 2

; kinds of key in keytab: 0 none, 1 from the layout table, or one of these
K_LEFT          equ     $81             ; and right, up, down
K_F1            equ     $85             ; to F5
K_ESC           equ     $8A
K_ENTER         equ     $8B
K_TAB           equ     $8C
K_SPACE         equ     $8D
K_CAPS          equ     $8E

; ---- low level: send d2.w bits of d1 (msb first) / receive d2.w bits in d1
ipc_send:
        lea     PC_IPCWR,a1
        lea     PC_IPCRD,a0
.llx      subq.w  #1,d2
        bmi     .x
        moveq   #$0C,d0
        btst    d2,d1
        beq     .z
        moveq   #$0E,d0
.z      move.b  d0,(a1)
        bsr     ipc_wait
        bra     .llx
.x      rts

ipc_recv:
        lea     PC_IPCWR,a1
        lea     PC_IPCRD,a0
        moveq   #0,d1
.llx      move.b  #$0E,(a1)
        bsr     ipc_wait
        move.b  (a0),d0
        add.b   d0,d0                   ; bit 7 -> X
        addx.l  d1,d1
        subq.w  #1,d2
        bne     .llx
        rts

; No time limit, as in QDOS: the IPC takes the bit when it can, in its own time,
; and to go on without it leaves the two sides on different bits of the protocol
; for good (random keys). A count of loops is not a time: with a fast CPU, or if
; its speed is changed while CP/M runs, it ends before the IPC answers.
ipc_wait:
        btst    #6,(a0)
        bne.s   ipc_wait
        rts

; ---- called every second frame from int_level2 (interrupts are off)
kbd_poll:
        moveq   #IPC_STAT,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        move.b  d1,ipc_stat             ; (bits 4/5: serial data waiting)
        btst    #0,d1                   ; keyboard data or key held?
        beq     .nokey
        moveq   #IPC_RDKB,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #4,d2
        bsr     ipc_recv
        move.w  d1,d7                   ; bit 3 = last key still held
        moveq   #7,d6
        and.w   d1,d6                   ; number of keys
        beq     .held
.next   moveq   #4,d2
        bsr     ipc_recv
        move.w  d1,d5                   ; modifiers: 8 lost 4 shift 2 ctrl 1 alt
        moveq   #8,d2
        bsr     ipc_recv                ; key row/column 00cccrrr
        and.w   #$3F,d1
        move.w  d5,d2
        bsr     key_decode
        subq.w  #1,d6
        bne     .next
        move.w  kb_k1,kb_rep            ; 1 s to auto repeat (25 or 50 polls)
        bra     .ack
.held   btst    #3,d7
        beq     .nokey
        tst.w   kb_last
        beq     .ack
        subq.w  #1,kb_rep
        bne     .ack
        move.w  kb_k2,kb_rep            ; 12 chars/s
        move.w  kb_last,d0
        bsr     kb_queue
        bra     .ack
.nokey  clr.w   kb_last
.ack    tst.b   ser_nopen
        beq.s   .ack2
        bsr     ser_rx                  ; serial bytes from the IPC
.ack2   move.b  #PC_INTRI,PC_INTR       ; clear the IPC interface interrupt
        rts

; ---- translate key d1 (keyrow 0..63) with modifiers d2, queue result
key_decode:
        lea     keyscan(pc),a2          ; Atari style scan code for GEMDOS
        move.b  0(a2,d1.w),kb_scan
        move.b  d2,kb_mods
        lea     keytab(pc),a2
        moveq   #0,d0
        move.b  0(a2,d1.w),d0
        beq     .x                      ; unused position
        bmi     .special
        ; ---- ordinary character, from the layout table: planes of 64
        ; keys: plain, CTRL, SHIFT, CTRL+SHIFT, second alphabet (plain, SHIFT)
        moveq   #6,d0
        and.w   d2,d0                   ; 4 = SHIFT, 2 = CTRL
        lsl.w   #5,d0
        btst    #1,d2
        bne.s   .pl
        tst.b   kb_alt
        beq.s   .pl
        lsr.w   #1,d0                   ; second alphabet
        add.w   #4*64,d0
        tst.b   caps
        beq.s   .pl
        lea     kb_planes+4*64,a2       ; CAPS LOCK: letters only
        tst.b   0(a2,d1.w)
        bpl.s   .pl
        cmp.b   #$FE,0(a2,d1.w)
        bhs.s   .pl
        eor.w   #64,d0
.pl     add.w   d0,d1
        lea     kb_planes,a2
        moveq   #0,d0
        move.b  0(a2,d1.w),d0
        beq     .x                      ; nothing on this key
        cmp.b   #$FE,d0                 ; a dead key?
        bhs     kb_accent
        tst.b   caps
        beq     .noctrl
        tst.b   kb_alt
        bne.s   .noctrl
        move.b  d0,d1                   ; CAPS LOCK: a-z, and the accented
        and.b   #$DF,d1                 ; letters $80-$8B / $A0-$AB
        cmp.b   #'A',d1
        blo.s   .noctrl
        cmp.b   #'Z',d1
        bls.s   .flip
        tst.b   cfg_greek
        bne.s   .noctrl
        cmp.b   #$80,d1
        blo.s   .noctrl
        cmp.b   #$8B,d1
        bhi.s   .noctrl
.flip   eor.b   #$20,d0
.noctrl btst    #0,d2                   ; ALT: set bit 7
        beq     .put
        or.b    #$80,d0
.put    bra     kb_put_code
.x      rts

.special
        cmp.b   #K_ENTER,d0
        bne     .tab
        moveq   #$0D,d0
        bra     .put
.tab    cmp.b   #K_TAB,d0
        bne     .spc
        moveq   #$09,d0
        bra     .put
.spc    cmp.b   #K_SPACE,d0
        bne     .esc
        moveq   #' ',d0
        btst    #1,d2
        beq     .put
        moveq   #$03,d0                 ; CTRL+SPACE = ^C (QL break)
        bra     .put
.esc    cmp.b   #K_ESC,d0
        bne     .caps
        moveq   #$1B,d0
        bra     .put
.caps   cmp.b   #K_CAPS,d0
        bne     .curs
        btst    #1,d2                   ; with CTRL: second alphabet
        beq.s   .caps1
        btst    #0,kb_flags
        beq.s   .caps2
        not.b   kb_alt
        rts
.caps1  not.b   caps
.caps2  rts
.curs   cmp.b   #K_LEFT,d0
        blo     .fkey
        cmp.b   #K_LEFT+3,d0
        bhi     .fkey
        tst.b   kb_gem                  ; GEM: scan code only
        beq     .cpm
        moveq   #0,d0
        bra     .put
.cpm    sub.b   #K_LEFT,d0                 ; 0 left 1 right 2 up 3 down
        btst    #2,d2
        beq     .c1
        lea     curs_ws(pc),a2
        move.b  0(a2,d0.w),d0     ; SHIFT: WordStar
        bra     .put
.c1     btst    #1,d2
        beq     .c2
        tst.b   d0
        bne     .c2
        moveq   #$7F,d0                 ; CTRL+LEFT: DEL
        bra     .put
.c2     lea     curs_adm(pc),a2
        move.b  0(a2,d0.w),d0
        bra     .put
.fkey   cmp.b   #K_F1,d0
        blo     .x2
        cmp.b   #K_F1+4,d0
        bhi     .x2
        tst.b   kb_gem
        beq     .fcpm
        moveq   #0,d0                   ; GEM: scan code only
        bra     kb_queue_s
.fcpm   sub.b   #K_F1-'P',d0             ; F1..F5 -> ESC P..T
        move.w  d0,-(sp)
        moveq   #$1B,d0
        bsr     kb_queue
        move.w  (sp)+,d0
        bra     kb_queue                ; (function keys do not repeat)
.x2     rts

curs_adm:       dc.b    $08,$0C,$0B,$0A
curs_ws:        dc.b    $13,$04,$05,$18

; dead key d0 = $FE / $FF: wait for the letter. Twice, the accent alone
kb_accent:
        cmp.b   kb_dead,d0
        beq.s   kb_accent1
        move.b  kb_dead,d1
        move.b  d0,kb_dead
        tst.b   d1
        beq.s   .x
        move.b  d1,d0                   ; the other one was waiting
        bra.s   kb_accent2
.x      rts
kb_accent1:
        clr.b   kb_dead
kb_accent2:                             ; d0 = $FE / $FF: its own character
        lea     kb_deadch,a2
        and.w   #1,d0
        move.b  0(a2,d0.w),d0
        bra     kb_queue_s

; queue character d0.b with the scan code of the key, remember it for
; auto repeat
kb_put_code:
        and.w   #$FF,d0
        tst.b   kb_dead                 ; after a dead key?
        beq.s   .nd
        moveq   #1,d1
        and.b   kb_dead,d1
        clr.b   kb_dead
        lsl.w   #4,d1
        lea     kb_comp,a2
        add.w   d1,a2
        moveq   #7,d3                   ; 8 pairs letter, accented letter
.dl     cmp.b   (a2)+,d0
        beq.s   .df
        addq.l  #1,a2
        dbra    d3,.dl
        lsr.w   #4,d1                   ; not one of them: accent + character
        lea     kb_deadch,a2
        move.b  0(a2,d1.w),d1
        cmp.b   #' ',d0                 ; with SPACE, the accent alone
        beq.s   .ds
        move.w  d0,-(sp)
        move.w  d1,d0
        bsr     kb_queue_s
        move.w  (sp)+,d0
        bra.s   .nd
.ds     move.b  d1,d0
        bra.s   .nd
.df     move.b  (a2),d0
.nd     cmp.b   #3,d0
        bne.s   .nb
        st      kb_brk
.nb
        move.b  kb_scan,-(sp)
        move.w  (sp)+,d1
        clr.b   d1
        or.w    d1,d0
        move.w  d0,kb_last
        bra     kb_queue
; queue d0.b with the current scan code (no repeat)
kb_queue_s:
        and.w   #$FF,d0
        move.b  kb_scan,-(sp)
        move.w  (sp)+,d1
        clr.b   d1
        or.w    d1,d0
        bra     kb_queue
; queue word d0 (scan << 8 | character), dropped when full
kb_queue:
        move.w  kb_tail,d1
        move.w  d1,d3
        addq.w  #1,d3
        and.w   #KBUFSZ-1,d3
        cmp.w   kb_head,d3
        beq     .full
        lea     kbuf,a0
        add.w   d1,d1
        move.w  d0,0(a0,d1.w)
        move.w  d3,kb_tail
.full   rts

; next key (one must be waiting) -> d0.w = scan << 8 | character
kb_get: move.w  kb_head,d1
        lea     kbuf,a0
        add.w   d1,d1
        move.w  0(a0,d1.w),d0
        lsr.w   #1,d1
        addq.w  #1,d1
        and.w   #KBUFSZ-1,d1
        move.w  d1,kb_head
        rts

; Atari ST scan codes of the QL keys (keyrow order), for GEMDOS/GEM
keyscan:
        dc.b    $00,$00,$00,$2D,$2F,$35,$31,$33   ; - - - x v / n ,
        dc.b    $09,$03,$07,$10,$12,$0B,$14,$16   ; 8 2 6 q e 0 t u
        dc.b    $0A,$11,$17,$0F,$13,$0C,$15,$18   ; 9 w i TAB r - y o
        dc.b    $26,$04,$23,$02,$1E,$19,$20,$24   ; l 3 h 1 a p d j
        dc.b    $1A,$3A,$25,$1F,$21,$0D,$22,$27   ; [ CAPS k s f = g ;
        dc.b    $1B,$2C,$34,$2E,$30,$29,$32,$28   ; ] z . c b ` m '
        dc.b    $1C,$4B,$48,$01,$4D,$2B,$39,$50   ; ENT LEFT UP ESC RIGHT \ SPC DOWN
        dc.b    $3E,$3B,$06,$3C,$3D,$3F,$05,$08   ; F4 F1 5 F2 F3 F5 4 7
        even

; ---- BEL: short beep through the IPC (interrupts off while talking to it)
beep:   move.w  sr,-(sp)
        or.w    #$0700,sr
        movem.l d0-d2/a0-a2,-(sp)
        moveq   #IPC_INSO,d1
        moveq   #4,d2
        bsr     ipc_send
        lea     beep_par(pc),a2
        moveq   #7,d3
.p      move.b  (a2)+,d1
        moveq   #8,d2
        move.w  d3,-(sp)
        bsr     ipc_send
        move.w  (sp)+,d3
        dbra    d3,.p
        move.b  #PC_INTRI,PC_INTR
        movem.l (sp)+,d0-d2/a0-a2
        move.w  (sp)+,sr
        rts
; pitch1, pitch2, interval (lsb,msb), duration (lsb,msb) in 72us, step/wrap,
; random/fuzz
beep_par:
        dc.b    20,20,0,0,$C4,$09,0,0
        even

; ---- what every key of the matrix is (number = row * 8 + bit, as in KEYROW)
keytab:
        dc.b    0,0,0,1,1,1,1,1
        dc.b    1,1,1,1,1,1,1,1
        dc.b    1,1,1,K_TAB,1,1,1,1
        dc.b    1,1,1,1,1,1,1,1
        dc.b    1,K_CAPS,1,1,1,1,1,1
        dc.b    1,1,1,1,1,1,1,1
        dc.b    K_ENTER,K_LEFT,K_LEFT+2,K_ESC,K_LEFT+1,1,K_SPACE,K_LEFT+3
        dc.b    K_F1+3,K_F1,1,K_F1+1,K_F1+2,K_F1+4,1,1
        even
