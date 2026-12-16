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
;  * Receive: the IPC (8049) samples RxD and keeps 23 bytes per port. Bit 4
;    (SER1) / 5 (SER2) of the IPC status (command 1) say that data is waiting;
;    command 6/7 returns  stop bits<<6 | count  followed by count bytes.
;    Commands 2/3 open and 4/5 close the receivers, command 13 + 4 bits sets
;    the baud rate (the receive baud rate is common to both ports).
;  * The IPC is polled from the frame interrupt (every frame while a port is
;    open, so 9600 baud and below is safe; 19200 only if the program calls
;    BIOS 37 often). Bytes land in a 256 byte ring buffer per port.
;  * Format: 8 data bits, no parity, the stop bits of the hardware.
;
; CP/M-68K BIOS functions
;    5 LIST out (d1.b)       -> port ser_lst  (default SER2)
;    6 AUXOUT   (d1.b)       -> port ser_aux  (default SER1)
;    7 AUXIN    waits, ^C on the console returns ^Z -> port ser_aux
;   15 LIST status: always ready      17 AUX input status: -1 = data waiting
; QL extensions (call through BDOS 50); 38: d1.w port -> d0 = baud |
;   $10000 handshake off | $20000 open; d1.w = 2 -> d0 = AUX | LST << 8
; QL extensions (call through BDOS 50)
;   32 d1.w = port 0/1, d2.l = baud (75 300 600 1200 2400 4800 9600 19200)
;      + $10000 handshake off, + $20000 handshake on          -> d0 = 0 / -1
;   33 d1.w = AUX port, d2.w = LST port (0/1)
;   34 d1.w = port -> d0 = count | $10000 tx ready | $20000 held up
;                     | $40000 open
;   35 d1.w = port: empty the receive buffer
;   36 d1.w = port, d2.w = 1 open / 0 close the receiver
;   37 poll the IPC now (for fast programs)
; =============================================================================

IPC_OPEN        equ     2               ; +port
IPC_CLOSE       equ     4               ; +port
IPC_RXSER       equ     6               ; +port
IPC_BAUD        equ     13

; ---- cold start
ser_init:
        move.b  #1,ser_baud             ; 9600 baud, code 1
        move.b  #1,ser_baud+1
        move.b  #0,ser_aux              ; AUX: = SER1
        move.b  #1,ser_lst              ; LST: = SER2
        move.w  #25,kb_k1               ; keyboard repeat in polls
        move.w  #2,kb_k2
        move.b  #1,ser_ctl
        move.b  #1,PC_TCTRL             ; SER1, 9600 (idle)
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

ser_ipc_baud:                           ; d1 = baud code
        move.w  sr,-(sp)
        move.w  #$2700,sr
        move.w  d1,-(sp)
        moveq   #IPC_BAUD,d1
        moveq   #4,d2
        bsr     ipc_send
        move.w  (sp)+,d1
        moveq   #4,d2
        bsr     ipc_send
        move.b  #PC_INTRI,PC_INTR
        move.w  (sp)+,sr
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
        lea     ser_baud,a0
        moveq   #0,d1
        move.b  0(a0,d3.w),d1
        bsr     ser_ipc_baud
        moveq   #IPC_OPEN,d1
        add.w   d3,d1
        bsr     ser_ipc_cmd
.x      rts

ser_closep:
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
.x      rts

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
        move.l  ticks,d5
        add.l   #100,d5                 ; 2 s of handshake
.hs     bsr     ser_held                ; d0.b <> 0: held up
        beq.s   .nohs
        move.l  ticks,d0
        cmp.l   d5,d0
        blo.s   .hs
        lea     ser_hsoff,a0            ; nobody listens: stop waiting
        move.b  #1,0(a0,d3.w)
.nohs   lea     ser_baud,a0
        moveq   #0,d0
        move.b  0(a0,d3.w),d0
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
.wait   bsr     ser_getc
        tst.l   d0
        bpl.s   .got
        move.w  kb_head,d1              ; ^C at the console: give up with ^Z
        cmp.w   kb_tail,d1
        beq.s   .idle
        lea     kbuf,a0
        add.w   d1,d1
        cmp.b   #3,1(a0,d1.w)
        bne.s   .idle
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
        lea     ser_baud,a0
        moveq   #0,d1
        move.b  0(a0,d3.w),d1
        bsr     ser_ipc_baud            ; the IPC has one receive baud rate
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
