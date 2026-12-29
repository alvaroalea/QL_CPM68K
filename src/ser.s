; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; ser.s - the two QL serial ports, SER1 and SER2
;
; Hardware (see Minerva inc/pc, ipcmd and the IPC firmware):
;  * Transmit: the ZX8302. PC_TCTRL ($18002) bits 0-2 = baud rate code
;    (0 = 19200 ... 6 = 300, 7 = 75), bit 3 = port (0 = SER1, 1 = SER2),
;    bit 4 = 0 for serial; the byte goes to PC_TDATA ($18022) once bit 1 of
;    the status register ($18020) says the transmit buffer is free. Bit 4
;    (SER1 DTR) / bit 5 (SER2 CTS) of the same register are set while the
;    peer holds the transmission up (hardware handshake).
;  * Receive: the IPC samples RxD and keeps the bytes of each port. Bit 4
;    (SER1) / 5 (SER2) of the IPC status (command 1) say that data is waiting;
;    command 6/7 returns  stop bits<<6 | count  followed by count bytes.
;    Commands 2/3 open and 4/5 close the receivers, command 13 + 4 bits sets
;    the baud rate.
;  * There are two IPCs (ser_herm, found out at the cold start):
;    - The 8049 of Sinclair counts the pulses of the baud rate clock that the
;      ZX8302 makes for the speed in PC_TCTRL. So there is one speed for
;      everything: command 13 alone is not enough, PC_TCTRL must be written
;      too, and must not change while a port receives. It has one receiver for
;      both ports: with both open it listens to them in turns, and only peers
;      that obey the handshake lose nothing. 23 bytes per port.
;    - Hermes measures the bits with its own timer: a receive speed per port
;      (command 12, 13, port << 7 | $40 | baud rate code), whatever PC_TCTRL
;      says, and both ports at once. 31 bytes per port, up to 25 in one go.
;  * With an 8049, while a receiver is open everything (sending too, on both
;    ports) goes at the speed of the port opened or configured last (ser_rxl).
;    With all of them closed, or with a Hermes, each port sends at its own.
;  * The IPC is polled from the frame interrupt (every frame while a port is
;    open, so 9600 baud and below is safe; 19200 only with the handshake or
;    if the program calls BIOS 37 often). Bytes land in a 256 byte ring buffer
;    per port. When it is nearly full they are left in the IPC, which then
;    stops the peer with the handshake (without handshake: they are lost).
;  * The warm start closes the receivers.
;  * Format: 8 data bits, no parity, the stop bits of the hardware.
;
; CP/M-68K BIOS functions
;    5 LIST out (d1.b)       -> port ser_lst  (default SER2)
;    6 AUXOUT   (d1.b)       -> port ser_aux  (default SER1)
;    7 AUXIN    waits, ^C on the console returns ^Z -> port ser_aux
;   15 LIST status: -1 = ready         17 AUX input status: -1 = data waiting
; A peer that holds the handshake is waited for as long as it takes. CTRL+C
; on the console gives up: that byte and the next ones are thrown away until
; the peer is ready again or the program ends, so that a printer that is off
; does not hang the system and one that is only busy loses nothing.
; QL extensions (call through BDOS 50); 38: d1.w port -> d0 = baud |
;   $10000 handshake off | $20000 open; d1.w = 2 -> d0 = AUX | LST << 8;
;   d1.w = 3 -> d0 = 1 there is a Hermes (a receive speed per port) / 0 8049
; QL extensions (call through BDOS 50)
;   32 d1.w = port 0/1, d2.l = baud (75 300 600 1200 2400 4800 9600 19200)
;      + $10000 handshake off, + $20000 handshake on          -> d0 = 0 / -1
;   33 d1.w = AUX port, d2.w = LST port (0/1)
;   34 d1.w = port -> d0 = count | $10000 tx ready | $20000 held up
;                     | $40000 open
;   35 d1.w = port: empty the receive buffer
;   36 d1.w = port, d2.w = 1 open / 0 close the receiver
;   37 poll the IPC now (for fast programs)
;   44 d1.w = port -> d0 = byte received, or -1: none. It does not open it
; =============================================================================

IPC_OPEN        equ     2               ; +port
IPC_CLOSE       equ     4               ; +port
IPC_RXSER       equ     6               ; +port
IPC_EXT         equ     12              ; 8049: microdrives; Hermes: extensions
IPC_BAUD        equ     13
IPC_TEST        equ     15
HERM_ON         equ     9               ; IPC_EXT: extensions on
HERM_RXB        equ     13              ; IPC_EXT: receive speed of a port
SER_IPCSZ       equ     31              ; most bytes that the IPC can hold

