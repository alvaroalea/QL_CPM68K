; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; serterm.s - SERTERM.68K: dumb terminal, console <-> the AUX: serial port
;
;   SERTERM          talk to AUX: (SER1 by default; see SERCFG)
;   CTRL+] leaves (hold CTRL, press ])
; Keyboard characters go to the port as typed; ENTER sends CR. What comes in
; is written to the console (ADM-3A / VT52 codes work).
; Position independent command file with an all zero relocation table.
; =============================================================================

        org     0
        dc.w    $601A
        dc.l    text_end-text
        dc.l    0,0,0,0,0
        dc.w    0

text:   lea     m_hello(pc),a0
        bsr     print
        moveq   #2,d1                   ; AUX port
        moveq   #38,d0
        bsr     bios
        and.l   #$FF,d0
        move.l  d0,d6                   ; d6 = port
        move.l  d6,d1
        moveq   #1,d2                   ; open the receiver
        moveq   #36,d0
        bsr     bios
loop:   moveq   #11,d0                  ; BDOS 11: console status
        trap    #2
        and.w   #$FF,d0
        beq.s   .rx
        moveq   #6,d0                   ; BDOS 6: raw console input
        move.w  #$FF,d1
        trap    #2
        and.w   #$FF,d0
        beq.s   .rx
        cmp.b   #$1D,d0                 ; CTRL+]
        beq.s   bye
        move.l  d0,d1                   ; send it
        moveq   #6,d0                   ; BIOS 6: AUX output
        moveq   #0,d2
        bsr     bios
.rx     move.l  d6,d1                   ; anything received?
        moveq   #34,d0
        bsr     bios
        and.l   #$FFFF,d0
        beq.s   .idle
.in     moveq   #7,d0                   ; BIOS 7: AUX input
        moveq   #0,d1
        moveq   #0,d2
        bsr     bios
        and.w   #$FF,d0
        move.w  d0,d1
        moveq   #6,d0                   ; BDOS 6: raw console output
        trap    #2
        bra.s   loop
.idle   bra     loop                    ; (programs run in user mode: no STOP)

bye:    lea     m_bye(pc),a0
        bsr     print
        moveq   #0,d0
        trap    #2

bios:   lea     cpb(pc),a0
        move.w  d0,(a0)
        move.l  d1,2(a0)
        move.l  d2,6(a0)
        move.l  a0,d1
        moveq   #50,d0
        trap    #2
        rts

print:  move.l  a0,d1
        moveq   #9,d0
        trap    #2
        rts

        even
cpb:    dc.w    0
        dc.l    0,0
m_hello:dc.b    "SERTERM: console <-> AUX:  (CTRL+] to leave)",13,10,"$"
m_bye:  dc.b    13,10,"SERTERM: done",13,10,"$"
        even
text_end:
        dcb.w   (text_end-text)/2,0
