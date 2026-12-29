; SPDX-License-Identifier: GPL-3.0-only
; Copyright (C) 2026 Alvaro Alea
; bss.inc - BIOS variables in fast RAM (after the code), cleared at cold start
dma             rs.l    1
cur_tb          rs.l    1
age_ctr         rs.l    1
ql_lastctx      rs.l    1
drv_last        rs.l    NDRIVES         ; tick of the last access per drive
sel_drv         rs.w    1
sel_trk         rs.w    1
sel_sec         rs.w    1
cur_sec         rs.w    1
motor_timer     rs.w    1
cur_x           rs.w    1
cur_y           rs.w    1
esc_state       rs.w    1
esc_row         rs.w    1
kb_head         rs.w    1
kb_tail         rs.w    1
kb_last         rs.w    1
kb_rep          rs.w    1
ql_lastf        rs.w    1
ql_lastb        rs.w    1
ql_lastg        rs.w    1
ql_nextblk      rs.w    1
ql_nextent      rs.w    1
ql_ndir         rs.w    1
                rs.w    1
fd_plug         rs.w    1               ; 0, or 4 with the add-on for four drives
drv_type        rs.b    NDRIVES
headpos         rs.b    NDRIVES
fd_lastctl      rs.b    1
fd_lastdrv      rs.b    1
fd_busy         rs.b    1
need_settle     rs.b    1
inverse         rs.b    1
cur_vis         rs.b    1
caps            rs.b    1
kb_scan         rs.b    1
kb_mods         rs.b    1               ; last SHIFT/CTRL/ALT (4/2/1)
kb_gem          rs.b    1               ; GEM key codes
kb_brk          rs.b    1               ; CTRL+C typed (cleared by who waits)
kb_alt          rs.b    1               ; second alphabet (Greek) on
kbuf            rs.w    KBUFSZ          ; scan << 8 | character
dphs            rs.b    NDRIVES*26
dirbuf          rs.b    128
ql_hdr          rs.b    64
ql_name         rs.b    12
ql_dpbs         rs.b    NQLDRV*16
; GSX-68K
bdos_trap2      rs.l    1
g_contrl        rs.l    1
g_intin         rs.l    1
g_ptsin         rs.l    1
g_intout        rs.l    1
g_ptsout        rs.l    1
g_patp          rs.l    1
g_fnt           rs.l    1               ; font of the program (.FNT), or 0
g_font          rs.w    1               ; 1, 2. (font1_tab: from here to g_fmask)
g_fw            rs.w    1               ; cell
g_fh            rs.w    1
g_ftop          rs.w    1               ; rows of the cell over the base line
g_fch           rs.w    1               ; height of a capital letter
g_fmask         rs.b    2               ; pixels of a row
g_glyph         rs.w    16              ; (only the high bytes; the low ones are 0)
g_npts          rs.w    1
g_wmode         rs.w    1
g_ltype         rs.w    1
g_lcol          rs.w    1
g_lpat          rs.w    1
g_mtype         rs.w    1
g_mcol          rs.w    1
g_mscale        rs.w    1
g_tcol          rs.w    1
g_tscale        rs.w    1
g_fint          rs.w    1
g_fstyle        rs.w    1
g_fcol          rs.w    1
g_locx          rs.w    1
g_locy          rs.w    1
g_inmode        rs.w    4               ; locator valuator choice string
g_rgb           rs.w    24              ; requested colours
g_pal           rs.b    8               ; index -> QL colour (2 green, 1 red)
g_c             rs.b    1               ; current QL colour
g_open          rs.b    1
g_gcur          rs.b    1               ; graphic cursor shown
g_rc            rs.b    1               ; raster coordinates (GEM)
; serial ports (ser.s)
ser_rxh         rs.w    2               ; receive ring: head (written by the IRQ)
ser_rxt         rs.w    2               ;                tail (read by CP/M)
ser_ovr         rs.w    2               ; bytes lost: ring full
kb_k1           rs.w    1               ; keyboard polls: 25 (50 Hz poll: 50)
kb_k2           rs.w    1               ;                  2 (4)
ser_open        rs.b    2               ; IPC receiver open
ser_drop        rs.b    2               ; peer not ready, given up with CTRL+C
ser_ctl         rs.b    1               ; last PC_TCTRL value
ser_nopen       rs.b    1               ; open receivers
ser_herm        rs.b    1               ; 1 = the IPC is a Hermes
ser_rxl         rs.b    1               ; 8049: port whose speed rules
ipc_stat        rs.b    1               ; last IPC status byte
kb_dead         rs.b    1               ; dead key typed ($FE / $FF, 0 = none)
; console colours, worked out from the configuration
col_ag          rs.w    1               ; ink: green plane, pixels = glyph & a ^ b
col_ar          rs.w    1               ;      red plane
col_hg          rs.w    2               ; highlight, the same (keep together)
col_bg          rs.w    1               ; paper
col_br          rs.w    1
col_fill        rs.l    1               ; 16 pixels of paper
iobyte          rs.w    1
sav_x           rs.w    1               ; ESC j / ESC k
sav_y           rs.w    1
                rs.w    1
; hooks of a window system (gem.s; the order is known outside)
gh_gsx          rs.l    1
gh_int          rs.l    1
gh_tick         rs.l    1
gh_move         rs.l    1
gh_but          rs.l    1
gh_conin        rs.l    1
gh_const        rs.l    1
gh_conout       rs.l    1
gh_wboot        rs.l    1
gh_catch        rs.l    1
gh_exit         rs.l    1
gh_lock         rs.w    1
gh_port         rs.w    1
gh_end          rs.l    1
gh_ack          rs.l    1               ; (stays when the rest is cleared)
gk_shift        rs.w    1               ; SHIFT CTRL ALT, and when they were read
gk_when         rs.l    1