; ---- cold start
ser_init:
                                        ; (speeds, handshake and devices come
                                        ; in the configuration block, cfg.inc)
        move.w  #25,kb_k1               ; keyboard repeat in polls
        move.w  #2,kb_k2
        move.b  ser_baud,ser_ctl
        move.b  ser_baud,PC_TCTRL       ; SER1 (idle)

; ---- which IPC? (interrupts are still off.) IPC_EXT + HERM_ON turns on the
; extensions of a Hermes, and then the test command answers the complement of
; its byte. For an 8049 it is IPC_EXT + 1: a line that was high stays high.
        moveq   #IPC_EXT,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #HERM_ON,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #$5A,d3
        bsr.s   .test
        bne.s   .x
        moveq   #$0F,d3
        bsr.s   .test
        bne.s   .x
        move.b  #1,ser_herm
.x      move.b  #PC_INTRI,PC_INTR
        rts
.test   moveq   #IPC_TEST,d1            ; Z set: d3 came back complemented
        moveq   #4,d2
        bsr     ipc_send
        move.w  d3,d1
        moveq   #8,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        not.b   d1
        cmp.b   d3,d1
        rts

; ---- the configuration block has changed: receive speed, nothing given up
ser_newcfg:
        clr.w   ser_drop
        moveq   #1,d3
.p      lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .n
        tst.b   ser_herm
        bne.s   .s
        cmp.b   ser_rxl,d3              ; 8049: only the port that rules
        bne.s   .n
.s      bsr     ser_rxbaud
.n      dbra    d3,.p
        rts

; ---- IPC commands from the foreground (interrupts off while talking)
ser_ipc_cmd:                            ; d1 = command
        move.w  sr,-(sp)
        move.w  #$2700,sr
        moveq   #4,d2
        bsr     ipc_send
        move.b  #PC_INTRI,PC_INTR
        move.w  (sp)+,sr
        rts

; ---- receive at the speed of port d3.w from now on
ser_rxbaud:
        tst.b   ser_herm
        bne.s   .herm
        move.b  d3,ser_rxl              ; 8049: the clock of the ZX8302 ...
        lea     ser_baud,a0
        move.b  0(a0,d3.w),d1
        move.b  ser_ctl,d0
        eor.b   d0,d1
        and.b   #7,d1
        beq.s   .same
        eor.b   d1,d0
        move.b  d0,-(sp)
        bsr     ser_txsync              ; (let the last byte leave first)
        move.b  (sp)+,d0
        move.b  d0,PC_TCTRL
        move.b  d0,ser_ctl
.same   move.w  sr,-(sp)                ; ... and tell the IPC
        move.w  #$2700,sr
        moveq   #IPC_BAUD,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #7,d1
        and.b   ser_ctl,d1
        moveq   #4,d2
        bsr     ipc_send
        bra.s   .end
.herm   move.w  sr,-(sp)
        move.w  #$2700,sr
        moveq   #IPC_EXT,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #HERM_RXB,d1
        moveq   #4,d2
        bsr     ipc_send
        move.w  d3,d1
        lsl.w   #7,d1                   ; port, not for IPC_BAUD, speed
        or.b    #$40,d1
        lea     ser_baud,a0
        or.b    0(a0,d3.w),d1
        moveq   #8,d2
        bsr     ipc_send
        moveq   #8,d2                   ; (the old value)
        bsr     ipc_recv
.end    move.b  #PC_INTRI,PC_INTR
        move.w  (sp)+,sr
        rts

; ---- port d3.w -> d0.l = baud code to send with
ser_txbaud:
        moveq   #0,d0
        tst.b   ser_herm
        bne.s   .own
        tst.b   ser_nopen
        beq.s   .own
        move.b  ser_rxl,d0
        lea     ser_baud,a0
        move.b  0(a0,d0.w),d0
        rts
.own    lea     ser_baud,a0
        move.b  0(a0,d3.w),d0
        rts

; ---- open / close the receiver of port d3.w
ser_openp:
        lea     ser_open,a0
        tst.b   0(a0,d3.w)
        bne.s   .x
        move.b  #1,0(a0,d3.w)
        addq.b  #1,ser_nopen
        move.w  #50,kb_k1               ; the IPC is polled every frame now
        move.w  #4,kb_k2
        move.w  d3,d0
        add.w   d0,d0
        lea     ser_rxh,a0
        clr.w   0(a0,d0.w)
        lea     ser_rxt,a0
        clr.w   0(a0,d0.w)
        bsr     ser_rxbaud
        moveq   #IPC_OPEN,d1
        add.w   d3,d1
        bsr     ser_ipc_cmd
