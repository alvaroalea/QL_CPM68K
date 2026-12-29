/* SPDX-License-Identifier: GPL-2.0-or-later
 * Copyright (C) 2026 Alvaro Alea
 *
 * dxf.c - files, and the drawings as ASCII DXF
 *
 * It writes what Release 10 wrote (AC1006) and reads also the ones of later releases
 * if their entities are known. What is not known is counted and skipped. A hatched
 * area does not exist in the DXF of then: it is a closed POLYLINE with a comment
 * (group 999) in front, which other programs skip. */
#include "cad.h"

/* ---- reading and writing: one file of each at a time */
#define FBUF 4096
static char rbuf[FBUF], wbuf[FBUF];
static int rh, rn, rp, wh, wn, werr;
int progdrv, f_drv;

int f_open(char *name)
{
        char b[24];

        f_drv = 0;
        rh = dos_open(name, 0);
        if (DOS_ERR) {
                if (name[1] == ':' || !progdrv) return 0;
                b[0] = '@' + progdrv; b[1] = ':';
                scpy(b + 2, name, 20);
                rh = dos_open(b, 0);
                if (DOS_ERR) return 0;
                f_drv = progdrv;
        }
        rn = rp = 0;
        return 1;
}

int f_getc()
{
        if (rp >= rn) {
                rn = (int) dos_read(rh, FBUF, rbuf);
                rp = 0;
                if (rn <= 0 || DOS_ERR) { rn = 0; return -1; }
        }
        return (uc) rbuf[rp++];
}

long f_read(char *b, int n)
{
        long k = dos_read(rh, n, b);

        return DOS_ERR ? 0L : k;
}

void f_close_r() { dos_close(rh); }

int f_create(char *name)
{
        wh = dos_create(name, 0);
        wn = werr = 0;
        return !DOS_ERR;
}

static void wflush()
{
        if (!wn) return;
        if (!werr && (dos_write(wh, wn, wbuf) != wn || DOS_ERR)) werr = 1;
        wn = 0;
}

static void wputc(int c)
{
        if (wn == FBUF) wflush();
        wbuf[wn++] = c;
}

int f_close()
{
        wputc(26);
        wflush();
        dos_close(wh);
        if (DOS_ERR) werr = 1;
        return !werr;
}

void f_putc(int c) { wputc(c); }

/* ---- groups */
static int gcode, gagain, ghatch, geof;
static char gval[258];

static int gline_(char *b, int max)
{
        int c, n = 0;

        while ((c = f_getc()) >= 0 && c != 26 && c != '\n') if (c != 13 && n < max) b[n++] = c;
        while (n && b[n - 1] == ' ') n--;
        b[n] = 0;
        if ((c < 0 || c == 26) && !n) { geof = 1; return 0; }
        return 1;
}

static int rdgrp()
{
        char b[12], *p;
        int neg;

        if (gagain) { gagain = 0; return 1; }
        do {
                if (!gline_(b, 10) || !gline_(gval, 255)) { gcode = 0; scpy(gval, "EOF", 4); if (geof) return 0; }
                for (p = b; *p == ' '; p++) ;
                neg = *p == '-';
                if (neg) p++;
                for (gcode = 0; *p >= '0' && *p <= '9'; p++) gcode = gcode * 10 + *p - '0';
                if (neg) gcode = -gcode;
                if (gcode == 999 && !sncmpi(gval, "CAD HATCH ", 10)) {
                        p = gval + 10;
                        ghatch = (int) str2d(&p) + 1;
                }
        } while (gcode == 999);
        return 1;
}

static double gnum() { char *p = gval; return str2d(&p); }

static int gint()
{
        register char *p = gval;
        register int v = 0;
        int neg = 0;

        while (*p == ' ') p++;
        if (*p == '-') { neg = 1; p++; }
        for (; *p >= '0' && *p <= '9'; p++) v = v * 10 + *p - '0';
        return neg ? -v : v;
}

/* the groups of one entity or table entry */
static double gp_[4][3], g4[10], g5[3], g6[3];
static int g7[10], gseen, glay, gcolr, gltyp, gsty_, gfl66;
static char gname[34], gtext[258], gfont[14];

