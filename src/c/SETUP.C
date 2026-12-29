/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * SETUP.C - settings of CP/M-68K for the QL: keyboard, colours, serial ports
 *
 *   SETUP                       menu
 *   SETUP [KEYBOARD] [COLOURS] [SAVE]      e.g.  SETUP SPANISH NIGHT SAVE
 *
 * The BIOS keeps all its settings in one block (src/cfg.inc; BIOS 40 gives
 * its address, BIOS 41 puts the changes to work). "Save" writes that block
 * over the one in the file cpm68k_bin of the QDOS boot disk, where the loader
 * takes it from at the next start. The keyboard layouts and the fonts come
 * from SETUP.DAT (tools/mkkeys.py).
 */
#include <stdio.h>
#include "QDISK.H"

#define SIG     "QLCPM68K-CONFIG"
#define SIGLEN  16
#define VERSION 1
#define INK     20              /* offsets in the block */
#define PAPER   21
#define GREEK   22
#define HILITE  23
#define BAUD    24
#define NOHS    26
#define AUXP    28
#define LSTP    29
#define LAYOUT  32
#define LAYLEN  432
#define FONT    464
#define FONTLEN 576
#define CFGLEN  1040

#define MAXLAY  20
#define F_GREEK 2               /* layout flag: wants the Greek font */

FILE *fopenb();
char fonts[2][FONTLEN];
char lays[MAXLAY][LAYLEN];
int  nlay;
char *cfg;                      /* the block of the BIOS */
char old[CFGLEN];               /* as it was */
char buf[1024];

/* colours: 0 black, 1 red, 2 green, 3 white */
struct theme {
    char *t_name, *t_other, *t_text;
    char t_paper, t_ink, t_hi;
} themes[3] = {
    { "NORMAL", "NORMAL",   "green on black, highlight white", 0, 2, 3 },
    { "NIGHT",  "NOCTURNO", "red on black, highlight green",   0, 1, 2 },
    { "DAY",    "DIURNO",   "black on white, highlight red",   3, 0, 1 }
};
long bauds[8] = { 19200L, 9600L, 4800L, 2400L, 1200L, 600L, 300L, 75L };

copy(d, s, n)
char *d, *s;
int n;
{
    while (n--)
        *d++ = *s++;
}

out(s)
char *s;
{
    while (*s) {
        if (*s == '\n')
            bios(4, 13L, 0L);
        bios(4, (long)(*s++ & 255), 0L);
    }
}

num(n)
long n;
{
    char b[12];
    sprintf(b, "%ld", n);
    out(b);
}

key()
{
    return (int)bios(3, 0L, 0L) & 255;
}

/* ---- the block */
apply(clear)
int clear;
{
    bios(41, (long)clear, 0L);
}

setlay(i)
int i;
{
    int g;

    copy(cfg + LAYOUT, lays[i], LAYLEN);
    g = (gw(lays[i] + 8) & F_GREEK) != 0;
    cfg[GREEK] = g;
    copy(cfg + FONT, fonts[g], FONTLEN);
}

settheme(i)
int i;
{
    cfg[PAPER] = themes[i].t_paper;
    cfg[INK] = themes[i].t_ink;
    cfg[HILITE] = themes[i].t_hi;
}

curtheme()
{
    int i;
    for (i = 0; i < 3; i++)
        if (cfg[PAPER] == themes[i].t_paper && cfg[INK] == themes[i].t_ink)
            return i;
    return -1;
}

/* name of a layout as a string */
char *layname(p)
char *p;
{
    static char s[9];
    int i;
    for (i = 0; i < 8 && p[i] != ' '; i++)
        s[i] = p[i];
    s[i] = 0;
    return s;
}

