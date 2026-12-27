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
        s.text(panel, 4.85, 1.56, "রাইদা", HEAVY, .46, red, 1.4)
        s.text(panel, 6.05, 1.68, "এন্টারপ্রাইজ", HAND, .20, red, 1)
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


LIVERIES = {"city_victor": victor, "city_raida": raida, "city_boishakhi": boishakhi, "city_agradut": agradut}


def paint(bus, plan, light, lens):
    levels = np.full((2048, 2048), 9., np.float32)
    v = np.arange(plan["strip"] - 2, dtype=np.float32)
    for at in (0, plan["strip"]):
        levels[at:at + len(v)] = (bus.top - v / plan["side"])[:, None]
    x0, y0 = plan["spots"]["front"]
    x1 = plan["spots"]["rear"][0] + int(2.6 * plan["end"])
    v = np.arange(2048 - y0, dtype=np.float32)
    levels[y0:, x0:x1] = (bus.top - v / plan["end"])[:, None]
    for seed, (name, draw) in enumerate(LIVERIES.items()):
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