/* C:\\ACAD\\ROMANS.SHX -> ROMANS */
void rfont(char *d, char *s)
{
        char *p, *q = s;

        for (p = s; *p; p++) if (*p == '\\' || *p == '/' || *p == ':') q = p + 1;
        for (p = q; *p && *p != '.'; p++) ;
        *p = 0;
        scpy(d, q, 13);
        upper(d);
}

static void rdent()
{
        int c, i;

        bzero_((char *) gp_, (long) sizeof(gp_));
        bzero_((char *) g4, (long) sizeof(g4));
        bzero_((char *) g7, (long) sizeof(g7));
        g5[0] = g5[1] = g5[2] = 0.0;
        g4[1] = g4[2] = g4[3] = 1.0;
        glay = gcolr = gltyp = gsty_ = gfl66 = gseen = 0;
        gname[0] = gtext[0] = gfont[0] = 0;
        while (rdgrp()) {
                c = gcode;
                if (c == 0) { gagain = 1; return; }
                if (c >= 10 && c <= 39) {
                        i = c % 10;
                        if (i < 4) gp_[i][c / 10 - 1] = gnum();
                        else if (i == 6) g6[c / 10 - 1] = gnum();
                } else if (c >= 40 && c <= 49) { g4[c - 40] = gnum(); gseen |= 1 << (c - 40); }
                else if (c >= 50 && c <= 52) g5[c - 50] = gnum();
                else if (c >= 70 && c <= 79) g7[c - 70] = gint();
                else switch (c) {
                        case 1: scpy(gtext, gval, 256); break;
                        case 2: scpy(gname, gval, 32); break;
                        case 3: rfont(gfont, gval); break;
                        case 6:
                                if (!scmpi(gval, "BYLAYER")) gltyp = 0;
                                else if (!scmpi(gval, "BYBLOCK")) gltyp = 255;
                                else gltyp = (i = lt_find(gval)) < 0 ? 2 : i + 1;
                                break;
                        case 7: gsty_ = sty_get(gval); break;
                        case 8: glay = lay_get(gval); break;
                        case 38: break;
                        case 62: i = gint(); gcolr = i == 0 ? 255 : i == 256 ? 0 : i; break;
                        case 66: gfl66 = gint(); break;
                        }
        }
        gagain = 1;
}

static void prop(ENT *e) { e->lay = glay; e->col = gcolr; e->lt = gltyp; }

static int nskip, nread;
static char skname[20];

static ENT *vert(ENT *e, double x, double y, double z, double bu, double w0, double w1)
{
        VERT *v = (VERT *) aend;

        if (aend + sizeof(VERT) > atop) return 0;
        v->x = x; v->y = y; v->z = z; v->bu = bu; v->w0 = w0; v->w1 = w1;
        aend += sizeof(VERT);
        e->size += sizeof(VERT);
        e->a++;
        return e;
}

/* closed polyline -> hatched area */
static void tohatch(ENT *e, int st)
{
        VERT *v = V(e);
        double *d = D(e);
        int k;

        for (k = 0; k < e->a; k++, v++) { *d++ = v->x; *d++ = v->y; }
        e->type = T_HATCH;
        e->b = st;
        aend = (char *) d;
        e->size = aend - (char *) e;
}

