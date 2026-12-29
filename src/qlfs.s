; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; =============================================================================
; qlfs.s - QDOS (level 1, 'QL5A', 720K DD) disks as read only CP/M drives
;
; QDOS disk: logical sector 0-2 = map. Map header (QDOS flp_ offsets):
;   0 'QL5A'  4 name[10]  14 random.w  16 update count.l  20 free.w
;   22 good.w  24 total.w  26 sectors/track.w  28 sectors/cylinder.w
;   30 tracks.w  32 sectors/group (allc).w  34 dir end: sector.w byte.w
;   38 track skew (soff).w  40 log->phys table[18] (bit 7 = side)
;   96 map: 3 bytes per group, 12 bit file number + 12 bit block number
; File 0 = directory: 64 byte entries, entry n describes file n:
;   0 length.l (includes the 64 byte header)  5 type.b  14 name length.w
;   16 name[36].  Every file starts with a copy of its 64 byte header.
;
; The CP/M view (dpb_ql): 2K blocks, directory = blocks 0-3 (256 entries)
; built in RAM at login; each QDOS file gets consecutive virtual blocks
; from block 4. Reading a virtual block reads the QDOS file through the map.
; The drive is put in the BDOS read only vector (the files are not marked
; R/O, PIP would copy the attribute).
; =============================================================================

QC_MAP          equ     0               ; 1536 bytes (3 sectors)
QC_DIR          equ     1536            ; 256 x 32 bytes CP/M directory
QC_FTAB         equ     QC_DIR+8192     ; 256 x 12: file.w start.w nblk.w pad.w len.l
QC_NF           equ     QC_FTAB+256*12  ; .w number of files
QC_SIZE         equ     QC_NF+4
QL_DIRENT       equ     256
QL_FIRSTBLK     equ     4
QL_MAXBLK       equ     1024

; a5 = context of drive d0
ql_ctx: move.l  d0,-(sp)
        mulu    #QC_SIZE,d0
        add.l   #qlctx,d0
        move.l  d0,a5
        move.l  (sp)+,d0
        rts

; ---- mount drive d0 (sector 0 known to start with QL5A). d0/Z = 0 ok
ql_mount:
        movem.l d1-d7/a0-a5,-(sp)
        move.w  d0,d7
        bsr     ql_ctx
        clr.w   ql_lastf                ; forget the map lookup cache
        move.w  #-1,ql_lastf
        move.w  d7,d0
        moveq   #0,d1                   ; logical 0 = lba 0
        bsr     get_sector
        bne     .bad
        lea     QC_MAP(a5),a1
        bsr     copy512
        cmp.w   #9,26(a5)               ; DD only: 9 sectors/track
        bne     .bad
        cmp.w   #18,28(a5)
        bne     .bad
        move.w  32(a5),d0               ; sectors per group 1..8
        beq     .bad
        cmp.w   #8,d0
        bhi     .bad
        move.w  24(a5),d1               ; total sectors -> groups
        and.l   #$FFFF,d1
        divu    d0,d1
        mulu    #3,d1
        add.l   #96,d1
        cmp.l   #1536,d1
        bhi     .bad
        moveq   #1,d6                   ; logical sectors 1 and 2
.ms     move.w  d6,d0
        bsr     ql_lba
        move.w  d7,d0
        bsr     get_sector
        bne     .bad
        move.w  d6,d1
        mulu    #512,d1
        lea     QC_MAP(a5,d1.l),a1
        bsr     copy512
        addq.w  #1,d6
        cmp.w   #3,d6
        blo.s   .ms
        bsr     ql_builddir
        moveq   #0,d0
        movem.l (sp)+,d1-d7/a0-a5
        rts
.bad    moveq   #1,d0
        movem.l (sp)+,d1-d7/a0-a5
        rts

copy512:
        move.w  #512/4-1,d0
.llx      move.l  (a0)+,(a1)+
        dbra    d0,.llx
        rts

