"""Liveries of the short Scania, drawn after the owner's photographs: Victor Classic, Raida, Boishakhi, Agradut.

Called by tools/build_scania.py. Distances are metres: t from the front bumper, y from the road, x across.
"""
import random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
import build_local_bus as local
from build_local_bus import HAND, HEAVY, LATIN, SS

ROOT = Path(__file__).resolve().parent.parent
BELT, HEAD = 1.96, 2.90          # lower and upper edge of the side windows


def windows_at(top):
    global BELT, HEAD
    BELT, HEAD = top - 1.42, top - .48


ORANGE, CREAM, WHITE = (240, 134, 28), (240, 226, 184), (240, 240, 236)


def spline(points, n=60):
    from scipy.interpolate import PchipInterpolator
    p = np.array(points, float)
    t = np.linspace(p[0, 0], p[-1, 0], n)
    return list(zip(t, PchipInterpolator(p[:, 0], p[:, 1])(t)))


def ribbon(s, panel, upper, lower, ink):
    s.shape(panel, spline(upper) + spline(lower)[::-1], ink)


def windows(s, r, band, metal=(96, 98, 102), frame=(34, 35, 38)):
    """Six sliding windows a side, a small one beside the door and the driver's own."""
    long = local.LONG
    for panel in ("left", "right"):
        s.box(panel, .62 if panel == "right" else .40, long - .34, BELT - .05, HEAD + .05, band, 8)
        first = 2.02
        each = (long - .46 - first) / 6
        for k in range(6):
            local.pane(s, panel, first + k * each + .02, first + (k + 1) * each - .02, BELT, HEAD, r, None, frame, True, metal)
    local.pane(s, "right", .72, 1.92, BELT - .22, HEAD, r, None, frame, True, metal)
    return first, each


def posters(s, panel, first, each, draw):
    """Printed film on the front half of every window, as the owners like it."""
    for k in range(6):
        a = first + k * each + .06
        draw(k, panel, a, a + each * .43)


def door(s, r, frame, leaf):
    s.box("left", .96, 1.94, .40, HEAD + .03, frame, 5)
    for a0, a1 in ((1.01, 1.43), (1.47, 1.89)):
        s.box("left", a0, a1, .46, HEAD - .02, leaf, 4, tuple(int(v * .6) for v in frame), 2)
        for y0, y1 in ((.70, 1.55), (1.66, HEAD - .10)):
            local.pane(s, "left", a0 + .05, a1 - .05, y0, y1, r, slide=False)
        s.line("left", [(a1 - .09, .95), (a1 - .09, 1.95)], (206, 180, 70), 3)
    local.pane(s, "left", .46, .90, BELT - .30, HEAD - .02, r, slide=False)


def face(s, surround, grille, rows=6, back=None):
    """Windscreen, grille and lamp surrounds; the lamps themselves come from the shader."""
    local.windscreen(s, 1.13, 1.22, 2.78)
    for side in (-1, 1):
        a = sorted((side * .60, side * 1.19))
        s.box("front", a[0], a[1], .71, 1.03, surround, 14)
    local.grille(s, "front", -.44, .44, .80, 1.06, grille, rows, back)


def rear(s, r, body):
    local.pane(s, "rear", -.86, .86, 2.02, 2.76, r, slide=False)
    s.box("rear", -.72, .72, .92, 1.82, None, 6, tuple(int(v * .55) for v in body), 2)
    for k in range(9):
        s.box("rear", -.42, .42, .98 + k * .05, 1.005 + k * .05, (32, 33, 34), 1)
    for side in (-1, 1):
        a = sorted((side * .86, side * 1.16))
        s.box("rear", a[0], a[1], .88, 1.38, (34, 34, 36), 6)


def trims(s, body):
    dark = tuple(int(v * .6) for v in body)
    for panel in ("left", "right"):
        for t in (3.45, 4.75, 6.05, 9.0, 10.2):
            s.line(panel, [(t, .36), (t, BELT - .08)], dark, 1)
        s.line(panel, [(2.0, .98), (local.LONG - .2, .98)], dark, 1)
        for t in (3.36, 7.1):
            s.box(panel, t, t + .09, .72, .77, (226, 140, 34), 2)


def oval(s, panel, a, y, w, h, fill, line=None):
    (x0, v0), (x1, v1) = s.at(panel, a - w / 2, y + h / 2), s.at(panel, a + w / 2, y - h / 2)
    s.d.ellipse((min(x0, x1), v0, max(x0, x1), v1), fill, line, 2 * SS)


def flowers(s, points, ink):
    """The white lace stuck along the edge of a windscreen."""
    for k, (a, y) in enumerate(points):
        x, v = s.at("front", a, y)
        q = (7 + 3 * (k % 3)) * SS
        for j in range(5):
            c = k + j * 1.2566
            s.d.ellipse((x + np.cos(c) * q * .7 - q * .42, v + np.sin(c) * q * .7 - q * .42, x + np.cos(c) * q * .7 + q * .42, v + np.sin(c) * q * .7 + q * .42), ink)