/* ---- SETUP.DAT: 0 = ok */
load()
{
    static char *where[2] = { "SETUP.DAT", "A:SETUP.DAT" };
    FILE *f;
    int i;

    f = NULL;
    for (i = 0; i < 2 && f == NULL; i++)
        f = fopenb(where[i], "r");
    if (f == NULL)
        return -1;
    i = rd(f, buf, 12);
    if (i == 0 && strncmp(buf, "QLSETUP1", 8) == 0 && gw(buf + 10) == LAYLEN) {
        nlay = gw(buf + 8);
        if (nlay > MAXLAY)
            nlay = MAXLAY;
        i = rd(f, fonts[0], 2 * FONTLEN);
        if (i == 0)
            i = rd(f, lays[0], nlay * LAYLEN);
    } else
        i = -1;
    fclose(f);
    if (i)
        nlay = 0;
    return i;
}

rd(f, p, n)
FILE *f;
char *p;
int n;
{
    int c;
    while (n--) {
        if ((c = getc(f)) == EOF)
            return -1;
        *p++ = c;
    }
    return 0;
}

/* ---- write the block into cpm68k_bin on drive drv: 0 = ok */
save(drv)
int drv;
{
    int f, i, k, n, s;
    long len, off, pos;
    char *p;

    if (qopen(drv) != 0)
        return -1;
    if ((f = qfind("cpm68k_bin", 0, dirlen())) < 0) {
        out("There is no cpm68k_bin on that disk\n");
        return -1;
    }
    /* look for the signature (it can lie across two sectors) */
    len = ent.q_len;
    pos = -1;
    for (i = 0; i < 512; i++)
        buf[i] = 0;
    for (off = 0; off < len && pos < 0; off += 512) {
        if ((s = fsec(f, off)) < 0 || secio(0, s, buf + 512) != 0)
            return -1;
        for (i = 512 - SIGLEN - 4; i < 1024 - SIGLEN - 4; i += 2)
            if (buf[i] == 'Q' && strncmp(buf + i, SIG, SIGLEN) == 0) {
                pos = off - 512 + i;
                break;
            }
        if (pos < 0)
            copy(buf, buf + 512, 512);
    }
    if (pos < 0 || gw(buf + i + 16) != VERSION || gw(buf + i + 18) != CFGLEN) {
        out("That cpm68k_bin is of another version: nothing saved\n");
        return -1;
    }
    /* over it, from the colours on */
    pos += INK;
    p = cfg + INK;
    n = CFGLEN - INK;
    while (n > 0) {
        if ((s = fsec(f, pos)) < 0 || secio(0, s, buf) != 0)
            return -1;
        i = pos % 512;
        k = 512 - i < n ? 512 - i : n;
        copy(buf + i, p, k);
        if (secio(1, s, buf) != 0)
            return -1;
        pos += k;
        p += k;
        n -= k;
    }
    return qclose();
}

/* ---- menu */
item(c, s)
int c;
char *s;
{
    char b[2];
    b[0] = c;
    b[1] = 0;
    out("  \033)");
    out(b);
    out("\033(  ");
    out(s);
}

show()
{
    int i, p;

    out("\033E\033)SETUP\033( - settings of CP/M-68K for the Sinclair QL\n\n");
    item('K', "Keyboard     ");
    out(layname(cfg + LAYOUT));
    out("\n");
    item('T', "Try the keyboard\n\n");
    item('C', "Colours      ");
    i = curtheme();
    out(i < 0 ? "OTHER" : themes[i].t_name);
    if (i >= 0) {
        out(": ");
        out(themes[i].t_text);
    }
    out("\n\n");
    for (p = 0; p < 2; p++) {
        item(p ? 'B' : 'A', p ? "SER2 speed   " : "SER1 speed   ");
        num(bauds[cfg[BAUD + p] & 7]);
        out(cfg[NOHS + p] ? " baud, no handshake\n" : " baud, handshake\n");
    }
    if (((cfg[BAUD] ^ cfg[BAUD + 1]) & 7) && bios(38, 3L, 0L) == 0L)
        out("       8049 IPC (no Hermes): while a port receives, both use its speed\n");
    item('H', "Handshake\n");
    item('D', "Devices      AUX: = SER");
    num((long)cfg[AUXP] + 1);
    out(", LST: = SER");
    num((long)cfg[LSTP] + 1);
    out("\n\n");
    item('S', "Save in the boot disk\n");
    item('U', "Undo the changes\n");
    item('Q', "Quit\n\n");
}

