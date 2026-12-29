/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * QDISK.C - QDOS (level 1, "QL5A") 720K disks from CP/M-68K for the QL
 *
 * The sectors are read and written with the BIOS extension 39, so the disks
 * can be in any drive and can be written, unlike the read only drives that
 * the BIOS makes out of them.
 *
 * The disk is a list of 480 groups of 3 sectors. Group 0 is the map: a header
 * of 96 bytes and 3 bytes per group (12 bits file number, 12 bits number of
 * the group inside the file; file $FDF and above = free, $F80 = the map). File
 * 0 is the directory, entry N of 64 bytes describes file N. Every file starts
 * with a copy of its entry.
 *
 * Order of the writes: data in free groups, then map, then directory, so the
 * disk is only inconsistent if the last step fails.
 */
#include <stdio.h>
#include "QDISK.H"

struct qent ent;
int  entno;
int  curdrv;
char map[GSIZE];
char dsec[512];                 /* one sector of a directory */
int  dsno = -1;                 /* which one: logical sector */

long bios(f, a, b)
int f;
long a, b;
{
    struct bpb p;
    long __BDOS();

    p.b_func = f;
    p.b_d1 = a;
    p.b_d2 = b;
    return __BDOS(50, (long)&p);
}

int gw(p)
char *p;
{
    return ((p[0] & 255) << 8) | (p[1] & 255);
}

long gw4(p)
char *p;
{
    return ((long)gw(p) << 16) | ((long)gw(p + 2) & 0xFFFFL);
}

pw(p, v)
char *p;
int v;
{
    p[0] = v >> 8;
    p[1] = v;
}

/* BIOS 39 on the current drive; 0 = ok */
rawio(func, sec, buf)
int func, sec;
char *buf;
{
    struct raw r;

    r.r_func = func;
    r.r_drive = curdrv;
    r.r_sec = sec;
    r.r_buf = buf;
    return (int)bios(39, (long)&r, 0L);
}

/* logical sector -> number on the disk (see ql_lba in qlfs.s) */
lsec(s)
int s;
{
    int cyl, t;

    cyl = s / 18;
    t = map[40 + s % 18] & 255;
    return (cyl * 2 + (t >> 7)) * 9 + ((t & 127) + gw(map + 38) * cyl) % 9;
}

secio(func, s, buf)
int func, s;
char *buf;
{
    if (rawio(func, lsec(s), buf) == 0)
        return 0;
    fprintf(stderr, "Disk error on drive %c:\n", curdrv + 'A');
    return -1;
}

/* map entry: file and group numbers */
mfile(g)
int g;
{
    char *p;
    p = map + 96 + 3 * g;
    return ((p[0] & 255) << 4) | ((p[1] >> 4) & 15);
}

mblock(g)
int g;
{
    char *p;
    p = map + 96 + 3 * g;
    return ((p[1] & 15) << 8) | (p[2] & 255);
}

mset(g, f, b)
int g, f, b;
{
    char *p;
    p = map + 96 + 3 * g;
    p[0] = f >> 4;
    p[1] = ((f & 15) << 4) | ((b >> 8) & 15);
    p[2] = b;
}

/* open the QDOS disk in drive drv (0-3): 0 = ok, with a message if not */
qopen(drv)
int drv;
{
    curdrv = drv;
    dsno = -1;
    if (rawio(3, 0, map) != 0) {        /* it may have been changed */
        fprintf(stderr, "Cannot write back drive %c:\n", drv + 'A');
        return -1;
    }
    if (rawio(0, 0, map) != 0) {
        fprintf(stderr, "Cannot read drive %c:\n", drv + 'A');
        return -1;
    }
    if (strncmp(map, "QL5A", 4) != 0) {
        fprintf(stderr, "The disk in %c: is not a QDOS 720K disk\n",
                drv + 'A');
        return -1;
    }
    if (gw(map + 28) != 18 || gw(map + 32) != 3 ||
        rawio(0, lsec(1), map + 512) != 0 ||
        rawio(0, lsec(2), map + 1024) != 0 || mfile(0) != 0xF80) {
        fprintf(stderr, "The map of the disk in %c: is damaged\n", drv + 'A');
        return -1;
    }
    return 0;
}

/* logical sector of byte `off' of file f, -1 = not there */
fsec(f, off)
int f;
long off;
{
    static int g;                       /* the last one, or the next */
    int b, n;

    b = off / GSIZE;
    for (n = 0; n < GROUPS; n++) {
        if (g >= GROUPS)
            g = 0;
        if (mfile(g) == f && mblock(g) == b)
            return g * 3 + (int)(off % GSIZE) / 512;
        g++;
    }
    return -1;
}

/* length of the main directory */
long dirlen()
{
    return (long)gw(map + 34) * 512 + gw(map + 36);
}

/* entry n of directory file f -> ent; 0 = ok */
qentry(f, n)
int f, n;
{
    int s, i;
    char *p, *q;

    if ((s = fsec(f, (long)n * HDR)) < 0)
        return -1;
    if (s != dsno) {
        dsno = -1;
        if (secio(0, s, dsec) != 0)
            return -1;
        dsno = s;
    }
    p = (char *)&ent;
    q = dsec + (n & 7) * HDR;
    for (i = 0; i < HDR; i++)
        *p++ = *q++;
    entno = n;
    return 0;
}