def victor(r):
    red, navy, yellow = (204, 34, 40), (38, 42, 108), (236, 190, 44)
    s = local.Sheet(WHITE)
    long = local.LONG
    for panel in ("left", "right"):
        # Red forward half sweeping down into white, navy and red bands behind the rear wheel.
        s.box(panel, 0, long, .30, BELT, WHITE)
        ribbon(s, panel, [(0, BELT), (5.0, BELT), (5.7, 1.72), (6.6, 1.18), (7.8, .80)], [(0, 1.02), (3.0, .86), (5.7, .77), (6.6, .75), (7.8, .78)], red)
        ribbon(s, panel, [(7.6, .98), (9.4, .80), (long, .74)], [(7.6, .84), (9.4, .60), (long, .52)], WHITE)
        ribbon(s, panel, [(0, 1.06), (3.0, .90), (6.4, .78), (9.2, .82)], [(0, 1.00), (3.0, .84), (6.4, .73), (9.2, .79)], WHITE)
        ribbon(s, panel, [(0, 1.00), (3.0, .84), (6.4, .73), (9.2, .79)], [(0, .82), (3.0, .66), (6.4, .62), (9.2, .77)], navy)
        ribbon(s, panel, [(3.6, .56), (6.5, .46), (9.0, .60), (long, 1.10)], [(3.6, .40), (6.5, .32), (9.0, .36), (long, .60)], red)
        ribbon(s, panel, [(7.3, BELT), (8.2, BELT), (long, BELT)], [(7.3, 1.93), (8.6, 1.36), (long, 1.18)], navy)
        for k in range(3):
            a = 9.35 + k * .52
            s.shape(panel, [(a, BELT), (a + .24, BELT), (a - .62, 1.14), (a - .90, 1.10)], WHITE if k != 1 else red)
        ribbon(s, panel, [(6.7, BELT), (7.1, 1.78), (7.5, 1.55)], [(6.7, 1.90), (7.1, 1.52), (7.5, 1.50)], yellow)
        s.box(panel, 0, long, 3.02, 3.4, navy)
        for k in range(3):
            s.box(panel, 5.0 + k * 2.0, 6.0 + k * 2.0, 3.02, 3.4, (red, WHITE, red)[k])
    trims(s, (150, 40, 50))
    first, each = windows(s, r, (30, 31, 34), (60, 62, 66))
    letters, stops = "VICTOR", ("সদরঘাট", "গুলিস্তান", "রামপুরা", "বিশ্বরোড", "এয়ারপোর্ট", "আব্দুল্লাহপুর")

    def film(k, panel, a0, a1):
        s.box(panel, a0, a1, BELT + .04, HEAD - .04, (32, 32, 35), 3)
        m = (a0 + a1) / 2
        s.text(panel, m, HEAD - .15, "VICTOR", LATIN, .10, WHITE)
        oval(s, panel, m, 2.46, .26, .28, None, WHITE)
        s.text(panel, m, 2.46, letters[k], LATIN, .17, WHITE)
        s.text(panel, m, 2.13, stops[k], HEAVY, .105, WHITE)

    for panel in ("left", "right"):
        posters(s, panel, first, each, film)
        s.text(panel, 3.75, 1.50, "ভিক্টর ক্লাসিক", HEAVY, .40, WHITE, 1)
        s.text(panel, 7.5, 3.09, "VICTOR", LATIN, .10, navy)
    door(s, r, (188, 30, 36), (176, 28, 34))
    # Front: white nose with the coloured wings, purple bumper, yellow lamp corners.
    s.box("front", -1.3, 1.3, .30, .70, (62, 48, 130))
    for side in (-1, 1):
        s.shape("front", [(side * .66, .30), (side * 1.3, .30), (side * 1.3, 1.10), (side * 1.18, 1.10), (side * 1.02, .66), (side * .70, .60)], yellow)
        for k, ink in enumerate((ORANGE, (28, 128, 110), red, yellow)):
            s.shape("front", [(side * (.12 + k * .06), 1.20 - k * .025), (side * (.92 - k * .04), 1.20 - k * .02), (side * (.70 - k * .04), 1.15 - k * .025), (side * (.16 + k * .05), 1.16 - k * .028)], ink)
        a = sorted((side * .62, side * .92))
        s.box("front", a[0], a[1], .40, .56, (34, 116, 84), 10)
    s.box("front", -1.3, 1.3, 2.80, 3.4, navy)
    face(s, yellow, (112, 28, 34), 7, (60, 20, 26))
    s.text("front", 0, 2.60, "ভিক্টর ক্লাসিক", HEAVY, .30, WHITE, 1)
    s.text("front", 0, 2.375, "সদরঘাট  বাইপাইল", HEAVY, .14, ORANGE)
    oval(s, "front", 0, 2.235, .84, .12, WHITE)
    s.text("front", 0, 2.235, "রুট নং এ ৪৩৬", HEAVY, .09, navy)
    flowers(s, [(side * (1.05 - .10 * k), 1.36) for side in (-1, 1) for k in range(5)] + [(side * 1.06, 1.42 + .12 * k) for side in (-1, 1) for k in range(8)], WHITE)
    s.box("rear", -1.3, 1.3, .30, .88, navy)
    ribbon(s, "rear", [(-1.3, 1.72), (0, 1.50), (1.3, 1.90)], [(-1.3, .88), (0, .88), (1.3, .88)], red)
    s.box("rear", -1.3, 1.3, 2.84, 3.4, navy)
    rear(s, r, red)
    s.text("rear", 0, 1.62, "ভিক্টর ক্লাসিক", HEAVY, .20, WHITE)
    return s, (196, 40, 36), (52, 54, 116), .75, .55


def raida(r):
    green, yellow, red, gold = (18, 122, 72), (242, 202, 40), (208, 34, 40), (172, 142, 76)
    s = local.Sheet(WHITE)
    long = local.LONG
    for panel in ("left", "right"):
        # Green rises over the front, white swells in the middle, green and stripes return behind.
        s.box(panel, 0, 2.2, .30, 3.4, green)
        ribbon(s, panel, [(2.2, BELT), (2.9, 1.80), (3.7, 1.30), (4.4, .92), (5.2, .74)], [(2.2, .30), (2.9, .30), (3.7, .30), (4.4, .30), (5.2, .30)], green)
        for off, ink in ((0, green), (.13, yellow), (.24, red), (.33, green)):
            ribbon(s, panel, [(4.7, .72 - off * .4), (6.2, 1.20 - off), (7.5, 1.56 - off), (8.9, 1.42 - off), (long, .86 - off * .6)], [(4.7, .30), (6.2, .30), (7.5, .30), (8.9, .30), (long, .30)], ink)
        s.box(panel, 2.2, long, 3.02, 3.4, (226, 224, 216))
        # The ring of arrows behind the door.
        for k in range(6):
            c = k * 1.047
            m = (2.62 + .42 * np.cos(c), 1.42 + .36 * np.sin(c))
            q = np.array([(-.10, -.11), (.07, -.11), (.17, .02), (.07, .13), (-.10, .13), (.0, .02)])
            turn = c + 1.6
            q = q @ np.array([[np.cos(turn), np.sin(turn)], [-np.sin(turn), np.cos(turn)]])
            s.shape(panel, [(m[0] + a, m[1] + b) for a, b in q], yellow if k % 2 else red)
        s.text(panel, 4.85 if panel == "left" else 6.0, 1.56, "রাইদা", HEAVY, .46, red, 1.4)
        s.text(panel, 6.05 if panel == "left" else 4.85, 1.68, "এন্টারপ্রাইজ", HAND, .20, red, 1)
    trims(s, (150, 160, 150))
    windows(s, r, (38, 38, 40), (120, 122, 122))
    door(s, r, (14, 100, 60), (18, 112, 66))
    s.box("left", .50, .86, 1.10, 1.52, (28, 30, 32), 4)
    s.text("left", .68, 1.36, "সিটি", HEAVY, .12, yellow)
    s.text("left", .68, 1.22, "সার্ভিস", HEAVY, .10, WHITE)
    s.box("front", -1.3, 1.3, 1.2, 2.9, green)
    s.box("front", -1.3, 1.3, .30, 1.2, (196, 198, 200))
    s.shape("front", [(-1.3, .30), (1.3, .30), (1.3, .72), (.74, .60), (.30, .54), (-.30, .54), (-.74, .60), (-1.3, .72)], green)
    s.shape("front", [(-1.3, .30), (1.3, .30), (1.3, .38), (0, .34), (-1.3, .38)], gold)
    for up, ink in ((.0, red), (.035, WHITE)):
        s.shape("front", [(-1.3, .74 + up), (-.74, .62 + up), (-.30, .56 + up), (.30, .56 + up), (.74, .62 + up), (1.3, .74 + up), (1.3, .77 + up), (.74, .65 + up), (.30, .59 + up), (-.30, .59 + up), (-.74, .65 + up), (-1.3, .77 + up)], ink)
    s.box("front", -1.3, 1.3, 1.08, 1.24, green)
    s.box("front", -1.3, 1.3, 2.80, 3.4, green)
    s.box("front", -1.05, 1.05, 2.86, 2.98, yellow, 6)
    face(s, (30, 32, 34), (36, 34, 28), 5, gold)
    s.text("front", 0, 2.57, "রাইদা", HEAVY, .42, WHITE, 2)
    s.text("front", -.46, 2.30, "সিটি সার্ভিস", HEAVY, .15, ORANGE)
    oval(s, "front", .46, 2.30, .72, .13, ORANGE)
    s.text("front", .46, 2.30, "রুট নং এ ৩১৭", HEAVY, .09, (30, 30, 32))
    s.text("front", 0, 2.14, "দিয়াবাড়ী  উত্তরা  এয়ারপোর্ট  বাড্ডা  খিলগাঁও  পোস্তগোলা", HEAVY, .072, WHITE)
    s.text("front", -.80, 1.155, "Raida", LATIN, .11, WHITE)
    s.box("rear", -1.3, 1.3, .30, .90, green)
    s.box("rear", -1.3, 1.3, .90, .96, red)
    s.box("rear", -1.3, 1.3, 2.80, 3.4, (112, 34, 72))
    rear(s, r, (190, 192, 190))
    s.text("rear", 0, 1.68, "রাইদা", HEAVY, .26, red, 1)
    for k in range(3):
        s.shape("rear", [(-1.12 + k * .11, 1.46), (-.98 + k * .11, 1.46), (-.86 + k * .11, 1.62), (-1.0 + k * .11, 1.62)], (red, yellow, green)[k])
    return s, (232, 232, 228), (206, 206, 198), .55, .30