; logical sector d0 -> lba d1 (map a5)
ql_lba: movem.l d0/d2-d3,-(sp)
        and.l   #$FFFF,d0
        divu    28(a5),d0               ; / sectors per cylinder
        move.w  d0,d2                   ; cylinder
        swap    d0                      ; sector in cylinder
        moveq   #0,d1
        move.b  40(a5,d0.w),d1          ; translated: bit 7 side
        moveq   #0,d3
        bclr    #7,d1
        beq.s   .s0
        moveq   #1,d3
.s0     move.w  d2,d0
        mulu    38(a5),d0               ; skew per track
        add.l   d0,d1
        divu    26(a5),d1
        swap    d1                      ; sector 0..8
        add.w   d2,d2
        add.w   d3,d2                   ; track side
        mulu    #SECS,d2
        add.w   d2,d1
        and.l   #$FFFF,d1
        movem.l (sp)+,d0/d2-d3
        rts

; group of file d0 block d1 -> d0 (-1 if none). map a5
ql_group:
        cmp.w   ql_lastf,d0
        bne.s   .scan
        cmp.w   ql_lastb,d1
        bne.s   .scan
        cmp.l   ql_lastctx,a5
        bne.s   .scan
        move.w  ql_lastg,d0
        rts
.scan   movem.l d1-d5/a0,-(sp)
        move.w  d0,ql_lastf
        move.w  d1,ql_lastb
        move.l  a5,ql_lastctx
        move.w  24(a5),d5
        and.l   #$FFFF,d5
        divu    32(a5),d5               ; groups
        lea     QC_MAP+96(a5),a0
        moveq   #0,d0
.llx      cmp.w   d5,d0
        bhs.s   .none
        moveq   #0,d2
        move.b  (a0)+,d2
        lsl.w   #8,d2
        move.b  (a0)+,d2                ; ffff ffff ffff bbbb
        moveq   #0,d4
        move.b  (a0)+,d4                ; bbbb bbbb
        move.w  d2,d1
        lsr.w   #4,d1                   ; file
        cmp.w   ql_lastf,d1
        bne.s   .n
        and.w   #$0F,d2
        lsl.w   #8,d2
        or.w    d4,d2                   ; block
        cmp.w   ql_lastb,d2
        beq.s   .f
.n      addq.w  #1,d0
        bra.s   .llx
.none   moveq   #-1,d0
.f      move.w  d0,ql_lastg
        movem.l (sp)+,d1-d5/a0
        rts

; read d2.w bytes (<= 512) of QDOS file d0 at byte position d1.l into (a1)+
; drive d7, map a5. d0/Z = 0 ok
ql_fread:
        movem.l d1-d6/a0,-(sp)
        move.w  d0,d6
.loop   tst.w   d2
        beq.s   .ok
        move.w  32(a5),d3
        mulu    #512,d3                 ; bytes per group
        move.l  d1,d4
        divu    d3,d4                   ; d4.w = block, high = offset
        move.l  d4,d5
        swap    d5                      ; offset in group
        move.w  d6,d0
        move.l  d1,-(sp)
        move.w  d4,d1
        bsr     ql_group
        move.l  (sp)+,d1
        tst.w   d0
        bmi.s   .err
        mulu    32(a5),d0               ; first logical sector of the group
        move.w  d5,d3
        lsr.w   #8,d3
        lsr.w   #1,d3                   ; sector in group
        add.w   d3,d0
        and.w   #511,d5                 ; offset in sector
        move.l  d1,-(sp)
        bsr     ql_lba
        move.w  d7,d0
        bsr     get_sector
        move.l  (sp)+,d1
        tst.l   d0
        bne.s   .err
        add.w   d5,a0
        move.w  #512,d3
        sub.w   d5,d3                   ; bytes left in the sector
        cmp.w   d2,d3
        bls.s   .n
        move.w  d2,d3
.n      sub.w   d3,d2
        add.l   d3,d1
        subq.w  #1,d3
.c      move.b  (a0)+,(a1)+
        dbra    d3,.c
        bra.s   .loop
.ok     moveq   #0,d0
        movem.l (sp)+,d1-d6/a0
        rts
.err    moveq   #1,d0
        movem.l (sp)+,d1-d6/a0
        rts

