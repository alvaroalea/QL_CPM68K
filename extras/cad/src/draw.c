/* SPDX-License-Identifier: GPL-2.0-or-later
 * Copyright (C) 2026 Alvaro Alea
 *
 * draw.c - the commands that draw */
#include "cad.h"

ENT *mkarc(double cx, double cy, double r, double a0, double da)
{
        ENT *e = e_new(da >= 360.0 ? T_CIRCLE : T_ARC, da >= 360.0 ? 32L : 48L);
        double *d;

        if (!e) return 0;
        d = D(e);
        d[0] = cx; d[1] = cy; d[3] = r;
        if (da < 360.0) { d[4] = norm(a0); d[5] = norm(a0 + da); }
        return e;
}

ENT *mktext(double x, double y, double h, double rot, char *s, int a, int b)
{
        ENT *e = e_new(T_TEXT, 72L + slen(s) + 1);
        double *d;

        if (!e) return 0;
        d = D(e);
        d[0] = d[7] = x; d[1] = d[8] = y;
        d[3] = h; d[4] = norm(rot); d[5] = style[csty].wf; d[6] = style[csty].ob;
        e->a = a; e->b = b;
        e->sty = csty;
        scpy((char *) (d + 9), s, 256);
        t_just(e);
        return e;
}

ENT *mkpline(VERT *v, int n, int closed)
{
        ENT *e = e_new(T_PLINE, n * (long) sizeof(VERT));

        if (!e) return 0;
        bcopy_((char *) V(e), (char *) v, n * (long) sizeof(VERT));
        e->a = n;
        e->b = closed ? 1 : 0;
        return e;
}

void c_point()
{
        double p[3];
        ENT *e;

        if (getpt("Point: ", (double *) 0, p) != G_PT) return;
        if (!(e = e_new(T_POINT, 24L))) return;
        D(e)[0] = p[0]; D(e)[1] = p[1];
        e_show(e);
}

void c_line()
{
        static ENT *ln[200];
        double p[3], s[3], b[3];
        int n = 0, r;
        ENT *e;

        r = getpt("From point: ", (double *) 0, p);
        if (r == G_NUL) { p[0] = lastpt[0]; p[1] = lastpt[1]; }
        else if (r != G_PT) return;
        s[0] = p[0]; s[1] = p[1]; s[2] = b[2] = 0.0;
        for (;;) {
                b[0] = p[0]; b[1] = p[1];
                r = getpt("\nTo point: ", b, p);
                if (r == G_CAN || r == G_NUL) return;
                if (r == G_STR) {
                        r = kw("Close Undo");
                        p[0] = b[0]; p[1] = b[1];
                        if (r == 2) {
                                if (!n) { pr("\nAll segments already undone."); continue; }
                                e = ln[--n];
                                p[0] = D(e)[0]; p[1] = D(e)[1];
                                e_kill(e);
                                continue;
                        }
                        if (r != 1 || n < 2) { pr("\nInvalid point."); continue; }
                        e = e_line(b[0], b[1], s[0], s[1]);
                        if (e) e_show(e);
                        return;
                }
                if (!(e = e_line(b[0], b[1], p[0], p[1]))) return;
                e_show(e);
                if (n < 200) ln[n++] = e;
        }
}

/* where a circle of centre c touches p */
void footof(PRIM *p, double *c, double *q)
{
        double dx, dy, l;

        if (p->arc) {
                dx = c[0] - p->cx; dy = c[1] - p->cy;
                l = hyp(dx, dy);
                if (l == 0.0) l = 1.0;
                q[0] = p->cx + p->r * dx / l; q[1] = p->cy + p->r * dy / l;
        } else {
                dx = p->x1 - p->x0; dy = p->y1 - p->y0;
                l = ((c[0] - p->x0) * dx + (c[1] - p->y0) * dy) / (dx * dx + dy * dy);
                q[0] = p->x0 + l * dx; q[1] = p->y0 + l * dy;
        }
}

static void offs(PRIM *p, double r, PRIM *o)
{
        double dx, dy, l;

        *o = *p;
        if (p->arc) { o->r = fabs(p->r + r); o->a0 = 0.0; o->a1 = 360.0; return; }
        dx = p->x1 - p->x0; dy = p->y1 - p->y0;
        l = hyp(dx, dy);
        if (l == 0.0) return;
        o->x0 -= dy / l * r; o->x1 -= dy / l * r;
        o->y0 += dx / l * r; o->y1 += dx / l * r;
}

/* centre of the circle of radius r that touches a and b nearest to pa and pb */
int tanc(PRIM *a, double *pa, PRIM *b, double *pb, double r, double *c)
{
        PRIM oa, ob;
        double o[4], q[2], d, best = 1e30;
        int i, j, k;

        for (i = -1; i < 2; i += 2) for (j = -1; j < 2; j += 2) {
                offs(a, i * r, &oa);
                offs(b, j * r, &ob);
                for (k = isect(&oa, &ob, o, 3) - 1; k >= 0; k--) {
                        footof(a, o + k + k, q);
                        d = hyp(q[0] - pa[0], q[1] - pa[1]);
                        footof(b, o + k + k, q);
                        d += hyp(q[0] - pb[0], q[1] - pb[1]);
                        if (d < best) { best = d; c[0] = o[k + k]; c[1] = o[k + k + 1]; }
                }
        }
        return best < 1e29;
}

/* the piece of e nearest to pt */
int prim1(ENT *e, double *pt, PRIM *p)
{
        PRIM *ps = pbuf;
        double q[2], d, b = 1e30;
        int n = prims(e, ps, MAXPB), i, at = -1;

        for (i = 0; i < n; i++) if ((d = nearest(ps + i, pt[0], pt[1], q)) < b) { b = d; at = i; }
        if (at < 0) return -1;
        *p = ps[at];
        return at;
}