def swirls(s, panel, ink, start, scale=1.):
    """The long red flourishes along a cream flank."""
    for k, (a, w) in enumerate(((start, 2.6), (start + 2.1, 1.7), (start + 3.3, 1.7), (start + 4.4, 2.3))):
        a1 = a + w
        ribbon(s, panel, [(a, .74), (a + w * .30, 1.12), (a + w * .62, 1.74), (a + w * .82, 1.80), (a1, 1.66)], [(a, .70), (a + w * .30, .90), (a + w * .62, 1.52), (a + w * .82, 1.66), (a1, 1.62)], ink)
        ribbon(s, panel, [(a + w * .56, 1.62), (a + w * .70, 1.40), (a + w * .84, .92)], [(a + w * .56, 1.52), (a + w * .70, 1.12), (a + w * .84, .84)], ink)


def boishakhi(r, name="বৈশাখী", route="বাড্ডা  নতুন বাজার  গুলশান ১  মহাখালী  শ্যামলী  গাবতলী  সাভার  নবীনগর", plain=False):
    red, cream = (206, 62, 40) if not plain else (208, 40, 34), CREAM
    blue, purple, yellow = (36, 120, 176), (98, 44, 118), (240, 198, 44)
    s = local.Sheet(cream)
    long = local.LONG
    for panel in ("left", "right"):
        s.box(panel, 0, long, BELT - .10, 3.4, red)
        s.box(panel, 0, long, .30, .46, red)
        s.box(panel, 0, .96, .30, BELT, red)
        ribbon(s, panel, [(9.3, .60), (10.2, 1.10), (long, BELT)], [(9.3, .30), (10.2, .30), (long, .30)], red)
        if plain:
            ribbon(s, panel, [(2.0, 1.02), (2.7, 1.62), (3.6, 1.72), (4.4, 1.46)], [(2.0, .94), (2.7, 1.50), (3.6, 1.62), (4.4, 1.42)], red)
            for k in range(4):
                a = 5.0 + k * 1.05
                ribbon(s, panel, [(a, .66), (a + .5, 1.16), (a + .95, 1.74)], [(a, .60), (a + .62, .98), (a + .95, 1.54)], red)
        else:
            swirls(s, panel, red, 2.6)
        s.box(panel, 2.10, 3.34, 1.48, 1.80, (238, 238, 232), 4)
        s.text(panel, 2.72, 1.67, name + " পরিবহন", HEAVY, .15, (196, 30, 34))
        s.text(panel, 2.72, 1.54, "গেট লক  সিটিং সার্ভিস", HEAVY, .075, (30, 60, 140))
    trims(s, (190, 160, 120))
    first, each = windows(s, r, (36, 37, 38), (150, 152, 150))

    def film(k, panel, a0, a1):
        s.box(panel, a0, a1, BELT + .04, HEAD - .04, (24, 70, 52) if not plain else (44, 56, 96), 3)
        m = (a0 + a1) / 2
        s.text(panel, m, HEAD - .14, name, HEAVY, .11, WHITE)
        for q in (.30, .20):
            oval(s, panel, m, 2.42, q, q * 1.05, None, (206, 214, 206))
        s.text(panel, m, 2.42, name[0] if plain else "বৈ", HEAVY, .11, (206, 214, 206))

    for panel in ("left", "right"):
        posters(s, panel, first, each, film)
    door(s, r, red, tuple(int(v * .9) for v in red))
    # Front: the painted mask in blue, purple and yellow round the grille.
    s.box("front", -1.3, 1.3, .30, 2.9, red)
    s.shape("front", [(-.92, 1.22), (.92, 1.22), (.66, .70), (.40, .56), (-.40, .56), (-.66, .70)], cream)
    if not plain:
        for side in (-1, 1):
            s.shape("front", [(side * 1.3, 1.22), (side * .60, 1.22), (side * .88, 1.10), (side * 1.3, 1.10)], cream)
            for k, ink in enumerate((ORANGE, blue, (30, 32, 34), purple, yellow)):
                s.shape("front", [(side * 1.3, 1.11 - k * .022), (side * .84, 1.12 - k * .03), (side * (.60 - k * .03), .70 - k * .05), (side * (.52 - k * .04), .66 - k * .05), (side * (.62 - k * .02), .74 - k * .05), (side * .90, 1.07 - k * .03), (side * 1.3, 1.07 - k * .022)], ink)
            s.shape("front", [(side * 1.3, .30), (side * .66, .30), (side * .82, .60), (side * 1.3, .66)], yellow)
            s.shape("front", [(side * .60, .30), (side * .20, .36), (side * .62, .54), (side * .74, .50)], purple)
    s.box("front", -1.3, 1.3, 2.80, 3.4, red)
    face(s, (30, 31, 34), (34, 34, 36), 7, (62, 60, 58))
    s.box("front", -1.06, 1.06, 2.40, 2.74, yellow if not plain else (240, 238, 226), 5)
    s.text("front", .30, 2.595, name, HEAVY, .20, (200, 22, 30), 1)
    s.text("front", -.62, 2.61, "পরিবহন লিঃ", HEAVY, .13, (26, 62, 150))
    s.text("front", 0, 2.445, route, HEAVY, .062, (30, 34, 60))
    flowers(s, [(side * (1.05 - .10 * k), 1.36) for side in (-1, 1) for k in range(4)] + [(side * 1.06, 1.42 + .13 * k) for side in (-1, 1) for k in range(6)], (214, 214, 206))
    ribbon(s, "rear", [(-1.3, 1.90), (0, 1.40), (1.3, 1.90)], [(-1.3, .30), (0, .30), (1.3, .30)], red)
    s.box("rear", -1.3, 1.3, 2.80, 3.4, red)
    rear(s, r, red)
    s.text("rear", 0, 1.63, name + " পরিবহন", HEAVY, .18, (186, 26, 30))
    return s, (190, 52, 36) if plain else (226, 222, 210), (176, 64, 44), .95, .85


def agradut(r):
    # The plainer red and cream coach of the photographs, under the other name the owner gave.
    return boishakhi(r, "অগ্রদূত", "সাভার  গাবতলী  শ্যামলী  আগারগাঁও  মহাখালী  বাড্ডা", True)


# ---- the second set of photographs: Prochesta, Azmeri Glory, Ochim, Asmani, Turag, Projapoti, and Ena on the highway
NIGHT = (30, 31, 34)


def nose(s, surround, grille, top=2.86, back=None, rows=6, g=(-.44, .44, .78, 1.04)):
    """As face(), with the taller glass of the newer bodies."""
    local.windscreen(s, 1.15, 1.20, top)
    for side in (-1, 1):
        a = sorted((side * .59, side * 1.19))
        s.box("front", a[0], a[1], .71, 1.03, surround, 16)
    local.grille(s, "front", *g, grille, rows, back)


def dial(s, y=1.24, ink=WHITE):
    """The speedometer sticker at the foot of the windscreen."""
    for q, w in ((.42, 4), (.33, 2)):
        s.line("front", [(q * np.cos(a), y + q * .62 * np.sin(a)) for a in np.linspace(.12, np.pi - .12, 26)], ink, w)
    for a in np.linspace(.2, np.pi - .2, 17):
        s.line("front", [(.34 * np.cos(a), y + .21 * np.sin(a)), (.41 * np.cos(a), y + .255 * np.sin(a))], ink, 2)
    s.line("front", [(0, y + .02), (.20, y + .13)], ink, 3)


def rosette(s, panel, a, y, q, ink, heart=None):
    for k in range(10):
        c = k * .6283
        oval(s, panel, a + np.cos(c) * q * .72, y + np.sin(c) * q * .72, q * .62, q * .62, ink)
    oval(s, panel, a, y, q * 1.5, q * 1.5, ink)
    if heart:
        oval(s, panel, a, y, q * .8, q * .8, heart)


