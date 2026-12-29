/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * QDOSWRIT.C - copy a CP/M file to a QDOS disk
 *   QDOSWRIT [-T] [-X SPACE] [D:]FILE.EXT [D:][qdos_name]
 *   -T text: line ends CR LF -> LF, stops at ^Z
 *   -X SPACE  a QDOS program (EXEC) with SPACE bytes of data space
 * Without the QDOS name, the CP/M one with _ as the dot. A file with the same
 * name is replaced; the old one is only freed when the new one is written, if
 * there is room for both.
 */
#include <stdio.h>
#include "QDISK.H"

FILE *fopenb();
long atol();
char buf[GSIZE];
int  tflag, ateof;
FILE *fi;

usage()
{
    printf("Copy to a QDOS disk: QDOSWRIT [-T] [-X SPACE] [D:]FILE.EXT [D:][qdos_name]\n");
    printf("  -T text file (line ends CR LF -> LF, ends at ^Z)\n");
    printf("  -X a QDOS program, with its data space in bytes\n");
    exit(1);
}

next()                          /* next byte of the CP/M file */
{
    int c;

    if (ateof)
        return EOF;
    do
        c = getc(fi);
    while (tflag && c == '\r');
    if (c == EOF || (tflag && c == 0x1A)) {
        ateof = 1;
        return EOF;
    }
    return c & 255;
}

fail(s)                         /* (the map on the disk is still the old one) */
char *s;
{
    printf("\n%s\n", s);
    exit(1);
}

freefile(f)
int f;
{
    int g;

    for (g = 1; g < GROUPS; g++)
        if (mfile(g) == f)
            mset(g, 0xFD0 | (f & 15), 0xFFF);
}

main(argc, argv)
int argc;
char **argv;
{
    int i, k, n, g, g0, b, c, drv, old, slot, tmp;
    long len, space, dl;
    char *from, *to, *name, *p, *q, qn[40];
    struct qent new;

    from = to = 0;
    space = -1;
    for (i = 1; i < argc; i++) {
        p = argv[i];
        if (*p == '-') {
            if (lower(p[1]) == 't') tflag = 1;
            else if (lower(p[1]) == 'x' && i + 1 < argc) space = atol(argv[++i]);
            else usage();
        } else if (!from) from = p;
        else if (!to) to = p;
        else usage();
    }
    if (!from || (drv = qdrive(to ? to : "", &name, 0)) < 0)
        usage();
    if (!*name)                 /* the CP/M name, without the drive */
        qdrive(from, &name, 0);
    for (i = 0; name[i] && i < 37; i++)
        qn[i] = name[i] == '.' ? '_' : lower(name[i]);
    qn[i] = 0;
    if (i == 0 || i > 36)
        usage();
    if ((fi = fopenb(from, "r")) == NULL) {
        printf("%s: not found\n", from);
        exit(1);
    }
    if (qopen(drv) != 0)
        exit(1);

    /* the entry: the old one, a deleted one or a new one at the end */
    dl = dirlen();
    old = slot = 0;
    p = (char *)&new;
    for (i = 0; i < HDR; i++)
        p[i] = 0;
    for (n = 1; (long)n * HDR < dl; n++) {
        if (qentry(0, n) != 0)
            fail("Cannot read the directory");
        if (!qused()) {
            if (!slot)
                slot = n;
            continue;
        }
        p = qname();
        if (same(p, qn)) {
            if ((ent.q_type & 255) == 255)
                fail("There is a directory with that name");
            old = n;
            new.q_vers = ent.q_vers + 1;
            strcpy(qn, p);              /* (keep upper and lower case) */
        } else if ((ent.q_type & 255) == 255) {
            for (k = 0; p[k] && lower(p[k]) == lower(qn[k]); k++)
                ;
            if (!p[k] && qn[k] == '_')
                fail("Files in sub directories cannot be written");
        }
    }
    if (old)
        slot = old;
    if (!slot) {
        slot = n;
        if (dl % GSIZE == 0 && qalloc(0, (int)(dl / GSIZE)) < 0)
            fail("The disk is full");
        dl += HDR;
        pw(map + 34, (int)(dl / 512));
        pw(map + 36, (int)(dl % 512));
    } else
        dl = 0;                         /* the directory does not grow */

    /* data: with a file number of its own until the old one is freed */
    tmp = 0xF00;
    printf("%s -> %c:%s  ", from, drv + 'A', qn);
    len = HDR;
    g0 = -1;
    for (b = 0; ; b++) {
        for (i = 0; i < GSIZE; i++)
            buf[i] = 0;
        for (i = b ? 0 : HDR; i < GSIZE && (c = next()) != EOF; i++) {
            buf[i] = c;
            len++;
        }
        if (b && i == 0)
            break;
        if ((g = qalloc(tmp, b)) < 0)
            fail(old ? "No room for the new file next to the old one: delete it first" :
                 "The disk is full");
        if (b == 0)
            g0 = g;
        for (k = 0; k < 3; k++)
            if (secio(1, g * 3 + k, buf + k * 512) != 0)
                exit(1);
        if (i < GSIZE)
            break;
    }
    /* the entry, and its copy at the start of the file */
    new.q_len = len;
    if (space >= 0) {
        new.q_type = 1;
        new.q_dspace = space;
    }
    new.q_nlen = strlen(qn);
    for (i = 0; qn[i]; i++)
        new.q_name[i] = qn[i];
    new.q_date = qnow();
    new.q_file = slot;
    if (secio(0, g0 * 3, buf) != 0)
        exit(1);
    p = buf;
    q = (char *)&new;
    for (i = 0; i < HDR; i++)
        *p++ = *q++;
    if (secio(1, g0 * 3, buf) != 0 || rawio(2, 0, buf) != 0)
        fail("Write error: nothing changed on the disk");

    /* map */
    if (old)
        freefile(old);
    for (g = 1; g < GROUPS; g++)
        if (mfile(g) == tmp)
            mset(g, slot, mblock(g));
    if (qputmap() != 0)
        exit(1);
    /* directory; the first entry has its length on some disks */
    if (dl) {
        if (slot % 24 == 0) {           /* a new group: clean it */
            for (i = 0; i < 512; i++)
                buf[i] = 0;
            for (k = 0; k < 3; k++)
                secio(1, fsec(0, (long)slot * HDR) + k, buf);
        }
        if (qentry(0, 0) == 0 && ent.q_len == dl - HDR) {
            ent.q_len = dl;
            qputent(0);
        }
    }
    p = (char *)&ent;
    q = (char *)&new;
    for (i = 0; i < HDR; i++)
        *p++ = *q++;
    if (qputent(slot) != 0 || qclose() != 0)
        exit(1);
    printf("%ld bytes\n", len - HDR);
    exit(0);
}
