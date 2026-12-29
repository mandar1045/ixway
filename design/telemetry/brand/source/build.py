"""Build the ixway Shortest x logo kit: outlined SVGs, PNGs, icons.

usage: build.py OUT_DIR
Geometry is defined once below as strokes; every shipped file is the filled
outline of those strokes (skia pathops), so nothing depends on stroke support.
"""
import math, os, sys
import pathops

OUT = sys.argv[1]
INK, PAPER, LIME, NIGHT = "#0a0d12", "#f2f5f8", "#c8f031", "#07090d"
COLORS = {"ink": INK, "paper": PAPER, "lime": LIME, "current": "currentColor"}

# ── geometry ──────────────────────────────────────────────────────────────
JX = 8 + 14 / math.tan(math.radians(60))  # 120° junction: 16.0829
MARK_LINES = [[(8, 10), (JX, 24), (8, 38)], [(JX, 24), (48 - JX, 24)],
              [(40, 10), (48 - JX, 24), (40, 38)]]
MARK_SW, MARK_SM_SW = 5.4, 6.4

# wordmark, spacing pass A: w +1.5, a +0.5, y -0.5 against round 2
W, A, Y = 1.5, 0.5, -0.5
WM_LINES = [[(2, 12), (2, 34)], [(10, 12), (28, 34)], [(28, 12), (10, 34)],
            [(34 + W, 12), (40 + W, 34), (46 + W, 12), (52 + W, 34), (58 + W, 12)],
            [(87 + A, 12), (87 + A, 34)],
            [(95 + Y, 12), (106 + Y, 34)], [(117 + Y, 12), (101 + Y, 44)]]
WM_RING = ((76 + A, 23), 11)
WM_DOT = ((2, 3.5), 2.9)
WM_SW = 4.4


def poly(pts):
    p = pathops.Path()
    p.moveTo(*pts[0])
    for q in pts[1:]:
        p.lineTo(*q)
    return p


def circle(c, r):
    # cubic quarters: pathops' conic-to-quad conversion flattens every second
    # consecutive conic, so circles avoid conics altogether
    (x, y), k = c, r * 0.5522847498
    p = pathops.Path()
    p.moveTo(x + r, y)
    p.cubicTo(x + r, y + k, x + k, y + r, x, y + r)
    p.cubicTo(x - k, y + r, x - r, y + k, x - r, y)
    p.cubicTo(x - r, y - k, x - k, y - r, x, y - r)
    p.cubicTo(x + k, y - r, x + r, y - k, x + r, y)
    p.close()
    return p


def thick(pts, sw):
    """A round-cap, round-join stroke as rectangles plus vertex discs.

    Built from lines and cubics only: pathops' own stroker emits conics, and
    its conic-to-quad conversion is unreliable (see circle()).
    """
    r = sw / 2
    parts = [circle(p, r) for p in pts]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        L = math.hypot(x1 - x0, y1 - y0)
        nx, ny = -(y1 - y0) / L * r, (x1 - x0) / L * r
        parts.append(poly([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny),
                           (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)]))
        parts[-1].close()
    return parts


def ring(c, r, sw):
    return pathops.op(circle(c, r + sw / 2), circle(c, r - sw / 2),
                      pathops.PathOp.DIFFERENCE)


def union(paths):
    b = pathops.OpBuilder()
    for p in paths:
        b.add(p, pathops.PathOp.UNION)
    return b.resolve()


class ArcMark:
    """The mark's outline as exact lines and arcs, derived from MARK_LINES.

    Three branches meet at 120°, so each wedge between them is a sharp
    concave corner at distance r / sin 60° from the junction, and each free
    end is a semicircular cap of radius r.
    """

    def __init__(self, sw):
        r = self.r = sw / 2
        c, h, d = r * math.cos(math.radians(30)), r / 2, r / math.sin(math.radians(60))
        self.seq = [
            ("M", (JX + d / 2, 24 - r)), ("L", (8 + c, 10 - h)), ("A", (8 - c, 10 + h)),
            ("L", (JX - d, 24)), ("L", (8 - c, 38 - h)), ("A", (8 + c, 38 + h)),
            ("L", (JX + d / 2, 24 + r)), ("L", (48 - JX - d / 2, 24 + r)),
            ("L", (40 - c, 38 + h)), ("A", (40 + c, 38 - h)),
            ("L", (48 - JX + d, 24)), ("L", (40 + c, 10 + h)), ("A", (40 - c, 10 - h)),
            ("L", (48 - JX - d / 2, 24 - r))]
        self.bounds = (8 - r, 10 - r, 40 + r, 38 + r)

    def contours(self, s, tx, ty):
        out = ""
        for verb, (x, y) in self.seq:
            pt = f"{num(x * s + tx)} {num(y * s + ty)}"
            out += f"A{num(self.r * s)} {num(self.r * s)} 0 0 0 {pt}" if verb == "A" else verb + pt
        return [out + "Z"]


def mark(sw):
    return ArcMark(sw)


def wordmark():
    parts = [p for l in WM_LINES for p in thick(l, WM_SW)]
    parts.append(ring(*WM_RING, WM_SW))
    parts.append(circle(*WM_DOT))
    return union(parts)