def flame(s, side, ink, x0, x1, y0, y1, tongues=3):
    """Painted flames that run from the lamp towards the middle."""
    points = [(side * x1, y0)]
    for k in range(tongues):
        f, g = k / tongues, (k + .55) / tongues
        points += [(side * (x1 - (x1 - x0) * (.35 + .35 * f)), y0 + (y1 - y0) * (f + .08)), (side * (x0 + (x1 - x0) * .35 * f), y0 + (y1 - y0) * (g + .22))]
    points += [(side * x1, y1)]
    s.shape("front", points, ink)


def back_name(s, r, body, name, ink, low, high=None, size=.24):
    s.box("rear", -1.3, 1.3, .30, .90, low)
    if high:
        s.box("rear", -1.3, 1.3, HEAD - .10, 3.6, high)
    rear(s, r, body)
    s.text("rear", 0, 1.64, name, HEAVY, size, ink, 1)


def prochesta(r):
    blue, green, yellow = (30, 104, 186), (104, 178, 62), (238, 190, 46)
    s = local.Sheet(blue)
    s.facing = True
    long = local.LONG
    for panel in ("left", "right"):
        ribbon(s, panel, [(0, 1.02), (3.6, 1.06), (6.2, 1.22), (8.6, 1.52), (long, 1.82)], [(0, .30), (3.6, .30), (6.2, .30), (8.6, .30), (long, .30)], yellow)
        ribbon(s, panel, [(0, .80), (3.6, .86), (6.2, 1.02), (8.6, 1.32), (long, 1.60)], [(0, .30), (3.6, .30), (6.2, .30), (8.6, .30), (long, .30)], green)
        for k in range(7):
            a, y = 3.75 + k * 1.03, .82 + .055 * k + .07 * (k % 2)
            s.line(panel, [(a, y - .16), (a + .05, .42)], (40, 116, 46), 3)
            rosette(s, panel, a, y, .16 - .02 * (k % 2), (214, 52, 78) if k % 2 else (244, 222, 226), (244, 214, 92) if k % 2 else (206, 48, 84))
        s.text(panel, 4.75, 1.58, "PROCHESTA PARIBAHAN (PVT.) LTD.", LATIN, .165, (244, 244, 240), .4)
        s.box(panel, 2.10, 2.32, 1.40, 1.78, yellow, 3)
    trims(s, (30, 84, 140))
    windows(s, r, NIGHT, (132, 136, 138))
    door(s, r, (24, 84, 154), (28, 94, 168))
    # Front: blue mask, yellow lamp corners drawn together over slatted green grilles.
    s.shape("front", [(-1.3, .30), (1.3, .30), (1.3, .52), (.92, .42), (-.92, .42), (-1.3, .52)], (24, 80, 150))
    for side in (-1, 1):
        s.shape("front", [(side * 1.3, 1.12), (side * .98, 1.08), (side * .56, .86), (side * .54, .74), (side * 1.3, .68)], yellow)
        s.shape("front", [(side * 1.22, .62), (side * .74, .58), (side * .80, .40), (side * 1.12, .42)], green)
        a = sorted((side * .84, side * 1.04))
        s.box("front", a[0], a[1], .46, .56, (226, 120, 40), 5)
    s.line("front", [(-.62, .90), (-.40, .80), (.40, .80), (.62, .90)], yellow, 9)
    nose(s, yellow, (36, 92, 58), g=(-.50, .50, .86, 1.10), rows=4, back=(20, 62, 40))
    local.grille(s, "front", -.40, .40, .60, .74, (36, 92, 58), 3, (20, 62, 40))
    s.text("front", 0, 2.58, "প্রচেষ্টা", HEAVY, .29, WHITE, 1.5)
    s.text("front", 0, 2.345, "ঢাকা-মাওয়া-আব্দুল্লাহপুর", HEAVY, .115, WHITE)
    for side in (-1, 1):
        rosette(s, "front", side * .93, 2.63, .085, WHITE, (90, 92, 96))
    s.box("front", -1.0, -.76, 2.10, 2.32, (244, 214, 40), 3)
    s.shape("front", [(-.95, 2.27), (-.88, 2.15), (-.81, 2.27), (-.88, 2.23)], (30, 130, 70))
    s.box("front", -.34, .02, 2.14, 2.25, (244, 208, 40), 3)
    s.text("front", -.16, 2.195, "রুট নং", HEAVY, .085, (190, 24, 30))
    s.box("front", .02, .62, 2.14, 2.25, (206, 30, 38), 3)
    s.text("front", .32, 2.195, "এ/১৭৩  সিটি সার্ভিস", HEAVY, .068, WHITE)
    dial(s, 1.22, (206, 206, 200))
    s.shape("rear", [(-1.3, 1.30), (0, 1.12), (1.3, 1.30), (1.3, .30), (-1.3, .30)], yellow)
    back_name(s, r, blue, "প্রচেষ্টা", WHITE, green)
    return s, (30, 100, 178), (44, 104, 170), .55, .25


def azmeri(r):
    white, red, navy, sky, green = (236, 236, 232), (206, 40, 36), (42, 48, 132), (52, 146, 206), (30, 122, 70)
    maroon, yellow = (122, 22, 34), (240, 200, 50)
    s = local.Sheet(white)
    s.facing = True
    long = local.LONG
    for panel in ("left", "right"):
        # Kites of blue, green and red opening towards the rear.
        s.shape(panel, [(4.5, .78), (7.6, BELT), (8.7, BELT), (6.9, .78)], sky)
        s.shape(panel, [(6.7, .78), (8.55, BELT), (9.1, BELT), (7.5, .78)], white)
        s.shape(panel, [(7.0, .78), (8.75, BELT), (9.7, BELT), (8.1, .78)], green)
        s.shape(panel, [(8.0, .78), (9.6, BELT), (9.8, BELT), (8.35, .78)], white)
        s.shape(panel, [(8.3, .78), (9.8, BELT), (long, BELT), (long, .78)], red)
        s.box(panel, 0, long, .30, .74, navy)
        s.box(panel, 0, long, .74, .81, yellow)
        s.box(panel, 0, .96 if panel == "left" else .66, .30, 3.6, maroon)
        s.text(panel, 3.55 if panel == "left" else 5.5, 1.56, "আজমেরী", HAND, .43, red, 2.2, .7)
        s.text(panel, 4.95 if panel == "left" else 4.1, 1.54, "গ্লোরী", HAND, .27, (206, 60, 40), 1.4, .5)
        s.text(panel, 3.95 if panel == "left" else 4.9, 1.20, "সদরঘাট, গুলিস্তান, মহাখালী, টঙ্গী, কোনাবাড়ী, চন্দ্রা", HAND, .15, (40, 44, 120), .7, .3)
    trims(s, (150, 150, 152))
    first, each = windows(s, r, NIGHT, (120, 122, 124))

    def film(k, panel, a0, a1):
        if k % 2:
            return
        s.box(panel, a0, a1, BELT + .04, HEAD - .04, (74, 96, 158) if k else (92, 124, 170), 3)
        m = (a0 + a1) / 2
        s.text(panel, m, HEAD - .13, "GLORY", LATIN, .09, WHITE)
        oval(s, panel, m, 2.45, .24, .30, None, WHITE)
        s.text(panel, m, BELT + .14, "AZMERI", LATIN, .075, WHITE)

    for panel in ("left", "right"):
        posters(s, panel, first, each, film)
    door(s, r, (34, 36, 40), (206, 208, 206))
    # Front: red face over a blue bumper with stars, flames beside the lamps.
    s.box("front", -1.3, 1.3, .30, 3.6, red)
    s.shape("front", [(-1.3, .84), (0, .72), (1.3, .84), (1.3, .36), (-1.3, .36)], navy)
    s.box("front", -1.3, 1.3, 2.88, 3.6, (238, 196, 52))
    for side in (-1, 1):
        s.box("front", *sorted((side * .60, side * 1.3)), .70, 1.17, yellow, 8)
        flame(s, side, green, .64, 1.3, 1.03, 1.17, 2)
        flame(s, side, red, .74, 1.3, 1.06, 1.15, 2)
        s.box("front", *sorted((side * .82, side * 1.08)), .48, .62, yellow, 6)
        s.box("front", *sorted((side * .87, side * 1.03)), .505, .595, (226, 228, 224), 5)
        for a in (.18, .50):
            pts = [(side * a + (.045 if k % 2 == 0 else .018) * np.sin(k * .6283), .63 + (.045 if k % 2 == 0 else .018) * np.cos(k * .6283)) for k in range(10)]
            s.shape("front", pts, (214, 40, 46))
    nose(s, yellow, (72, 170, 216), g=(-.52, .52, .86, 1.07), rows=4, back=(24, 40, 70))
    s.shape("front", [(-.36, 1.12), (-.08, 1.10), (.08, 1.10), (.36, 1.12), (.30, 1.16), (.09, 1.17), (-.09, 1.17), (-.30, 1.16)], (208, 210, 212))
    s.text("front", 0, 2.60, "আজমেরী গ্লোরী", HEAVY, .245, (232, 176, 46), 1.4)
    s.text("front", 0, 2.36, "সদরঘাট-মহাখালী-টঙ্গী-কোনাবাড়ী-চন্দ্রা", HEAVY, .092, WHITE)
    oval(s, "front", 0, 2.23, .56, .11, None, (232, 176, 46))
    s.text("front", 0, 2.23, "সিটি সার্ভিস", HEAVY, .08, (232, 176, 46))
    for side in (-1, 1):
        rosette(s, "front", side * .96, 2.70, .07, WHITE)
        flowers(s, [(side * (1.05 - .05 * (k % 2)), 1.33 + .09 * k) for k in range(4)], WHITE)
    dial(s)
    back_name(s, r, maroon, "আজমেরী গ্লোরী", (240, 196, 60), navy, red, .19)
    s.box("rear", -1.3, 1.3, .90, .97, yellow)
    return s, (196, 52, 38), (214, 212, 204), .75, .45