; ---- build the CP/M directory of drive d7 (context a5)
ql_builddir:
        lea     QC_DIR(a5),a0           ; empty directory
        move.w  #8192/4-1,d0
        move.l  #$E5E5E5E5,d1
.e      move.l  d1,(a0)+
        dbra    d0,.e
        clr.w   QC_NF(a5)
        move.w  #QL_FIRSTBLK,ql_nextblk
        clr.w   ql_nextent
        move.w  34(a5),d0               ; directory length: sector, byte
        mulu    #512,d0
        moveq   #0,d1
        move.w  36(a5),d1
        add.l   d1,d0
        lsr.l   #6,d0                   ; entries
        cmp.l   #1000,d0
        bls.s   .n
        move.l  #1000,d0
.n      move.w  d0,ql_ndir
        moveq   #1,d6                   ; entry 0 = the directory itself
.ent    cmp.w   ql_ndir,d6
        bhs     .done
        moveq   #0,d0
        moveq   #0,d1
        move.w  d6,d1
        lsl.l   #6,d1
        moveq   #64,d2
        lea     ql_hdr,a1
        bsr     ql_fread
        bne     .next
        lea     ql_hdr,a0
        move.l  (a0),d4                 ; length incl. header
        sub.l   #64,d4
        bmi     .next
        cmp.b   #$FF,5(a0)              ; level 2 sub directory
        beq     .next
        move.w  14(a0),d0
        beq     .next
        cmp.w   #36,d0
        bhi     .next
        ; blocks and entries needed
        move.l  d4,d5
        add.l   #2047,d5
        moveq   #11,d1
        lsr.l   d1,d5                   ; blocks
        move.w  ql_nextblk,d1
        add.w   d5,d1
        cmp.w   #QL_MAXBLK,d1
        bhi     .next                   ; no virtual space left
        move.l  d4,d3
        add.l   #16383,d3
        moveq   #14,d1
        lsr.l   d1,d3                   ; extents (16K each)
        bne.s   .x1
        moveq   #1,d3
.x1     move.w  ql_nextent,d1
        add.w   d3,d1
        cmp.w   #QL_DIRENT,d1
        bhi     .done                   ; directory full
        ; name
        lea     16(a0),a0
        lea     ql_name,a1
        bsr     ql_cpmname
        bsr     ql_unique
        ; file table entry
        move.w  QC_NF(a5),d0
        mulu    #12,d0
        lea     QC_FTAB(a5),a1
        add.l   d0,a1
        move.w  d6,(a1)+                ; QDOS file number
        move.w  ql_nextblk,(a1)+        ; first virtual block
        move.w  d5,(a1)+                ; blocks
        clr.w   (a1)+
        move.l  d4,(a1)+                ; data length
        addq.w  #1,QC_NF(a5)
        ; extents
        move.l  d4,d2
        add.l   #127,d2
        lsr.l   #7,d2                   ; records
        moveq   #0,d1                   ; extent number
.ext    move.w  ql_nextent,d0
        lsl.w   #5,d0
        lea     QC_DIR(a5),a1
        add.w   d0,a1
        addq.w  #1,ql_nextent
        clr.b   (a1)+                   ; user 0
        lea     ql_name,a0
        moveq   #10,d0
.nm     move.b  (a0)+,(a1)+
        dbra    d0,.nm
        move.b  d1,d0
        and.b   #31,d0
        move.b  d0,(a1)+                ; EX
        clr.b   (a1)+                   ; S1
        move.w  d1,d0
        lsr.w   #5,d0
        move.b  d0,(a1)+                ; S2
        move.l  d2,d0
        cmp.l   #128,d0
        bls.s   .rc
        moveq   #0,d0
        move.b  #128,d0
.rc     move.b  d0,(a1)+                ; RC
        moveq   #7,d3                   ; 8 block numbers, little endian
        move.w  d1,d0
        lsl.w   #3,d0                   ; first block of the extent
.bl     cmp.w   d5,d0
        bhs.s   .b0
        move.w  d0,-(sp)
        add.w   ql_nextblk,d0
        move.b  d0,(a1)+
        lsr.w   #8,d0
        move.b  d0,(a1)+
        move.w  (sp)+,d0
        bra.s   .b1