static double lastrad = 1.0;
void c_circle()
{
        double c[3], a[3], b[3], r;
        ENT *e, *f;
        PRIM p, q;
        int k = getpt("3P/2P/TTR/<Center point>: ", (double *) 0, c);

        if (k == G_STR) switch (kw("3P 2P TTR")) {
                case 1:
                        if (getpt("\nFirst point: ", (double *) 0, a) != G_PT) return;
                        if (getpt("\nSecond point: ", (double *) 0, b) != G_PT) return;
                        if (getpt("\nThird point: ", (double *) 0, c) != G_PT) return;
                        if (!circ3(a, b, c, c, &r)) { pr("\nCircle does not exist."); return; }
                        goto make;
                case 2:
                        if (getpt("\nFirst point on diameter: ", (double *) 0, a) != G_PT) return;
                        if (getpt("\nSecond point on diameter: ", a, b) != G_PT) return;
                        c[0] = (a[0] + b[0]) / 2.0; c[1] = (a[1] + b[1]) / 2.0;
                        r = hyp(a[0] - b[0], a[1] - b[1]) / 2.0;
                        goto make;
                case 3:
                        if (!(e = pickone("\nEnter Tangent spec: ", a)) || prim1(e, a, &p) < 0) return;
                        if (!(f = pickone("\nEnter second Tangent spec: ", b)) || prim1(f, b, &q) < 0) return;
                        pr("\nRadius <%f>: ", lastrad);
                        k = getdist("", (double *) 0, &r);
                        if (k == G_NUL) r = lastrad;
                        else if (k != G_PT) return;
                        if (!tanc(&p, a, &q, b, r, c)) { pr("\nCircle does not exist."); return; }
                        goto make;
                default: pr("\nInvalid."); return;
        }
        if (k != G_PT) return;
        pr("\nDiameter/<Radius>: ");
        k = getdist("", c, &r);
        if (k == G_STR && kw("Diameter")) {
                k = getdist("\nDiameter: ", c, &r);
                r /= 2.0;
        }
        if (k != G_PT) return;
make:   if (r <= 0.0) { pr("\nValue must be positive and nonzero."); return; }
        lastrad = r;
        if ((e = mkarc(c[0], c[1], r, 0.0, 360.0)) != 0) e_show(e);
}

static void showarc(double *c, double r, double a0, double da)
{
        ENT *e;

        if (r <= 0.0 || da == 0.0) { pr("\n*Invalid*"); return; }
        if (da < 0.0) { a0 += da; da = -da; }
        if ((e = mkarc(c[0], c[1], r, a0, da >= 360.0 ? 359.999 : da)) != 0) e_show(e);
}

/* centre and start are known: Angle/Length of chord/<End point> */
static void arcend(double *c, double *s)
{
        double e[3], r = hyp(s[0] - c[0], s[1] - c[1]), a = ang(s[0] - c[0], s[1] - c[1]), v;
        int k = getpt("\nAngle/Length of chord/<End point>: ", c, e);

        if (k == G_STR) switch (kw("Angle Length")) {
                case 1:
                        if (getang("\nIncluded angle: ", c, &v) == G_PT) showarc(c, r, a, v);
                        return;
                case 2:
                        if (getdist("\nLength of chord: ", s, &v) != G_PT || fabs(v) > r + r || r == 0.0) return;
                        k = v < 0.0;
                        v = fabs(v) / (r + r);
                        v = v >= 1.0 ? 180.0 : 2.0 * DEG(atan(v / sqrt(1.0 - v * v)));
                        showarc(c, r, a, k ? 360.0 - v : v);
                        return;
                default: pr("\nInvalid."); return;
        }
        if (k != G_PT) return;
        v = norm(ang(e[0] - c[0], e[1] - c[1]) - a);
        showarc(c, r, a, v);
        lastpt[0] = e[0]; lastpt[1] = e[1];
}

void c_arc()
{
        double s[3], m[3], e[3], c[3], r, a, b, l;
        int k = getpt("Center/<Start point>: ", (double *) 0, s);

        if (k == G_STR && kw("Center")) {
                if (getpt("\nCenter: ", (double *) 0, c) != G_PT) return;
                if (getpt("\nStart point: ", c, s) != G_PT) return;
                arcend(c, s);
                return;
        }
        if (k != G_PT) return;
        k = getpt("\nCenter/End/<Second point>: ", s, m);
        if (k == G_STR && (k = kw("Center End")) != 0) {
                if (k == 1) {
                        if (getpt("\nCenter: ", s, c) != G_PT) return;
                        arcend(c, s);
                        return;
                }
                if (getpt("\nEnd point: ", s, e) != G_PT) return;
                k = getpt("\nAngle/Direction/Radius/<Center point>: ", e, c);
                l = hyp(e[0] - s[0], e[1] - s[1]);
                b = ang(e[0] - s[0], e[1] - s[1]);
                if (l == 0.0) return;
                if (k == G_STR) {
                        PRIM p;
                        k = kw("Angle Direction Radius");
                        if (k == 1) {
                                if (getang("\nIncluded angle: ", s, &a) != G_PT) return;
                        } else if (k == 2) {
                                if (getang("\nDirection from start point: ", s, &a) != G_PT) return;
                                a = norm(b - a);
                                if (a > 180.0) a -= 360.0;
                                a *= 2.0;
                        } else if (k == 3) {
                                if (getdist("\nRadius: ", e, &r) != G_PT || fabs(r) * 2.0 < l) { pr("\n*Invalid*"); return; }
                                a = l / (2.0 * fabs(r));
                                a = a >= 1.0 ? 180.0 : 2.0 * DEG(atan(a / sqrt(1.0 - a * a)));
                                if (r < 0.0) a = 360.0 - a;
                        } else { pr("\nInvalid."); return; }
                        if (a == 0.0 || fabs(a) >= 360.0) { pr("\n*Invalid*"); return; }
                        bulge2arc(s[0], s[1], e[0], e[1], tan(RAD(a / 4.0)), &p);
                        c[0] = p.cx; c[1] = p.cy;
                        showarc(c, p.r, p.a0, p.a1);
                        return;
                }
                if (k != G_PT) return;
                a = ang(s[0] - c[0], s[1] - c[1]);
                showarc(c, hyp(s[0] - c[0], s[1] - c[1]), a, norm(ang(e[0] - c[0], e[1] - c[1]) - a));
                return;
        }
        if (k != G_PT) return;
        if (getpt("\nEnd point: ", m, e) != G_PT) return;
        if (!circ3(s, m, e, c, &r)) { pr("\nPoints are in line."); return; }
        a = ang(s[0] - c[0], s[1] - c[1]);
        b = ang(e[0] - c[0], e[1] - c[1]);
        if (inarc(ang(m[0] - c[0], m[1] - c[1]), a, norm(b - a))) showarc(c, r, a, norm(b - a));
        else showarc(c, r, b, norm(a - b));
}