static int entity(char *n)
{
        ENT *e;
        double *d;
        int i, k, h, fl;
        double w0, w1;

        nread++;
        if (!scmp(n, "3DFACE") || !scmp(n, "SOLID") || !scmp(n, "TRACE")) {
                i = n[0];
                rdent();
                if (!(e = e_new(i == '3' ? T_FACE : T_SOLID, 96L))) return 0;
                prop(e);
                bcopy_((char *) D(e), (char *) gp_, 96L);
                e->a = i == '3' ? g7[0] : i == 'T';
                return 1;
        }
        if (!scmp(n, "LINE") || !scmp(n, "3DLINE")) {
                rdent();
                if (!(e = e_new(T_LINE, 48L))) return 0;
                prop(e);
                bcopy_((char *) D(e), (char *) gp_, 48L);
                return 1;
        }
        if (!scmp(n, "POINT") || !scmp(n, "CIRCLE") || !scmp(n, "ARC")) {
                i = n[0] == 'P' ? T_POINT : n[0] == 'C' ? T_CIRCLE : T_ARC;
                rdent();
                if (!(e = e_new(i, i == T_POINT ? 24L : i == T_CIRCLE ? 32L : 48L))) return 0;
                prop(e);
                d = D(e);
                for (k = 0; k < 3; k++) d[k] = gp_[0][k];
                if (i != T_POINT) d[3] = g4[0];
                if (i == T_ARC) { d[4] = g5[0]; d[5] = g5[1]; }
                return 1;
        }
        if (!scmp(n, "TEXT") || !scmp(n, "ATTRIB")) {
                rdent();
                if (!(e = e_new(T_TEXT, 72L + slen(gtext) + 1))) return 0;
                prop(e);
                d = D(e);
                for (k = 0; k < 3; k++) d[k] = gp_[0][k];
                d[3] = g4[0]; d[4] = norm(g5[0]); d[5] = g4[1]; d[6] = g5[1];
                d[7] = gp_[1][0]; d[8] = gp_[1][1];
                e->a = g7[2]; e->b = n[0] == 'T' ? g7[3] : g7[4];
                e->sty = gsty_;
                scpy((char *) (d + 9), gtext, 256);
                return 1;
        }
        if (!scmp(n, "INSERT") || !scmp(n, "DIMENSION")) {
                rdent();
                if (!gname[0] || (k = blk_get(gname)) < 0) { nskip++; return 1; }
                if (!(e = e_new(T_INSERT, 72L))) return 0;
                prop(e);
                d = D(e);
                e->a = k; e->b = g7[0]; e->c = g7[1];
                d[3] = d[4] = d[5] = 1.0;
                if (n[0] == 'I') {
                        for (k = 0; k < 3; k++) { d[k] = gp_[0][k]; d[k + 3] = g4[k + 1]; }
                        d[6] = norm(g5[0]); d[7] = g4[4]; d[8] = g4[5];
                } else e->b = e->c = 0;
                return 1;
        }
        if (!scmp(n, "POLYLINE")) {
                h = ghatch; ghatch = 0;
                rdent();
                if (!(e = e_new(T_PLINE, 0L))) return 0;
                prop(e);
                fl = e->b = g7[0] & 0xFF; e->c = g7[1]; e->d2 = g7[2];
                w0 = g4[0]; w1 = gseen & 2 ? g4[1] : 0.0;
                while (rdgrp() && gcode == 0 && !scmp(gval, "VERTEX")) {
                        rdent();
                        if (g7[0] & 16 || fl & 64) continue;    /* control points; polyface */
                        if (!vert(e, gp_[0][0], gp_[0][1], gp_[0][2], gseen & 4 ? g4[2] : 0.0,
                            gseen & 1 ? g4[0] : w0, gseen & 2 ? g4[1] : w1)) {
                                pr("\n** Out of memory **");
                                return 0;
                        }
                }
                if (gcode == 0 && !scmp(gval, "SEQEND")) rdent(); else gagain = 1;
                if (fl & 64) { nskip++; e_drop(e); return 1; }
                if (h) tohatch(e, h - 1);
                return 1;
        }
        if (!scmp(n, "LWPOLYLINE")) {
                VERT *v = 0;
                w0 = 0.0; h = 0;
                if (!(e = e_new(T_PLINE, 0L))) return 0;
                glay = gcolr = gltyp = 0;
                while (rdgrp() && gcode) switch (gcode) {
                        case 8: glay = lay_get(gval); break;
                        case 62: i = gint(); gcolr = i == 0 ? 255 : i == 256 ? 0 : i; break;
                        case 6: gltyp = (i = lt_find(gval)) < 0 ? 0 : i + 1; break;
                        case 70: e->b = gint() & 1; break;
                        case 43: w0 = gnum(); break;
                        case 10: v = (VERT *) aend; if (!vert(e, gnum(), 0.0, 0.0, 0.0, w0, w0)) return 0; break;
                        case 20: if (v) v->y = gnum(); break;
                        case 42: if (v) v->bu = gnum(); break;
                        case 40: if (v) v->w0 = gnum(); break;
                        case 41: if (v) v->w1 = gnum(); break;
                }
                gagain = 1;
                prop(e);
                return 1;
        }
        i = !scmp(n, "SEQEND") || !scmp(n, "ATTDEF") || !scmp(n, "VIEWPORT");
        if (!i) { if (!nskip++) scpy(skname, n, 20); }
        rdent();
        return 1;
}

