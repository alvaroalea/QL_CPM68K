; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; disk.s - CP/M disk functions, track buffer cache, WD1770 driver
;
; Physical disks: 80 cylinders, 2 sides, 9 sectors of 512 bytes (1..9) per
; track side. Physical sector number (LBA) = (cyl*2+side)*9 + sector-1.
; A track side (9 sectors) is read in one go into a track buffer: the QL
; format puts sector ids 1..9 in physical order, so the WD1770 reads them all
; in about one revolution. Writes stay in the buffer (dirty bits) until
; flushed: directory writes, BIOS flush, warm boot, console input wait,
; buffer reuse and drive login.
;
; CP/M disk layout (DPB below): 160 tracks of 36 records (track = cyl*2+side),
; track 0 reserved (sector 1 holds an id), 2K blocks, 128 directory entries.
; =============================================================================

CPM_SPT         equ     36
CPM_TRACKS      equ     160
CPM_DIRREC      equ     CPM_SPT         ; first directory record (track 1)

; ---- disk parameter blocks
        even
dpb_cpm:
        dc.w    CPM_SPT                 ; spt (128 byte records per track)
        dc.b    4,15,0,0                ; bsh blm exm (2K blocks, dsm>255)
        dc.w    356                     ; dsm: (159*36/16)-1
        dc.w    127                     ; drm: 128 directory entries (2 blocks)
        dc.w    $C000                   ; al0 al1
        dc.w    32                      ; cks: removable, check 32 dir records
        dc.w    1                       ; off: 1 reserved track
dpb_ql:                                 ; virtual drive for QDOS disks
        dc.w    64                      ; spt
        dc.b    4,15,0,0                ; 2K blocks
        dc.w    1023                    ; dsm (virtual 2MB)
        dc.w    255                     ; drm: 256 entries = 4 blocks
        dc.w    $F000
        dc.w    64                      ; cks: whole directory
        dc.w    0

; ---- BIOS 9: select disk d1.b, d2 bit 0 = 0 for the first select (login)
f_seldsk:
        moveq   #0,d0
        and.w   #$FF,d1
        cmp.w   #NDRIVES,d1
        bhs.s   .x
        move.w  d1,sel_drv
        lea     drv_type,a0
        btst    #0,d2
        beq.s   .login
        tst.b   0(a0,d1.w)
        bne.s   .ok
.login  bsr     login
.ok     move.w  sel_drv,d1
        mulu    #26,d1
        lea     dphs,a0
        add.l   d1,a0
        move.l  a0,d0
.x      rts

; ---- BIOS 8/10/11/12
f_home: clr.w   sel_trk
        moveq   #0,d0
        rts
f_settrk:
        move.w  d1,sel_trk
        rts
f_setsec:
        move.w  d1,sel_sec
        rts
f_setdma:
        move.l  d1,dma
        rts

; ---- BIOS 21: flush
f_flush:
        bsr     flush_all
        rts

; ---- BIOS 13: read 128 bytes
f_read: st      fd_busy
        move.w  sel_drv,d7
        lea     drv_type,a0
        cmp.b   #DT_QL,0(a0,d7.w)
        bne.s   .cpm
        bsr     ql_read
        bra.s   .x
.cpm    moveq   #-1,d6                  ; (reading)
        bsr     cpm_lba                 ; d1 = lba, d2 = byte offset
        bne.s   .x
        move.w  d7,d0
        bsr     get_sector
        bne.s   .x
        add.w   d2,a0
        move.l  dma,a1
        bsr     copy128
        moveq   #0,d0
.x      bra     disk_done

; ---- BIOS 14: write 128 bytes, d1 = 0 normal, 1 directory, 2 new block
f_write:
        st      fd_busy
        move.w  d1,d6
        move.w  sel_drv,d7
        lea     drv_type,a0
        moveq   #1,d0
        cmp.b   #DT_QL,0(a0,d7.w)
        beq.s   .x                      ; QL disks are read only
        bsr     cpm_lba
        bne.s   .x
        move.w  d7,d0
        bsr     get_sector              ; (a buffer always gets the track)
        bne.s   .x
        add.w   d2,a0
        move.l  dma,a1
        exg     a0,a1
        bsr     copy128
        move.l  cur_tb,a3
        move.w  cur_sec,d0
        move.w  TB_DIRTY(a3),d1
        bset    d0,d1
        move.w  d1,TB_DIRTY(a3)
        moveq   #0,d0
        cmp.w   #1,d6
        bne.s   .x
        move.w  d7,d0                   ; directory write: commit the drive
        bsr     flush_drive
.x      bra     disk_done

disk_done:
        move.w  #MOTOR_TICKS,motor_timer
        clr.b   fd_busy
        lea     drv_last,a0             ; tick of last access, per drive
        move.w  sel_drv,d1
        add.w   d1,d1
        add.w   d1,d1
        move.l  ticks,0(a0,d1.w)
        and.l   #$FF,d0
        rts