/* ---- PLINE */
VERT pv[MAXPV + 1];
static double plw0, plw1;       /* widths */
static struct { ENT e; VERT v[2]; } ptmp;

static void pseg_(int n, int black)     /* the piece that ends in vertex n */
{
        ptmp.e.type = T_PLINE;
        ptmp.e.size = sizeof(ptmp);
        ptmp.e.a = 2; ptmp.e.b = 0;
        ptmp.e.lay = clay; ptmp.e.col = ccol; ptmp.e.lt = clt;
        ptmp.v[0] = pv[n - 1]; ptmp.v[1] = pv[n];
        v_temp(&ptmp.e, black);
}

static double pdir(int n)       /* direction at vertex n */
{
        double a;

        if (!n) return 0.0;
        a = ang(pv[n].x - pv[n - 1].x, pv[n].y - pv[n - 1].y);
        return pv[n - 1].bu == 0.0 ? a : norm(a + 2.0 * DEG(atan(pv[n - 1].bu)));
}

void c_pline()
{
        double p[3], b[3], q[3], c[3], r, a, dir = 0.0, w;
        int n = 1, k, arc = 0, dirset = 0, closed = 0, half;
        ENT *e;
        VERT *v;

        if (getpt("From point: ", (double *) 0, p) != G_PT) return;
        bzero_((char *) pv, (long) sizeof(pv));
        pv[0].x = p[0]; pv[0].y = p[1];
        pr("\nCurrent line-width is %f", plw0);
        b[2] = 0.0;
        while (n < MAXPV) {
                b[0] = pv[n - 1].x; b[1] = pv[n - 1].y;
                v = &pv[n - 1];
                k = getpt(arc ? "\nAngle/CEnter/CLose/Direction/Halfwidth/Line/Second pt/Undo/Width/<Endpoint of arc>: "
                        : "\nArc/Close/Halfwidth/Length/Undo/Width/<Endpoint of line>: ", b, p);
                if (k == G_CAN || k == G_NUL) break;
                a = 0.0;
                if (k == G_STR) {
                        k = arc ? kw("Angle CEnter CLose Direction Halfwidth Line Second Undo Width") + 10
                                : kw("Arc Close Halfwidth LEngth Undo Width");
                        if (!arc && !k && kw("Length")) k = 4;
                        switch (k) {
                        case 1: arc = 1; dirset = 0; continue;
                        case 2: case 13:
                                if (n < 2 || (n < 3 && !arc)) continue;
                                closed = 1;
                                v->w0 = plw0; v->w1 = plw1;
                                if (arc) {
                                        if (!dirset) dir = pdir(n - 1);
                                        a = norm(ang(pv[0].x - v->x, pv[0].y - v->y) - dir);
                                        if (a > 180.0) a -= 360.0;
                                        v->bu = tan(RAD(a / 2.0));
                                }
                                goto done;
                        case 3: case 6: case 15: case 19:
                                half = k == 3 || k == 15;
                                w = half ? plw0 / 2.0 : plw0;
                                pr(half ? "\nStarting half-width <%f>: " : "\nStarting width <%f>: ", w);
                                k = getdist("", b, &w);
                                if (k == G_CAN) goto done;
                                q[0] = w;
                                pr(half ? "\nEnding half-width <%f>: " : "\nEnding width <%f>: ", w);
                                k = getdist("", b, &w);
                                if (k == G_CAN) goto done;
                                plw0 = half ? q[0] * 2.0 : q[0];
                                plw1 = half ? w * 2.0 : w;
                                continue;
                        case 4:
                                if (getdist("\nLength of line: ", b, &r) != G_PT) continue;
                                a = RAD(pdir(n - 1));
                                p[0] = b[0] + r * cos(a); p[1] = b[1] + r * sin(a);
                                lastpt[0] = p[0]; lastpt[1] = p[1];
                                a = 0.0;
                                break;
                        case 5: case 18:
                                if (n < 2) { pr("\nAll segments already undone."); continue; }
                                n--;
                                pseg_(n, 1);
                                pv[n - 1].bu = 0.0;
                                lastpt[0] = pv[n - 1].x; lastpt[1] = pv[n - 1].y;
                                continue;
                        case 11:
                                if (getang("\nIncluded angle: ", b, &a) != G_PT || a == 0.0) continue;
                                if (getpt("\nEnd point: ", b, p) != G_PT) continue;
                                a = tan(RAD(a / 4.0));
                                break;
                        case 12:
                                if (getpt("\nCenter point: ", b, c) != G_PT) continue;
                                if (getpt("\nEnd point: ", c, p) != G_PT) continue;
                                r = hyp(b[0] - c[0], b[1] - c[1]);
                                w = RAD(ang(p[0] - c[0], p[1] - c[1]));
                                p[0] = c[0] + r * cos(w); p[1] = c[1] + r * sin(w);
                                a = tan(RAD(norm(DEG(w) - ang(b[0] - c[0], b[1] - c[1])) / 4.0));
                                break;
                        case 14:
                                if (getang("\nDirection from starting point: ", b, &dir) == G_PT) dirset = 1;
                                continue;
                        case 16: arc = 0; continue;
                        case 17:
                                if (getpt("\nSecond point: ", b, q) != G_PT) continue;
                                if (getpt("\nEnd point: ", q, p) != G_PT) continue;
                                if (!circ3(b, q, p, c, &r)) break;
                                a = norm(ang(p[0] - c[0], p[1] - c[1]) - ang(b[0] - c[0], b[1] - c[1]));
                                if (!inarc(ang(q[0] - c[0], q[1] - c[1]), ang(b[0] - c[0], b[1] - c[1]), a)) a -= 360.0;
                                a = tan(RAD(a / 4.0));
                                break;
                        default: pr("\nInvalid."); continue;
                        }
                } else if (arc) {
                        if (!dirset) dir = pdir(n - 1);
                        a = norm(ang(p[0] - b[0], p[1] - b[1]) - dir);
                        if (a > 180.0) a -= 360.0;
                        a = fabs(a) < 1e-6 ? 0.0 : tan(RAD(a / 2.0));
                }
                if (p[0] == b[0] && p[1] == b[1]) continue;
                dirset = 0;
                v->bu = a; v->w0 = plw0; v->w1 = plw1;
                pv[n].x = p[0]; pv[n].y = p[1]; pv[n].bu = 0.0;
                pseg_(n, 0);
                n++;
                plw0 = plw1;
        }
done:   if (n > 1 && (e = mkpline(pv, n, closed)) != 0) e_show(e);
}