static void header()
{
        char v[16];
        int k;
        double x;

        v[0] = 0;
        while (rdgrp() && gcode != 0) {
                if (gcode == 9) { scpy(v, gval, 16); continue; }
                k = gcode / 10 - 1;
                if (gcode >= 10 && gcode < 40) {
                        x = gnum();
                        if (!scmp(v, "$LIMMIN") && k < 2) lim[k] = x;
                        else if (!scmp(v, "$LIMMAX") && k < 2) lim[k + 2] = x;
                        else if (!scmp(v, "$VIEWDIR")) g6[k] = x;
                        else if (!scmp(v, "$VIEWCTR") && k < 2) view[MAXVIEW - 1].dir[k] = x;
                        else if (!scmp(v, "$SNAPUNIT") && k < 2) snapsp[k] = x;
                        else if (!scmp(v, "$GRIDUNIT") && k < 2) gridsp[k] = x;
                } else if (!scmp(v, "$VIEWSIZE")) view[MAXVIEW - 1].h = gnum();
                else if (!scmp(v, "$TEXTSIZE")) textsz = gnum();
                else if (!scmp(v, "$CLAYER")) clay = lay_get(gval);
                else if (!scmp(v, "$SNAPMODE")) snap = gint();
                else if (!scmp(v, "$GRIDMODE")) grid = gint();
                else if (!scmp(v, "$ORTHOMODE")) ortho = gint();
                else if (!scmp(v, "$FILLMODE")) fill = gint();
        }
        gagain = 1;
}

static void table(char *n)
{
        int k;
        VIEW *v;

        rdent();
        if (!scmp(n, "LAYER") && gname[0]) {
                k = lay_get(gname);
                layer[k].frz = g7[0] & 1;
                layer[k].off = 0;
                if (gcolr < 0) { layer[k].off = 1; gcolr = -gcolr; }
                layer[k].col = gcolr == 255 || !gcolr ? 7 : gcolr;
                layer[k].lt = gltyp ? gltyp : 1;
        } else if (!scmp(n, "STYLE") && gname[0]) {
                if ((k = sty_get(gname)) < 0) return;
                style[k].h = g4[0]; style[k].wf = g4[1] == 0.0 ? 1.0 : g4[1]; style[k].ob = g5[0];
                if (gfont[0]) scpy(style[k].font, gfont, 14);
                style[k].shx = 0;
        } else if (!scmp(n, "VIEW") && nview < MAXVIEW - 1) {
                v = &view[nview++];
                scpy(v->name, gname, 16);
                v->x = gp_[0][0]; v->y = gp_[0][1]; v->h = g4[0];
                for (k = 0; k < 3; k++) v->dir[k] = gp_[1][k];
        } else if (!scmp(n, "VPORT") && !scmpi(gname, "*ACTIVE") && g4[0] > 0.0) {
                view[MAXVIEW - 1].dir[0] = gp_[2][0]; view[MAXVIEW - 1].dir[1] = gp_[2][1];
                view[MAXVIEW - 1].h = g4[0];
        }
}