def ochim(r):
    yellow, navy, red = (236, 200, 34), (38, 42, 120), (204, 30, 40)
    s = local.Sheet(yellow)
    s.facing = True
    long = local.LONG
    for panel in ("left", "right"):
        # Navy skirt; three lines leave it and climb over the rear wheel.
        s.box(panel, 0, long, .30, .70, navy)
        ribbon(s, panel, [(7.2, .70), (8.4, .92), (9.6, 1.34), (long, 1.52)], [(7.2, .30), (8.4, .30), (9.6, .30), (long, .30)], navy)
        for k in range(3):
            up = .10 + k * .125
            wide = .062 - k * .008
            path = lambda off: [(0, .70 + up + off), (6.2, .70 + up + off), (7.6, .82 + up * 1.15 + off), (8.7, 1.16 + up * 1.2 + off), (9.6, 1.47 + up * 1.05 + off), (long, 1.55 + up + off)]
            ribbon(s, panel, path(wide), path(0), navy)
        t, way = (3.1, 1) if panel == "left" else (4.9, -1)
        s.text(panel, t, 1.60, "অছিম", HAND, .56, red, 2.6, .9)
        s.text(panel, t + 1.42 * way, 1.55, "পরিবহন (প্রাঃ) লিঃ", HAND, .21, navy, 1, .4)
        s.text(panel, 7.0, 1.72, "ডেমরা  স্টাফ কোয়ার্টার  রামপুরা  বাড্ডা", HAND, .13, red, .7, .3)
        s.text(panel, 6.9, 1.55, "মিরপুর  ১  ২  ১০  ১১  ১২   সিটি সার্ভিস", HAND, .13, red, .7, .3)
    trims(s, (176, 142, 30))
    windows(s, r, (46, 48, 52), (156, 160, 158))
    door(s, r, (206, 172, 30), (214, 180, 34))
    s.box("front", -1.3, 1.3, .30, .70, navy)
    s.box("front", -1.3, 1.3, 2.88, 3.6, (232, 190, 34))
    s.box("front", -1.3, 1.3, 2.97, 3.02, (196, 60, 36))
    for side in (-1, 1):
        # Red petals round the lamps.
        for k in range(6):
            c = .35 + k * .42
            m = (side * (.86 - .02 * k), .92)
            tip = (m[0] - side * np.cos(c) * .42, m[1] + np.sin(c) * .24)
            s.shape("front", [(m[0] - side * .16, m[1] - .06), tip, (m[0] + side * .16, m[1] + .06)], red)
        s.box("front", *sorted((side * .57, side * 1.3)), .70, 1.04, red, 14)
    nose(s, (170, 24, 34), (36, 32, 20), g=(-.36, .36, .84, 1.06), rows=5, back=(150, 122, 24))
    local.grille(s, "front", -.44, .44, .56, .66, (104, 30, 40), 3)
    s.box("front", -1.10, 1.10, 2.44, 2.82, (30, 138, 84), 4)
    s.box("front", -1.10, .64, 2.52, 2.82, (222, 236, 214), 4)
    s.text("front", -.52, 2.645, "অছিম", HEAVY, .20, red, 1.4)
    s.text("front", .17, 2.65, "পরিবহন (প্রাঃ) লিঃ", HEAVY, .10, (28, 110, 60))
    oval(s, "front", .78, 2.65, .22, .22, (240, 240, 226), (28, 110, 60))
    s.text("front", .78, 2.65, "সিটি", HEAVY, .10, red)
    s.text("front", 0, 2.48, "ডেমরা-রামপুরা-বাড্ডা-কুড়িল-মিরপুর ১২-১১-১০-২-১", HEAVY, .072, WHITE)
    s.box("front", -.10, .10, 2.10, 2.36, (236, 236, 230), 1)
    s.text("front", 0, 2.24, "৫", HEAVY, .14, (40, 40, 44))
    back_name(s, r, yellow, "অছিম পরিবহন", red, navy, None, .21)
    for k in range(2):
        s.box("rear", -1.3, 1.3, .96 + k * .10, 1.01 + k * .10, navy)
    return s, (216, 180, 36), (146, 108, 92), 1.15, 1.35