void c_donut()
{
        static double di = 0.5, dout = 1.0;
        double c[3], r, w;
        ENT *e;
        int k;

        pr("Inside diameter <%f>: ", di);
        k = getdist("", (double *) 0, &di);
        if (k == G_CAN) return;
        pr("\nOutside diameter <%f>: ", dout);
        k = getdist("", (double *) 0, &dout);
        if (k == G_CAN) return;
        if (dout < di) { r = di; di = dout; dout = r; }
        while (getpt("\nCenter of doughnut: ", (double *) 0, c) == G_PT) {
                r = (di + dout) / 4.0;
                w = (dout - di) / 2.0;
                if (r <= 0.0) return;
                bzero_((char *) pv, 2L * sizeof(VERT));
                for (k = 0; k < 2; k++) {
                        pv[k].x = k ? c[0] + r : c[0] - r; pv[k].y = c[1];
                        pv[k].bu = 1.0; pv[k].w0 = pv[k].w1 = w;
                }
                if (!(e = mkpline(pv, 2, 1))) return;
                e_show(e);
        }
}

void c_polygon()
{
        static int ns = 4;
        double c[3], p[3], r, a, b;
        int k, i, out = 0;
        ENT *e;

        pr("Number of sides <%d>: ", ns);
        if (getint("", &ns) == G_CAN) return;
        if (ns < 3 || ns > MAXPV) { pr("\nIt must be 3 to %d.", MAXPV); ns = 4; return; }
        k = getpt("\nEdge/<Center of polygon>: ", (double *) 0, c);
        if (k == G_STR && kw("Edge")) {
                if (getpt("\nFirst endpoint of edge: ", (double *) 0, c) != G_PT) return;
                if (getpt("\nSecond endpoint of edge: ", c, p) != G_PT) return;
                b = ang(p[0] - c[0], p[1] - c[1]);
                r = hyp(p[0] - c[0], p[1] - c[1]);
                bzero_((char *) pv, (long) ns * sizeof(VERT));
                pv[0].x = c[0]; pv[0].y = c[1];
                for (i = 1; i < ns; i++) {
                        a = RAD(b + 360.0 * (i - 1) / ns);
                        pv[i].x = pv[i - 1].x + r * cos(a); pv[i].y = pv[i - 1].y + r * sin(a);
                }
        } else {
                if (k != G_PT) return;
                k = getkw("\nInscribed in circle/Circumscribed about circle (I/C) <I>: ", "Inscribed Circumscribed");
                if (k == G_CAN) return;
                out = k == 2;
                k = getln("\nRadius of circle: ", 0, c, p);
                if (k == G_CAN || k == G_NUL) return;
                if (k == G_STR && isnum(ibuf)) {
                        char *s = ibuf;
                        r = str2d(&s);
                        a = -90.0 + (out ? 0.0 : 180.0 / ns);
                        if (out) a = -90.0;
                } else {
                        if (k == G_STR && !parsept(ibuf, p)) return;
                        r = hyp(p[0] - c[0], p[1] - c[1]);
                        a = ang(p[0] - c[0], p[1] - c[1]);
                }
                if (r <= 0.0) return;
                if (out) { r /= cos(RAD(180.0 / ns)); a += 180.0 / ns; }
                bzero_((char *) pv, (long) ns * sizeof(VERT));
                for (i = 0; i < ns; i++) {
                        b = RAD(a + 360.0 * i / ns);
                        pv[i].x = c[0] + r * cos(b); pv[i].y = c[1] + r * sin(b);
                }
        }
        if ((e = mkpline(pv, ns, 1)) != 0) e_show(e);
}

/* 16 arcs, tangent to each other */
void c_ellipse()
{
        double a[3], b[3], c[3], q[3], ra, rb, rot, co, si, t, x, y, d;
        int k, i;
        ENT *e;

        k = getpt("<Axis endpoint 1>/Center: ", (double *) 0, a);
        c[2] = 0.0;
        if (k == G_STR && kw("Center")) {
                if (getpt("\nCenter of ellipse: ", (double *) 0, c) != G_PT) return;
                if (getpt("\nAxis endpoint: ", c, b) != G_PT) return;
        } else {
                if (k != G_PT) return;
                if (getpt("\nAxis endpoint 2: ", a, b) != G_PT) return;
                c[0] = (a[0] + b[0]) / 2.0; c[1] = (a[1] + b[1]) / 2.0;
        }
        ra = hyp(b[0] - c[0], b[1] - c[1]);
        rot = ang(b[0] - c[0], b[1] - c[1]);
        k = getdist("\n<Other axis distance>/Rotation: ", c, &rb);
        if (k == G_STR && kw("Rotation")) {
                k = getang("\nRotation around major axis: ", c, &t);
                rb = ra * fabs(cos(RAD(t)));
        }
        if (k != G_PT || ra <= 0.0 || rb <= 0.0) return;
        co = cos(RAD(rot)); si = sin(RAD(rot));
        bzero_((char *) pv, 17L * sizeof(VERT));
        for (i = 0; i <= 16; i++) {
                t = RAD(22.5 * i);
                x = ra * cos(t); y = rb * sin(t);
                pv[i].x = c[0] + x * co - y * si; pv[i].y = c[1] + x * si + y * co;
        }
        for (i = 0; i < 16; i++) {
                t = RAD(22.5 * i + 11.25);      /* (through the middle point) */
                x = ra * cos(t); y = rb * sin(t);
                q[0] = c[0] + x * co - y * si; q[1] = c[1] + x * si + y * co;
                x = pv[i + 1].x - pv[i].x; y = pv[i + 1].y - pv[i].y;
                d = hyp(x, y);
                pv[i].bu = 2.0 * fabs((q[0] - pv[i].x) * y - (q[1] - pv[i].y) * x) / (d * d);
        }
        if ((e = mkpline(pv, 16, 1)) != 0) e_show(e);
}

