/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * qlemu.c - test harness for CP/M-68K on the Sinclair QL
 *
 * Emulates just enough of: 68008 (Musashi 68000 core, address errors on),
 * QL ROM + RAM, ZX8302 (frame interrupt, 65536 Hz bit, IPC link with a
 * keyboard), ZX8301 screen (OCR of the text, PPM dump), Trump Card RAM and
 * WD1770 + drive latch with raw 720K disk images, and the QICT OS card
 * (1K RAM on $000-$3FF switched by any write cycle to $3FE).
 *
 * usage: qlemu ROM LOADER SCRIPT
 * script commands (one per line, # comments):
 *   disk N FILE [ro]   attach raw 737280 byte image to drive N (0..3)
 *   nocard             no OS card fitted
 *   sermouse PORT msys|micr   the mouse is a serial one
 *   qimsi              the mouse is a QIMSI (PS/2, ROM port), not a QIMI
 *   addon              four drives add-on (74LS138) in the Trump Card
 *   latch              OS card modified to latch (set, not toggle)
 *   start ADDR         load LOADER at ADDR and CALL it in user mode
 *   run MS             run MS milliseconds of emulated time
 *   wait TEXT MS       run until TEXT is on the screen (fail after MS)
 *   type TEXT          queue keys (\n = ENTER, \e = ESC, ^X = CTRL+X)
 *   screen             print the screen text
 *   ppm FILE           dump the screen
 *   save N FILE        write a disk image back
 *   expect TEXT        fail if TEXT is not on the screen
 *   trace              print the last executed PCs
 *   hermes             the IPC is a Hermes, not an 8049
 *   serrate PORT BAUD [nohs]  the peer sends at BAUD, byte by byte, and obeys
 *                      the handshake (nohs: it does not). Without this command
 *                      what it sends is in the IPC at once and never damaged
 *   serin PORT TEXT / serseq PORT N   the peer sends TEXT / N bytes A-Z A-Z ...
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <signal.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include "m68k.h"

#define CLK 7500000ULL
#define FRAME (CLK / 50)
#define MS(x) ((uint64_t)(x) * (CLK / 1000))

static uint8_t snapbuf[0x8000];
#define MEMSZ 0x1000000                 /* 16MB of address space */
static uint8_t mem[MEMSZ];
static uint8_t rom[0xC000];
static uint8_t tcrom[0x8000];
static int have_tcrom;
static uint8_t card[0x400];
static int card_present = 1, card_latch = 0, card_on = 0;
static uint64_t base_cycles;
static int failed = 0;
static uint8_t font[97 * 9];

static uint64_t now(void) { return base_cycles + m68k_cycles_run(); }

/* ------------------------------------------------------------ 8302 */
static uint8_t pc_pending;
static uint64_t next_frame = FRAME;

static void update_irq(void)
{
    m68k_set_irq((pc_pending & 0x1F) ? 2 : 0);
}

/* IPC */
static int ipc_reply[1024], ipc_rlen, ipc_rpos, ipc_bit7;
static uint32_t ipc_acc;
static int ipc_nbits, ipc_cmd = -1, ipc_need;
static struct { int key, mods; } kq[4096];
static int kq_head, kq_tail;
static uint64_t kq_next;

static void ipc_put(int v, int bits)
{
    for (int i = bits - 1; i >= 0; i--)
        ipc_reply[ipc_rlen++] = (v >> i) & 1;
}

static int ipc_params(int c)
{
    switch (c) {
    case 9: case 12: case 13: return 4;
    case 10: return 64;
    case 15: return 8;
    default: return 0;
    }
}

/* serial ports: ZX8302 transmit + IPC receive (SER1 = 0, SER2 = 1) */
static uint8_t ser_ctl;                         /* last write to $18002 */
static unsigned char ser_out[2][65536];
static int ser_outn[2], ser_outbaud[2] = {-1, -1};
static unsigned char ser_in[2][65536];
static int ser_inh[2], ser_int[2], ser_open[2], ser_hold[2];
static int ser_ipcbaud = -1;
static uint64_t ser_txbusy;
static const int ser_rates[8] = {19200, 9600, 4800, 2400, 1200, 600, 300, 75};

/* The line of a port with "serrate". An 8049 samples with the clock that the
 * ZX8302 makes for the transmit speed, and has one receiver that listens to the
 * open ports in turns (how long each turn lasts is only roughly right here).
 * A Hermes has its own clock, a speed per port and hears both at once. */
static int hermes, herm_on, herm_rxb[2] = {1, 1}, herm_lock[2];
static struct {
    int rate, nohs, busy, heard, bad, n;
    uint64_t end;
    unsigned char buf[32];
} sline[2];
static int turn, turn_n, line_lost;
static uint64_t turn_t;

static int line_cts(int p)
{
    if (!ser_open[p]) return 0;
    return hermes ? sline[p].n < 28 : turn == p && sline[p].n < 20;
}
static void line_step(void)
{
    for (int p = 0; p < 2; p++) {
        if (!sline[p].rate) continue;
        uint64_t len = CLK * 10 / sline[p].rate;
        for (;;) {
            if (sline[p].busy) {
                if (now() < sline[p].end) break;
                int v = ser_in[p][ser_int[p]++], cap = hermes ? 31 : 23;
                int r = hermes ? herm_rxb[p] : ser_ctl & 7;
                sline[p].busy = 0;
                if (ser_rates[r] != sline[p].rate || (!hermes && ser_ipcbaud != r))
                    sline[p].bad = 1;
                if (!sline[p].heard || !ser_open[p] || sline[p].n >= cap) line_lost++;
                else sline[p].buf[sline[p].n++] = sline[p].bad ? '?' : v;
                if (turn == p) { turn_n++; turn_t = now(); }
            }
            if (!hermes && turn == p && turn_n >= 16 && ser_open[!p]) break;
            if (ser_inh[p] == ser_int[p] || !(sline[p].nohs || line_cts(p))) break;
            if (now() - sline[p].end > 4000) sline[p].end = now();
            sline[p].end += len;
            sline[p].busy = 1;
            sline[p].bad = 0;
            sline[p].heard = hermes || (ser_open[p] && turn == p);
        }
    }
    if (!hermes && !sline[turn].busy && ser_open[!turn] &&
        (turn_n >= 16 || !line_cts(turn) || now() - turn_t > MS(1))) {
        turn = !turn;
        turn_n = 0;
        turn_t = now();
    }
}
static int ser_avail(int p) { return sline[p].rate ? sline[p].n : ser_inh[p] - ser_int[p]; }

static int key_ready(void) { return kq_head != kq_tail && now() >= kq_next; }

static int ipclog;
static void ipc_exec(void)
{
    ipc_rlen = ipc_rpos = 0;
    if (ipclog) printf("IPC cmd %d par %X\n", ipc_cmd, ipc_acc);
    switch (ipc_cmd) {
    case 1:
        ipc_put((key_ready() ? 1 : 0) | (ser_open[0] && ser_avail(0) ? 0x10 : 0) |
                (ser_open[1] && ser_avail(1) ? 0x20 : 0), 8);
        break;
    case 2: case 3: ser_open[ipc_cmd - 2] = 1; break;
    case 4: case 5: ser_open[ipc_cmd - 4] = 0; break;
    case 6: case 7: {
        int p = ipc_cmd - 6, n = ser_open[p] ? ser_avail(p) : 0;
        int max = hermes ? 25 : 23;         /* the 8049 has 23 bytes, a Hermes */
        if (n > max) n = max;               /* 31 but gives 25 in one go */
        ipc_put(n, 8);
        if (sline[p].rate) {
            for (int i = 0; i < n; i++) ipc_put(sline[p].buf[i], 8);
            sline[p].n -= n;
            memmove(sline[p].buf, sline[p].buf + n, sline[p].n);
            break;
        }
        while (n--) ipc_put(ser_in[p][ser_int[p]++], 8);
        break;
    }
    case 13:
        ser_ipcbaud = ipc_acc & 7;
        for (int p = 0; p < 2; p++)
            if (!herm_lock[p]) herm_rxb[p] = ser_ipcbaud;
        break;
    case 12:
        if (ipc_need == 12) {               /* Hermes: RXBAUD% */
            int p = (ipc_acc >> 7) & 1;
            ipc_put(herm_rxb[p] | herm_lock[p] << 6 | !ser_open[p] << 7, 8);
            herm_rxb[p] = ipc_acc & 7;
            herm_lock[p] = (ipc_acc >> 6) & 1;
        } else if (hermes && (ipc_acc & 15) == 9)
            herm_on = 1;
        break;
    case 8:
        if (key_ready()) {
            ipc_put(1, 4);
            ipc_put(kq[kq_head].mods, 4);
            ipc_put(kq[kq_head].key, 8);
            kq_head = (kq_head + 1) % 4096;
            kq_next = now() + MS(45);
        } else
            ipc_put(0, 4);
        break;
    case 9:
        ipc_put(0, 8);
        break;
    case 15:
        ipc_put((herm_on ? ~ipc_acc : ipc_acc) & 0xFF, 8);  /* test: echo */
        break;
    case 14:
        ipc_put(0x1234, 16);
        break;
    }
    ipc_cmd = -1;
    ipc_acc = 0;
    ipc_nbits = 0;
}

static void ipc_write(uint8_t v)
{
    int bit = (v >> 1) & 1;
    if ((v & 0x0D) != 0x0C)     /* only %000011x0 are link bits (boot writes 1) */
        return;
    if (ipc_rpos < ipc_rlen) {
        ipc_bit7 = ipc_reply[ipc_rpos++];
        return;
    }
    ipc_bit7 = 0;
    ipc_acc = (ipc_acc << 1) | bit;
    ipc_nbits++;
    if (ipc_cmd < 0) {
        if (ipc_nbits == 4) {
            ipc_cmd = ipc_acc & 15;
            ipc_acc = 0;
            ipc_nbits = 0;
            ipc_need = ipc_params(ipc_cmd);
            if (!ipc_need)
                ipc_exec();
        }
    } else if (ipc_nbits == ipc_need) {
        if (ipc_cmd == 12 && herm_on && ipc_need == 4 && (ipc_acc & 15) == 13)
            ipc_need = 12;                  /* one more byte */
        else
            ipc_exec();
    }
}

/* --------------------------------------------------------- WD1770 */
#define DSKSZ 737280
static int fdclog;
static uint8_t *disk[4];
static long badsec[4] = {-1, -1, -1, -1};     /* LBA that cannot be written */
static int disk_ro[4], cyl[4];
static uint8_t ctl;             /* drive latch */
static struct {
    uint8_t cmd, track, sector, data, status;
    int type, busy, drq, pos, len, write, lost;
    uint64_t t_done, t_drq;
    uint8_t buf[8192];
} fdc;

static int addon;               /* 74LS138 add-on for four drives */

static int sel_drive(void)
{
    if (addon) {                /* D1 D0 = 00, 10, 01, 11 with the motor on */
        static const int8_t unit[4] = {0, 2, 1, 3};
        return (ctl & 4) ? unit[ctl & 3] : -1;
    }
    switch (ctl & 0x33) {
    case 0x02: return 0;
    case 0x01: return 1;
    case 0x10: return 2;
    case 0x20: return 3;
    }
    return -1;
}

static int side(void) { return (ctl >> 3) & 1; }

static long sec_off(int d, int s)
{
    if (s < 1 || s > 9 || cyl[d] > 79)
        return -1;
    return ((long)(cyl[d] * 2 + side()) * 9 + s - 1) * 512;
}

static void fdc_finish_write(void)
{
    int d = sel_drive();
    if ((fdc.cmd & 0xF0) == 0xF0) {         /* write track: parse it */
        for (int i = 0; i + 10 < fdc.pos; i++) {
            if (fdc.buf[i] == 0xF5 && fdc.buf[i + 1] == 0xF5 &&
                fdc.buf[i + 2] == 0xF5 && fdc.buf[i + 3] == 0xFE) {
                int c = fdc.buf[i + 4], h = fdc.buf[i + 5], s = fdc.buf[i + 6];
                for (int j = i + 8; j + 520 < fdc.pos; j++)
                    if (fdc.buf[j] == 0xF5 && fdc.buf[j + 1] == 0xF5 &&
                        fdc.buf[j + 2] == 0xF5 && fdc.buf[j + 3] == 0xFB) {
                        if (c == cyl[d] && h == side() && s >= 1 && s <= 9)
                            memcpy(disk[d] + ((c * 2 + h) * 9 + s - 1) * 512L,
                                   fdc.buf + j + 4, 512);
                        else {
                            printf("FDC: bad id in format c%d h%d s%d\n", c, h, s);
                            failed = 1;
                        }
                        break;
                    }
            }
        }
    } else {
        long o = sec_off(d, fdc.sector);
        memcpy(disk[d] + o, fdc.buf, 512);
    }
}

static void fdc_update(void)
{
    uint64_t t = now();
    if (fdc.busy && fdc.type == 2 && fdc.len) {
        if (fdc.drq && t > fdc.t_drq + 3000) {
            fdc.lost = 1;           /* host too slow (very lenient) */
        }
        if (!fdc.drq && t >= fdc.t_drq) {
            if (fdc.pos < fdc.len)
                fdc.drq = 1;
            else {
                if (fdc.write)
                    fdc_finish_write();
                fdc.busy = 0;
                fdc.len = 0;
                fdc.status = fdc.lost ? 0x04 : 0;
                if (fdclog) printf("FDC %6.3fs done pos %d lost %d\n", (double)t / CLK, fdc.pos, fdc.lost);
            }
        }
    }
    if (fdc.busy && !fdc.len && t >= fdc.t_done) {
        fdc.busy = 0;
    }
}

static uint8_t fdc_status(void)
{
    fdc_update();
    uint8_t s = fdc.status & ~3;
    if (fdc.busy) s |= 1;
    if (fdc.type == 1) {
        int d = sel_drive();
        s &= ~0xE6;
        s |= 0xA0;  /* motor on, spun up */
        if (d >= 0 && disk[d] && cyl[d] == 0) s |= 4;
        if (addon && !(ctl & 4)) s |= 4;    /* how the ROM finds it */
        if (d >= 0 && disk[d] && (now() % MS(200)) < MS(4)) s |= 2;
    } else if (fdc.drq)
        s |= 2;
    return s;
}

static void fdc_command(uint8_t c)
{
    int d = sel_drive();
    uint64_t t = now();
    if (fdclog)
        printf("FDC %6.3fs cmd %02X drv %d ctl %02X trk %d sec %d data %d cyl %d\n",
               (double)t / CLK, c, d, ctl, fdc.track, fdc.sector, fdc.data,
               d >= 0 ? cyl[d] : -1);
    if ((c & 0xF0) == 0xD0) {
        fdc.busy = 0; fdc.drq = 0; fdc.len = 0; fdc.type = 1; fdc.status = 0;
        return;
    }
    if (fdc.busy) return;
    fdc.cmd = c;
    fdc.status = 0; fdc.drq = 0; fdc.pos = 0; fdc.len = 0; fdc.lost = 0;
    if (!(c & 0x80)) {                       /* type I */
        fdc.type = 1;
        fdc.busy = 1;
        fdc.t_done = t + MS(5);
        if ((c & 0xF0) >= 0x20) return;      /* step: only used to look at TR00 */
        if (d < 0 || !disk[d]) { fdc.t_done = t + MS(500); fdc.status = 0x10; return; }
        if ((c & 0xF0) == 0x00) { cyl[d] = 0; fdc.track = 0; }
        else if ((c & 0xF0) == 0x10) {
            fdc.t_done = t + MS(3) * (abs(fdc.data - cyl[d]) + 1);
            cyl[d] = fdc.data; fdc.track = fdc.data;
            if (cyl[d] > 81) cyl[d] = 81;
        }
        return;
    }
    fdc.type = 2;
    fdc.busy = 1;
    if ((c & 0xE0) == 0x80 || (c & 0xE0) == 0xA0) {   /* read / write */
        long o = (d >= 0 && disk[d]) ? sec_off(d, fdc.sector) : -1;
        if (o < 0 || fdc.track != cyl[d]) {
            fdc.t_done = t + MS(800);
            fdc.status = 0x10;              /* record not found */
            return;
        }
        if ((c & 0xE0) == 0xA0 && o / 512 == badsec[d]) {
            fdc.t_done = t + MS(400);
            fdc.status = 0x10;
            return;
        }
        if ((c & 0xE0) == 0xA0 && disk_ro[d]) {
            fdc.busy = 0;
            fdc.status = 0x40;
            return;
        }
        fdc.write = (c & 0xE0) == 0xA0;
        if (!fdc.write) memcpy(fdc.buf, disk[d] + o, 512);
        fdc.len = 512;
        fdc.t_drq = t + MS(2);
        return;
    }
    if ((c & 0xF0) == 0xF0) {                /* write track */
        if (d < 0 || !disk[d] || disk_ro[d]) {
            fdc.busy = 0; fdc.status = 0x40; return;
        }
        fdc.write = 1;
        fdc.len = 6250;
        fdc.t_drq = t + 100;
        return;
    }
    fdc.t_done = t + MS(10);                 /* read address etc: ignore */
    fdc.status = 0x10;
}

static uint8_t fdc_read(uint32_t a)
{
    switch (a & 3) {
    case 0: return fdc_status();
    case 1: return fdc.track;
    case 2: return fdc.sector;
    default:
        fdc_update();
        if (fdc.drq && !fdc.write) {
            fdc.data = fdc.buf[fdc.pos++];
            fdc.drq = 0;
            fdc.t_drq = now() + 40;
        }
        return fdc.data;
    }
}

static void fdc_write(uint32_t a, uint8_t v)
{
    switch (a & 3) {
    case 0: fdc_command(v); break;
    case 1: fdc.track = v; break;
    case 2: fdc.sector = v; break;
    default:
        fdc_update();
        fdc.data = v;
        if (fdc.drq && fdc.write) {
            fdc.buf[fdc.pos++] = v;
            fdc.drq = 0;
            fdc.t_drq = now() + 40;
        }
    }
}

/* ------------------------------------------------------------ QIMI */
/* $1BF9C buttons (bit 4 right, bit 5 left, 0 = pressed), $1BFBC movement
 * (bit 2 x moved, bit 4 x direction 1=right, bit 5 y moved, bit 0 y
 * direction 1=up). $1BFBE read/write takes the step and enables the interrupt
 * (EXTINT) for ever: it is asked for again until $1BFBE is accessed. */
static int qimsi;                       /* the mouse is a QIMSI (below) */
static int sermouse, sm_msys, sm_but;   /* or a serial one: port, protocol */
static int qimi_dx, qimi_dy, qimi_ready = 1, qimi_on, qimi_left, qimi_right;
static uint8_t qimi_move;

/* a packet when the last one is out. 1200 baud, no handshake (serrate). The 7
 * bits of Microsoft are received as 8, with the stop bit as the high one */
static void sermouse_step(void)
{
    int p = sermouse - 1, but = qimi_left | qimi_right << 1, x, y;
    unsigned char *o;

    if (ser_inh[p] != ser_int[p] || sline[p].busy ||
        (!qimi_dx && !qimi_dy && but == sm_but)) return;
    if (ser_inh[p] > 65000) { ser_inh[p] = ser_int[p] = 0; }
    x = qimi_dx > 100 ? 100 : qimi_dx < -100 ? -100 : qimi_dx;
    y = qimi_dy > 100 ? 100 : qimi_dy < -100 ? -100 : qimi_dy;
    qimi_dx -= x; qimi_dy -= y; sm_but = but;
    o = ser_in[p] + ser_inh[p];
    if (sm_msys) {                      /* the movement in two halves */
        o[0] = 0x80 | (but & 1 ? 0 : 4) | 2 | (but & 2 ? 0 : 1);
        o[1] = x / 2; o[2] = y / 2; o[3] = x - x / 2; o[4] = y - y / 2;
        ser_inh[p] += 5;
    } else {
        y = -y;
        o[0] = 0xC0 | (but & 1 ? 0x20 : 0) | (but & 2 ? 0x10 : 0) | (y >> 4 & 12) | (x >> 6 & 3);
        o[1] = 0x80 | (x & 63); o[2] = 0x80 | (y & 63);
        ser_inh[p] += 3;
    }
}

static void qimi_step(void)
{
    if (sermouse) { sermouse_step(); return; }
    if (qimsi || !qimi_ready || (!qimi_dx && !qimi_dy))
        return;
    qimi_move = 0;
    if (qimi_dx) {
        qimi_move |= 0x04 | (qimi_dx > 0 ? 0x10 : 0);
        qimi_dx += qimi_dx > 0 ? -1 : 1;
    } else {
        qimi_move |= 0x20 | (qimi_dy > 0 ? 0x01 : 0);
        qimi_dy += qimi_dy > 0 ? -1 : 1;
    }
    qimi_ready = 0;
    if (!qimi_on) return;
    pc_pending |= 0x10;
    update_irq();
}
static void qimi_ack(void)
{
    qimi_ready = qimi_on = 1;
    qimi_move &= ~0x24;                 /* the step flags; the direction stays */
    pc_pending &= ~0x10;
    update_irq();
}

/* ------------------------------------------------------------ QIMSI */
/* PS/2 mouse in the ROM port, only reads (as sQLux has it): $FEDF status, bit 0
 * a byte is there, bit 4 it has a wheel; $FEDD the byte; $FEDE take it. The
 * next byte comes 0.92 ms later, a packet every 10 ms. `mouse' moves it. */
static int qs_pos = 4, qs_but;
static uint8_t qs_pkt[4];
static uint64_t qs_ready, qs_next;

static int qimsi_read(uint32_t a)
{
    uint64_t t = now();
    int but = qimi_left | qimi_right << 1, x, y;

    if (qs_pos == 4 && t >= qs_next && (qimi_dx || qimi_dy || but != qs_but)) {
        x = qimi_dx > 200 ? 200 : qimi_dx < -200 ? -200 : qimi_dx;
        y = qimi_dy > 200 ? 200 : qimi_dy < -200 ? -200 : qimi_dy;
        qimi_dx -= x; qimi_dy -= y; qs_but = but;
        qs_pkt[0] = 8 | but | (x < 0 ? 0x10 : 0) | (y < 0 ? 0x20 : 0);
        qs_pkt[1] = x; qs_pkt[2] = y; qs_pkt[3] = 0;
        qs_pos = 0; qs_next = t + MS(10);
    }
    int ready = qs_pos < 4 && t >= qs_ready;
    if (a == 0xFEDF) return 0x10 | ready;
    if (a == 0xFEDD) return qs_pkt[qs_pos & 3];
    if (a == 0xFEDE && ready) { qs_pos++; qs_ready = t + MS(1) * 92 / 100; }
    return 0;
}

/* ------------------------------------------------------------ bus */
static uint8_t io_read(uint32_t a)
{
    if (a == 0x1BF9C)
        return 0xCF | (qimi_right ? 0 : 0x10) | (qimi_left ? 0 : 0x20);
    if (a == 0x1BFBC)
        return qimi_move;
    if (a == 0x1BFBE) {
        qimi_ack();
        return 0;
    }
    if (a >= 0x1C000 && a < 0x1E000) return fdc_read(a);
    if (a >= 0x1E000) return 0xFF;
    switch (a & 0x63) {
    case 0x00: case 0x01: case 0x02: case 0x03: {   /* clock, since 1961:
                                               it is always 2026-01-01 12:34 */
        uint32_t t = 283996800u + 1767270840u + now() / CLK;
        return t >> (24 - 8 * (a & 3));
    }
    case 0x20: return (ipc_bit7 ? 0x80 : 0) | 0x08 |
                      (now() < ser_txbusy ? 0x02 : 0) |
                      (ser_hold[0] ? 0x10 : 0) | (ser_hold[1] ? 0x20 : 0);
    case 0x21: {
        uint8_t b = pc_pending & 0x1F;
        if ((now() * 65536 / CLK) & 1) b |= 0x20;
        return b | 0x40;
    }
    default: return 0;
    }
}

static void io_write(uint32_t a, uint8_t v)
{
    if (a == 0x1BFBE) { qimi_ack(); return; }
    if (a >= 0x1C000 && a < 0x1E000) { fdc_write(a, v); return; }
    if (a >= 0x1E000) { ctl = v; return; }
    switch (a & 0x63) {
    case 0x02:
        line_step();
        if ((v ^ ser_ctl) & 0x1F) {
            if (now() < ser_txbusy) { printf("SER: port or speed changed while sending\n"); failed = 1; }
            if (((v ^ ser_ctl) & 7) && !hermes) sline[0].bad = sline[1].bad = 1;
        }
        ser_ctl = v;
        break;
    case 0x22: {                            /* transmit register */
        if (ser_ctl & 0x10) break;          /* microdrive / network mode */
        int p = (ser_ctl >> 3) & 1;
        if (now() < ser_txbusy) { printf("SER: byte written while the buffer was full\n"); failed = 1; }
        if (ser_outn[p] < 65536) ser_out[p][ser_outn[p]++] = v;
        ser_outbaud[p] = ser_rates[ser_ctl & 7];
        ser_txbusy = now() + (uint64_t)CLK * 10 / ser_rates[ser_ctl & 7];
        break;
    }
    case 0x03: ipc_write(v); break;
    case 0x21:
        pc_pending &= ~(v & 0x1F);
        if (qimi_on && !qimi_ready) pc_pending |= 0x10;     /* still asks */
        update_irq();
        break;
    default: break;
    }
}

/* RAM is $20000..ramtop; above it nothing (reads $FF) or a ROM. Up to 1MB
 * the bus is the 68008's 20 bits (addresses repeat every 1MB); above, 24. */
static uint32_t ramtop = 0x100000;
static uint32_t amask = 0xFFFFF;
static unsigned rd8(uint32_t a)
{
    a &= amask;
    if (a >= ramtop) return 0xFF;
    if (a < 0x400 && card_on) return card[a];
    if (a < 0xC000) return rom[a];
    if (a >= 0x10000 && a < 0x18000 && have_tcrom) return tcrom[a - 0x10000];
    if (qimsi && a >= 0xFED0 && a < 0xFEE0) return qimsi_read(a);
    if (a < 0x18000) return 0;
    if (a < 0x20000) return io_read(a);
    return mem[a];
}

static void wr8(uint32_t a, unsigned v)
{
    a &= amask;
    if (a < 0x400) {
        int was = card_on;      /* the flip-flop clocks at the end of the cycle */
        if (card_present && a == 0x3FE)
            card_on = card_latch ? 1 : !card_on;
        if (was) card[a] = v;
        return;
    }
    if (a < 0x18000) return;
    if (a < 0x20000) { io_write(a, v); return; }
    if (a >= ramtop) return;
    mem[a] = v;
}

unsigned int m68k_read_memory_8(unsigned int a) { return rd8(a); }
unsigned int m68k_read_memory_16(unsigned int a) { return rd8(a) << 8 | rd8(a + 1); }
unsigned int m68k_read_memory_32(unsigned int a)
{
    return m68k_read_memory_16(a) << 16 | m68k_read_memory_16(a + 2);
}
void m68k_write_memory_8(unsigned int a, unsigned int v) { wr8(a, v); }
void m68k_write_memory_16(unsigned int a, unsigned int v) { wr8(a, v >> 8); wr8(a + 1, v); }
void m68k_write_memory_32(unsigned int a, unsigned int v)
{
    m68k_write_memory_16(a, v >> 16);
    m68k_write_memory_16(a + 2, v);
}
unsigned int m68k_read_disassembler_8(unsigned int a) { return rd8(a); }
unsigned int m68k_read_disassembler_16(unsigned int a) { return m68k_read_memory_16(a); }
unsigned int m68k_read_disassembler_32(unsigned int a) { return m68k_read_memory_32(a); }

static unsigned pchist[256];
static int pcpos;
static unsigned halt_pc = 0xFFFFFFFF;
static int halted;
static int last_ret = 12345;

static unsigned bps[16];
static int nbps, bphits, bptrace;
static void trace(void);
static unsigned gdlog_pc = 1, gdret_pc = 1, vdilog_pc = 1;
static void vdi_log(void)
{
    unsigned pb = m68k_get_reg(NULL, M68K_REG_D1);
    unsigned c = m68k_read_memory_32(pb), ii = m68k_read_memory_32(pb + 4);
    unsigned pi = m68k_read_memory_32(pb + 8);
    int op = m68k_read_memory_16(c), np = m68k_read_memory_16(c + 2);
    int ni = m68k_read_memory_16(c + 6), sub = m68k_read_memory_16(c + 10);
    printf("VDI %3d h%d sub%d pts%d:", op, m68k_read_memory_16(c + 12), sub, np);
    for (int i = 0; i < np * 2 && i < 8; i++) printf(" %d", (short)m68k_read_memory_16(pi + 2 * i));
    if (op == 109 || op == 121 || op == 110)
        for (int k = 0; k < 2; k++) {
            unsigned m = m68k_read_memory_32(c + 14 + 4 * k);
            printf(" [%s %06X w%d h%d wd%d st%d pl%d]", k ? "dst" : "src",
                   m68k_read_memory_32(m), m68k_read_memory_16(m + 4),
                   m68k_read_memory_16(m + 6), m68k_read_memory_16(m + 8),
                   m68k_read_memory_16(m + 10), m68k_read_memory_16(m + 12));
        }
    printf(" int%d:", ni);
    for (int i = 0; i < ni && i < 6; i++) printf(" %d", (short)m68k_read_memory_16(ii + 2 * i));
    printf("\n");
}
static void gemdos_log(void)
{
    unsigned sr = m68k_get_reg(NULL, M68K_REG_SR);
    unsigned sp = m68k_get_reg(NULL, M68K_REG_A7);
    unsigned a = (rd8(sp) & 0x20) ? sp + 6 : m68k_get_reg(NULL, M68K_REG_USP);
    unsigned fn = rd8(a) << 8 | rd8(a + 1);
    (void)sr;
    printf("GEMDOS %02X", fn);
    if (fn == 0x3D || fn == 0x4E || fn == 0x3C || fn == 0x4B || fn == 0x3B ||
        fn == 0x41 || fn == 0x39 || fn == 0x3A) {
        unsigned p = m68k_read_memory_32(a + (fn == 0x4B ? 4 : 2));
        printf(" \"");
        for (int i = 0; i < 64 && rd8(p + i); i++) putchar(rd8(p + i));
        printf("\"");
    } else
        printf(" %04X %08X", rd8(a + 2) << 8 | rd8(a + 3),
               m68k_read_memory_32(a + 2));
    printf("\n");
}
void emu_instr_hook(unsigned int pc)
{
    if (pc == gdlog_pc) gemdos_log();
    if (pc == vdilog_pc) vdi_log();
    if (pc == gdret_pc) printf("  -> %08X\n", m68k_get_reg(NULL, M68K_REG_D0));
    pchist[pcpos++ & 255] = pc;
    for (int i = 0; i < nbps; i++)
        if (pc == bps[i] && bphits < 40) {
            bphits++;
            if (bptrace) { printf("BP %06X\n", pc); trace(); continue; }
            unsigned a0 = m68k_get_reg(NULL, M68K_REG_A0);
            printf("BP %06X d0=%08X d5=%08X d6=%08X a0=%06X a4=%06X feof=%08X  ent:", pc,
                   m68k_get_reg(NULL, M68K_REG_D0), m68k_get_reg(NULL, M68K_REG_D5),
                   m68k_get_reg(NULL, M68K_REG_D6), a0, m68k_get_reg(NULL, M68K_REG_A4),
                   m68k_read_memory_32(a0 + 0x24));
            for (int k = 0x60; k < 0x80; k++) printf("%02X", rd8(a0 + k));
            printf("\n");
        }
    if (pc == halt_pc) { halted = 1; m68k_end_timeslice(); }
}

/* ------------------------------------------------------------ screen */
/* QL colour of a mode 4 pixel: bit 1 green, bit 0 red */
static int pix(int x, int y)
{
    uint8_t *p = mem + 0x20000 + y * 128 + (x / 8) * 2;
    return ((p[0] >> (7 - x % 8)) & 1) << 1 | ((p[1] >> (7 - x % 8)) & 1);
}

/* characters $80-$BF, with the font that is in use in the BIOS */
static const char *hi_ql[64] = {
    "ä","ã","å","é","ö","õ","ø","ü","ç","ñ","æ","œ","á","à","â","ë",
    "è","ê","ï","í","ì","î","ó","ò","ô","ú","ù","û","ß","¢","¥","`",
    "Ä","Ã","Å","É","Ö","Õ","Ø","Ü","Ç","Ñ","Æ","Œ","α","δ","θ","λ",
    "μ","π","φ","¡","¿","Ş","§","¤","«","»","°","÷","←","→","↑","↓" };
static const char *hi_gr[64] = {
    "Α","Β","Γ","Δ","Ε","Ζ","Η","Θ","Ι","Κ","Λ","Μ","Ν","Ξ","Ο","Π",
    "Ρ","Σ","Σ","Τ","Υ","Φ","Χ","Ψ","Ω","ά","έ","ή","ί","ό","ύ","ώ",
    "α","β","γ","δ","ε","ζ","η","θ","ι","κ","λ","μ","ν","ξ","ο","π",
    "ρ","σ","ς","τ","υ","φ","χ","ψ","ω","ϋ","«","»","←","→","↑","↓" };
static uint8_t *hi_cfg(void)
{
    static uint8_t *c;
    if (c && !memcmp(c, "QLCPM68K-CONFIG", 16)) return c;
    for (c = mem + 0x40000; c < mem + 0x400000; c += 4)
        if (!memcmp(c, "QLCPM68K-CONFIG", 16)) return c;
    return c = 0;
}

/* The top pixel row of a cell is always blank: it gives the paper, so any
 * colours will do (reverse video too). */
static void screen_text(char *out)
{
    char *p = out;
    uint8_t *cfg = hi_cfg();
    for (int r = 0; r < 25; r++) {
        for (int c = 0; c < 80; c++) {
            int pat[10], ch = '?';
            const char *hi = 0;
            int paper = pix(c * 6, r * 10);
            for (int y = 0; y < 10; y++) {
                int v = 0;
                for (int x = 0; x < 6; x++)
                    v = v << 1 | (pix(c * 6 + x, r * 10 + y) != paper);
                pat[y] = v;
            }
            for (int k = 1; k < 97; k++) {
                int ok = pat[0] == 0;
                for (int y = 0; ok && y < 9; y++)
                    ok = pat[y + 1] == (font[k * 9 + y] >> 2);
                if (ok) { ch = 0x1F + k; break; }
            }
            for (int k = 0; cfg && ch == '?' && !hi && k < 64; k++) {
                int ok = pat[0] == 0;
                for (int y = 0; ok && y < 9; y++)
                    ok = pat[y + 1] == (cfg[464 + k * 9 + y] >> 2);
                if (ok) hi = cfg[22] ? hi_gr[k] : hi_ql[k];
            }
            if (hi) { strcpy(p, hi); p += strlen(hi); }
            else *p++ = ch;
        }
        while (p > out && p[-1] == ' ') p--;
        *p++ = '\n';
    }
    *p = 0;
}

static void print_screen(void)
{
    static char t[25 * 242 + 1];
    screen_text(t);
    printf("+--------------------------------------------------------------------------------+\n");
    for (char *l = t; *l;) {
        char *e = strchr(l, '\n');
        printf("|%-80.*s|\n", (int)(e - l), l);
        l = e + 1;
    }
    printf("+--------------------------------------------------------------------------------+\n");
}

static void dump_ppm(const char *f)
{
    FILE *o = fopen(f, "wb");
    fprintf(o, "P6 512 256 255\n");
    for (int y = 0; y < 256; y++)
        for (int x = 0; x < 512; x++) {
            int g = (mem[0x20000 + y * 128 + (x / 8) * 2] >> (7 - x % 8)) & 1;
            int r = (mem[0x20000 + y * 128 + (x / 8) * 2 + 1] >> (7 - x % 8)) & 1;
            fputc(r * 255, o); fputc(g * 255, o); fputc(r & g ? 255 : 0, o);
        }
    fclose(o);
}

/* ------------------------------------------------------------ keys */
/* the letters on the keys of a British QL, by key number from 3; space = not a
 * character key */
static const char keytab[] =
    "   xv/n," "826qe0tu" "9wi r-yo" "l3h1apdj"
    "[ ksf=g;" "]z.cb`m'" "     \\  " "  5   47";
static const char shifted[] = "\"()*+<_>?)!@#$%^&*(::<+";   /* $27..$3D */

static void push_key(int key, int mods)
{
    kq[kq_tail].key = key; kq[kq_tail].mods = mods;
    kq_tail = (kq_tail + 1) % 4096;
}

static void type_char(int ch, int ctrl)
{
    if (ch == '\n') { push_key(48, 0); return; }
    if (ch == 27) { push_key(51, 0); return; }
    if (ch == ' ') { push_key(54, ctrl ? 2 : 0); return; }
    for (int k = 3; k < 64; k++)
        if (keytab[k] == ch || (ch >= 'A' && ch <= 'Z' && keytab[k] == ch + 32)) {
            push_key(k, (ch >= 'A' && ch <= 'Z' ? 4 : 0) | (ctrl ? 2 : 0));
            return;
        }
    for (int i = 0; shifted[i]; i++)
        if (shifted[i] == ch)
            for (int k = 3; k < 64; k++)
                if (keytab[k] == 0x27 + i) { push_key(k, 4); return; }
    if (ch == '~') { push_key(45, 4); return; }
    if (ch == '{' || ch == '|' || ch == '}')
        for (int k = 3; k < 64; k++)
            if (keytab[k] == ch - 32) { push_key(k, 4); return; }
    printf("cannot type %02x\n", ch);
}

/* serpipe PORT COMMAND: a program (its stdin and stdout) is at the other end of
 * the serial port. The emulator is slowed down to about 10 times the speed of
 * a QL while it runs, so that the time-outs of both sides make sense. */
static int pipe_fd[2] = {-1, -1}, pipe_pos[2];
static pid_t pipe_pid[2];
static void ser_pipe(int p, const char *cmd)
{
    int sv[2];
    socketpair(AF_UNIX, SOCK_STREAM, 0, sv);
    fflush(stdout);
    if ((pipe_pid[p] = fork()) == 0) {
        dup2(sv[1], 0); dup2(sv[1], 1);
        close(sv[0]); close(sv[1]);
        execl("/bin/sh", "sh", "-c", cmd, (char *)0);
        _exit(127);
    }
    close(sv[1]);
    pipe_fd[p] = sv[0];
    fcntl(sv[0], F_SETFL, O_NONBLOCK);
    signal(SIGPIPE, SIG_IGN);
    pipe_pos[p] = ser_outn[p];
}
static void ser_pump(void)
{
    for (int p = 0; p < 2; p++) {
        if (pipe_fd[p] < 0) continue;
        while (pipe_pos[p] < ser_outn[p]) {
            int k = write(pipe_fd[p], ser_out[p] + pipe_pos[p], ser_outn[p] - pipe_pos[p]);
            if (k <= 0) break;
            pipe_pos[p] += k;
        }
        if (pipe_pos[p] == ser_outn[p]) pipe_pos[p] = ser_outn[p] = 0;
        if (ser_inh[p] == ser_int[p]) ser_inh[p] = ser_int[p] = 0;
        int room = 65536 - ser_inh[p];
        int k = room ? read(pipe_fd[p], ser_in[p] + ser_inh[p], room) : -1;
        if (k > 0) ser_inh[p] += k;
        usleep(2000);
    }
}

/* ------------------------------------------------------------ run */
static void run_cycles(uint64_t n)
{
    uint64_t end = now() + n;
    while (now() < end && !halted) {
        uint64_t slice = end - now();
        if (slice > 2000) slice = 2000;
        qimi_step();
        line_step();
        if (now() >= next_frame) {
            next_frame += FRAME;
            ser_pump();
            pc_pending |= 0x08;
            update_irq();
        }
        int done = m68k_execute((int)slice);
        base_cycles += done;
    }
}

static void trace(void)
{
    char buf[128];
    for (int i = 0; i < 48; i++) {
        unsigned pc = pchist[(pcpos - 48 + i) & 255];
        m68k_disassemble(buf, pc, M68K_CPU_TYPE_68000);
        printf("  %06X  %s\n", pc, buf);
    }
    printf("  D0-7:");
    for (int r = M68K_REG_D0; r <= M68K_REG_D7; r++) printf(" %08X", m68k_get_reg(NULL, r));
    printf("\n  A0-7:");
    for (int r = M68K_REG_A0; r <= M68K_REG_A7; r++) printf(" %08X", m68k_get_reg(NULL, r));
    printf("\n  SR %04X PC %06X\n", m68k_get_reg(NULL, M68K_REG_SR), m68k_get_reg(NULL, M68K_REG_PC));
}

static void unescape(char *s)
{
    char *o = s;
    for (; *s; s++) {
        if (*s == '\\' && s[1] == 'n') { *o++ = '\n'; s++; }
        else if (*s == '\\' && s[1] == 'e') { *o++ = 27; s++; }
        else if (*s == '\\' && s[1] == 's') { *o++ = ' '; s++; }
        else *o++ = *s;
    }
    *o = 0;
}

int main(int argc, char **argv)
{
    if (argc < 4) { fprintf(stderr, "usage: qlemu ROM LOADER SCRIPT\n"); return 2; }
    FILE *f = fopen(argv[1], "rb");
    if (!f || fread(rom, 1, sizeof rom, f) < 0xC000) { perror(argv[1]); return 2; }
    fclose(f);
    {
        /* font: same search as tools/build.py */
        static const uint8_t A[9] = {0x38,0x44,0x44,0x7C,0x44,0x44,0x44,0,0};
        for (int i = 0; i < 0xC000 - 900; i++)
            if (rom[i] == 0x1F && rom[i + 1] == 0x60 &&
                !memcmp(rom + i + 2 + (0x41 - 0x1F) * 9, A, 9)) {
                memcpy(font, rom + i + 2, sizeof font);
                break;
            }
    }
    m68k_init();
    m68k_set_cpu_type(M68K_CPU_TYPE_68000);
    m68k_pulse_reset();
    srand(1);
    for (int i = 0; i < 0x400; i++) card[i] = rand();   /* power-up junk */

    FILE *s = fopen(argv[3], "r");
    char line[1024];
    while (s && fgets(line, sizeof line, s) && !failed) {
        char cmd[32], a1[512] = "", a2[512] = "";
        line[strcspn(line, "\r\n")] = 0;
        if (!line[0] || line[0] == '#') continue;
        sscanf(line, "%31s", cmd);
        char *rest = line + strlen(cmd);
        while (*rest == ' ') rest++;
        printf("> %s\n", line);
        if (!strcmp(cmd, "disk")) {
            int n;
            char ro[8] = "";
            sscanf(rest, "%d %511s %7s", &n, a1, ro);
            disk[n] = calloc(1, DSKSZ);
            FILE *d = fopen(a1, "rb");
            if (d) { if (fread(disk[n], 1, DSKSZ, d) != DSKSZ) printf("short image\n"); fclose(d); }
            disk_ro[n] = !strcmp(ro, "ro");
        } else if (!strcmp(cmd, "nocard")) card_present = 0;
        else if (!strcmp(cmd, "tcrom")) {
            FILE *t = fopen(rest, "rb");
            have_tcrom = t && fread(tcrom, 1, sizeof tcrom, t) > 0;
            if (t) fclose(t);
        } else if (!strcmp(cmd, "reset")) {
            m68k_pulse_reset();     /* boot the QL ROM */
        } else if (!strcmp(cmd, "key")) {
            int k, m = 0;
            sscanf(rest, "%d %d", &k, &m);
            push_key(k, m);
        }
        else if (!strcmp(cmd, "badsec")) {      /* badsec DRIVE LBA (-1: none) */
            int n; long l;
            if (sscanf(rest, "%d %ld", &n, &l) == 2) badsec[n & 3] = l;
        } else if (!strcmp(cmd, "expectcol")) { /* expectcol X Y COLOUR (0-3) */
            int x, y, c;
            if (sscanf(rest, "%d %d %d", &x, &y, &c) != 3 || pix(x, y) != c) {
                printf("EXPECTCOL failed: %s, it is %d\n", rest, pix(x, y)); failed = 1;
            }
        }
        else if (!strcmp(cmd, "latch")) card_latch = 1;
        else if (!strcmp(cmd, "addon")) addon = 1;
        else if (!strcmp(cmd, "qimsi")) qimsi = 1;
        else if (!strcmp(cmd, "sermouse")) {
            sermouse = atoi(rest);
            sm_msys = strstr(rest, "msys") != NULL;
            sline[sermouse - 1].rate = 1200; sline[sermouse - 1].nohs = 1;
        }
        else if (!strcmp(cmd, "fdclog")) fdclog = atoi(rest);
        else if (!strcmp(cmd, "bp")) bps[nbps++] = strtoul(rest, 0, 0);
        else if (!strcmp(cmd, "gemdos")) {  /* gemdos TRAP1_ENTRY RTE_ADDR */
            char *e;
            gdlog_pc = strtoul(rest, &e, 0);
            gdret_pc = strtoul(e, 0, 0);
        }
        else if (!strcmp(cmd, "gemcheck")) {   /* back in GEM: no text left */
            static char t[25 * 242 + 1];
            screen_text(t);
            if (strstr(t, "Command") || strstr(t, "BIOS")) {
                printf("FAIL: still on the console\n%s\n", t);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "ramtop")) {     /* ramtop K (128 .. 16384) */
            ramtop = strtoul(rest, 0, 0) * 1024;
            amask = ramtop > 0x100000 ? 0xFFFFFF : 0xFFFFF;
        }
        else if (!strcmp(cmd, "snap"))      /* keep a copy of the screen */
            memcpy(snapbuf, mem + 0x20000, 0x8000);
        else if (!strcmp(cmd, "expectsame") || !strcmp(cmd, "expectchanged")) {
            /* X1 Y1 X2 Y2 as at snap (or not) */
            int x1, y1, x2, y2, bad = 0;
            sscanf(rest, "%d %d %d %d", &x1, &y1, &x2, &y2);
            for (int y = y1; y <= y2; y++)
                for (int x = x1; x <= x2; x++) {
                    int o = y * 128 + (x / 8) * 2, b = 0x80 >> (x % 8);
                    if ((mem[0x20000 + o] ^ snapbuf[o]) & b ||
                        (mem[0x20001 + o] ^ snapbuf[o + 1]) & b) bad++;
                }
            if (!strcmp(cmd, "expectsame") ? bad != 0 : bad < 100) {
                printf("EXPECT FAILED: %d pixels changed\n", bad);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "vdilog")) vdilog_pc = strtoul(rest, 0, 0);
        else if (!strcmp(cmd, "bpt")) { bptrace = 1; bps[nbps++] = strtoul(rest, 0, 0); }
        else if (!strcmp(cmd, "dump")) {    /* dump ADDR LEN */
            char *e;
            unsigned a = strtoul(rest, &e, 0), n = strtoul(e, 0, 0);
            for (unsigned i = 0; i < n; i++) {
                if (i % 16 == 0) printf("%s%06X:", i ? "\n" : "", a + i);
                printf(" %02X", rd8(a + i));
            }
            printf("\n");
        }
        else if (!strcmp(cmd, "mouse")) {   /* mouse DX DY (QIMI steps, y up) */
            int dx, dy;
            sscanf(rest, "%d %d", &dx, &dy);
            qimi_dx += dx;
            qimi_dy += dy;
        } else if (!strcmp(cmd, "button")) { /* button L|R 0|1 */
            char b;
            int v;
            sscanf(rest, " %c %d", &b, &v);
            if (b == 'L' || b == 'l') qimi_left = v; else qimi_right = v;
        }
        else if (!strcmp(cmd, "ipclog")) ipclog = atoi(rest);
        else if (!strcmp(cmd, "serin")) {        /* serin PORT TEXT: bytes arrive */
            int p = atoi(rest) - 1;
            char *t = strchr(rest, ' ');
            if (p < 0 || p > 1 || !t) { printf("bad serin\n"); failed = 1; }
            else {
                unescape(t + 1);
                for (char *c = t + 1; *c; c++) ser_in[p][ser_inh[p]++] = *c;
            }
        } else if (!strcmp(cmd, "hermes")) hermes = 1;
        else if (!strcmp(cmd, "serrate")) {      /* serrate PORT BAUD [nohs] */
            int p = (atoi(rest) - 1) & 1;
            sline[p].rate = atoi(strchr(rest, ' ') + 1);
            sline[p].nohs = strstr(rest, "nohs") != NULL;
        } else if (!strcmp(cmd, "serseq")) {     /* serseq PORT N */
            int p = (atoi(rest) - 1) & 1, n = atoi(strchr(rest, ' ') + 1);
            for (int i = 0; i < n; i++) ser_in[p][ser_inh[p]++] = 'A' + i % 26;
        } else if (!strcmp(cmd, "serpipe")) {    /* serpipe PORT COMMAND */
            ser_pipe((atoi(rest) - 1) & 1, strchr(rest, ' ') + 1);
        } else if (!strcmp(cmd, "serwait")) {    /* serwait PORT: it must end well */
            int p = (atoi(rest) - 1) & 1, st = 0, k = 0;
            while (waitpid(pipe_pid[p], &st, WNOHANG) == 0 && k++ < 30000) run_cycles(MS(20));
            if (k > 30000 || st) { printf("SERWAIT failed: status %X\n", st); failed = 1; }
            ser_pump();
            close(pipe_fd[p]); pipe_fd[p] = -1;
        } else if (!strcmp(cmd, "serhold")) {    /* serhold PORT 0|1 */
            int p = atoi(rest) - 1;
            ser_hold[p & 1] = atoi(strchr(rest, ' ') + 1);
        } else if (!strcmp(cmd, "expectser")) {  /* expectser PORT [@BAUD] TEXT */
            int p = atoi(rest) - 1;
            char *t = strchr(rest, ' ') + 1;
            if (*t == '@') {
                int b = atoi(t + 1);
                if (ser_outbaud[p] != b) {
                    printf("EXPECT FAILED: SER%d baud %d, wanted %d\n", p + 1, ser_outbaud[p], b);
                    failed = 1;
                }
                t = strchr(t, ' ') + 1;
            }
            unescape(t);
            ser_out[p][ser_outn[p]] = 0;
            if (!strstr((char *)ser_out[p], t)) {
                printf("EXPECT FAILED: SER%d sent \"%s\", wanted \"%s\"\n", p + 1, ser_out[p], t);
                failed = 1;
            }
        }
        else if (!strcmp(cmd, "start")) {
            unsigned addr = strtoul(rest, 0, 0);
            FILE *l = fopen(argv[2], "rb");
            size_t n = fread(mem + addr, 1, ramtop - addr, l);
            fgetc(l);
            printf("loader %zu bytes at %06X\n", n, addr);
            if (!feof(l)) { printf("loader does not fit in the RAM\n"); failed = 1; }
            fclose(l);
            /* like SuperBASIC CALL: user mode, return address on the stack */
            mem[0x3F800] = 0x60; mem[0x3F801] = 0xFE;           /* bra * */
            halt_pc = 0x3F800;
            m68k_set_reg(M68K_REG_SR, 0x2700);
            m68k_set_reg(M68K_REG_ISP, 0x3FF00);
            m68k_set_reg(M68K_REG_SR, 0x0000);
            m68k_set_reg(M68K_REG_A7, 0x3F000 - 4);
            m68k_write_memory_32(0x3F000 - 4, 0x3F800);
            m68k_set_reg(M68K_REG_PC, addr);
        } else if (!strcmp(cmd, "run")) {
            run_cycles(MS(atoi(rest)));
        } else if (!strcmp(cmd, "wait")) {
            /* TEXT may contain spaces: last word is the timeout */
            char *sp = strrchr(rest, ' ');
            int ms = atoi(sp + 1);
            *sp = 0;
            unescape(rest);
            static char t[25 * 242 + 1];
            uint64_t end = now() + MS(ms);
            for (;;) {
                screen_text(t);
                if (strstr(t, rest)) break;
                if (now() >= end || halted) {
                    printf("TIMEOUT waiting for \"%s\"\n", rest);
                    print_screen();
                    trace();
                    failed = 1;
                    break;
                }
                run_cycles(MS(20));
            }
        } else if (!strcmp(cmd, "expectnot")) {  /* TEXT must not be there */
            static char t[25 * 242 + 1];
            screen_text(t);
            if (strstr(t, rest)) { printf("EXPECT FAILED: found \"%s\"\n", rest); print_screen(); failed = 1; }
        } else if (!strcmp(cmd, "expect")) {
            static char t[25 * 242 + 1];
            unescape(rest);
            screen_text(t);
            if (!strstr(t, rest)) { printf("EXPECT FAILED: \"%s\"\n", rest); print_screen(); failed = 1; }
        } else if (!strcmp(cmd, "type")) {
            int buf[1024], n = 0;
            for (char *p = rest; *p; p++) {
                if (*p == '\\' && p[1] == 'n') { buf[n++] = '\n'; p++; }
                else if (*p == '\\' && p[1] == 'e') { buf[n++] = 27; p++; }
                else if (*p == '\\' && p[1] == 's') { buf[n++] = ' '; p++; }
                else if (*p == '^' && p[1]) { buf[n++] = 0x100 | (p[1] >= '[' && p[1] <= '_' ? p[1] : (p[1] | 0x20)); p++; }
                else buf[n++] = (unsigned char)*p;
            }
            for (int i = 0; i < n; i++)
                if (buf[i] & 0x100) type_char(buf[i] & 0xFF, 1);
                else type_char(buf[i], 0);
        } else if (!strcmp(cmd, "screen")) print_screen();
        else if (!strcmp(cmd, "ppm")) dump_ppm(rest);
        else if (!strcmp(cmd, "save")) {
            int n;
            sscanf(rest, "%d %511s", &n, a1);
            FILE *d = fopen(a1, "wb");
            fwrite(disk[n], 1, DSKSZ, d);
            fclose(d);
        } else if (!strcmp(cmd, "trace")) trace();
        else if (!strcmp(cmd, "card")) printf("OS card paged: %d\n", card_on);
        else if (!strcmp(cmd, "expectcard")) {
            if (card_on != atoi(rest)) { printf("EXPECT FAILED: OS card paged %d\n", card_on); failed = 1; }
        } else if (!strcmp(cmd, "expectret")) {
            if (last_ret != atoi(rest)) { printf("EXPECT FAILED: loader returned %d\n", last_ret); failed = 1; }
        }
        else { printf("unknown command %s\n", cmd); failed = 1; }
        if (halted && strcmp(cmd, "trace")) {
            last_ret = (int)m68k_get_reg(NULL, M68K_REG_D0);
            printf("loader returned to BASIC: D0=%d\n", last_ret);
            halted = 0;
            halt_pc = 0xFFFFFFFF;
        }
        (void)a2;
    }
    printf(failed ? "RESULT: FAIL\n" : "RESULT: OK\n");
    return failed;
}