def asmani(r):
    orange, yellow, blue, dark = (206, 92, 36), (240, 188, 44), (40, 92, 160), (34, 34, 38)
    s = local.Sheet(orange)
    s.facing = True
    long = local.LONG
    for panel in ("left", "right"):
        # The striped nose of the photograph carried back along the flank.
        for k, ink in enumerate((WHITE, yellow, blue, dark)):
            o = k * .19
            ribbon(s, panel, [(0, 1.16 - o), (3.0, 1.10 - o), (5.6, 1.02 - o), (7.4, 1.34 - o), (9.2, 1.90 - o), (long, 2.02 - o)], [(0, .97 - o), (3.0, .91 - o), (5.6, .83 - o), (7.4, 1.15 - o), (9.2, 1.71 - o), (long, 1.83 - o)], ink)
        s.box(panel, 0, long, .30, .42, dark)
        t, way = (3.3, 1) if panel == "left" else (5.2, -1)
        s.text(panel, t, 1.60, "আসমানী", HAND, .42, (250, 246, 232), 2.2, .7, (96, 30, 16))
        s.text(panel, t + 1.62 * way, 1.56, "পরিবহন লিঃ", HAND, .21, (250, 240, 214), 1.1, .4)
        s.text(panel, 7.0, .62, "রামপুরা - বাড্ডা - কুড়িল - এয়ারপোর্ট - আব্দুল্লাহপুর", HAND, .14, (250, 240, 214), .7, .3)
    trims(s, (140, 58, 26))
    windows(s, r, NIGHT, (112, 114, 116))
    door(s, r, (168, 70, 30), (180, 78, 32))
    for k, ink in enumerate((WHITE, yellow, blue, dark)):
        o = k * .13
        s.shape("front", [(-1.3, 1.18 - o), (-.52, 1.18 - o), (-.20, .68 - o * .4), (.20, .68 - o * .4), (.52, 1.18 - o), (1.3, 1.18 - o), (1.3, 1.05 - o), (.60, 1.05 - o), (.26, .60 - o * .4), (-.26, .60 - o * .4), (-.60, 1.05 - o), (-1.3, 1.05 - o)], ink)
    s.box("front", -1.3, 1.3, .30, .42, dark)
    for side in (-1, 1):
        s.box("front", *sorted((side * .54, side * .84)), 2.93, 3.05, (224, 224, 218), 12)
        oval(s, "front", side * .69, 2.99, .10, .10, dark)
    s.box("front", -.34, .34, 2.97, 3.03, dark, 5)
    nose(s, dark, (40, 36, 34), g=(-.42, .42, .84, 1.08), rows=5, back=(130, 52, 24))
    s.box("front", -1.10, 1.10, 2.44, 2.83, (176, 220, 140), 3)
    s.box("front", -1.10, 1.10, 2.78, 2.83, (54, 140, 160), 3)
    s.text("front", -.33, 2.65, "আসমানী", HEAVY, .21, (196, 28, 34), 1.4, 0, (255, 246, 220))
    s.text("front", .42, 2.655, "পরিবহন লিঃ", HEAVY, .125, (30, 40, 120), .4)
    for side in (-1, 1):
        rosette(s, "front", side * .97, 2.68, .062, (34, 60, 140), (176, 220, 140))
    s.shape("front", [(-1.10, 2.44), (1.10, 2.44), (1.10, 2.50), (.60, 2.535), (-.80, 2.535), (-1.10, 2.50)], (34, 58, 150))
    s.text("front", -.10, 2.485, "মদনপুর-সাইনবোর্ড-স্টাফ কোয়ার্টার-রামপুরা-বাড্ডা-কুড়িল-এয়ারপোর্ট", HEAVY, .062, WHITE)
    s.box("front", .62, .98, 2.325, 2.425, (244, 230, 120), 3)
    s.text("front", .80, 2.375, "রুট নং এ/৩৬২", HEAVY, .066, (190, 24, 30))
    back_name(s, r, orange, "আসমানী", (250, 246, 232), dark, None, .26)
    for k, ink in enumerate((WHITE, yellow, blue)):
        s.box("rear", -1.3, 1.3, 1.18 - k * .09, 1.26 - k * .09, ink)
    rear(s, r, orange)
    s.text("rear", 0, 1.64, "আসমানী", HEAVY, .26, (250, 246, 232), 1)
    return s, (40, 40, 44), (196, 116, 74), .95, .85


def turag(r):
    white, green, yellow, red = (234, 234, 226), (18, 116, 66), (240, 182, 34), (206, 42, 44)
    s = local.Sheet(white)
    s.facing = True
    long = local.LONG
    for panel in ("left", "right"):
        s.box(panel, 0, long, .30, .74, green)
        s.box(panel, 0, long, .80, .90, yellow)
        # Behind the door the green steps up to the windows with a yellow field inside it.
        s.shape(panel, [(4.7, .74), (5.7, 1.62), (long, 1.62), (long, .74)], green)
        s.shape(panel, [(4.35, .90), (4.5, .90), (5.5, 1.74), (5.35, 1.74)], yellow)
        s.shape(panel, [(5.75, .84), (6.42, 1.40), (long, 1.40), (long, .84)], white)
        s.shape(panel, [(5.95, .88), (6.50, 1.34), (long, 1.34), (long, .88)], yellow)
        s.box(panel, 0, long, .74, .78, white)
        s.box(panel, 0, long, 1.86, BELT, green)
        t, way = (2.95, 1) if panel == "left" else (3.0, -1)
        s.text(panel, t - .72 * way, 1.42, "গ্রেট", HAND, .19, (30, 60, 140), 1, .4)
        s.text(panel, t + .05, 1.44, "তুরাগ", HAND, .50, red, 2.4, .9, (60, 60, 120))
        s.text(panel, 7.75, 1.745, "যাত্রাবাড়ী-সায়েদাবাদ-মালিবাগ-রামপুরা-বাড্ডা-নতুনবাজার-বিশ্বরোড-এয়ারপোর্ট-টঙ্গী", HAND, .155, red, .8, .3)
        s.text(panel, 4.0, 1.18, "এ/২৪৩", HAND, .17, red, .8, .4)
        s.box(panel, 0, long, HEAD + .10, 3.6, (208, 74, 62))
    trims(s, (120, 146, 124))
    windows(s, r, NIGHT, (126, 130, 128))
    door(s, r, (206, 204, 194), (214, 212, 202))
    s.box("front", -1.3, 1.3, .30, .74, green)
    s.box("front", -1.3, 1.3, .30, .40, (204, 66, 54))
    s.box("front", -1.3, 1.3, 2.88, 3.6, (206, 58, 48))
    s.box("front", -.42, .42, 2.95, 3.01, (24, 26, 28), 5)
    for side in (-1, 1):
        s.box("front", *sorted((side * .62, side * .98)), 2.93, 3.05, yellow, 10)
        s.shape("front", [(side * 1.3, .68), (side * .52, .72), (side * .46, .90), (side * .72, .98), (side * 1.3, 1.04)], yellow)
        flame(s, side, red, .52, .92, .99, 1.17, 2)
        flame(s, side, yellow, .86, 1.22, 1.04, 1.18, 2)
    nose(s, yellow, (196, 40, 44), g=(-.40, .40, .88, 1.10), rows=5, back=(96, 18, 24))
    local.grille(s, "front", -.46, .46, .66, .82, (20, 96, 56), 4, (10, 50, 32))
    s.shape("front", [(-1.3, 1.24), (1.3, 1.24), (1.3, 1.16), (.86, 1.19), (-.86, 1.19), (-1.3, 1.16)], green)
    s.box("front", -.70, .70, 1.12, 1.19, yellow, 6)
    s.text("front", 0, 2.55, "তুরাগ", HEAVY, .30, WHITE, 1.8)
    s.text("front", -.62, 2.62, "গ্রেট", HEAVY, .15, WHITE, .6)
    s.text("front", .70, 2.62, "ট্রান্সপোর্ট", HEAVY, .11, WHITE)
    s.text("front", 0, 2.34, "যাত্রাবাড়ী-খিলগাঁও-বাড্ডা-বিশ্বরোড-এয়ারপোর্ট-টঙ্গী", HEAVY, .084, WHITE)
    oval(s, "front", 0, 2.21, .66, .12, None, (232, 182, 50))
    s.text("front", 0, 2.21, "রুট নং-এ-২৪৩", HEAVY, .085, (232, 182, 50))
    back_name(s, r, white, "তুরাগ", red, green, (206, 58, 48), .28)
    s.box("rear", -1.3, 1.3, .92, 1.0, yellow)
    return s, (38, 40, 42), (200, 78, 66), 1.1, 1.25


def soft(points, times=3):
    """Corners cut until they are round."""
    p = np.array(points, float)
    for _ in range(times):
        n = np.roll(p, -1, 0)
        p = np.stack([p * .75 + n * .25, p * .25 + n * .75], 1).reshape(-1, 2)
    return [tuple(k) for k in p]