.x      rts

ser_closep:
        move.w  d3,d0
        addq.w  #1,d0
        cmp.w   gh_port,d0              ; the mouse is there
        beq.s   .x
        lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .x
        clr.b   0(a0,d3.w)
        subq.b  #1,ser_nopen
        bne.s   .c
        move.w  #25,kb_k1
        move.w  #2,kb_k2
.c      moveq   #IPC_CLOSE,d1
        add.w   d3,d1
        bsr     ser_ipc_cmd
        tst.b   ser_nopen               ; the other one is still open: back to
        beq.s   .x                      ; its speed
        eor.w   #1,d3
        bsr     ser_rxbaud
        eor.w   #1,d3
.x      rts

; ---- close both receivers (warm start)
ser_closeall:
        moveq   #1,d3
        bsr     ser_closep
        moveq   #0,d3
        bra     ser_closep

; ---- receive: called from kbd_poll (interrupts off) with ipc_stat valid
ser_rx:
        moveq   #0,d6
.port   lea     ser_open,a0
        tst.b   0(a0,d6.w)
        beq.s   .next
        moveq   #4,d0
        add.w   d6,d0
        move.b  ipc_stat,d1
        btst    d0,d1                   ; data waiting?
        beq.s   .next
        lea     ser_hsoff,a0            ; no room for all: let the IPC hold
        tst.b   0(a0,d6.w)              ; the peer (if it obeys)
        bne.s   .read
        move.w  d6,d1
        add.w   d1,d1
        lea     ser_rxh,a0
        move.w  0(a0,d1.w),d0
        lea     ser_rxt,a0
        sub.w   0(a0,d1.w),d0
        and.w   #SER_RXSZ-1,d0
        cmp.w   #SER_RXSZ-1-SER_IPCSZ,d0
        bhi.s   .next
.read
        moveq   #IPC_RXSER,d1
        add.w   d6,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        moveq   #$3F,d5
        and.w   d1,d5                   ; byte count
        beq.s   .next
.byte   moveq   #8,d2
        bsr     ipc_recv
        bsr     ser_put
        subq.w  #1,d5
        bne.s   .byte
.next   addq.w  #1,d6
        cmp.w   #2,d6
        blo.s   .port
        rts

; d6 = port, d1.b = byte: store in the ring (dropped when full)
ser_put:
        move.w  d6,d0
        add.w   d0,d0
        lea     ser_rxh,a0
        move.w  0(a0,d0.w),d3           ; head
        move.w  d3,d4
        addq.w  #1,d4
        and.w   #SER_RXSZ-1,d4
        lea     ser_rxt,a2
        cmp.w   0(a2,d0.w),d4
        beq.s   .full
        move.w  d4,-(sp)
        lea     serbuf,a2
        move.w  d6,d4
        lsl.w   #8,d4                   ; * SER_RXSZ (256)
        lea     0(a2,d4.w),a2
        move.b  d1,0(a2,d3.w)
        move.w  (sp)+,0(a0,d0.w)
        rts
.full   lea     ser_ovr,a0
        addq.w  #1,0(a0,d0.w)
        rts

; BIOS 44: d1.w = port (0/1) -> d0.l = byte, or -1 when empty
f_sergetc:
        move.w  d1,d3
; d3 = port -> d0.l = byte, or -1 when empty
ser_getc:
        move.w  d3,d0
        add.w   d0,d0
        lea     ser_rxt,a0
        move.w  0(a0,d0.w),d1
        lea     ser_rxh,a1
        cmp.w   0(a1,d0.w),d1
        beq.s   .none
        lea     serbuf,a2
        move.w  d3,d2
        lsl.w   #8,d2
        lea     0(a2,d2.w),a2
        moveq   #0,d2
        move.b  0(a2,d1.w),d2
        addq.w  #1,d1
        and.w   #SER_RXSZ-1,d1
        move.w  d1,0(a0,d0.w)
        move.l  d2,d0
        rts
.none   moveq   #-1,d0
        rts

; d3 = port -> d0.l = bytes waiting
ser_count:
        move.w  d3,d0
        add.w   d0,d0
        lea     ser_rxh,a0
        move.w  0(a0,d0.w),d1
        lea     ser_rxt,a0
        sub.w   0(a0,d0.w),d1
        and.w   #SER_RXSZ-1,d1
        moveq   #0,d0
        move.w  d1,d0
        rts