void c_solid()
{
        double p[4][3];
        int k;
        ENT *e;

        if (getpt("First point: ", (double *) 0, p[0]) != G_PT) return;
        if (getpt("\nSecond point: ", p[0], p[1]) != G_PT) return;
        for (;;) {
                if (getpt("\nThird point: ", p[1], p[2]) != G_PT) return;
                k = getpt("\nFourth point: ", p[2], p[3]);
                if (k == G_CAN || k == G_STR) return;
                if (k == G_NUL) { p[3][0] = p[2][0]; p[3][1] = p[2][1]; p[3][2] = 0.0; }
                if (!(e = e_new(T_SOLID, 96L))) return;
                bcopy_((char *) D(e), (char *) p, 96L);
                e_show(e);
                if (k == G_NUL) return;
                bcopy_((char *) p, (char *) p[2], 48L);
        }
}

void c_trace()
{
        static double w = 0.05;
        double a[3], b[3], l, x, y, *d;
        ENT *e;

        pr("Trace width <%f>: ", w);
        if (getdist("", (double *) 0, &w) == G_CAN) return;
        if (getpt("\nFrom point: ", (double *) 0, a) != G_PT) return;
        while (getpt("\nTo point: ", a, b) == G_PT) {
                l = hyp(b[0] - a[0], b[1] - a[1]);
                if (l == 0.0) continue;
                x = -(b[1] - a[1]) * w / (l + l); y = (b[0] - a[0]) * w / (l + l);
                if (!(e = e_new(T_SOLID, 96L))) return;
                e->a = 1;
                d = D(e);
                d[0] = a[0] + x; d[1] = a[1] + y; d[3] = a[0] - x; d[4] = a[1] - y;
                d[6] = b[0] + x; d[7] = b[1] + y; d[9] = b[0] - x; d[10] = b[1] - y;
                e_show(e);
                a[0] = b[0]; a[1] = b[1];
        }
}

/* ---- TEXT */
static double txnext[3], txrot, txh;
static int txju, txany;
void c_text()
{
        double p[3], q[3], h, w;
        int k, ju = 0, vj = 0, same = 0;
        ENT *e;

again:  k = getpt("Start point or Align/Center/Fit/Middle/Right/Style: ", (double *) 0, p);
        if (k == G_CAN) return;
        if (k == G_NUL) {
                if (!txany) return;
                p[0] = txnext[0]; p[1] = txnext[1];
                ju = txju;
                same = 1;
        }
        if (k == G_STR) {
                k = kw("Align Center Fit Middle Right Style");
                if (k == 6) {
                        char n[16];
                        pr("\nStyle name (or ?) <%s>: ", style[csty].name);
                        if (getstr("", n, 16) != G_STR) goto again;
                        if (n[0] == '?') {
                                for (k = 0; k < nsty; k++) pr("\n%s  font %s", style[k].name, style[k].font);
                        } else {
                                upper(n);
                                for (k = 0; k < nsty; k++) if (!scmpi(style[k].name, n)) break;
                                if (k == nsty) pr("\nUnknown text style %s.  Use the STYLE command to create it.", n);
                                else csty = k;
                        }
                        pr("\n");
                        goto again;
                }
                if (!k) { pr("\nInvalid.\n"); goto again; }
                ju = k == 1 ? 3 : k == 2 ? 1 : k == 3 ? 5 : k == 4 ? 4 : 2;
                if (ju == 3 || ju == 5) {
                        if (getpt("\nFirst text line point: ", (double *) 0, p) != G_PT) return;
                        if (getpt("\nSecond text line point: ", p, q) != G_PT) return;
                } else if (getpt(ju == 1 ? "\nCenter point: " : ju == 2 ? "\nEnd point: " : "\nMiddle point: ",
                        (double *) 0, p) != G_PT) return;
        }
        if (!same) {
                h = style[csty].h;
                if (h == 0.0 && ju != 3) {
                        h = textsz;
                        pr("\nHeight <%f>: ", h);
                        if (getdist("", p, &h) == G_CAN) return;
                        if (h <= 0.0) return;
                        textsz = h;
                }
                if (h == 0.0) h = 1.0;
                if (ju != 3 && ju != 5) {
                        pr("\nRotation angle <%a>: ", txrot);
                        if (getang("", p, &txrot) == G_CAN) return;
                } else txrot = ang(q[0] - p[0], q[1] - p[1]);
                txh = h;
        }
        if (getln("\nText: ", I_STR, (double *) 0, (double *) 0) != G_STR) return;
        if (!(e = mktext(p[0], p[1], txh, txrot, ibuf, ju, vj))) return;
        if (ju == 3 || ju == 5) {
                w = v_textw(e);
                if (w > 0.0) {
                        w = hyp(q[0] - p[0], q[1] - p[1]) / w;
                        if (ju == 3) { D(e)[3] *= w; txh = D(e)[3]; }
                        else D(e)[5] *= w;
                }
                D(e)[7] = q[0]; D(e)[8] = q[1];
        }
        e_show(e);
        txany = 1;
        txju = ju == 3 || ju == 5 ? 0 : ju;
        txnext[0] = p[0] + txh * 1.6667 * sin(RAD(txrot));
        txnext[1] = p[1] - txh * 1.6667 * cos(RAD(txrot));
}

/* ---- HATCH: the areas of GSX, inside closed lines */
/* points of p (without the last one) in o, rev: from its end */
int flat(PRIM *p, double *o, int max, int rev)
{
        int n, k;
        double a;

        if (!p->arc) {
                if (max < 1) return 0;
                o[0] = rev ? p->x1 : p->x0; o[1] = rev ? p->y1 : p->y0;
                return 1;
        }
        n = (int) (p->a1 / 10.0) + 1;
        if (n > max) n = max;
        for (k = 0; k < n; k++) {
                a = RAD(p->a0 + p->a1 * (rev ? n - k : k) / n);
                *o++ = p->cx + p->r * cos(a);
                *o++ = p->cy + p->r * sin(a);
        }
        return n;
}

#define MAXHP 130
#define hpr pbuf
static double hpt[MAXHP * 2 + 4];