def butterfly(s, panel, a, y, q, wing, vein):
    for side in (-1, 1):
        up = [(0, .0), (side * .22, .70), (side * .70, 1.05), (side * .98, .70), (side * .62, .10)]
        down = [(0, .0), (side * .62, .02), (side * .78, -.50), (side * .36, -.90), (side * .06, -.40)]
        for shape in (up, down):
            s.shape(panel, [(a + q * u, y + q * v) for u, v in soft(shape)], wing)
            s.shape(panel, [(a + q * (u * .62 + side * .08), y + q * v * .62) for u, v in soft(shape)], vein)
    s.line(panel, [(a, y - q * .42), (a, y + q * .30)], (40, 34, 66), 5)
    for side in (-1, 1):
        s.line(panel, [(a, y + q * .28), (a + side * q * .22, y + q * .60)], (40, 34, 66), 2)


def projapoti(r):
    blue, orange, yellow, red = (36, 62, 164), (232, 112, 58), (240, 196, 52), (200, 36, 50)
    s = local.Sheet(blue)
    s.facing = True
    long = local.LONG
    wings = (((206, 190, 226), (150, 120, 196)), ((240, 170, 90), (204, 84, 60)), ((190, 214, 236), (96, 140, 206)))
    for panel in ("left", "right"):
        s.box(panel, 0, long, .30, .46, orange)
        s.box(panel, 0, long, .46, .50, yellow)
        for k in range(6):
            a = 2.55 + k * 1.52
            if k in (1, 2):
                continue
            butterfly(s, panel, a, 1.22 + .08 * (k % 2), .52, *wings[k % 3])
        s.text(panel, 4.85, 1.50, "প্রজাপতি", HAND, .44, (246, 240, 226), 2.2, .7)
        s.text(panel, 4.85, 1.12, "পরিবহন লিঃ", HAND, .22, yellow, 1.1, .4)
    trims(s, (24, 42, 120))
    windows(s, r, NIGHT, (110, 114, 120))
    door(s, r, (30, 52, 140), (34, 58, 152))
    s.box("front", -1.3, 1.3, .30, .42, orange)
    s.shape("front", [(-1.3, 1.24), (1.3, 1.24), (1.3, 1.10), (.78, 1.10), (.62, 1.17), (-.62, 1.17), (-.78, 1.10), (-1.3, 1.10)], yellow)
    for a in (-.72, 0, .72):
        s.box("front", a - .26, a + .26, 2.95, 3.03, (224, 96, 48), 10)
    for side in (-1, 1):
        flame(s, side, yellow, .74, 1.26, 1.00, 1.10, 2)
        flame(s, side, red, .92, 1.28, 1.02, 1.10, 1)
    nose(s, (176, 34, 52), (228, 112, 62), g=(-.46, .46, .80, 1.06), rows=5, back=(30, 24, 30))
    local.grille(s, "front", -.36, .36, .60, .70, (228, 112, 62), 2, (30, 24, 30))
    s.box("front", -1.10, 1.10, 2.44, 2.83, (92, 62, 166), 3)
    oval(s, "front", -.80, 2.68, .20, .20, (70, 190, 190), WHITE)
    s.shape("front", [(-.87, 2.74), (-.80, 2.69), (-.73, 2.74), (-.75, 2.63), (-.80, 2.67), (-.85, 2.63)], (206, 40, 110))
    for k, (part, ink) in enumerate((("প্র", (214, 60, 130)), ("জা", (40, 150, 90)), ("প", (36, 120, 206)), ("তি", (210, 48, 44)))):
        a = -.55 + k * .235
        s.shape("front", [(a - .15, 2.55), (a + .08, 2.55), (a + .15, 2.82), (a - .08, 2.82)], ink)
        s.text("front", a, 2.685, part, HEAVY, .175, WHITE, .8)
    s.text("front", .58, 2.68, "পরিবহন লিঃ", HEAVY, .11, (250, 236, 120), .5)
    s.box("front", -1.10, 1.10, 2.44, 2.535, (216, 60, 84), 3)
    s.text("front", 0, 2.488, "ঘাটারচর-মোহাম্মদপুর-শ্যামলী-মিরপুর-কালশী-এয়ারপোর্ট-উত্তরা", HEAVY, .070, WHITE)
    back_name(s, r, blue, "প্রজাপতি", (246, 240, 226), (28, 48, 132), None, .25)
    for side in (-1, 1):
        butterfly(s, "rear", side * .98, 1.68, .22, *wings[0])
    s.box("rear", -1.3, 1.3, .30, .42, orange)
    return s, (38, 38, 42), (52, 74, 150), .85, .85


def arc(s, panel, points, wide, ink):
    """A sickle: thick in the middle, drawn out to points."""
    p = np.array(points, float)
    t = np.linspace(0, 1, 40)[:, None]
    m = (1 - t) ** 2 * p[0] + 2 * (1 - t) * t * p[1] + t ** 2 * p[2]
    way = np.gradient(m, axis=0)
    off = np.stack([-way[:, 1], way[:, 0]], -1) / np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-6)
    half = wide * np.sin(np.pi * t ** .8) ** 1.1 / 2
    s.shape(panel, [tuple(k) for k in np.concatenate([m + off * half, (m - off * half)[::-1]])], ink)


def ena(r):
    coal, white, maroon, orange = (47, 49, 51), (238, 238, 236), (104, 34, 50), (240, 138, 34)
    s = local.Sheet(coal)
    s.facing = True
    long, waist = local.LONG, BELT
    for panel in ("left", "right"):
        # The white line of the sill, and the double sickle that runs from wheel to wheel.
        s.box(panel, 1.0, long - .1, .62, .67, white)
        for off, wide, ink in ((0., .24, white), (.10, .15, maroon), (.17, .035, white)):
            arc(s, panel, [(5.5 + off, waist - .12), (6.9 - off, 1.30), (5.3 + off, .82)], wide, ink)
            arc(s, panel, [(11.4 - off, waist - .06), (12.1 + off, 1.02), (9.3 + off, .86)], wide * 1.2, ink)
        arc(s, panel, [(5.6, .90), (7.6, 1.16), (10.6, 1.14)], .07, white)
        arc(s, panel, [(5.6, .97), (7.8, 1.27), (10.8, 1.22)], .05, maroon)
        s.text(panel, 4.05, 1.55, "Ena", local.MARKS, .62, white, 2.6)
    trims(s, (92, 94, 96))
    first, each = windows(s, r, (22, 23, 25), (54, 56, 58))
    door(s, r, (38, 39, 42), (44, 46, 48))
    s.box("front", -1.3, 1.3, .30, .40, (36, 37, 39))
    nose(s, (24, 25, 27), (22, 23, 25), top=HEAD - .02, g=(-.44, .44, .80, 1.08), rows=6, back=(66, 68, 70))
    # Chrome wing over the grille.
    s.shape("front", [(-.44, 1.155), (-.10, 1.115), (.10, 1.115), (.44, 1.155), (.36, 1.185), (.12, 1.19), (-.12, 1.19), (-.36, 1.185)], (208, 210, 214))
    s.box("front", -.10, .10, 1.125, 1.18, (184, 30, 38), 8)
    for side in (-1, 1):
        s.box("front", *sorted((side * .92, side * 1.08)), .46, .55, (222, 226, 228), 8)
    top = HEAD - .02
    s.text("front", .34, top - .26, "Ena", local.MARKS, .44, orange, 1.6)
    s.box("front", -1.08, -.30, top - .36, top - .06, (70, 160, 196), 3)
    s.shape("front", [(-1.00, top - .16), (-.80, top - .19), (-.70, top - .24), (-.52, top - .13), (-.40, top - .11), (-.58, top - .24), (-.68, top - .30), (-.80, top - .25)], white)
    s.box("front", -.30, .30, 1.50, 1.76, (30, 92, 72), 3)
    s.text("front", 0, 1.68, "ঢাকা-সিলেট", HEAVY, .11, white)
    s.text("front", 0, 1.565, "মহাখালী", HEAVY, .09, (240, 214, 90))
    # Rear: black glass with the name, a great moon below it.
    s.box("rear", -1.3, 1.3, .30, .40, (36, 37, 39))
    rear(s, r, coal)
    s.box("rear", -.74, .74, .90, 1.96, coal)
    for off, wide, ink in ((0., .26, white), (-.13, .20, maroon), (-.26, .05, white)):
        arc(s, "rear", [(.62, 1.86), (-1.05 - off, 1.52 + off * .3), (.86, 1.02)], wide, ink)
    s.text("rear", 0, HEAD - .30, "Ena", local.MARKS, .40, orange, 2.2)
    return s, (44, 45, 48), (58, 60, 62), .28, 0


