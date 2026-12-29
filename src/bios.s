; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; bios.s - CP/M-68K 1.3 BIOS for the Sinclair QL
;          with Miracle Trump Card (768K RAM + WD1770 floppy controller)
;          and QICT "OS module" card (1K RAM over the 68008 vector table)
;
; Assembler: vasm (vasmm68k_mot -m68000 -Fbin)
;
; Memory map while CP/M runs
;   $000000-$0003FF  OS card RAM: exception vectors ($3FC-$3FF untouchable)
;   $000400-$00BFFF  QL ROM (still visible, unused)
;   $010000-$017FFF  Trump Card ROM (unused)
;   $018000-$01BFFF  ZX8301/8302
;   $01C000 / $01E000 WD1770 / drive control latch
;   $020000-$027FFF  screen 0 (console)
;   $028000-$03FFFF  QL internal RAM: BIOS disk buffers (BUFBASE)
;   $040000-SYSBASE  TPA (expansion RAM, no ZX8301 contention); with less
;                    than 256K of it, the TPA starts in the internal RAM
;   SYSBASE-RAM top  CP/M-68K (CCP+BDOS from DRI CPMLIB) followed by this BIOS
;                    (the loader relocates it to the top of the RAM found)
;   Code that polls the WD1770 (32 us per byte) must not run from the
;   internal RAM, which is slowed down by the screen DMA: that is why the
;   system lives at the top of the Trump Card RAM.
;
; Disk drives  A: B: C: D:  = Trump Card units 1..4 (FLP1_..FLP4_)
;   CP/M disks: 3.5" DD, 80 cyl, 2 sides, 9 x 512 sectors (same physical
;   format as QL disks), 2K blocks, 128 dir entries, 1 reserved track.
;   QL (QDOS level 1, 'QL5A') disks in A: or B: are presented as a READ ONLY
;   CP/M drive whose directory is synthesised from the QDOS directory:
;   "cpm68k_bin" -> CPM68K.BIN, "pip_68k" -> PIP.68K.
;
; Console: 80x25 text on the mode 4 screen (6x10 cells, QL ROM font),
;   ADM-3A / VT52 style control codes, keyboard read through the IPC.
; =============================================================================

        include "hw.inc"
        include "cpmsyms.inc"           ; generated: _ccp, _ro_dsk, BIOS_BASE..

        org     BIOS_BASE

NDRIVES         equ     4
NQLDRV          equ     2               ; drives that can hold a QL disk (A,B)
NTRKBUF         equ     4               ; track buffers (9 sectors each)
NFUNC           equ     45
SER_RXSZ        equ     256             ; serial receive ring (power of 2 <= 256)

; drive types
DT_NONE         equ     0
DT_CPM          equ     1
DT_QL           equ     2

; =============================================================================
; Cold start, called by the CCP ("jsr _init") with SR=$2700
; =============================================================================
_init:
        move.w  #$2700,sr
        movem.l d1-d7/a0-a6,-(sp)
        lea     bss_start,a0            ; clear BIOS variables
        lea     bss_end,a1
.clr    clr.w   (a0)+
        cmp.l   a1,a0
        blo.s   .clr

        bsr     vec_init
        bsr     hw_init
        bsr     ser_init
        bsr     con_init
        bsr     mem_check

        lea     msg_banner(pc),a0
        bsr     puts
        move.l  mrt_len,d0              ; TPA size in K
        moveq   #10,d1
        lsr.l   d1,d0
        bsr     putdec
        lea     msg_tpa(pc),a0
        bsr     puts
        move.l  mrt_base,d0
        bsr     puthex6
        lea     msg_crlf(pc),a0
        bsr     puts

        movem.l (sp)+,d1-d7/a0-a6
        moveq   #0,d0                   ; user 0, drive A:
        move.w  #$2000,sr               ; supervisor, interrupts on
        rts

; -----------------------------------------------------------------------------
; Exception vectors. The BDOS installs its own handlers for 2-23 and 32-47
; (except trap 2/3) through setexc; here every vector gets a default first.
vec_init:
        lea     $8,a0
        lea     unexpected(pc),a1
        move.w  #254-2,d0               ; vectors 2..254, NOT 255 ($3FC-$3FF)
.v      move.l  a1,(a0)+
        dbra    d0,.v
        lea     int_rte(pc),a1
        move.l  a1,24*4.w               ; spurious
        moveq   #25,d1
        lea     25*4.w,a0