/* a closed line with the pieces hpr[0..n-1]; the used ones get arc = -1. Points, 0 = open */
static int loop1(int n, int s)
{
        int np = 0, k, rev = 0;
        double x, y, x0, y0, tol;
        PRIM *p = hpr + s;

        if (p->arc && p->a1 >= 360.0) { np = flat(p, hpt, MAXHP, 0); p->arc = -1; return np; }
        x0 = p->x0; y0 = p->y0;
        for (;;) {
                np += flat(p, hpt + np + np, MAXHP - np, rev);
                x = rev ? p->x0 : p->x1; y = rev ? p->y0 : p->y1;
                p->arc = -1;
                tol = 1e-4 + 1e-6 * (fabs(x) + fabs(y));
                if (fabs(x - x0) < tol && fabs(y - y0) < tol) return np > 2 ? np : 0;
                for (k = 0; k < n; k++) {
                        p = hpr + k;
                        if (p->arc < 0) continue;
                        if (fabs(p->x0 - x) < tol && fabs(p->y0 - y) < tol) { rev = 0; break; }
                        if (fabs(p->x1 - x) < tol && fabs(p->y1 - y) < tol) { rev = 1; break; }
                }
                if (k == n || np >= MAXHP) return 0;
        }
}

void c_hatch()
{
        static int last = 9;
        char b[16];
        int k, i, n, np, any = 0, st;
        ENT *e;

        for (;;) {
                pr("Pattern (? or name) <%s>: ", hpat[last]);
                k = getstr("", b, 16);
                if (k == G_CAN) return;
                if (k == G_NUL) break;
                if (b[0] == '?') {
                        u_text();
                        for (k = 0; k < NHPAT; k++) pr("\n  %d  %s", k, hpat[k]);
                        pr("\n");
                        continue;
                }
                upper(b);
                if (b[0] >= '0' && b[0] <= '9') { char *s = b; k = (int) str2d(&s); }
                else for (k = 0; k < NHPAT; k++) if (!scmpi(b, hpat[k])) break;
                if (k < NHPAT) { last = k; break; }
                pr("\nUnknown pattern name %s.\n", b);
        }
        st = last;
        if (select_((ENT ***) 0) < 1) return;
        for (i = n = 0; i < nsel && n < MAXPB; i++) n += prims(sel[i], hpr + n, MAXPB - n);
        for (i = 0; i < n; i++) {
                if (hpr[i].arc < 0) continue;
                if ((np = loop1(n, i)) < 3) continue;
                if (!(e = e_new(T_HATCH, np * 16L))) return;
                e->a = np; e->b = st;
                bcopy_((char *) D(e), (char *) hpt, np * 16L);
                e_show(e);
                any++;
        }
        if (!any) pr("\nThe boundary is not closed.");
}

/* ---- blocks */
void c_block()
{
        char n[32];
        double p[3];
        int k, i;
        ENT *b, *e;

        k = getstr("Block name (or ?): ", n, 32);
        if (k != G_STR) return;
        if (n[0] == '?') {
                u_text();
                pr("\nDefined blocks.");
                for (k = i = 0; k < nblk; k++) if (block[k].e) { pr("\n  %s", block[k].name); i++; u_more(); }
                pr("\n%d user blocks.", i);
                return;
        }
        k = blk_find(n);
        if (k >= 0 && block[k].e) {
                pr("\nBlock %s already exists.\n", block[k].name);
                if (getkw("Redefine it? <N> ", "Yes No") != 1) return;
        }
        if (getpt("\nInsertion base point: ", (double *) 0, p) != G_PT) return;
        if (select_((ENT ***) 0) < 1) return;
        if ((k = blk_get(n)) < 0) { pr("\nToo many blocks."); return; }
        for (i = 0; i < nsel; i++) if (sel[i]->type == T_INSERT && sel[i]->a == k) {
                pr("\nBlock %s references itself.", block[k].name);
                return;
        }
        if (!(b = e_new(T_BLOCK, 24L))) return;
        D(b)[0] = p[0]; D(b)[1] = p[1];
        b->a = k;
        inblk = b;
        for (i = 0; i < nsel; i++) {
                if (!(e = e_dup(sel[i]))) break;
        }
        inblk = 0;
        if (i < nsel) { e_drop(b); return; }
        b->size = aend - (char *) b;
        block[k].e = b;
        for (i = 0; i < nsel; i++) e_kill(sel[i]);
        for (e = first(), i = 0; e; e = more(e)) if (e->type == T_INSERT && e->a == k) i = 1;
        if (i) v_regen();
}

static char lastblk[32];
static void insert(int multi)
{
        char n[34];
        double p[3], sx = 1.0, sy, rot = 0.0, dr = 0.0, dc = 0.0;
        int k, nr = 1, nc = 1;
        ENT *e;

        pr(lastblk[0] ? "Block name (or ?) <%s>: " : "Block name (or ?): ", lastblk);
        k = getstr("", n, 34);
        if (k == G_CAN) return;
        if (k == G_NUL) { if (!lastblk[0]) return; scpy(n, lastblk, 34); }
        if (n[0] == '?') {
                u_text();
                for (k = 0; k < nblk; k++) if (block[k].e) { pr("\n  %s", block[k].name); u_more(); }
                return;
        }
        k = blk_find(n);
        if (k < 0 || !block[k].e) { upper(n); pr("\nBlock %s is not defined.", n); return; }
        scpy(lastblk, block[k].name, 32);
        if (getpt("\nInsertion point: ", (double *) 0, p) != G_PT) return;
        if (getdist("\nX scale factor <1>: ", p, &sx) == G_CAN || sx == 0.0) return;
        sy = sx;
        if (getdist("\nY scale factor (default=X): ", p, &sy) == G_CAN || sy == 0.0) return;
        if (getang("\nRotation angle <0>: ", p, &rot) == G_CAN) return;
        if (multi) {
                if (getint("\nNumber of rows (---) <1>: ", &nr) == G_CAN) return;
                if (getint("\nNumber of columns (|||) <1>: ", &nc) == G_CAN) return;
                if (nr > 1 && getdist("\nUnit cell or distance between rows (---): ", (double *) 0, &dr) != G_PT) return;
                if (nc > 1 && getdist("\nDistance between columns (|||): ", (double *) 0, &dc) != G_PT) return;
        }
        if (!(e = e_new(T_INSERT, 72L))) return;
        e->a = k; e->b = nc; e->c = nr;
        D(e)[0] = p[0]; D(e)[1] = p[1];
        D(e)[3] = sx; D(e)[4] = sy; D(e)[5] = fabs(sx);
        D(e)[6] = norm(rot); D(e)[7] = dc; D(e)[8] = dr;
        e_show(e);
}
void c_insert() { insert(0); }
void c_minsert() { insert(1); }