.b0     clr.b   (a1)+
        clr.b   (a1)+
.b1     addq.w  #1,d0
        dbra    d3,.bl
        addq.w  #1,d1
        sub.l   #128,d2
        bgt.s   .ext
        add.w   d5,ql_nextblk
.next   addq.w  #1,d6
        bra     .ent
.done   rts

; QDOS name at (a0) (word length at -2(a0)) -> 11 char CP/M name at (a1)
; "cpm68k_bin" -> CPM68K  BIN, the last '_' or '.' with 1-3 chars after it
; separates the type.
ql_cpmname:
        movem.l d0-d4/a0-a2,-(sp)
        move.w  -2(a0),d0               ; length
        move.l  a1,a2
        moveq   #10,d1
.sp     move.b  #' ',(a2)+
        dbra    d1,.sp
        move.w  d0,d2                   ; split point = length (no type)
        move.w  d0,d1
.find   subq.w  #1,d1
        ble.s   .nosplit
        move.b  0(a0,d1.w),d3
        cmp.b   #'_',d3
        beq.s   .sep
        cmp.b   #'.',d3
        bne.s   .find
.sep    move.w  d0,d4
        sub.w   d1,d4
        subq.w  #1,d4                   ; chars after the separator
        beq.s   .nosplit
        cmp.w   #3,d4
        bhi.s   .nosplit
        move.w  d1,d2
.nosplit
        moveq   #0,d1                   ; name part
        move.l  a1,a2
.n      cmp.w   d2,d1
        bhs.s   .typ
        cmp.w   #8,d1
        bhs.s   .typ
        move.b  0(a0,d1.w),d3
        bsr.s   .conv
        move.b  d3,(a2)+
        addq.w  #1,d1
        bra.s   .n
.typ    lea     8(a1),a2
        move.w  d2,d1
        addq.w  #1,d1
        moveq   #0,d4
.t      cmp.w   d0,d1
        bhs.s   .x
        cmp.w   #3,d4
        bhs.s   .x
        move.b  0(a0,d1.w),d3
        bsr.s   .conv
        move.b  d3,(a2)+
        addq.w  #1,d1
        addq.w  #1,d4
        bra.s   .t
.x      cmp.b   #' ',(a1)               ; empty name?
        bne.s   .x2
        move.b  #'-',(a1)
.x2     movem.l (sp)+,d0-d4/a0-a2
        rts
.conv   cmp.b   #'a',d3
        blo.s   .c1
        cmp.b   #'z',d3
        bhi.s   .c1
        sub.b   #32,d3
        rts
.c1     cmp.b   #' ',d3
        bls.s   .bad
        cmp.b   #$7F,d3
        bhs.s   .bad
        move.l  a0,-(sp)
        lea     badch(pc),a0
.c2     tst.b   (a0)
        beq.s   .okc
        cmp.b   (a0)+,d3
        bne.s   .c2
        move.l  (sp)+,a0
.bad    moveq   #'-',d3
        rts
.okc    move.l  (sp)+,a0
        rts
badch:  dc.b    ".,;:=?*[]<>|",0
        even

; make ql_name different from every name already in the directory
ql_unique:
        movem.l d0-d3/a0-a2,-(sp)
        moveq   #'1',d3
.again  lea     QC_DIR(a5),a0
        move.w  ql_nextent,d2
.llx      subq.w  #1,d2
        bmi.s   .uniq
        lea     1(a0),a1
        lea     ql_name,a2
        moveq   #10,d0
.c      move.b  (a1)+,d1
        and.b   #$7F,d1
        cmp.b   (a2)+,d1
        bne.s   .diff
        dbra    d0,.c
        ; same name: change the last character of the name part
        lea     ql_name+7,a1
.lc     cmp.b   #' ',(a1)
        bne.s   .set
        cmp.l   #ql_name,a1
        beq.s   .set
        subq.l  #1,a1
        bra.s   .lc
.set    move.b  d3,(a1)
        addq.b  #1,d3
        cmp.b   #'9'+1,d3
        bne.s   .again
        moveq   #'A',d3
        bra.s   .again