; ---- poll the IPC now (foreground): status + receive
ser_pollnow:
        move.w  sr,-(sp)
        move.w  #$2700,sr
        movem.l d3-d6/a2,-(sp)
        moveq   #IPC_STAT,d1
        moveq   #4,d2
        bsr     ipc_send
        moveq   #8,d2
        bsr     ipc_recv
        move.b  d1,ipc_stat
        bsr     ser_rx
        move.b  #PC_INTRI,PC_INTR
        movem.l (sp)+,d3-d6/a2
        move.w  (sp)+,sr
        rts

; ---- transmit d4.b on port d3.w
ser_tx:
        and.w   #1,d3
        lea     ser_hsoff,a0
        tst.b   0(a0,d3.w)
        bne.s   .nohs
        bsr     ser_held                ; held up by the peer?
        beq.s   .ready
        lea     ser_drop,a0
        tst.b   0(a0,d3.w)              ; given up already: throw it away
        bne.s   .lost
        clr.b   kb_brk
.hs     tst.b   kb_brk                  ; CTRL+C
        bne.s   .giveup
        bsr     ser_held
        bne.s   .hs
.ready  lea     ser_drop,a0
        clr.b   0(a0,d3.w)
        bra.s   .nohs
.giveup lea     ser_drop,a0
        move.b  #1,0(a0,d3.w)
.lost   moveq   #-1,d0
        rts
.nohs   bsr     ser_txbaud
        move.w  d3,d1
        lsl.w   #3,d1
        or.b    d1,d0                   ; control byte
        cmp.b   ser_ctl,d0
        beq.s   .same
        move.b  d0,-(sp)
        bsr     ser_txsync              ; let the last byte leave first
        move.b  (sp)+,d0
        move.b  d0,PC_TCTRL
        move.b  d0,ser_ctl
.same   move.l  ticks,d5
        add.l   #100,d5
.free   btst    #1,PC_IPCRD             ; transmit buffer full?
        beq.s   .go
        move.l  ticks,d0
        cmp.l   d5,d0
        blo.s   .free
        moveq   #-1,d0                  ; stuck: drop the byte
        rts
.go     move.b  d4,PC_TDATA
        moveq   #0,d0
        rts

; Z set when port d3 is NOT held up by the peer
ser_held:
        moveq   #4,d1
        add.w   d3,d1                   ; bit 4 (SER1 DTR) / 5 (SER2 CTS)
        move.b  PC_IPCRD,d0
        btst    d1,d0
        sne     d0
        tst.b   d0
        rts

; wait until the byte being sent is out (before changing port or speed)
ser_txsync:
        move.l  ticks,d5
        add.l   #100,d5
.f      btst    #1,PC_IPCRD
        beq.s   .e
        move.l  ticks,d0
        cmp.l   d5,d0
        blo.s   .f
.e      moveq   #7,d0
        and.b   ser_ctl,d0
        lea     ser_dly(pc),a0
        moveq   #0,d1
        move.b  0(a0,d0.w),d1           ; ticks for 11 bits at this speed
        add.l   ticks,d1
.d      cmp.l   ticks,d1
        bhi.s   .d
        rts
ser_dly:dc.b    2,2,2,2,2,3,4,10

; ---- BIOS 5 / 6 / 7 / 15 / 17
f_list:
        moveq   #0,d3
        move.b  ser_lst,d3
        move.b  d1,d4
        bra     ser_tx

; ready: the transmit buffer is free and the peer does not hold us up (or
; f_list would not wait for it)
f_listst:
        moveq   #0,d3
        move.b  ser_lst,d3
        btst    #1,PC_IPCRD
        bne.s   .no
        lea     ser_hsoff,a0
        tst.b   0(a0,d3.w)
        bne.s   .yes
        lea     ser_drop,a0
        tst.b   0(a0,d3.w)
        bne.s   .yes
        bsr     ser_held
        beq.s   .yes
.no     moveq   #0,d0
        rts
.yes    moveq   #-1,d0
        rts

f_auxout:
        moveq   #0,d3
        move.b  ser_aux,d3
        move.b  d1,d4
        bra     ser_tx

f_auxist:
        moveq   #0,d3
        move.b  ser_aux,d3
        lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .no
        bsr     ser_count
        tst.l   d0
        beq.s   .no
        moveq   #-1,d0
        rts
.no     moveq   #0,d0
        rts

f_auxin:
        moveq   #0,d3
        move.b  ser_aux,d3
        bsr     ser_openp
        move.w  kb_head,d1              ; (one typed ahead counts too)
        cmp.w   kb_tail,d1
        bne.s   .wait
        clr.b   kb_brk