ROUND, ELITE = "/usr/share/fonts/truetype/google-fonts/ofl/firasans/FiraSans-Black.ttf", "/usr/share/fonts/truetype/google-fonts/ofl/montserrat/Montserrat[wght].ttf"


def scroll(s, a, y, q, side, up, ink):
    """One curl of a gilt frame."""
    t = np.linspace(0, 2.6 * np.pi, 50)
    w = q * (1 - t / t[-1] * .86)
    s.line("front", list(zip(a + side * (q * .9 + w * np.cos(t + np.pi) * 1.0), y + up * w * np.sin(t) * .85)), ink, 3.2)


def shohagh(s):
    ink, silver, gold = (34, 35, 38), (142, 147, 152), (206, 172, 86)
    long = local.LONG
    for panel in ("left", "right"):
        way = 1 if panel == "left" else -1
        # The great name: grey letters, a white margin and a black outline.
        t = 6.35
        for bold, tone, off in ((9, ink, .0), (5.2, (238, 239, 239), .0), (0, silver, .0)):
            s.text(panel, t + off, 1.74, "Shohagh", ROUND, .80, tone, bold)
        # A maned head of our own drawing, in flowing strokes, looking forwards.
        c, y = 12.45, 1.24
        curl = lambda *p, wide=.07: arc(s, panel, [(c + u, y + v) for u, v in p], wide, ink)
        for u0, v0, u1, v1, u2, v2, w in ((-.30, .62, .10, .86, .52, .66, .10), (-.10, .50, .42, .66, .74, .28, .12), (.06, .30, .60, .36, .80, -.08, .12), (.10, .10, .58, .02, .74, -.42, .12),
                                          (.04, -.10, .46, -.24, .52, -.70, .11), (-.08, -.28, .24, -.46, .22, -.86, .10), (-.22, -.40, .02, -.62, -.06, -.92, .08)):
            curl((u0, v0), (u1, v1), (u2, v2), wide=w)
        # Brow, muzzle and jaw.
        curl((-.32, .60), (-.70, .56), (-.86, .22), wide=.07)
        curl((-.86, .24), (-.98, .10), (-.84, .02), wide=.08)
        curl((-.84, .02), (-.62, .06), (-.46, -.04), wide=.05)
        curl((-.80, -.08), (-.66, -.24), (-.40, -.20), wide=.07)
        curl((-.62, .34), (-.46, .42), (-.30, .28), wide=.08)
        s.shape(panel, [(c + u, y + v) for u, v in ((-.54, .27), (-.42, .32), (-.33, .25), (-.44, .23))], ink)
        curl((-.40, -.20), (-.26, -.44), (-.34, -.74), wide=.07)
        # Small boards along the top of the glass.
        for k in range(5):
            a = 3.0 + k * 2.1
            if k % 2:
                s.text(panel, a, 3.02, "Hot & Cool", ROUND, .12, (232, 234, 234))
            else:
                s.box(panel, a - .42, a + .42, 2.90, 3.12, (32, 31, 30), 4, gold, 2)
                s.text(panel, a - .12 * way, 3.01, "Shohagh", ROUND, .105, (240, 240, 238))
                s.text(panel, a + .25 * way, 3.01, "ELITE", LATIN, .065, (240, 240, 238))
    # Headboard over the windscreen.
    s.box("front", -.94, .94, 2.54, 2.92, (31, 30, 32), 5)
    s.box("front", -.90, .90, 2.575, 2.885, None, 3, gold, 3)
    s.box("front", -.875, .875, 2.595, 2.865, None, 3, (128, 104, 50), 1.5)
    for up, y in ((1, 2.905), (-1, 2.555)):
        s.box("front", -.24, .24, y - .02, y + .02, (31, 30, 32))
        for side in (-1, 1):
            scroll(s, 0, y, .075, side, up, gold)
            scroll(s, side * .13, y, .045, side, -up, gold)
        oval(s, "front", 0, y, .04, .05, gold)
    s.text("front", -.33, 2.73, "Shohagh", ROUND, .235, (244, 244, 242), .6)
    for k, c in enumerate("ELITE"):
        s.text("front", .25 + k * .135, 2.73, c, "/usr/share/fonts/truetype/google-fonts/Lora-Variable.ttf", .20, (236, 236, 230))
    s.text("rear", 0, 1.62, "Shohagh", ROUND, .34, ink, 5)
    s.text("rear", 0, 1.62, "Shohagh", ROUND, .34, silver, 0)
    s.box("rear", -.62, .62, 2.62, 2.82, (31, 30, 32), 4, gold, 2.5)
    s.text("rear", -.18, 2.72, "Shohagh", ROUND, .15, (244, 244, 242))
    s.text("rear", .36, 2.72, "ELITE", LATIN, .10, (236, 236, 230))


HIGHWAY = {"highway_ena": ena}
CITY = {"city_victor": victor, "city_raida": raida, "city_boishakhi": boishakhi, "city_agradut": agradut, "city_prochesta": prochesta, "city_azmeri": azmeri, "city_ochim": ochim, "city_asmani": asmani, "city_turag": turag, "city_projapoti": projapoti}


def paint(bus, plan, light, liveries):
    windows_at(bus.top)
    levels = np.full((2048, 2048), 9., np.float32)
    v = np.arange(plan["strip"] - 2, dtype=np.float32)
    for at in (0, plan["strip"]):
        levels[at:at + len(v)] = (bus.top - v / plan["side"])[:, None]
    x0, y0 = plan["spots"]["front"]
    x1 = plan["spots"]["rear"][0] + int(2.6 * plan["end"])
    v = np.arange(2048 - y0, dtype=np.float32)
    levels[y0:, x0:x1] = (bus.top - v / plan["end"])[:, None]
    for seed, (name, draw) in enumerate(liveries.items()):
        r = random.Random(70 + seed)
        s, mirror, roof, dirt, rust = draw(r)
        x, y = plan["spots"]["roof"]
        s.d.rectangle((x * SS, y * SS, 2048 * SS, (y + 220) * SS), roof)
        clean = s.im.resize((2048, 2048), Image.LANCZOS)
        # Joints, creases and hollows of the real bodywork, measured on the original, lie over the paint.
        a = np.asarray(clean, np.float32)
        solid = a.max(2) >= 14
        shade = np.where(solid & (levels < BELT) | (levels > HEAD + .1), light, 1.)[..., None]
        shaded = Image.fromarray((a * (.18 + .82 * shade) * 1.06).clip(0, 255).astype(np.uint8))
        sheet = local.seal(local.wear(shaded, r, dirt, rust, levels=levels, glass=(BELT - .06, HEAD + .06)), clean)
        x, y = plan["spots"]["swatch"]
        sheet.paste(mirror, (x, y, x + 60, y + 60))
        path = ROOT / f"assets/traffic/buses/{name}.jpg"
        sheet.save(path, quality=91, subsampling=0)
        print(name, path.stat().st_size // 1024, "KB")
