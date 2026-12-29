/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * QDOSREAD.C - copy a file from a QDOS disk to a CP/M one
 *   QDOSREAD [-T] [D:]qdos_name [D:][FILE.EXT]
 *   -T text: line ends LF -> CR LF, ^Z at the end
 * Without the CP/M name, the QDOS one with its last _ as the dot. A CP/M file
 * is a multiple of 128 bytes: the rest is filled with ^Z.
 */
#include <stdio.h>
#include "QDISK.H"

FILE *fopenb();
char buf[512];

usage()
{
    printf("Copy from a QDOS disk: QDOSREAD [-T] [D:]qdos_name [D:][FILE.EXT]\n");
    printf("  -T text file (line ends LF -> CR LF)\n");
    exit(1);
}

/* qdos_name_ext -> QDOSNAME.EXT */
cpmname(s, d)
char *s, *d;
{
    int i, n, dot;

    for (dot = -1, i = 0; s[i]; i++)
        if (s[i] == '_' || s[i] == '.')
            dot = i;
    for (i = n = 0; s[i] && i != dot; i++)
        if (n < 8 && s[i] != '_' && s[i] != '.') {
            *d++ = s[i];
            n++;
        }
    if (n == 0)
        *d++ = 'X';
    if (dot >= 0) {
        *d++ = '.';
        for (i = dot + 1, n = 0; s[i] && n < 3; i++, n++)
            *d++ = s[i];
    }
    *d = 0;
}

main(argc, argv)
int argc;
char **argv;
{
    int i, k, f, n, drv, s, tflag;
    long off, len, out;
    char *from, *to, *name, *p, cname[40];
    FILE *fo;

    from = to = 0;
    tflag = 0;
    for (i = 1; i < argc; i++) {
        p = argv[i];
        if (*p == '-') {
            if (lower(p[1]) != 't') usage();
            tflag = 1;
        } else if (!from) from = p;
        else if (!to) to = p;
        else usage();
    }
    if (!from || (drv = qdrive(from, &name, 0)) < 0 || !*name)
        usage();
    if (qopen(drv) != 0)
        exit(1);
    if ((f = qfind(name, 0, dirlen())) < 0) {
        printf("%s: not found in %c:\n", name, drv + 'A');
        exit(1);
    }
    cname[0] = 0;
    if (!to || (to[1] == ':' && !to[2])) {
        if (to) {
            cname[0] = to[0];
            cname[1] = ':';
            cname[2] = 0;
        }
        cpmname(qname(), cname + strlen(cname));
        to = cname;
    }
    len = ent.q_len;
    printf("%c:%s -> %s  ", drv + 'A', qname(), to);
    if ((ent.q_type & 255) == 1)
        printf("(program, data space %ld)  ", ent.q_dspace);
    if ((fo = fopenb(to, "w")) == NULL) {
        printf("\nCannot create %s\n", to);
        exit(1);
    }
    out = 0;
    for (off = 0; off < len; off += 512) {
        if ((s = fsec(f, off)) < 0) {
            printf("\nThe file is damaged: part missing\n");
            exit(1);
        }
        if (secio(0, s, buf) != 0)
            exit(1);
        n = len - off < 512 ? (int)(len - off) : 512;
        for (k = off ? 0 : HDR; k < n; k++) {
            if (tflag && buf[k] == '\n') {
                putc('\r', fo);
                out++;
            }
            putc(buf[k], fo);
            out++;
        }
    }
    while (out & 127) {
        putc(0x1A, fo);
        out++;
    }
    if (fflush(fo) == EOF || ferror(fo) || fclose(fo) == EOF) {
        printf("\nWrite error: is the disk full?\n");
        exit(1);
    }
    printf("%ld bytes\n", len - HDR);
    exit(0);
}