/* reads a drawing. merge: into the one that there is. 0 = no such file */
int dxf_load(char *name, int merge)
{
        ENT *e, *b;
        char n[34];
        int sec = 0, ok = 1, old = clay, bad = 0;
        long at = aend - arena;
        long cnt = 0;

        if (!f_open(name)) return 0;
        if (!merge) { db_new(); at = 0; }
        u_new();
        gagain = ghatch = geof = nskip = nread = 0;
        clay = 0;
        view[MAXVIEW - 1].h = 0.0;
        g6[0] = g6[1] = g6[2] = 0.0;
        while (ok && rdgrp()) {
                if (gcode != 0) { if (!cnt && !sec) { bad = 1; break; } continue; }
                scpy(n, gval, 32);
                cnt++;
                if (!scmp(n, "EOF")) break;
                if (!scmp(n, "SECTION")) {
                        rdgrp();
                        sec = !scmp(gval, "HEADER") ? 1 : !scmp(gval, "TABLES") ? 2 : !scmp(gval, "BLOCKS") ? 3
                                : !scmp(gval, "ENTITIES") ? 4 : 5;
                        if (sec == 1) {
                                if (merge) { sec = 5; continue; }
                                header();
                        }
                } else if (!scmp(n, "ENDSEC")) sec = 5;
                else if (sec == 2) { if (scmp(n, "TABLE")) table(n); }
                else if (sec == 3) {
                        if (!scmp(n, "BLOCK")) {
                                rdent();
                                if (sncmpi(gname, "*M", 2) && sncmpi(gname, "*P", 2) && sncmpi(gname, "$M", 2) && sncmpi(gname, "$P", 2)) {
                                        int k = blk_get(gname);
                                        if (k < 0) { nskip++; continue; }
                                        b = e_new(T_BLOCK, 24L);
                                        if (!b) { ok = 0; break; }
                                        bcopy_((char *) D(b), (char *) gp_, 24L);
                                        b->a = k;
                                        b->lay = 0;
                                        inblk = b;
                                        if (merge && block[k].e) { b->type = T_DEAD; k = -1; }
                                        if (k >= 0) block[k].e = b;
                                }
                        } else if (!scmp(n, "ENDBLK")) {
                                rdent();
                                if (inblk) inblk->size = aend - (char *) inblk;
                                inblk = 0;
                        } else if (inblk) ok = entity(n);
                        else rdent();
                } else if (sec == 4) ok = entity(n);
                if (!(cnt & 63)) { if (u_key()) break; }
        }
        if (inblk) { inblk->size = aend - (char *) inblk; inblk = 0; }
        f_close_r();
        if (bad) pr("\nIt is not an ASCII DXF file.");
        if (!merge) {
                for (e = (ENT *) arena; (char *) e < aend; e = NEXT(e)) e->born = 0;
                ulev = umax = 0;
                modified = 0;
                if (g6[0] != 0.0 || g6[1] != 0.0 || g6[2] != 0.0) v_dir(g6[0], g6[1], g6[2]);
                else v_dir(0.0, 0.0, 1.0);
                vsc = 0.0;                      /* (0: all of it, see cmds.c) */
                if (view[MAXVIEW - 1].h > 0.0) {
                        vcx = view[MAXVIEW - 1].dir[0]; vcy = view[MAXVIEW - 1].dir[1];
                        vsc = (WY1 - WY0) / (view[MAXVIEW - 1].h * ASP);
                }
        } else {
                clay = old;
                for (e = (ENT *) (arena + at); (char *) e < aend; e = NEXT(e)) if (vis(e)) e_show(e);
        }
        pr("\n%d entities read.", nread);
        if (nskip) pr("  %d not known (%s), skipped.", nskip, skname[0] ? skname : "-");
        return 1;
}

/* ---- writing */
static void ws(int code, char *s)
{
        char b[8], *p;
        int n;

        n = fmti(b, (long) code) - b;
        while (n++ < 3) wputc(' ');
        for (p = b; *p; p++) wputc(*p);
        wputc(13); wputc(10);
        while (*s) wputc(*s++);
        wputc(13); wputc(10);
}

static void wi(int code, int v) { char b[8]; fmti(b, (long) v); ws(code, b); }

static void wd(int code, double v)
{
        char b[32], *p = fmtd(b, v, 8);

        while (p[-1] == '0' && p[-2] != '.') p--;
        *p = 0;
        ws(code, b);
}

static void wp(int k, double *d, int z)
{
        wd(10 + k, d[0]); wd(20 + k, d[1]);
        if (z) wd(30 + k, d[2]);
}