/* ---- DIM: lines, SOLID arrows and texts (as with DIMASO off) */
double dimtxt = 0.18, dimasz = 0.18, dimexo = 0.0625, dimexe = 0.18, dimscale = 1.0;
extern int luprec;

static void dl_(double x0, double y0, double x1, double y1)
{
        ENT *e = e_line(x0, y0, x1, y1);
        if (e) e_show(e);
}

/* arrow with the point in x, y, that comes from the direction a (degrees) */
static void arrow(double x, double y, double a)
{
        ENT *e = e_new(T_SOLID, 96L);
        double *d, c = cos(RAD(a)), s = sin(RAD(a)), l = dimasz * dimscale, w = l / 6.0;

        if (!e) return;
        d = D(e);
        d[0] = x - l * c - w * s; d[1] = y - l * s + w * c;
        d[3] = x - l * c + w * s; d[4] = y - l * s - w * c;
        d[6] = d[9] = x; d[7] = d[10] = y;
        e_show(e);
}

static int dimtext(char *b, double v, char *pre)
{
        char t[40];
        int k;

        scpy(t, pre, 10);
        fmtd(t + slen(t), v, luprec);
        pr("\nDimension text <%s>: ", t);
        k = getln("", I_STR, (double *) 0, (double *) 0);
        if (k == G_CAN) return 0;
        scpy(b, k == G_STR ? ibuf : t, 60);
        return 1;
}

static ENT *dtx(double x, double y, char *s, int ju)
{
        ENT *e = mktext(x, y, dimtxt * dimscale, 0.0, s, ju, ju == 4 ? 0 : 2);
        return e;
}

/* mode 1 horizontal, 2 vertical, 3 aligned, 4 rotated */
static void dimlin(int mode)
{
        double a[3], b[3], l[3], dir = 0.0, c, s, t, d, w, h, pa, pb, qa[2], qb[2], g, ta, x, y;
        char tx[60];
        ENT *e;
        PRIM p;
        int k, sg;

        if (mode == 4 && getang("\nDimension line angle <0>: ", (double *) 0, &dir) == G_CAN) return;
        k = getpt("\nFirst extension line origin or RETURN to select: ", (double *) 0, a);
        if (k == G_NUL) {
                if (!(e = pickone("\nSelect line, arc, or circle: ", l)) || prim1(e, l, &p) < 0) return;
                if (p.arc && p.a1 >= 360.0) {
                        a[0] = p.cx - p.r; b[0] = p.cx + p.r; a[1] = b[1] = p.cy;
                        if (mode == 2) { a[0] = b[0] = p.cx; a[1] = p.cy - p.r; b[1] = p.cy + p.r; }
                } else { a[0] = p.x0; a[1] = p.y0; b[0] = p.x1; b[1] = p.y1; }
        } else {
                if (k != G_PT) return;
                if (getpt("\nSecond extension line origin: ", a, b) != G_PT) return;
        }
        if (getpt("\nDimension line location: ", b, l) != G_PT) return;
        if (mode == 2) dir = 90.0;
        if (mode == 3) dir = ang(b[0] - a[0], b[1] - a[1]);
        c = cos(RAD(dir)); s = sin(RAD(dir));
        if (mode == 1) { c = 1.0; s = 0.0; }
        if (mode == 2) { c = 0.0; s = 1.0; }
        pa = a[0] * c + a[1] * s; pb = b[0] * c + b[1] * s;     /* along the dimension line */
        h = l[1] * c - l[0] * s;                                /* its height */
        d = fabs(pb - pa);
        if (!dimtext(tx, d, "")) return;
        if (pb < pa) { t = pa; pa = pb; pb = t; for (k = 0; k < 2; k++) { t = a[k]; a[k] = b[k]; b[k] = t; } }
        qa[0] = pa * c - h * s; qa[1] = pa * s + h * c;
        qb[0] = pb * c - h * s; qb[1] = pb * s + h * c;
        for (k = 0; k < 2; k++) {               /* extension lines */
                double *o = k ? b : a, *q = k ? qb : qa;
                t = h - (o[1] * c - o[0] * s);
                sg = t < 0.0 ? -1 : 1;
                if (fabs(t) > dimexo * dimscale)
                        dl_(o[0] - sg * dimexo * dimscale * s, o[1] + sg * dimexo * dimscale * c,
                                q[0] - sg * dimexe * dimscale * s, q[1] + sg * dimexe * dimscale * c);
        }
        x = (qa[0] + qb[0]) / 2.0; y = (qa[1] + qb[1]) / 2.0;
        e = dtx(x, y, tx, 4);
        if (!e) return;
        w = v_textw(e);
        ta = dimasz * dimscale;
        g = fabs(c) > 0.1 ? w / 2.0 / fabs(c) : 1e9;             /* half of the gap for the text */
        if (fabs(s) > 0.1) g = dmin(g, dimtxt * dimscale * 0.5 / fabs(s));
        g += dimtxt * dimscale * 0.4;
        if (g + g + ta * 2.0 > d) {             /* it does not fit: out, after the second one */
                double z = pb + ta * 2.5 + (fabs(c) > 0.1 ? w / 2.0 : dimtxt * dimscale);
                D(e)[7] = z * c - h * s; D(e)[8] = z * s + h * c;
                t_just(e);
                e_show(e);
                arrow(qa[0], qa[1], dir);
                arrow(qb[0], qb[1], dir + 180.0);
                dl_(qa[0] - 2.0 * ta * c, qa[1] - 2.0 * ta * s, qa[0], qa[1]);
                dl_(qb[0], qb[1], qb[0] + 2.0 * ta * c, qb[1] + 2.0 * ta * s);
                return;
        }
        e_show(e);
        dl_(qa[0], qa[1], x - g * c, y - g * s);
        dl_(x + g * c, y + g * s, qb[0], qb[1]);
        arrow(qa[0], qa[1], dir + 180.0);
        arrow(qb[0], qb[1], dir);
}

