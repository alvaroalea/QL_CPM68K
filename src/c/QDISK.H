/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * QDISK.H - QDOS (level 1, "QL5A") disks from CP/M-68K, see QDISK.C
 */
#define GROUPS  480             /* allocation groups of 3 sectors */
#define GSIZE   1536
#define HDR     64              /* header in front of every file */

/* a directory entry (all fields as on the disk) */
struct qent {
    long  q_len;                /* length, with the 64 bytes of the header */
    char  q_access;
    char  q_type;               /* 0 data, 1 program, 255 directory */
    long  q_dspace;             /* data space of a program */
    long  q_extra;
    int   q_nlen;
    char  q_name[36];
    long  q_date;               /* seconds since 1961 */
    int   q_vers;
    int   q_file;
    long  q_backup;
};

struct bpb {                    /* BDOS 50: direct BIOS call */
    int   b_func;
    long  b_d1, b_d2;
};
struct raw {                    /* BIOS 39: disk sectors */
    int   r_func, r_drive, r_sec;
    char *r_buf;
};

extern struct qent ent;         /* the entry found by qfind / qnext */
extern int  entno;              /* its number = QDOS file number */
extern int  curdrv;             /* drive of qopen */
extern char map[];              /* the map: 3 sectors */

extern long bios(), dirlen(), qnow(), gw4();
extern int  gw();
extern char *qname();
