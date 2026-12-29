; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; buf.inc - big BIOS buffers in the QL internal RAM ($28000-$3FFFF)
trkbuf          rs.b    NTRKBUF*TB_SIZE ; track buffers (also format image)
fmt_sector      rs.b    512
csv_area        rs.b    NDRIVES*64      ; directory check vectors
alv_area        rs.b    NDRIVES*128     ; allocation vectors (dsm <= 1023)
qlctx           rs.b    NQLDRV*QC_SIZE  ; QDOS disk contexts
g_pts           rs.w    MAXPTS*2        ; GSX: PTSIN in device units
g_tmp           rs.w    MAXPTS*2        ; GSX: generated polygons
g_xs            rs.w    MAXPTS          ; GSX: scan line crossings
serbuf         rs.b    2*SER_RXSZ      ; serial receive rings