.av     move.l  a1,(a0)+                ; autovectors 1..7
        addq.w  #1,d1
        cmp.w   #31,d1
        bls.s   .av
        lea     int_level2(pc),a1
        move.l  a1,26*4.w               ; ZX8302: frame / ext / IPC ...
        lea     trap3(pc),a1
        move.l  a1,35*4.w               ; trap #3 = BIOS
        rts

int_rte:
        rte

; Unexpected exception before the BDOS took over: show and halt.
unexpected:
        move.w  #$2700,sr
        lea     msg_unexp(pc),a0
        bsr     puts
        move.l  2(sp),d0
        bsr     puthex6
.halt   bra.s   .halt

; -----------------------------------------------------------------------------
hw_init:
        move.b  #$1F,PC_INTR            ; clear pending, mask transmit/IPC/gap
        move.b  #$1F,PC_INTR            ; (twice, hardware bug)
        move.b  #0,PC_TCTRL
        move.b  #2,PC_MCTRL             ; microdrives: deselect (clock bit)
        moveq   #7,d0
.mdv    move.b  #2,PC_MCTRL             ; clock 8 zero bits -> nothing selected
        move.b  #0,PC_MCTRL
        dbra    d0,.mdv
        move.b  #2,PC_MCTRL
        move.l  #QIMI_ACK,gh_ack
        move.b  #0,FDCCTL               ; floppies: deselect, motor off
        move.b  #WD_FINT,FDC+FDC_CMD
        bsr     delay_short
        move.b  FDC+FDC_STAT,d0         ; clear INTRQ
        bsr     fd_detect               ; three drives or the add-on for four
        moveq   #NDRIVES-1,d0
        lea     headpos,a0
.hp     move.b  #$FF,(a0)+              ; head positions unknown
        dbra    d0,.hp
        move.b  #$FF,fd_lastctl
        move.b  #$FF,fd_lastdrv
        moveq   #NTRKBUF-1,d0
        lea     trkbuf,a0
.tb     move.b  #$FF,TB_DRV(a0)
        lea     TB_SIZE(a0),a0
        dbra    d0,.tb
        rts

; -----------------------------------------------------------------------------
; Memory region table: TPA = $40000..SYSBASE (the loader put the system at
; the top of the RAM it found). With less than TPA_BIG of expansion RAM
; under the system, the free internal RAM is used too: TPA_LOW..SYSBASE.
; Check every 16K that it is RAM.
mem_check:
        move.w  #1,mrt_count
        move.l  #TPA_START,d0
        move.l  #TPA_END,d1
        sub.l   d0,d1
        cmp.l   #TPA_BIG,d1
        bhs.s   .big
        move.l  #TPA_LOW,d0
        move.l  #TPA_END,d1
        sub.l   d0,d1
.big    move.l  d0,mrt_base
        move.l  d1,mrt_len
        move.l  d0,a0
.loop   move.l  (a0),d2
        move.l  #$5AA55AA5,(a0)
        cmp.l   #$5AA55AA5,(a0)
        bne.s   .bad
        move.l  d2,(a0)
        add.l   #$4000,a0
        cmp.l   #TPA_END,a0
        blo.s   .loop
        rts
.bad    move.l  a0,d0                   ; TPA ends at the first bad block
        sub.l   mrt_base,d0
        move.l  d0,mrt_len
        lea     msg_noram(pc),a0
        bra     puts

; =============================================================================
; BIOS trap #3 dispatcher: d0.w = function, d1/d2 = parameters, d0 = result
; =============================================================================
trap3:
        cmp.w   #NFUNC,d0
        bhs.s   .bad
        movem.l d1-d7/a0-a6,-(sp)
        add.w   d0,d0
        move.w  ftab(pc,d0.w),d0
        jsr     ftab(pc,d0.w)
        movem.l (sp)+,d1-d7/a0-a6
        rte
.bad    moveq   #-1,d0
        rte