.wait   bsr     ser_getc
        tst.l   d0
        bpl.s   .got
        tst.b   kb_brk                  ; ^C at the console: give up with ^Z
        beq.s   .idle
        clr.b   kb_brk
        moveq   #$1A,d0
        rts
.idle   stop    #$2000                  ; the next interrupt receives bytes
        bra.s   .wait
.got    rts

; ---- QL extensions 32..37
f_sercfg:                               ; d1.w port, d2.l baud (+flags)
        move.w  d1,d3
        cmp.w   #1,d3
        bhi.s   .bad
        move.l  d2,d4
        swap    d4
        and.w   #3,d4                   ; flags: 1 handshake off, 2 on
        and.l   #$FFFF,d2
        lea     ser_rates(pc),a0
        moveq   #0,d0
.f      cmp.w   (a0)+,d2
        beq.s   .found
        addq.w  #1,d0
        cmp.w   #8,d0
        blo.s   .f
        bra.s   .bad
.found  lea     ser_baud,a0
        move.b  d0,0(a0,d3.w)
        lea     ser_drop,a0
        clr.b   0(a0,d3.w)
        lea     ser_hsoff,a0
        btst    #0,d4
        beq.s   .on
        move.b  #1,0(a0,d3.w)
.on     btst    #1,d4
        beq.s   .nf
        clr.b   0(a0,d3.w)
.nf     lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .done
        bsr     ser_rxbaud
.done   moveq   #0,d0
        rts
.bad    moveq   #-1,d0
        rts
ser_rates:
        dc.w    19200,9600,4800,2400,1200,600,300,75

f_sermap:                               ; d1.w AUX port, d2.w LST port
        cmp.w   #1,d1
        bhi.s   .bad
        cmp.w   #1,d2
        bhi.s   .bad
        move.b  d1,ser_aux
        move.b  d2,ser_lst
        moveq   #0,d0
        rts
.bad    moveq   #-1,d0
        rts

f_serstat:                              ; d1.w port
        move.w  d1,d3
        cmp.w   #1,d3
        bhi.s   .bad
        bsr     ser_count
        move.l  d0,-(sp)
        bsr     ser_held                ; Z = not held
        beq.s   .nh
        or.l    #$20000,(sp)
.nh     btst    #1,PC_IPCRD
        bne.s   .nb
        or.l    #$10000,(sp)
.nb     lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .cl
        or.l    #$40000,(sp)
.cl     move.l  (sp)+,d0
        rts
.bad    moveq   #-1,d0
        rts

f_serflush:
        move.w  d1,d3
        cmp.w   #1,d3
        bhi.s   .x
        move.w  d3,d0
        add.w   d0,d0
        move.w  #$2700,d2
        move.w  sr,-(sp)
        move.w  d2,sr
        lea     ser_rxh,a0
        move.w  0(a0,d0.w),d1
        lea     ser_rxt,a0
        move.w  d1,0(a0,d0.w)
        move.w  (sp)+,sr
.x      moveq   #0,d0
        rts

f_seropen:                              ; d1.w port, d2.w 1 open / 0 close
        move.w  d1,d3
        cmp.w   #1,d3
        bhi.s   .bad
        tst.w   d2
        beq.s   .cl
        bsr     ser_openp
        bra.s   .ok
.cl     bsr     ser_closep
.ok     moveq   #0,d0
        rts
.bad    moveq   #-1,d0
        rts

f_serget:                               ; d1.w 0/1: baud | $10000 hs off | $20000 open
        cmp.w   #2,d1                   ;     2: AUX port | LST port << 8
        beq.s   .map
        cmp.w   #3,d1                   ;     3: 1 = Hermes, 0 = 8049
        beq.s   .ipc
        bhi.s   .bad
        move.w  d1,d3
        lea     ser_baud,a0
        moveq   #0,d0
        move.b  0(a0,d3.w),d0
        add.w   d0,d0
        lea     ser_rates(pc),a0
        move.w  0(a0,d0.w),d0
        lea     ser_hsoff,a0
        tst.b   0(a0,d3.w)
        beq.s   .h
        or.l    #$10000,d0
.h      lea     ser_open,a0
        tst.b   0(a0,d3.w)
        beq.s   .x
        or.l    #$20000,d0
.x      rts
.ipc    moveq   #0,d0
        move.b  ser_herm,d0
        rts
.map    moveq   #0,d0
        move.b  ser_lst,d0
        lsl.w   #8,d0
        move.b  ser_aux,d0
        rts
.bad    moveq   #-1,d0
        rts

f_serpoll:
        tst.b   ser_nopen
        beq.s   .x
        bsr     ser_pollnow
.x      moveq   #0,d0
        rts