static void dimrad(int dia)
{
        double pt[3], a, c, s, x, y, w;
        char tx[60];
        ENT *e;
        PRIM p;

        if (!(e = pickone("\nSelect arc or circle: ", pt))) return;
        if (prim1(e, pt, &p) < 0 || !p.arc) { pr("\nObject selected is not a circle or arc"); return; }
        if (!dimtext(tx, dia ? p.r * 2.0 : p.r, dia ? "%%c" : "R")) return;
        a = ang(pt[0] - p.cx, pt[1] - p.cy);
        c = cos(RAD(a)); s = sin(RAD(a));
        x = p.cx + p.r * c; y = p.cy + p.r * s;
        arrow(x, y, a);
        if (dia) { arrow(p.cx - p.r * c, p.cy - p.r * s, a + 180.0); dl_(p.cx - p.r * c, p.cy - p.r * s, x, y); }
        else dl_(p.cx, p.cy, x, y);
        w = dimasz * dimscale * 2.0;
        dl_(x, y, x + w * c, y + w * s);
        x += w * c; y += w * s;
        if (c < 0.0) w = -w;
        dl_(x, y, x + w / 2.0, y);
        if ((e = dtx(x + w * 0.75, y, tx, c < 0.0 ? 2 : 0)) != 0) e_show(e);
}

static void dimcen()
{
        double pt[3], m = 0.09 * dimscale;
        ENT *e;
        PRIM p;

        if (!(e = pickone("\nSelect arc or circle: ", pt)) || prim1(e, pt, &p) < 0 || !p.arc) return;
        dl_(p.cx - m, p.cy, p.cx + m, p.cy);
        dl_(p.cx, p.cy - m, p.cx, p.cy + m);
}

static void dimang()
{
        double a[3], b[3], l[3], o[4], r, t0, t1, tl, da, g;
        char tx[60], n[20];
        ENT *e, *f;
        PRIM p, q;

        if (!(e = pickone("\nSelect first line: ", a)) || prim1(e, a, &p) < 0) return;
        if (!(f = pickone("\nSecond line: ", b)) || prim1(f, b, &q) < 0) return;
        if (p.arc || q.arc || !isect(&p, &q, o, 3)) { pr("\nLines are parallel."); return; }
        if (getpt("\nEnter dimension line arc location: ", o, l) != G_PT) return;
        r = hyp(l[0] - o[0], l[1] - o[1]);
        t0 = ang(a[0] - o[0], a[1] - o[1]); t1 = ang(b[0] - o[0], b[1] - o[1]);
        tl = ang(l[0] - o[0], l[1] - o[1]);
        da = norm(t1 - t0);
        if (da > 180.0) { g = t0; t0 = t1; t1 = g; da = 360.0 - da; }
        if (!inarc(tl, t0, da)) {               /* one of the other three angles */
                if (inarc(tl, t0 + 180.0, da)) t0 = norm(t0 + 180.0);
                else if (inarc(tl, t0 + da, 180.0 - da)) { t0 = norm(t0 + da); da = 180.0 - da; }
                else { t0 = norm(t0 + da + 180.0); da = 180.0 - da; }
        }
        fmtd(n, da, 0);
        scpy(tx, n, 20);
        scpy(tx + slen(tx), "%%d", 4);
        pr("\nDimension text <%s>: ", tx);
        if (getln("", I_STR, (double *) 0, (double *) 0) == G_CAN) return;
        if (ibuf[0]) scpy(tx, ibuf, 60);
        if (r <= 0.0) return;
        g = DEG((dimtxt * dimscale * 1.6) / r);
        if (g * 2.0 < da) {
                if ((e = mkarc(o[0], o[1], r, t0, da / 2.0 - g)) != 0) e_show(e);
                if ((e = mkarc(o[0], o[1], r, t0 + da / 2.0 + g, da / 2.0 - g)) != 0) e_show(e);
                g = 0.0;
        } else {
                if ((e = mkarc(o[0], o[1], r, t0, da)) != 0) e_show(e);
                g = dimtxt * dimscale * 2.0;
        }
        arrow(o[0] + r * cos(RAD(t0)), o[1] + r * sin(RAD(t0)), t0 - 90.0);
        arrow(o[0] + r * cos(RAD(t0 + da)), o[1] + r * sin(RAD(t0 + da)), t0 + da + 90.0);
        t0 = RAD(t0 + da / 2.0);
        if ((e = dtx(o[0] + (r + g) * cos(t0), o[1] + (r + g) * sin(t0), tx, 4)) != 0) e_show(e);
}

static void dimlea()
{
        double a[3], b[3], w;
        int n = 0;
        ENT *e;

        if (getpt("\nLeader start: ", (double *) 0, a) != G_PT) return;
        while (getpt("\nTo point: ", a, b) == G_PT) {
                if (!n++) arrow(a[0], a[1], ang(a[0] - b[0], a[1] - b[1]));
                w = b[0] - a[0];
                dl_(a[0], a[1], b[0], b[1]);
                a[0] = b[0]; a[1] = b[1];
        }
        if (!n || cancelled) return;
        if (getln("\nDimension text: ", I_STR, (double *) 0, (double *) 0) != G_STR) return;
        w = w < 0.0 ? -dimasz * dimscale : dimasz * dimscale;
        dl_(a[0], a[1], a[0] + w, a[1]);
        if ((e = dtx(a[0] + w * 1.5, a[1], ibuf, w < 0.0 ? 2 : 0)) != 0) e_show(e);
}

extern int setvar(char *n);
static void dim(int one)
{
        int k;

        for (;;) {
                k = getln("\nDim: ", 0, (double *) 0, (double *) 0);
                if (k == G_CAN) return;
                if (k == G_NUL) { if (one) return; continue; }
                u_new();                        /* U: one dimension */
                switch (kw("HORizontal VERtical ALIgned ROTated RADius DIAmeter ANGular LEAder CENter EXIT REDraw UNDo")) {
                case 1: dimlin(1); break;
                case 2: dimlin(2); break;
                case 3: dimlin(3); break;
                case 4: dimlin(4); break;
                case 5: dimrad(0); break;
                case 6: dimrad(1); break;
                case 7: dimang(); break;
                case 8: dimlea(); break;
                case 9: dimcen(); break;
                case 10: return;
                case 11: v_redraw(); break;
                case 12: u_step(-1); break;
                default: if (!setvar(ibuf)) pr("\nUnknown command.");
                }
                cancelled = 0;
                if (one) return;
        }
}
void c_dim() { dim(0); }
void c_dim1() { dim(1); }
