/* SPDX-License-Identifier: GPL-2.0-or-later
 * Copyright (C) 2026 Alvaro Alea
 *
 * term.c - TERM.APP: a window with the prompt of CP/M-68K
 *
 * The same terminal as the console of the BIOS (src/con.s): 80x25, ADM-3A +
 * VT52 + H19 codes, $80-$BF the characters of the QL. The text is kept here
 * (cells) and drawn from time to time, so fast output scrolls in jumps.
 * term_rt.s has the hooks: t_putc, t_getc and t_stat are the BIOS functions
 * 4, 3 and 2 while the window is open; they run in supervisor mode.
 */
#include "portab.h"
#include "machine.h"
#include "obdefs.h"
#include "gembind.h"
#include "vdibind.h"

#define COLS    80
#define ROWS    25
#define CW      6
#define RH      9               /* the glyphs of the QL have 9 lines */
#define KIND    (NAME | CLOSER | MOVER)
#define FLUSH   8               /* ticks (1/50 s) between two drawings */
#define NKEYS   64
#define A_INV   1
#define A_HI    2
#define WHITE_  0
#define BLACK_  1
#define RED_    2

typedef unsigned char uch;
typedef struct { uch ch[COLS], at[COLS]; int lo, hi; } LINE;    /* lo..hi: to draw */

extern long t_ticks();
extern int  t_kstat();
extern int  t_drv;              /* the current drive */

static LINE lines[ROWS];
static LINE *row[ROWS];
static int cx, cy, attr, esc, escrow, savx, savy;
static int nscr;                /* lines scrolled and not drawn yet */
static int dirty, curon, curx, cury;
static long tflush, tpoll;
static uch keys[NKEYS];
static int kh, kt;
static int vh, wh, wx, wy;      /* workstation, window and its work area */
static int msg[8], wout[57];
static char title[] = " CP/M-68K ";
static long tp;                 /* its address */

/* ---- the text */
static void mark(int y, int a, int b)
{
    LINE *l = row[y];

    if (a < l->lo) l->lo = a;
    if (b > l->hi) l->hi = b;
    dirty = 1;
}

static void blank(int y, int a, int b)
{
    LINE *l = row[y];
    register uch *p = l->ch + a, *q = l->at + a;
    register int n = b - a;

    do { *p++ = ' '; *q++ = 0; } while (--n >= 0);
    mark(y, a, b);
}

static void cls(void)
{
    int y;

    for (y = 0; y < ROWS; y++) blank(y, 0, COLS - 1);
    cx = cy = 0;
    nscr = 0;
}

/* line y goes away, the ones below go up */
static void delline(int y)
{
    LINE *l = row[y];
    int i;

    if (y == 0) nscr++;
    for (i = y; i < ROWS - 1; i++) {
        row[i] = row[i + 1];
        if (y) mark(i, 0, COLS - 1);
    }
    row[ROWS - 1] = l;
    blank(ROWS - 1, 0, COLS - 1);
}

static void repaint(void)
{
    int y;

    for (y = 0; y < ROWS; y++) mark(y, 0, COLS - 1);
    nscr = 0;
    curon = 0;
}

static void insline(int y)
{
    LINE *l = row[ROWS - 1];
    int i;

    repaint();                          /* (the pending scroll) */
    for (i = ROWS - 1; i > y; i--) row[i] = row[i - 1];
    row[y] = l;
    blank(y, 0, COLS - 1);
}

/* ---- drawing */
static void bar(int x0, int y0, int x1, int y1)
{
    int xy[4];

    xy[0] = x0; xy[1] = y0; xy[2] = x1; xy[3] = y1;
    vr_recfl(vh, xy);
}

static void drawrow(int y)
{
    LINE *l = row[y];
    int a, b, e, at, ink, paper, i;
    register int n;
    register uch *p;
    register int *q;

    for (a = l->lo; a <= l->hi; a = b + 1) {
        at = l->at[a];
        for (b = a; b < l->hi && l->at[b + 1] == (uch)at; b++) ;
        ink = (at & A_HI) ? RED_ : BLACK_;
        paper = WHITE_;
        if (at & A_INV) { paper = ink; ink = WHITE_; }
        vsf_color(vh, paper);
        bar(wx + a * CW, wy + y * RH, wx + b * CW + CW - 1, wy + y * RH + RH - 1);
        for (i = a; i <= b && l->ch[i] == ' '; i++) ;
        for (e = b; e >= i && l->ch[e] == ' '; e--) ;
        if (i > e) continue;
        vst_color(vh, ink);
        p = l->ch + i;
        q = intin;
        for (n = e - i + 1; n > 0; n--) *q++ = *p++;
        ptsin[0] = wx + i * CW;
        ptsin[1] = wy + y * RH - 1;     /* (the cell has an empty line on top) */
        vdi_op(vh, 8, 1, e - i + 1, 0);
    }
}

