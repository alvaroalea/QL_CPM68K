/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * QDOSDIR.C - directory of a QDOS disk
 *   QDOSDIR [-L] [-R] [D:][NAME]
 *   -L long: length, type, date   -R also the files in sub directories
 *   NAME: only the files whose names start with it
 */
#include <stdio.h>
#include "QDISK.H"

int  lflag, rflag, nfiles, col;
char *want;

list(f, len, depth)
int f, depth;
long len;
{
    int n, i, t;
    char *s;

    for (n = f ? 0 : 1; (long)n * HDR < len; n++) {
        if (qentry(f, n) != 0)
            return;
        if (!qused())
            continue;
        s = qname();
        for (i = 0; want[i] && lower(want[i]) == lower(s[i]); i++)
            ;
        t = ent.q_type & 255;
        if (!want[i]) {
            nfiles++;
            if (lflag) {
                printf("%7ld ", ent.q_len - (t == 255 ? 0L : (long)HDR));
                if (t == 255)
                    printf("directory      ");
                else if (t == 1)
                    printf("exec %-9ld ", ent.q_dspace);
                else if (t == 0)
                    printf("               ");
                else
                    printf("type %-9d ", t);
                if (ent.q_date)
                    pdate(ent.q_date);
                else
                    printf("                ");
                printf("  %s\n", s);
            } else {
                printf("%s%s", s, t == 255 ? " ->" : "");
                i = strlen(s) + (t == 255 ? 3 : 0);
                col += 20;
                while (i >= 19 && col < 80) {
                    i -= 20;
                    col += 20;
                }
                if (col >= 80) {
                    printf("\n");
                    col = 0;
                } else
                    for (; i < 20; i++)
                        printf(" ");
            }
        }
        if (t == 255 && rflag && depth < 5)
            list(qfileno(f, n), ent.q_len, depth + 1);
    }
}

main(argc, argv)
int argc;
char **argv;
{
    int i, drv;
    char *p;

    want = "";
    drv = 0;
    for (i = 1; i < argc; i++) {
        p = argv[i];
        if (*p == '-') {
            while (*++p)
                if (lower(*p) == 'l') lflag = 1;
                else if (lower(*p) == 'r') rflag = 1;
                else drv = -1;
        } else
            drv = qdrive(p, &want, 0);
        if (drv < 0) {
            printf("Directory of a QDOS disk: QDOSDIR [-L] [-R] [D:][NAME]\n");
            printf("  -L length, type and date   -R sub directories too\n");
            exit(1);
        }
    }
    if (qopen(drv) != 0)
        exit(1);
    printf("%c: %.10s  %d of %d sectors free\n", drv + 'A', map + 4,
           gw(map + 20), gw(map + 22));
    list(0, dirlen(), 0);
    if (col)
        printf("\n");
    printf("%d file%s\n", nfiles, nfiles == 1 ? "" : "s");
    exit(0);
}