keyboard()
{
    int i, c;

    if (nlay == 0) {
        out("SETUP.DAT is not on this disk: no keyboards to choose\n");
        pause();
        return;
    }
    out("\033E\033)Keyboard\033(\n\n");
    for (i = 0; i < nlay; i++) {
        item('A' + i, layname(lays[i]));
        out("\n");
    }
    out("\nLetter (ENTER = no change): ");
    c = lower(key()) - 'a';
    if (c >= 0 && c < nlay)
        setlay(c);
}

pause()
{
    out("Press a key ");
    key();
}

try()
{
    int c;

    out("Type anything, ENTER to end:");
    if (gw(cfg + LAYOUT + 8) & 1)
        out(" (CTRL+CAPS LOCK: Greek / Latin)");
    out("\n");
    while ((c = key()) != 13) {
        if (c < ' ' || c == 127) {
            out("^");
            c ^= 64;
        }
        bios(4, (long)c, 0L);
    }
}

menu()
{
    int c;

    for (;;) {
        apply(0);
        show();
        c = lower(key());
        switch (c) {
        case 'k':
            keyboard();
            break;
        case 't':
            try();
            break;
        case 'c':
            settheme((curtheme() + 1) % 3);
            break;
        case 'a':
            cfg[BAUD] = (cfg[BAUD] + 1) & 7;
            break;
        case 'b':
            cfg[BAUD + 1] = (cfg[BAUD + 1] + 1) & 7;
            break;
        case 'h':                       /* the four combinations */
            if (cfg[NOHS] ^= 1)
                break;
            cfg[NOHS + 1] ^= 1;
            break;
        case 'd':
            if (cfg[AUXP] ^= 1)
                break;
            cfg[LSTP] ^= 1;
            break;
        case 's':
            out("Boot disk (QDOS) in drive A-D, ENTER = no: ");
            c = lower(key()) - 'a';
            if (c < 0 || c > 3)
                break;
            out("\n");
            if (save(c) == 0) {
                out("Saved: it will be used from the next start on\n");
                copy(old, cfg, CFGLEN);
            }
            pause();
            break;
        case 'u':
            copy(cfg, old, CFGLEN);
            break;
        case 'q':
        case 3:
        case 27:
            out("\n");
            return;
        }
    }
}

main(argc, argv)
int argc;
char **argv;
{
    int i, k, r, sv, ok;

    cfg = (char *)bios(40, 0L, 0L);
    if ((long)cfg == -1L || strncmp(cfg, SIG, SIGLEN) != 0 ||
        gw(cfg + 16) != VERSION || gw(cfg + 18) != CFGLEN) {
        printf("SETUP is for another version of the QL BIOS\n");
        exit(1);
    }
    copy(old, cfg, CFGLEN);
    r = load();
    if (argc < 2) {
        menu();
        exit(0);
    }
    sv = 0;
    for (i = 1; i < argc; i++) {
        ok = 0;
        if (same(argv[i], "SAVE"))
            ok = sv = 1;
        for (k = 0; k < 3; k++)
            if (same(argv[i], themes[k].t_name) || same(argv[i], themes[k].t_other)) {
                settheme(k);
                ok = 1;
            }
        for (k = 0; k < nlay; k++)
            if (same(argv[i], layname(lays[k]))) {
                setlay(k);
                ok = 1;
            }
        if (!ok) {
            copy(cfg, old, CFGLEN);
            printf("SETUP [keyboard] [NORMAL|NIGHT|DAY] [SAVE]\n");
            if (r)
                printf("SETUP.DAT is not on this disk: no keyboards to choose\n");
            else
                for (k = 0; k < nlay; k++)
                    printf("%s%s", layname(lays[k]), k < nlay - 1 ? " " : "\n");
            exit(1);
        }
    }
    apply(cfg[PAPER] != old[PAPER] || cfg[INK] != old[INK]);
    if (sv && save(0) != 0)
        exit(1);
    exit(0);
}