static void wprop(char *n, ENT *e)
{
        ws(0, n);
        ws(8, layer[e->lay].name);
        if (e->col) wi(62, e->col == 255 ? 0 : e->col);
        if (e->lt) ws(6, e->lt == 255 ? "BYBLOCK" : ltype[e->lt - 1].name);
}

static void went(ENT *e)
{
        double *d = D(e);
        VERT *v;
        int k;
        char b[20];

        switch (e->type) {
        case T_POINT: wprop("POINT", e); wp(0, d, 1); break;
        case T_LINE: wprop("LINE", e); wp(0, d, 1); wp(1, d + 3, 1); break;
        case T_CIRCLE: wprop("CIRCLE", e); wp(0, d, 1); wd(40, d[3]); break;
        case T_ARC: wprop("ARC", e); wp(0, d, 1); wd(40, d[3]); wd(50, d[4]); wd(51, d[5]); break;
        case T_SOLID: case T_FACE:
                wprop(e->type == T_FACE ? "3DFACE" : e->a ? "TRACE" : "SOLID", e);
                for (k = 0; k < 4; k++) wp(k, d + 3 * k, 1);
                if (e->type == T_FACE && e->a) wi(70, e->a);
                break;
        case T_TEXT:
                wprop("TEXT", e);
                wp(0, d, 1); wd(40, d[3]);
                ws(1, (char *) (d + 9));
                if (d[4] != 0.0) wd(50, d[4]);
                if (d[5] != 1.0) wd(41, d[5]);
                if (d[6] != 0.0) wd(51, d[6]);
                if (e->sty) ws(7, style[e->sty].name);
                if (e->a) wi(72, e->a);
                if (e->a || e->b) wp(1, d + 7, 0);
                break;
        case T_INSERT:
                if (!block[e->a].e) break;
                wprop("INSERT", e);
                ws(2, block[e->a].name);
                wp(0, d, 1);
                for (k = 0; k < 3; k++) if (d[3 + k] != 1.0) wd(41 + k, d[3 + k]);
                if (d[6] != 0.0) wd(50, d[6]);
                if (e->b > 1) { wi(70, e->b); wd(44, d[7]); }
                if (e->c > 1) { wi(71, e->c); wd(45, d[8]); }
                break;
        case T_PLINE:
                wprop("POLYLINE", e);
                wi(66, 1);
                if (e->b) wi(70, e->b);
                if (e->c) { wi(71, e->c); wi(72, e->d2); }
                for (v = V(e), k = 0; k < e->a; k++, v++) {
                        ws(0, "VERTEX");
                        ws(8, layer[e->lay].name);
                        wp(0, &v->x, 1);
                        if (v->w0 != 0.0 || v->w1 != 0.0) { wd(40, (double) v->w0); wd(41, (double) v->w1); }
                        if (v->bu != 0.0) wd(42, v->bu);
                }
                ws(0, "SEQEND"); ws(8, layer[e->lay].name);
                break;
        case T_HATCH:
                scpy(b, "CAD HATCH ", 20);
                fmti(b + 10, (long) e->b);
                ws(999, b);
                wprop("POLYLINE", e);
                wi(66, 1); wi(70, 1);
                for (k = 0; k < e->a; k++) {
                        ws(0, "VERTEX"); ws(8, layer[e->lay].name);
                        wp(0, d + k + k, 0);
                }
                ws(0, "SEQEND"); ws(8, layer[e->lay].name);
                break;
        }
}

static void wtab(char *n, int c) { ws(0, "TABLE"); ws(2, n); wi(70, c); }
static void wvar(char *n) { ws(9, n); }