.diff   lea     32(a0),a0
        bra.s   .llx
.uniq   movem.l (sp)+,d0-d3/a0-a2
        rts

; ---- BIOS read for a QL drive (d7 = drive). d0 = 0 ok
ql_read:
        move.w  d7,d0
        bsr     ql_ctx
        move.w  sel_sec,d1
        cmp.w   #64,d1
        bhs     .bad
        move.w  sel_trk,d0
        cmp.w   #QL_MAXBLK*16/64,d0
        bhs     .bad
        lsl.w   #6,d0
        add.w   d1,d0                   ; record
        cmp.w   #QL_DIRENT/4,d0
        bhs.s   .data
        ; directory record
        tst.w   d0
        bne.s   .dir
        move.w  d0,-(sp)
        bsr     ql_check
        move.w  (sp)+,d0
.dir    lsl.w   #7,d0
        lea     QC_DIR(a5),a0
        add.w   d0,a0
        move.l  dma,a1
        bsr     copy128
        moveq   #0,d0
        rts
.data   move.w  d0,d1
        lsr.w   #4,d1                   ; block
        lea     QC_FTAB(a5),a0
        move.w  QC_NF(a5),d2
.f      subq.w  #1,d2
        bmi.s   .eof
        move.w  2(a0),d3
        cmp.w   d3,d1
        blo.s   .nf
        add.w   4(a0),d3
        cmp.w   d3,d1
        blo.s   .found
.nf     lea     12(a0),a0
        bra.s   .f
.found  sub.w   2(a0),d1
        moveq   #11,d3
        and.l   #$FFFF,d1
        lsl.l   d3,d1
        and.w   #15,d0
        lsl.w   #7,d0
        add.l   d0,d1                   ; offset in the data
        move.l  8(a0),d2
        sub.l   d1,d2                   ; bytes left
        ble.s   .eof
        cmp.l   #128,d2
        bls.s   .cnt
        moveq   #0,d2
        move.b  #128,d2
.cnt    move.w  (a0),d0                 ; QDOS file
        add.l   #64,d1                  ; skip the header
        move.l  dma,a1
        move.w  d2,-(sp)
        bsr     ql_fread
        move.w  (sp)+,d2
        tst.l   d0
        bne.s   .bad
        move.w  #128,d1                 ; pad the last record with ^Z
        sub.w   d2,d1
        bra.s   .pe
.pad    move.b  #$1A,(a1)+
.pe     dbra    d1,.pad
        moveq   #0,d0
        rts
.eof    move.l  dma,a1
        moveq   #127,d1
.ef     move.b  #$1A,(a1)+
        dbra    d1,.ef
        moveq   #0,d0
        rts
.bad    moveq   #1,d0
        rts

; first directory record of a QL drive after > 2 s idle: has the disk
; changed? re-read sector 0 and compare the map header.
ql_check:
        lea     drv_last,a0
        move.w  d7,d1
        add.w   d1,d1
        add.w   d1,d1
        move.l  ticks,d0
        sub.l   0(a0,d1.w),d0
        cmp.l   #100,d0
        blo.s   .x
        move.w  d7,d0
        bsr     drop_drive
        move.w  d7,d0
        moveq   #0,d1
        bsr     get_sector
        bne.s   .gone
        moveq   #96/4-1,d0
        lea     QC_MAP(a5),a1
.c      cmp.l   (a0)+,(a1)+
        dbne    d0,.c
        beq.s   .x                      ; same disk
        move.w  d7,d0
        bsr     get_sector
        cmp.l   #'QL5A',(a0)
        bne.s   .gone
        move.w  d7,d0
        bsr     ql_mount                ; another QL disk: new directory
        beq.s   .x
.gone   lea     QC_DIR(a5),a0           ; not a QL disk any more: an empty
        move.w  #8192/4-1,d0            ; directory makes the BDOS log the
        move.l  #$E5E5E5E5,d1           ; drive in again (checksums)
.e      move.l  d1,(a0)+
        dbra    d0,.e
        clr.w   QC_NF(a5)                ; (the type stays QL until then)
.x      rts