ftab:   dc.w    f_nop-ftab              ; 0  init (only called directly)
        dc.w    f_wboot-ftab            ; 1  warm boot
        dc.w    f_const-ftab            ; 2  console status
        dc.w    f_conin-ftab            ; 3  console input
        dc.w    f_conout-ftab           ; 4  console output
        dc.w    f_list-ftab             ; 5  list output (SER2)
        dc.w    f_auxout-ftab           ; 6  auxiliary output (SER1)
        dc.w    f_auxin-ftab            ; 7  auxiliary input
        dc.w    f_home-ftab             ; 8  home
        dc.w    f_seldsk-ftab           ; 9  select disk
        dc.w    f_settrk-ftab           ; 10 set track
        dc.w    f_setsec-ftab           ; 11 set sector
        dc.w    f_setdma-ftab           ; 12 set DMA address
        dc.w    f_read-ftab             ; 13 read
        dc.w    f_write-ftab            ; 14 write
        dc.w    f_listst-ftab           ; 15 list status
        dc.w    f_sectran-ftab          ; 16 sector translate
        dc.w    f_auxist-ftab           ; 17 QL: AUX input status
        dc.w    f_getseg-ftab           ; 18 memory region table
        dc.w    f_getiob-ftab           ; 19 get IOBYTE (only stored)
        dc.w    f_setiob-ftab           ; 20 set IOBYTE
        dc.w    f_flush-ftab            ; 21 flush buffers
        dc.w    f_setexc-ftab           ; 22 set exception vector
        dc.w    f_nop-ftab              ; 23
        dc.w    f_nop-ftab              ; 24
        dc.w    f_nop-ftab              ; 25
        dc.w    f_nop-ftab              ; 26
        dc.w    f_nop-ftab              ; 27
        dc.w    f_nop-ftab              ; 28
        dc.w    f_info-ftab             ; 29 QL: BIOS info string -> d0
        dc.w    f_format-ftab           ; 30 QL: format drive d1 as CP/M
        dc.w    f_initdir-ftab          ; 31 QL: initialise CP/M directory d1
        dc.w    f_sercfg-ftab           ; 32 QL: serial port d1 baud d2
        dc.w    f_sermap-ftab           ; 33 QL: AUX port d1, LST port d2
        dc.w    f_serstat-ftab          ; 34 QL: serial port status
        dc.w    f_serflush-ftab         ; 35 QL: empty receive buffer
        dc.w    f_seropen-ftab          ; 36 QL: open / close receiver
        dc.w    f_serpoll-ftab          ; 37 QL: poll the IPC now
        dc.w    f_serget-ftab           ; 38 QL: read the serial configuration
        dc.w    f_rawio-ftab            ; 39 QL: read / write disk sectors
        dc.w    f_cfgadr-ftab           ; 40 QL: address of the configuration
        dc.w    f_cfgset-ftab           ; 41 QL: the configuration has changed
        dc.w    f_gemkey-ftab           ; 42 QL: keys, ticks for a window system
        dc.w    f_gemhook-ftab          ; 43 QL: hooks for it (gem.s)
        dc.w    f_sergetc-ftab          ; 44 QL: byte received by port d1

f_nop:  moveq   #0,d0
        rts

f_wboot:
        bsr     flush_final
        clr.w   ser_drop
        move.w  #$2000,sr
        bsr     ser_closeall
        move.l  gh_wboot,d0             ; a window system takes it?
        beq.s   .ccp
        move.l  d0,a0
        jmp     (a0)
.ccp    clr.l   gh_catch
        clr.l   g_fnt                   ; (it was in the memory of the program)
        move.w  #1,g_font
        jmp     _ccp                    ; resets the stack itself

f_getseg:
        move.l  #mrt_count,d0
        rts

f_info: move.l  #msg_banner,d0
        rts

f_getiob:
        moveq   #0,d0
        move.w  iobyte,d0
        rts
f_setiob:
        move.w  d1,iobyte
        rts

; ---- BIOS 40: address of the configuration block (cfg.inc)
f_cfgadr:
        move.l  #cfg_block,d0
        rts
; ---- BIOS 41: put a changed block to work. The screen is cleared if d1 = 1
f_cfgset:
        move.w  d1,-(sp)
        clr.b   kb_alt
        clr.b   kb_dead
        bsr     set_colours
        bsr     ser_newcfg
        tst.w   (sp)+
        beq.s   .x
        tst.l   gh_gsx                  ; (a window system has the screen)
        bne.s   .x
        bsr     cursor_off
        bsr     cls
.x      moveq   #0,d0
        rts

f_sectran:
        moveq   #0,d0
        move.w  d1,d0
        tst.l   d2
        beq.s   .x
        move.l  d2,a0
        move.b  0(a0,d1.w),d0
.x      rts

; d1.w = exception number, d2.l = new handler, d0 = old handler
f_setexc:
        and.l   #$FF,d1
        cmp.w   #34,d1                  ; trap #2: GSX-68K sits in front of
        bne.s   .n2                     ; the BDOS
        move.l  bdos_trap2,d0
        bne.s   .h2
        move.l  34*4.w,d0
.h2     move.l  d2,bdos_trap2
        lea     gsx_trap2(pc),a0
        move.l  a0,34*4.w
        rts
.n2
        cmp.w   #255,d1                 ; $3FC: writing $3FE toggles the OS card!
        beq.s   .no
        cmp.w   #26,d1                  ; level 2 belongs to the BIOS
        beq.s   .no
        lsl.w   #2,d1
        move.l  d1,a0
        move.l  (a0),d0
        move.l  d2,(a0)
        rts