; copy 128 bytes (a0) -> (a1), any alignment
copy128:
        move.w  a0,d0
        btst    #0,d0
        bne.s   .bytes
        move.w  a1,d0
        btst    #0,d0
        bne.s   .bytes
        moveq   #128/16-1,d0
.llx      move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        dbra    d0,.llx
        rts
.bytes  moveq   #127,d0
.bbx      move.b  (a0)+,(a1)+
        dbra    d0,.bbx
        rts

; CP/M record -> d1 = lba, d2 = offset in sector; d0/Z = 0 ok, 1 bad
; Reading the first directory record after the drive has been idle for 2 s
; drops its buffers, so a changed disk is noticed by the BDOS checksums.
; d6.w < 0 = reading (a write retried after a long wait must not do it).
cpm_lba:
        move.w  sel_trk,d1
        cmp.w   #CPM_TRACKS,d1
        bhs.s   .bad
        mulu    #CPM_SPT,d1
        move.w  sel_sec,d2
        cmp.w   #CPM_SPT,d2
        bhs.s   .bad
        add.w   d2,d1
        cmp.w   #CPM_DIRREC,d1
        bne.s   .nodir
        tst.w   d6
        bpl.s   .nodir
        move.w  d1,-(sp)
        bsr     check_idle
        move.w  (sp)+,d1
.nodir  moveq   #3,d2
        and.w   d1,d2
        lsl.w   #7,d2
        lsr.w   #2,d1
        moveq   #0,d0
        rts
.bad    moveq   #1,d0
        rts

; if drive d7 was idle > 2 s: write back and forget its buffers
check_idle:
        lea     drv_last,a0
        move.w  d7,d1
        add.w   d1,d1
        add.w   d1,d1
        move.l  ticks,d0
        sub.l   0(a0,d1.w),d0
        cmp.l   #100,d0
        blo.s   .x
        move.w  d7,d0
        bra     drop_drive
.x      rts

; -----------------------------------------------------------------------------
; login drive d1 (= sel_drv): find the disk type, set up its DPH
login:
        move.w  d1,d7
        st      fd_busy
        move.w  d7,d0
        bsr     drop_drive              ; flush + forget buffers
        lea     drv_type,a0
        move.b  #DT_CPM,0(a0,d7.w)
        cmp.w   #NQLDRV,d7
        bhs.s   .set
        move.w  d7,d0
        moveq   #0,d1
        bsr     get_sector              ; cylinder 0 side 0 sector 1
        bne.s   .set
        cmp.l   #'QL5A',(a0)
        bne.s   .set
        move.w  d7,d0
        bsr     ql_mount
        bne.s   .set
        lea     drv_type,a0
        move.b  #DT_QL,0(a0,d7.w)
        move.w  _ro_dsk,d0              ; BDOS read only vector
        bset    d7,d0
        move.w  d0,_ro_dsk
        bra.s   .set2
.set    move.w  _ro_dsk,d0              ; a CP/M disk replacing a QL one
        bclr    d7,d0
        move.w  d0,_ro_dsk