/* write ent as entry n of the main directory; 0 = ok */
qputent(n)
int n;
{
    int s, i;
    char *p, *q;

    if ((s = fsec(0, (long)n * HDR)) < 0)
        return -1;
    if (s != dsno && secio(0, s, dsec) != 0)
        return -1;
    dsno = s;
    q = (char *)&ent;
    p = dsec + (n & 7) * HDR;
    for (i = 0; i < HDR; i++)
        *p++ = *q++;
    return secio(1, s, dsec);
}

lower(c)
int c;
{
    return c >= 'A' && c <= 'Z' ? c + 32 : c;
}

/* is this entry in use? (deleted files have no length or no name) */
qused()
{
    return ent.q_len >= HDR && ent.q_nlen > 0 && ent.q_nlen <= 36;
}

/* the name of ent as a string */
char *qname()
{
    static char s[37];
    int i;

    for (i = 0; i < ent.q_nlen && i < 36; i++)
        s[i] = ent.q_name[i];
    s[i] = 0;
    return s;
}

/* like strcmp == 0; upper and lower case are the same, and '.' is '_' */
same(a, b)
char *a, *b;
{
    int x, y;

    do {
        x = lower(*a++);
        y = lower(*b++);
        if (x == '.') x = '_';
        if (y == '.') y = '_';
        if (x != y)
            return 0;
    } while (x);
    return 1;
}

/* find a file by name, in the main directory f = 0 of length len and below;
 * ent and entno are set and the QDOS file number is returned, or -1 */
qfind(name, f, len)
char *name;
int f;
long len;
{
    int n, k, r;
    long l;
    char *s;

    for (n = f ? 0 : 1; (long)n * HDR < len; n++) {
        if (qentry(f, n) != 0)
            return -1;
        if (!qused())
            continue;
        s = qname();
        if ((ent.q_type & 255) == 255) {
            /* a sub directory: its files are called NAME_... */
            k = strlen(s);
            for (r = 0; r < k && lower(s[r]) == lower(name[r]); r++)
                ;
            if (r == k && (name[k] == '_' || name[k] == '.')) {
                l = ent.q_len;
                if (f != ent.q_file && (r = qfind(name, qfileno(f, n), l)) >= 0)
                    return r;
                continue;               /* (ent is read again) */
            }
        } else if (same(s, name))
            return qfileno(f, n);
    }
    return -1;
}

/* QDOS number of the file of entry n of directory f: the entry number in the
 * main directory; in the others the header has it, plus one */
qfileno(f, n)
int f, n;
{
    if (f == 0)
        return n;
    return ent.q_file - 1;
}

qfree()                                 /* free groups */
{
    int g, n;

    for (g = n = 0; g < GROUPS; g++)
        if (mfile(g) >= 0xFD0 && mfile(g) < 0xFE0)
            n++;
    return n;
}

/* a free group for block b of file f, or -1 */
qalloc(f, b)
int f, b;
{
    static int g;
    int n;

    for (n = 0; n < GROUPS; n++) {
        if (++g >= GROUPS)
            g = 1;
        if (mfile(g) >= 0xFD0 && mfile(g) < 0xFE0) {
            mset(g, f, b);
            return g;
        }
    }
    return -1;
}

/* write the map (with one more update and the free sectors) */
qputmap()
{
    int i;
    long n;

    n = gw4(map + 16) + 1;
    pw(map + 16, (int)(n >> 16));
    pw(map + 18, (int)n);
    pw(map + 20, qfree() * 3);
    for (i = 0; i < 3; i++)
        if (secio(1, i, map + i * 512) != 0)
            return -1;
    return 0;
}

/* everything to the disk, and let CP/M log it in again */
qclose()
{
    dsno = -1;
    if (rawio(3, 0, map) == 0)
        return 0;
    fprintf(stderr, "Write error on drive %c:\n", curdrv + 'A');
    return -1;
}

/* date now, from the clock of the QL */
long qnow()
{
    long *p, t;

    p = 0x18000L;
    do
        t = *p;
    while (t != *p);
    return t;
}

/* 1961 seconds -> yyyy-mm-dd hh:mm */
pdate(t)
long t;
{
    static int ml[12] = {31,28,31,30,31,30,31,31,30,31,30,31};
    long d, s;
    int y, m, l;

    d = (t >> 1) / 43200L;              /* (it is unsigned) */
    s = t - d * 86400L;
    for (y = 1961; ; y++) {
        l = (y & 3) == 0 ? 366 : 365;
        if (d < l)
            break;
        d -= l;
    }
    for (m = 0; ; m++) {
        l = ml[m] + (m == 1 && (y & 3) == 0);
        if (d < l)
            break;
        d -= l;
    }
    printf("%d-%02d-%02d %02d:%02d", y, m + 1, (int)d + 1,
           (int)(s / 3600), (int)(s % 3600) / 60);
}

/* "X:NAME" -> drive number, *np = the name; no drive: def */
qdrive(s, np, def)
char *s, **np;
int def;
{
    int c;

    *np = s;
    if (s[0] && s[1] == ':') {
        c = lower(s[0]);
        if (c < 'a' || c > 'd')
            return -1;
        *np = s + 2;
        return c - 'a';
    }
    return def;
}