.no     lsl.w   #2,d1
        move.l  d1,a0
        move.l  (a0),d0
        rts

; =============================================================================
; Level 2 interrupt (ZX8302): 50 Hz frame -> keyboard poll, disk motor timer
; =============================================================================
int_level2:
        movem.l d0-d7/a0-a6,-(sp)
        move.b  PC_INTR,d0
        and.b   #$1F,d0
        move.b  d0,PC_INTR              ; acknowledge (masks stay 0)
        btst    #4,d0
        beq.s   .noext
        move.l  gh_ack,a0
        move.l  gh_int,d1               ; driver of a mouse
        beq.s   .nodrv
        move.l  d1,a0
        move.w  d0,-(sp)
        jsr     (a0)
        move.w  (sp)+,d0
        bra.s   .fdc
.nodrv  tst.b   (a0)                    ; none: only take the interrupt
.fdc    tst.b   fd_busy
        bne.s   .noext
        move.b  FDC+FDC_STAT,d1         ; just in case the TC raises EXTINT
.noext  btst    #3,d0
        beq.s   .out
        addq.l  #1,ticks
        tst.w   motor_timer
        beq.s   .nomot
        subq.w  #1,motor_timer
        bne.s   .nomot
        tst.b   fd_busy
        bne.s   .nomot
        move.b  #0,FDCCTL               ; motor off, deselect
        move.b  #$FF,fd_lastctl
.nomot  tst.b   ser_nopen               ; every frame if a port is open,
        bne.s   .kbd                    ; else every other one
        btst    #0,ticks+3
        bne.s   .nokbd
.kbd    bsr     kbd_poll
.nokbd  move.l  gh_tick,d0
        beq.s   .out
        move.l  d0,a0
        jsr     (a0)
.out    movem.l (sp)+,d0-d7/a0-a6
        rte

        include "con.s"
        include "kbd.s"
        include "ser.s"
        include "fd.s"
        include "disk.s"
        include "qlfs.s"
        include "gsx.s"
        include "gem.s"

; =============================================================================
; messages
; =============================================================================
msg_banner:
        dc.b    $1A
        dc.b    27,")CP/M-68K 1.3",27,"( (c) 1982-1985 Digital Research",13,10
        dc.b    "Sinclair QL BIOS 0.3: Trump Card + QICT OS card, GSX-68K",13,10
        dc.b    "Drives A:-D: = FLP1_-FLP4_, QL disks read only in A: B:",13,10
        dc.b    "Keyboard, colours, serial ports AUX: and LST: -> SETUP",13,10,0
msg_tpa:        dc.b    "K TPA at $",0
msg_crlf:       dc.b    13,10,0
msg_werr:       dc.b    13,10,"BIOS: disk write error. The data are still in memory and will be"
                dc.b    13,10,"      written later: do not change the disk.",13,10,0
msg_lost:       dc.b    13,10,"BIOS: WRITE ERROR ON DRIVE ",0
msg_lost2:      dc.b    ": DATA LOST, the last file written is damaged",7,13,10,0
msg_noram:      dc.b    "BIOS: part of the TPA is not RAM!",13,10,0
msg_unexp:      dc.b    13,10,"BIOS: unexpected exception at $",0
        even

layout: dc.l    SYS_END,BUF_END,TPA_LOW ; (for the symbol table)
font:   incbin  "font.bin"              ; QL ROM font, chars $1F-$7F, 9 bytes
        even
        include "cfg.inc"

code_end:

; =============================================================================
; variables: not stored in the image, cleared by _init (rs = offset counter)
; Keep every group a multiple of 4 bytes so longs/buffers stay aligned.
; =============================================================================
bss_start       equ     (code_end+3)&-4
        rsset   bss_start
mrt_count       rs.w    1               ; memory region table: 1 region
mrt_base        rs.l    1
mrt_len         rs.l    1
                rs.w    1
ticks           rs.l    1

        include "bss.inc"

bss_end         rs.b    0
SYS_END         equ     bss_end

; big buffers in the QL internal RAM (not cleared as a whole)
        rsset   BUFBASE
        include "buf.inc"
BUF_END         rs.b    0
        ifgt    BUF_END-$40000
        fail    "BIOS buffers do not fit in the QL internal RAM"
        endif

TPA_START       equ     $40000
TPA_LOW         equ     (BUF_END+$3FF)&-$400
TPA_BIG         equ     256*1024
TPA_END         equ     CPM_BASE