.set2   move.w  d7,d1                   ; DPH: dpb according to the type
        mulu    #26,d1
        lea     dphs,a1
        add.l   d1,a1
        lea     dpb_cpm(pc),a2
        lea     drv_type,a0
        cmp.b   #DT_QL,0(a0,d7.w)
        bne.s   .dpb
        lea     dpb_ql(pc),a0           ; QL: per drive copy, dsm = used
        lea     ql_dpbs,a2
        move.w  d7,d0
        lsl.w   #4,d0
        add.w   d0,a2
        move.l  (a0)+,(a2)
        move.l  (a0)+,4(a2)
        move.l  (a0)+,8(a2)
        move.l  (a0)+,12(a2)
        move.w  ql_nextblk,d0           ; blocks in use (dsm >= 256 keeps
        subq.w  #1,d0                   ; 16 bit block numbers)
        cmp.w   #256,d0
        bhs.s   .dsm
        move.w  #256,d0
.dsm    move.w  d0,6(a2)
.dpb    clr.l   (a1)                    ; no translate table
        clr.w   4(a1)                   ; hiwater
        move.l  #dirbuf,10(a1)
        move.l  a2,14(a1)
        move.w  d7,d1
        mulu    #64,d1
        add.l   #csv_area,d1
        move.l  d1,18(a1)
        move.w  d7,d1
        mulu    #128,d1
        add.l   #alv_area,d1
        move.l  d1,22(a1)
        moveq   #0,d0
        bra     disk_done

; =============================================================================
; BIOS 39: sectors of any disk by number, for the QDOS disk utilities.
; d1.l = parameter block:  0 function.w  2 drive.w  4 sector.w (lba 0-1439)
;   6 buffer.l   functions: 0 read, 1 write (stays in the track buffers),
;   2 write back, 3 write back and forget the disk (it may have changed;
;   the drive is logged in again), 4 = 0 if the drive holds a QL disk
; d0 = 0 ok, 1 error, -1 bad parameter
; =============================================================================
f_rawio:
        move.l  d1,a2
        move.w  2(a2),d7
        cmp.w   #NDRIVES,d7
        bhs     fmt_bad
        move.w  (a2),d6
        cmp.w   #4,d6
        bhi     fmt_bad
        st      fd_busy
        cmp.w   #2,d6
        blo.s   .rw
        beq.s   .fl
        move.w  d7,d0
        cmp.w   #3,d6
        beq.s   .drop
        moveq   #0,d1                   ; 4: a QL disk?
        bsr     get_sector
        bne.s   .err
        cmp.l   #'QL5A',(a0)
        bne.s   .err
        bra.s   .ok
.drop   bsr     drop_drive
        lea     drv_type,a0
        clr.b   0(a0,d7.w)
        bra.s   .res
.fl     move.w  d7,d0
        bsr     flush_drive
.res    tst.l   d0
        bne.s   .err
.ok     moveq   #0,d0
.fin    move.w  #MOTOR_TICKS,motor_timer
        clr.b   fd_busy
        rts
.err    moveq   #1,d0
        bra.s   .fin
.rw     moveq   #0,d1
        move.w  4(a2),d1
        cmp.w   #1440,d1
        bhs.s   .err
        move.w  d7,d0
        bsr     get_sector
        bne.s   .err
        move.l  6(a2),a1
        tst.w   d6
        beq.s   .copy
        exg     a0,a1
        move.l  cur_tb,a3
        move.w  cur_sec,d0
        move.w  TB_DIRTY(a3),d1
        bset    d0,d1
        move.w  d1,TB_DIRTY(a3)
.copy   move.w  #511,d0
.c      move.b  (a0)+,(a1)+
        dbra    d0,.c
        bra.s   .ok

; =============================================================================
; BIOS 30/31: prepare a CP/M disk in drive d1.w
;   30 = format all 160 track sides (destroys everything) + 31
;   31 = write the id sector and an empty directory (quick, on a formatted
;        disk, e.g. one formatted by the QL)
; d0 = 0 ok, else error
; =============================================================================
f_format:
        cmp.w   #NDRIVES,d1
        bhs     fmt_bad
        st      fd_busy
        move.w  d1,d7
        move.w  d7,d0
        bsr     drop_drive
        bsr     flush_final             ; (the other drives)
        st      fd_busy
        bsr     drop_all_buffers        ; the cache becomes the track image
        moveq   #0,d6                   ; track side 0..159
.ts     bsr     fmt_track
        move.l  d0,-(sp)
        bsr     drop_all_buffers        ; (the image covers the header of one)
        move.l  (sp)+,d0
        bne     fmt_err
        addq.w  #1,d6
        cmp.w   #CPM_TRACKS,d6
        blo.s   .ts
        move.w  d7,d1
        bra.s   initdir

f_initdir:
        cmp.w   #NDRIVES,d1
        bhs     fmt_bad
        st      fd_busy
        move.w  d1,d7
        move.w  d7,d0
        bsr     drop_drive
; write the id sector (lba 0), empty lba 1-8 and the directory (lba 9-16)
initdir:
        moveq   #0,d6                   ; lba
.ssx      lea     fmt_sector,a1
        move.w  #511,d0
        moveq   #0,d1
        cmp.w   #9,d6
        blo.s   .f
        moveq   #-$1B,d1                ; $E5
.f      move.b  d1,(a1)+
        dbra    d0,.f
        tst.w   d6
        bne.s   .wwx
        lea     fmt_sector,a1           ; id sector
        lea     cpm_id(pc),a0
.id     move.b  (a0)+,(a1)+
        bne.s   .id
.wwx      move.w  d6,d2
        and.l   #$FFFF,d2
        divu    #SECS,d2
        move.l  d2,d4
        swap    d4
        addq.w  #1,d4                   ; sector id
        moveq   #1,d3
        and.w   d2,d3                   ; side
        lsr.w   #1,d2                   ; cylinder
        move.w  d7,d1
        lea     fmt_sector,a1
        moveq   #3,d5
.r      moveq   #1,d0
        bsr     fd_sector
        beq.s   .ok
        dbra    d5,.r
        bra.s   fmt_err
.ok     addq.w  #1,d6
        cmp.w   #17,d6
        blo.s   .ssx
        lea     drv_type,a0
        clr.b   0(a0,d7.w)              ; force a new login
        moveq   #0,d0
        bra     disk_done
fmt_err:
        moveq   #1,d0
        bra     disk_done
fmt_bad:
        moveq   #-1,d0
        rts

cpm_id: dc.b    "CP/M-68K QL disk, 80x2x9x512",0
        even