static void cursor(int x, int y)
{
    vswr_mode(vh, 3);
    vsf_color(vh, BLACK_);
    bar(wx + x * CW, wy + y * RH, wx + x * CW + CW - 1, wy + y * RH + RH - 1);
    vswr_mode(vh, 2);
}

static void flush(void)
{
    int x, y, w, h, i, xy[8];
    static long mfdb[5];                /* (0: the screen) */

    wind_update(1);
    graf_mouse(256, 0L);
    wind_get(wh, WF_FIRSTXYWH, &x, &y, &w, &h);
    if (nscr && (nscr >= ROWS || x != wx || y != wy || w != COLS * CW || h != ROWS * RH))
        repaint();                      /* it is not all in sight: no copy */
    while (w && h) {
        xy[0] = x; xy[1] = y; xy[2] = x + w - 1; xy[3] = y + h - 1;
        vs_clip(vh, 1, xy);
        if (curon) cursor(curx, cury);
        if (nscr) {
            xy[0] = xy[4] = wx; xy[2] = xy[6] = wx + COLS * CW - 1;
            xy[1] = wy + nscr * RH; xy[3] = wy + ROWS * RH - 1;
            xy[5] = wy; xy[7] = wy + (ROWS - nscr) * RH - 1;
            vro_cpyfm(vh, 3, xy, (long)mfdb, (long)mfdb);
        }
        for (i = 0; i < ROWS; i++)
            if (row[i]->lo <= row[i]->hi) drawrow(i);
        cursor(cx < COLS ? cx : COLS - 1, cy);
        wind_get(wh, WF_NEXTXYWH, &x, &y, &w, &h);
    }
    graf_mouse(257, 0L);
    wind_update(0);
    for (i = 0; i < ROWS; i++) { row[i]->lo = COLS; row[i]->hi = -1; }
    curon = 1; curx = cx < COLS ? cx : COLS - 1; cury = cy;
    nscr = dirty = 0;
    tflush = t_ticks();
}

/* ---- the end: from the window, or EXIT.68K */
int t_quit(void)
{
    wind_close(wh);
    wind_delete(wh);
    v_clsvwk(vh);
    appl_exit();
    t_end();
    return 0;
}

/* ---- events: keys go to the buffer. wait: until there is one */
static void events(int wait)
{
    int ev, mx, my, mb, ks, kr, br;

    do {
        ev = evnt_multi(wait ? MU_KEYBD | MU_MESAG : MU_KEYBD | MU_MESAG | MU_TIMER,
                        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, (long)msg, 0, 0,
                        &mx, &my, &mb, &ks, &kr, &br);
        if ((ev & MU_KEYBD) && (kr & 0xFF) && ((kh + 1) & (NKEYS - 1)) != kt) {
            keys[kh] = (uch)kr;
            kh = (kh + 1) & (NKEYS - 1);
        }
        if ((ev & MU_MESAG) && msg[3] == wh) switch (msg[0]) {
        case WM_REDRAW:
            repaint();
            flush();
            break;
        case WM_TOPPED:
            wind_set(wh, WF_TOP, 0, 0, 0, 0);
            break;
        case WM_MOVED:
            wind_set(wh, WF_CXYWH, msg[4], msg[5], msg[6], msg[7]);
            wind_get(wh, WF_WXYWH, &wx, &wy, &mx, &my);
            break;
        case WM_CLOSED:
            t_quit();
        }
    } while (wait ? kh == kt : (ev & (MU_KEYBD | MU_MESAG)) != 0);
    tpoll = t_ticks();
}

/* the output is drawn, and the window lives, while a program runs */
static void idle(void)
{
    long t = t_ticks();

    if (dirty && t - tflush >= FLUSH) flush();
    if (t - tpoll >= 10 || (t != tpoll && t_kstat())) events(0);
}

/* ---- BIOS 2, 3 and 4 */
int t_stat(void)
{
    idle();
    return kh != kt ? 0xFF : 0;
}

int t_getc(void)
{
    int c;

    if (dirty || !curon || cx != curx || cy != cury) flush();
    if (kh == kt) events(1);
    c = keys[kt];
    kt = (kt + 1) & (NKEYS - 1);
    return c;
}

static void linefeed(void)
{
    if (cy < ROWS - 1) cy++;
    else delline(0);
}