int dxf_save(char *name)
{
        int i, k;
        ENT *e, *end;
        char *p, *q, b[20];
        double t, x, box[4];
        static char tmp[16];

        /* with another name, until it is all there: a full disk does not spoil the old one */
        k = name[1] == ':' ? 2 : 0;
        bcopy_(tmp, name, 2L);
        scpy(tmp + k, "CADSAVE.$$$", 13);
        if (!f_create(tmp)) return 0;
        ws(0, "SECTION"); ws(2, "HEADER");
        wvar("$ACADVER"); ws(1, "AC1006");
        wvar("$LIMMIN"); wd(10, lim[0]); wd(20, lim[1]);
        wvar("$LIMMAX"); wd(10, lim[2]); wd(20, lim[3]);
        if (plan && v_ext(box)) {
                wvar("$EXTMIN"); wd(10, box[0]); wd(20, box[1]);
                wvar("$EXTMAX"); wd(10, box[2]); wd(20, box[3]);
        }
        wvar("$VIEWCTR"); wd(10, vcx); wd(20, vcy);
        wvar("$VIEWSIZE"); wd(40, (WY1 - WY0) / (vsc * ASP));
        wvar("$VIEWDIR"); wp(0, vdir, 1);
        wvar("$ORTHOMODE"); wi(70, ortho);
        wvar("$FILLMODE"); wi(70, fill);
        wvar("$TEXTSIZE"); wd(40, textsz);
        wvar("$SNAPMODE"); wi(70, snap);
        wvar("$SNAPUNIT"); wd(10, snapsp[0]); wd(20, snapsp[1]);
        wvar("$GRIDMODE"); wi(70, grid);
        wvar("$GRIDUNIT"); wd(10, gridsp[0]); wd(20, gridsp[1]);
        wvar("$CLAYER"); ws(8, layer[clay].name);
        ws(0, "ENDSEC");
        ws(0, "SECTION"); ws(2, "TABLES");
        wtab("LTYPE", NLT);
        for (i = 0; i < NLT; i++) {
                ws(0, "LTYPE"); ws(2, ltype[i].name); wi(70, 64); ws(3, ltype[i].desc); wi(72, 65);
                for (p = ltype[i].pat, k = 0, t = 0.0; *p; k++) { x = str2d(&p); t += fabs(x); if (*p == ',') p++; }
                wi(73, k); wd(40, t);
                for (p = ltype[i].pat; *p; ) { wd(49, str2d(&p)); if (*p == ',') p++; }
        }
        ws(0, "ENDTAB");
        wtab("LAYER", nlay);
        for (i = 0; i < nlay; i++) {
                ws(0, "LAYER"); ws(2, layer[i].name); wi(70, layer[i].frz ? 65 : 64);
                wi(62, layer[i].off ? -layer[i].col : layer[i].col);
                ws(6, ltype[layer[i].lt - 1].name);
        }
        ws(0, "ENDTAB");
        wtab("STYLE", nsty);
        for (i = 0; i < nsty; i++) {
                ws(0, "STYLE"); ws(2, style[i].name); wi(70, 0); wd(40, style[i].h); wd(41, style[i].wf);
                wd(50, style[i].ob); wi(71, 0); wd(42, textsz);
                for (p = style[i].font, q = b; *p; ) *q++ = *p++;
                *q = 0;
                ws(3, b); ws(4, "");
        }
        ws(0, "ENDTAB");
        wtab("VIEW", nview);
        for (i = 0; i < nview; i++) {
                ws(0, "VIEW"); ws(2, view[i].name); wi(70, 0); wd(40, view[i].h); wd(10, view[i].x); wd(20, view[i].y);
                wd(41, view[i].h * 2.0); wp(1, view[i].dir, 1);
        }
        ws(0, "ENDTAB");
        ws(0, "ENDSEC");
        ws(0, "SECTION"); ws(2, "BLOCKS");
        for (i = 0; i < nblk; i++) {
                if (!(e = block[i].e)) continue;
                ws(0, "BLOCK"); ws(8, "0"); ws(2, block[i].name); wi(70, block[i].name[0] == '*' ? 1 : 0);
                wp(0, D(e), 1);
                end = NEXT(e);
                for (e = (ENT *) (D(e) + 3); e < end; e = NEXT(e)) went(e);
                ws(0, "ENDBLK"); ws(8, "0");
        }
        ws(0, "ENDSEC");
        ws(0, "SECTION"); ws(2, "ENTITIES");
        EACH(e) went(e);
        ws(0, "ENDSEC");
        ws(0, "EOF");
        if (!f_close()) { dos_delete(tmp); return 0; }
        dos_delete(name);
        dos_rename(tmp, name);
        return !DOS_ERR;
}