# ── path helpers (affine applied at output) ───────────────────────────────
def contours(path, s=1.0, tx=0.0, ty=0.0):
    """List of SVG subpath strings with points mapped by (s, tx, ty)."""
    if isinstance(path, ArcMark):
        return path.contours(s, tx, ty)
    f = lambda pt: f"{num(pt[0] * s + tx)} {num(pt[1] * s + ty)}"
    take = {"MOVE": 1, "LINE": 1, "QUAD": 2, "CUBIC": 3, "CLOSE": 0}
    pts, out, cur = list(path.points), [], ""
    for verb in path.verbs:
        n = take[verb.name]  # KeyError on CONIC: none should reach here
        args, pts = pts[:n], pts[n:]
        if verb.name == "MOVE":
            cur = "M" + f(args[0])
        elif verb.name == "CLOSE":
            out.append(cur + "Z")
        else:
            cur += {"LINE": "L", "QUAD": "Q", "CUBIC": "C"}[verb.name] + " ".join(map(f, args))
    return out


def bounds(path, s=1.0, tx=0.0, ty=0.0):
    x0, y0, x1, y1 = path.bounds
    return x0 * s + tx, y0 * s + ty, x1 * s + tx, y1 * s + ty


class Art:
    """A set of placed paths with a combined bounding box."""

    def __init__(self, *placed):  # (path, s, tx, ty)
        self.placed = placed
        bs = [bounds(*p) for p in placed]
        self.box = (min(b[0] for b in bs), min(b[1] for b in bs),
                    max(b[2] for b in bs), max(b[3] for b in bs))

    def d(self, ox=0.0, oy=0.0, k=1.0):
        """Path data translated so the box starts at (ox, oy), scaled by k."""
        x0, y0 = self.box[:2]
        return "".join(c for (p, s, tx, ty) in self.placed
                       for c in contours(p, s * k, (tx - x0) * k + ox, (ty - y0) * k + oy))

    @property
    def size(self):
        return self.box[2] - self.box[0], self.box[3] - self.box[1]


def num(v):
    return f"{v:.3f}".rstrip("0").rstrip(".")


def svg_logo(art, fill, title):
    w, h = art.size
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {num(w)} {num(h)}" '
            f'role="img" aria-label="{title}"><title>{title}</title>'
            f'<path fill="{fill}" d="{art.d()}"/></svg>\n')


# ── artwork ───────────────────────────────────────────────────────────────
M, MSM, WMK = mark(MARK_SW), mark(MARK_SM_SW), wordmark()
ARTS = {
    "mark": Art((M, 1, 0, 0)),
    "mark-small": Art((MSM, 1, 0, 0)),
    "wordmark": Art((WMK, 1, 0, 0)),
    # horizontal: mark on the 48 grid, wordmark at 0.92 from x=64 (round 2 lockup)
    "lockup": Art((M, 1, 0, 0), (WMK, 0.92, 64, 2.5)),
}
# stacked: mark 1.5x, centred over the wordmark, gap = 0.5 x mark height
wx0, wy0, wx1, wy1 = bounds(WMK)
mx0, my0, mx1, my1 = bounds(M, 1.5)
gap = 0.5 * (my1 - my0)
ARTS["lockup-stacked"] = Art(
    (M, 1.5, (wx0 + wx1) / 2 - (mx0 + mx1) / 2, 0),
    (WMK, 1, 0, my1 + gap - wy0))

TITLES = {"mark": "ixway", "mark-small": "ixway", "wordmark": "ixway",
          "lockup": "ixway", "lockup-stacked": "ixway"}


def icon_svg(bg, fg, rx, frac, px=None):
    """Square tile, mark-small centred at `frac` of the tile width."""
    art = ARTS["mark-small"]
    w, h = art.size
    k = 48 * frac / w
    ox, oy = (48 - w * k) / 2, (48 - h * k) / 2
    size = f' width="{px}" height="{px}"' if px else ""
    tile = f'<rect width="48" height="48" rx="{num(rx)}" fill="{bg}"/>' if bg else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"{size}>'
            f'<title>ixway</title>{tile}<path fill="{fg}" d="{art.d(ox, oy, k)}"/></svg>\n')


def lockup_tile_svg(bg, fg, pad=17, corner=10 / 48):
    """The horizontal lockup on a rounded tile, for grounds we don't control.

    `pad` is the clear space on every side: at least half the mark's height
    (16.7 units). `corner` is the radius as a share of the tile's height, the
    favicon's proportion. The path is moved by a transform, so its data stays
    identical to the plain lockup's.
    """
    art = ARTS["lockup"]
    w, h = (side + 2 * pad for side in art.size)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {num(w)} {num(h)}" '
            f'role="img" aria-label="ixway"><title>ixway</title>'
            f'<rect width="{num(w)}" height="{num(h)}" rx="{num(h * corner)}" fill="{bg}"/>'
            f'<path fill="{fg}" transform="translate({num(pad)} {num(pad)})" d="{art.d()}"/></svg>\n')


ICONS = {
    # favicon / UI tile: lime, ink mark, the Telemetry brand chip
    "favicon": (LIME, INK, 10, 0.70),
    "icon-lime": (LIME, INK, 10.7, 0.62),
    "icon-dark": (NIGHT, LIME, 10.7, 0.62),
    # full-bleed squares: platforms mask these themselves
    "apple-touch-icon": (LIME, INK, 0, 0.62),
    "icon-maskable": (LIME, INK, 0, 0.52),
}


def write(rel, text):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        fh.write(text)


for name, art in ARTS.items():
    for cname, col in COLORS.items():
        write(f"svg/ixway-{name}-{cname}.svg", svg_logo(art, col, TITLES[name]))
for name, (bg, fg, rx, frac) in ICONS.items():
    write(f"icons/{name}.svg", icon_svg(bg, fg, rx, frac))
write("svg/ixway-lockup-tile.svg", lockup_tile_svg(LIME, INK))

if __name__ == "__main__" and os.environ.get("REPORT"):
    for n, a in ARTS.items():
        print(n, [round(v, 2) for v in a.box], [round(v, 2) for v in a.size])