static void escape(int c)
{
    int y;

    if (esc == 2) {                             /* row */
        c -= 32;
        escrow = c < 0 ? 0 : c > ROWS - 1 ? ROWS - 1 : c;
        esc = 3;
        return;
    }
    y = esc;
    esc = 0;
    if (y == 3) {                               /* column */
        c -= 32;
        cx = c < 0 ? 0 : c > COLS - 1 ? COLS - 1 : c;
        cy = escrow;
        return;
    }
    if (y == 4) return;
    if (cx > COLS - 1 && c != 'p' && c != 'q' && c != '(' && c != ')') cx = COLS - 1;
    switch (c) {
    case 'Y': case '=': esc = 2; break;
    case 'x': case 'y': esc = 4; break;
    case 'A': if (cy) cy--; break;
    case 'B': if (cy < ROWS - 1) cy++; break;
    case 'C': if (cx < COLS - 1) cx++; break;
    case 'D': if (cx) cx--; break;
    case 'H': cx = cy = 0; break;
    case 'E': case '*': cls(); break;
    case 'J':
        for (y = cy + 1; y < ROWS; y++) blank(y, 0, COLS - 1);
        /* and the line */
    case 'K': case 'T': blank(cy, cx, COLS - 1); break;
    case 'L': insline(cy); break;
    case 'M': delline(cy); break;
    case 'p': attr |= A_INV; break;
    case 'q': attr &= ~A_INV; break;
    case ')': attr |= A_HI; break;
    case '(': attr &= ~A_HI; break;
    case 'I': if (cy) cy--; else insline(0); break;
    case 'l': blank(cy, 0, COLS - 1); cx = 0; break;
    case 'b':
        for (y = 0; y < cy; y++) blank(y, 0, COLS - 1);
        /* and the line */
    case 'o': blank(cy, 0, cx); break;
    case 'j': savx = cx; savy = cy; break;
    case 'k': cx = savx; cy = savy; break;
    }
}

int t_putc(int c)
{
    register LINE *l;

    if (esc) escape(c);
    else if (c >= 32) {
        if (c != 0x7F && c < 0xC0) {
            if (cx >= COLS) { cx = 0; linefeed(); }
            l = row[cy];
            l->ch[cx] = (uch)c;
            l->at[cx] = (uch)attr;
            if (cx < l->lo) l->lo = cx;
            if (cx > l->hi) l->hi = cx;
            dirty = 1;
            cx++;
        }
    } else switch (c) {
    case 13: cx = 0; break;
    case 10: linefeed(); break;
    case 8:  if (cx > COLS - 1) cx = COLS - 1;
             if (cx) cx--;
             break;
    case 9:  cx = (cx + 8) & ~7; if (cx > COLS - 1) cx = COLS - 1; break;
    case 7:  t_bell(); break;
    case 11: if (cy) cy--; break;
    case 12: if (cx < COLS - 1) cx++; break;
    case 26: cls(); break;
    case 30: cx = cy = 0; break;
    case 27: esc = 1; break;
    }
    idle();
    return 0;
}

static void puts_(char *s)
{
    while (*s) t_putc(*s++);
}

/* the command line that the AES passes: " B:\PROG.68K arguments". For the CCP:
   without the "\" and the type */
static void command(uch *tail, uch *out)
{
    uch *p = tail + 1, *e = p + tail[0], *o = out + 1;
    int inname = 1;

    while (p < e && *p <= ' ') p++;
    while (p < e && *p >= ' ') {
        if (*p == ' ') inname = 0;
        if (inname && *p == '\\') { p++; continue; }
        if (inname && e - p >= 4 && p[0] == '.' &&
            ((p[1] == '6' && p[2] == '8' && p[3] == 'K') ||
             (p[1] == 'S' && p[2] == 'U' && p[3] == 'B'))) { p += 4; continue; }
        *o++ = *p++;
    }
    *o = 0;
    out[0] = (uch)(o - out - 1);
}

int main(int argc, char *argv)
{
    static uch cmd[140];
    int i, x, y, w, h, win[11];

    (void)argc;
    if (appl_init() < 0) return 1;
    for (i = 0; i < ROWS; i++) row[i] = &lines[i];
    cls();
    vh = graf_handle(&x, &y, &w, &h);
    for (i = 0; i < 10; i++) win[i] = 1;
    win[10] = 2;
    v_opnvwk(win, &vh, wout);
    vsf_interior(vh, 1);
    vsf_perimeter(vh, 0);
    vswr_mode(vh, 2);
    vst_alignment(vh, 0, 5, &x, &y);
    graf_mouse(0, 0L);

    wind_get(0, WF_WXYWH, &x, &y, &w, &h);
    wind_calc(0, KIND, x + (w - COLS * CW) / 2, y, COLS * CW, ROWS * RH, &wx, &wy, &w, &h);
    wy = y;
    tp = (long)title;
    wh = wind_create(KIND, wx, wy, w, h);
    wind_set(wh, WF_NAME, ((int *)&tp)[0], ((int *)&tp)[1], 0, 0);
    wind_open(wh, wx, wy, w, h);
    wind_get(wh, WF_WXYWH, &wx, &wy, &w, &h);
    command((uch *)argv + 0x80, cmd);
    t_init();
    if (!cmd[0]) {                              /* start in the drive of GEM */
        cmd[0] = 2; cmd[1] = (uch)('A' + t_drv); cmd[2] = ':';
    }
    puts_("CP/M-68K in a GEM window. EXIT, or the box of the window, to go back.\r\n");
    t_run(argv, cmd);
    return 0;
}
