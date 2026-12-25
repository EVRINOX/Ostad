#!/usr/bin/env python3
"""Model the traffic vehicles and Dhaka buses. Original geometry at the owner's request; see tools/vehicle_shell.py.

python3 tools/build_vehicles.py [name ...]      writes assets/traffic/*.glb (forward -Z, metres, ground at 0)
Generic body types with no maker's badges. Bus names are painted by tools/build_vehicle_art.py.
Needs numpy, shapely and triangle.
"""
import math
import sys
from pathlib import Path
import numpy as np
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from vehicle_shell import *

OUT = Path(__file__).resolve().parent.parent/'assets/traffic'
RED, AMBER, LAMP = (.55, .012, .010), (.80, .26, .02), (.86, .88, .90)
SEAT, SHIRT = (.10, .10, .11), (.30, .36, .44)


def loop(points):
    return Polygon(points)


def rounded(shape, r):
    return shape.buffer(-r).buffer(r)


def person(m, x, y, z, shirt=SHIRT, scale=1.0):
    """Head and shoulders of somebody sitting behind glass."""
    if LITE[0]:
        return
    skin, hair = (.23, .13, .08), (.02, .018, .016)
    m.pad((x, y+.27*scale, z), (.42*scale, .52*scale, .22*scale), .10, FIXED, shirt, 0, 2)
    m.pad((x, y+.57*scale, z-.01), (.11, .12, .11), .05, FIXED, skin, 1)
    m.pad((x, y+.71*scale, z-.02), (.15, .22, .19), .072, FIXED, skin, 1)
    m.pad((x, y+.775*scale, z+.005), (.165, .13, .20), .062, FIXED, hair, 1)
    for s in (-1, 1):
        m.tube([(x+s*.21, y+.42, z), (x+s*.24, y+.22, z-.16), (x+s*.15, y+.24, z-.42)], .042, FIXED, shirt if s else skin, 6)


def seat(m, x, y, z, wide=.48, tone=SEAT, head=True):
    if LITE[0]:
        return
    m.pad((x, y, z-.05), (wide, .16, .50), .06, FIXED, tone, 0, 1)
    m.pad((x, y+.34, z+.22), (wide, .62, .13), .055, FIXED, tone, 0, 1)
    if head:
        m.pad((x, y+.72, z+.25), (wide*.5, .17, .10), .045, FIXED, tone, 0, 1)


def steering(m, x, y, z, r=.19):
    ring = [(x+math.cos(a)*r, y+math.sin(a)*r*.86, z+math.sin(a)*r*.42) for a in np.linspace(0, math.tau, 29)]
    m.tube(ring, .014, TRIM, BLACK, 5)
    m.tube([(x-r, y, z), (x+r, y, z)], .012, TRIM, BLACK, 4)
    m.tube([(x, y, z), (x, y-.12, z-.22)], .02, TRIM, BLACK, 5)


def plate(m, y, z, facing, wide=.42, tall=.13, tilt=0.0):
    """Number plate; the shader picks one of sixteen from the shared sheet."""
    m.box((0, y, z), (wide+.02, tall+.02, .012), TRIM, BLACK)
    e = Mesh(); e.box((0, y, z+facing*.008), (wide, tall, .006), SKIN, WHITE, uv=(0, 0, 1, 1), param=1.0)
    p, n, t, k, c, f = e.arrays()
    keep = n[f[:, 0], 2]*facing > .5
    m.add(p, n, f[keep], SKIN, WHITE, t, 1.0)


class Width:
    def __init__(self, half, front, rear, belt, height, lean, nose, tail, flat=.55, tuck=.05, power=2.4, crease=.80, relief=1.0):
        self.__dict__.update(locals())

    def __call__(self, z, y):
        z, y = np.asarray(z, float), np.asarray(y, float)
        middle, reach = (self.front+self.rear)/2, (self.rear-self.front)/2
        a = np.clip((np.abs(z-middle)/reach-self.flat)/(1-self.flat), 0, 1.05)
        plan = 1-np.where(z < middle, self.nose, self.tail)*a**self.power
        up = np.clip((y-self.belt)/(self.height-self.belt), 0, 1.1)
        down = np.clip((self.belt-.12-y)/self.belt, 0, 1)
        # Straight glass above a soft bend at the belt line; the sill tucks under.
        lean = np.where(up < .16, up*up/.32, up-.08)/.92
        body = self.half*plan*(1-self.lean*lean)*(1-self.tuck*(down*1.35)**2)
        # Pressed shoulder line below the glass, and doors that draw in under it.
        line = self.crease+.05*(z-middle)/reach
        press = np.where(y > line, np.exp(-((y-line)/.075)**2), np.exp(-((y-line)/.022)**2))*.011-np.exp(-((y-line+.20)/.13)**2)*.013
        return body+press*np.clip(1.25-a*1.2, 0, 1)*self.relief


FARAWAY = {}


def finish(name, body, glass, wheels, far, people=None):
    """wheels: (node name, position, Mesh, side)."""
    if LITE[0]:
        FARAWAY[name] = merged([(body, 1, np.zeros(3))]+[(far, s, np.array(at)) for _n, at, _m, s in wheels])
        return
    nodes = [('body', None, [('body', body), ('glass', glass)])]
    if people is not None:
        nodes.append(('people', None, [('body', people)]))
    nodes.append(('wheels_static', (0, 0, 0), [('body', FARAWAY[name])]))
    for label, at, m, s in wheels:
        nodes.append((label, at, [('body', merged([(m, s, np.zeros(3))]))]))
    count = write_glb(OUT/f'{name}.glb', nodes)
    p = np.vstack(body.p)
    print(f'{name}: {count} triangles, size', np.round(p.max(0)-p.min(0), 2), (OUT/f'{name}.glb').stat().st_size//1024, 'KB')


def car(name, spec):
    G = dict(lean=.24, nose=.20, tail=.17, tuck=.05, crown=.05, bow=.11, shoulder=.045, sill=.24, arch=.055, tone='alloy', rim=.215, tyre=.20, seats=2, **{})
    G.update(spec)
    E = G['profile']; H, half = max(p[1] for p in E), G['half']
    zf, zr = min(p[0] for p in E), max(p[0] for p in E)
    belt = G['belt']
    width = Width(half, zf, zr, belt(0), H, G['lean'], G['nose'], G['tail'], G.get('flat', .55), G['tuck'], G.get('power', 2.4), G.get('crease', belt(0)-.13), G.get('relief', 1.0))
    hood, cowl, top, back, tail = (G['marks'][k] for k in ('hood', 'cowl', 'top', 'back', 'tail'))
    shell = None
    def crown(s, z, y):
        on_roof = np.clip((z-E[top][0]+.35)/.5, 0, 1)*np.clip((E[back][0]+.35-z)/.5, 0, 1)
        return G['crown']*(.55+.45*on_roof)
    def bow(s, z, y):
        # Nose and tail are round in plan; glass is bent less.
        front = np.clip((E[cowl][0]-z)/(E[cowl][0]-zf), 0, 1); rear = np.clip((z-E[tail][0])/(zr-E[tail][0]+1e-6), 0, 1)
        glass = np.exp(-((z-(E[cowl][0]+E[top][0])/2)/.45)**2)*.09
        return -G['bow']*front-glass+G['bow']*.8*rear
    shell = Shell(E, width, crown, bow, G['shoulder'], .055); shell.span = half
    S = shell.length; at = shell.at
    body, glass = Mesh(), Mesh()
    R, axles = G['wheel'], G['axles']
    outline = shell.side_outline(G['sill'])
    arches = [Point(z, R).buffer(R+G['arch'], 24) for z in axles]
    skirt = box(zf-1, 0, zr+1, G['sill']+.0)
    outline = outline.difference(unary_union(arches)).difference(skirt)
    outline = max(pieces(outline), key=lambda q: q.area)

    # Daylight opening: the outline shrunk, above the belt.
    line = [(z, belt(z)) for z in np.linspace(zf, zr, 30)]
    above = Polygon(line+[(zr, 5), (zf, 5)])
    dlo = rounded(shell.side_outline(G['sill']).buffer(-G.get('rail', .055)).intersection(above).intersection(box(G['glass'][0], 0, G['glass'][1], 5)), .03)
    pillars = [LineString([(z0, belt(z0)-.1), (z1, H+.1)]).buffer(w/2, cap_style=2) for z0, z1, w in G['pillars']]
    panes = rounded(dlo.buffer(-.012).difference(unary_union(pillars)), .018)
    side_layers = []
    gap = lambda pts, w=.0045: LineString(pts).buffer(w, cap_style=2)
    for pts in G['gaps']:
        side_layers.append(dict(shape=gap(pts), kind=TRIM, tone=BLACK, depth=.007, area=.05, step=.17))
    if G.get('rub'):
        z0, z1, y, h = G['rub']
        side_layers.append(dict(shape=box(z0, y-h/2, z1, y+h/2).difference(unary_union([gap(p, .006) for p in G['gaps']])), kind=G.get('rub_kind', TRIM), tone=G.get('rub_tone', DARK), depth=-.010))
    if G.get('cladding'):
        side_layers.insert(0, dict(shape=unary_union([box(zf, 0, zr, G['cladding'])]+[Point(z, R).buffer(R+G['arch']+.075, 24) for z in axles]), kind=TRIM, tone=DARK, depth=-.012))
    for z0, z1, y0, y1, tone in G.get('bands', []):
        side_layers.append(dict(shape=box(z0, y0, z1, y1), kind=FIXED, tone=tone))
    side_layers.append(dict(shape=dlo, kind=TRIM, tone=BLACK, depth=.004))
    for p in pieces(panes):
        side_layers.append(dict(shape=p, kind=FIXED, tone=(.02, .022, .025), depth=.012, glass=True))
    ly0, ly1 = G['lamp']            # head lamp band, heights
    ty0, ty1 = G['tail_lamp']
    lamp_z, tail_z = G['lamp_wrap'], G['tail_wrap']
    lower = belt
    def wrap(z_in, z_out, y0, y1, slant):
        return Polygon([(z_out, y0), (z_in-slant*.4, y0+.01), (z_in, y1), (z_out, y1)])
    front_side = wrap(zf+lamp_z, zf-.3, ly0, ly1, .10)
    rear_side = wrap(zr-tail_z, zr+.3, ty0, ty1, -.06)
    for side in (-1, 1):
        own = list(side_layers)
        turn = LEFT if side < 0 else RIGHT
        own.append(dict(shape=front_side, kind=HEAD, tone=LAMP, depth=-.002, param=.5))
        own.append(dict(shape=rear_side, kind=TAIL, tone=RED, depth=-.003))
        # Repeater on the wing.
        own.append(dict(shape=box(axles[0]+R+.12, ly1-.10, axles[0]+R+.19, ly1-.065), kind=turn, tone=AMBER, depth=-.006, area=.1))
        sheet(body, outline, shell.side_lift(side), own, dict(kind=PAINT, tone=(1, 1, 1)), step=.105, area=.05, glass=glass)
        for z, y in G['handles']:
            x = side*float(width(z, y))
            body.pad((x+side*.012, y, z), (.030, .030, .17), .013, G.get('handle_kind', PAINT), G.get('handle_tone', (1, 1, 1)), 2)
            body.pad((x-side*.004, y-.004, z), (.02, .055, .13), .009, TRIM, BLACK, 2)
        # Door mirror.
        mz, my = G['mirror']; x = side*float(width(mz, my))
        body.pad((x+side*.10, my+.035, mz), (.20, .135, .11), .05, PAINT, (1, 1, 1), 0, 3)
        body.pad((x+side*.10, my+.035, mz+.044), (.165, .10, .012), .004, METAL, (.42, .47, .52), 0)
        body.pad((x+side*.012, my-.02, mz), (.07, .04, .06), .015, TRIM, BLACK, 0)
        body.pad((x+side*.185, my+.035, mz-.03), (.035, .022, .06), .009, turn, AMBER, 1)
    # Wheel wells and lips.
    for z in axles:
        r = R+G['arch']; w = np.linspace(-.18, math.pi+.18, 19)
        for side in (-1, 1):
            rim = np.column_stack([z-np.cos(w)*r, R+np.sin(w)*r]); rim = rim[rim[:, 1] > G['sill']-.02]
            x = side*width(rim[:, 0], rim[:, 1])
            rows = [np.column_stack([x-side*d, rim[:, 1], rim[:, 0]]) for d in (0, .30)]
            c = V(0, R, z)
            p = np.vstack(rows); n = np.column_stack([p[:, 0]*0, R-p[:, 1], z-p[:, 2]]); m = len(rim)
            body.add(p, n, [q for i in range(m-1) for q in ((i, i+1, m+i), (i+1, m+i+1, m+i))], TRIM, BLACK)
            body.fan(np.column_stack([np.full(m, side*(half-.33)), rim[:, 1], rim[:, 0]]), V(side, 0, 0), TRIM, BLACK)
            # Rolled lip.
            rows = []
            for k, (dr, dx) in enumerate(((0, -.004), (.004, .007), (.016, .009), (.028, 0))):
                q = np.column_stack([z-np.cos(w)*(r+dr), R+np.sin(w)*(r+dr)])[:len(w)]
                q = q[(R+np.sin(w)*r) > G['sill']-.02]
                rows.append(np.column_stack([side*(width(q[:, 0], q[:, 1])+dx), q[:, 1], q[:, 0]]))
            body.grid(rows, TRIM if G.get('cladding') else PAINT, DARK if G.get('cladding') else (1, 1, 1), out=V(0, R, z))
    # ---- top sheet: bumper, grille, bonnet, glass, roof, tail.
    U = half
    sbox = lambda s0, s1, u0, u1: box(s0, u0*U, s1, u1*U)
    def height(y, front=True):
        """Where along the curve a height is reached on the nose or the tail."""
        i = np.arange(len(shell.s)); z = shell.curve[:, 0]
        pick = i[(z < E[cowl][0]) if front else (z > E[back][0])]
        order = pick if front else pick[::-1]
        ys = shell.curve[order, 1]
        # First crossing going up.
        for a, b in zip(order[:-1], order[1:]):
            if (shell.curve[a, 1]-y)*(shell.curve[b, 1]-y) <= 0:
                t = (y-shell.curve[a, 1])/(shell.curve[b, 1]-shell.curve[a, 1]+1e-9)
                return shell.s[a]+(shell.s[b]-shell.s[a])*t
        return shell.s[order[np.argmin(abs(ys-y))]]
    layers = []
    top_gap = lambda pts, w=.0045: LineString([(s, u*U) for s, u in pts]).buffer(w, cap_style=2)
    s_hood, s_cowl, s_top, s_back, s_tail = at(hood), at(cowl), at(top), at(back), at(tail)
    f0, f1 = height(ly0), height(ly1)
    r0, r1 = sorted((height(ty0, False), height(ty1, False)))
    # Bonnet and boot shut lines.
    if G.get('bonnet', True):
        layers.append(dict(shape=top_gap([(s_cowl-.05, -.88), (s_hood+.03, -.80), (s_hood, -.70), (s_hood, .70), (s_hood+.03, .80), (s_cowl-.05, .88)]), kind=TRIM, tone=BLACK, depth=.006, area=.05, step=.17))
        for u in (-.42, .42):  # pressed crease
            layers.append(dict(shape=top_gap([(s_hood+.10, u*.8), (s_cowl-.12, u*1.15)], .012), kind=PAINT, tone=(1, 1, 1), depth=-.005, wall=(PAINT, (1, 1, 1)), area=.05, step=.17))
    # Black plenum with wipers' trough, then the windscreen with its printed border.
    layers.append(dict(shape=sbox(s_cowl-.045, s_cowl+.02, -.90, .90), kind=TRIM, tone=DARK, depth=.006))
    layers.append(dict(shape=rounded(sbox(s_cowl+.02, s_top-.01, -.965, .965), .05), kind=TRIM, tone=BLACK, depth=.003))
    layers.append(dict(shape=rounded(sbox(s_cowl+.065, s_top-.05, -.92, .92), .05), kind=FIXED, tone=(.02, .022, .025), depth=.005, glass=True))
    if G.get('rear_glass', True):
        span = G.get('rear_span')
        g0, g1 = (s_back+.10, s_tail-.02)
        if span == 'cab':
            g0, g1 = at(10)+.06, at(11)-.10
        elif span == 'van':
            g0, g1 = at(9)+.06, at(11)-.02
        elif name == 'sedan':
            g0, g1 = s_back+.03, s_tail-.03
        layers.append(dict(shape=rounded(sbox(g0, g1, -.90, .90), .05), kind=TRIM, tone=BLACK, depth=.003))
        layers.append(dict(shape=rounded(sbox(g0+.035, g1-.035, -.85, .85), .05), kind=FIXED, tone=(.02, .022, .025), depth=.006, glass=True))
    if G.get('roof_rails'):
        for u in (-.90, .90):
            layers.append(dict(shape=top_gap([(s_top+.05, u), (s_back-.05, u)], .016), kind=TRIM, tone=BLACK, depth=.004, area=.05))
    # Grille and intake.
    gy0, gy1, gu = G['grille']; a, b = height(gy0), height(gy1)
    grille = rounded(affinity.translate(Polygon([(a, -gu*.90*U), (b, -gu*U), (b, gu*U), (a, gu*.90*U)]), 0, 0), .018)
    layers.append(dict(shape=grille.buffer(.014), kind=METAL, tone=CHROME, depth=-.004) if G.get('chrome', True) else dict(shape=grille.buffer(.012), kind=TRIM, tone=DARK, depth=-.004))
    layers.append(dict(shape=grille, kind=TRIM, tone=BLACK, depth=.028, wall=(TRIM, DARK)))
    bars = G.get('bars', 3)
    for k in range(bars):
        s = a+(b-a)*(k+1)/(bars+1)
        layers.append(dict(shape=sbox(s-.006, s+.006, -gu*.93, gu*.93), kind=METAL if G.get('chrome', True) else TRIM, tone=CHROME if G.get('chrome', True) else GREY, depth=.006, area=.05, step=.17))
    iy0, iy1, iu = G['intake']; a, b = height(iy0), height(iy1)
    layers.append(dict(shape=rounded(Polygon([(a, -iu*U), (b, -iu*.88*U), (b, iu*.88*U), (a, iu*U)]), .015), kind=TRIM, tone=BLACK, depth=.022, wall=(TRIM, DARK)))
    for side in (-1, 1):
        # Fog lamp pocket.
        layers.append(dict(shape=affinity.scale(Point((a+b)/2, side*(iu+.14)*U).buffer(.05, 8), 1, 1.35), kind=TRIM, tone=BLACK, depth=.010, area=.05))
        layers.append(dict(shape=Point((a+b)/2, side*(iu+.14)*U).buffer(.030, 8), kind=HEAD, tone=LAMP, depth=.006, area=.05, step=.17, param=.2))
        # Head lamps: one swept lens with two reflectors, amber at the outer end.
        inner = G['lamp_inner']
        shape = rounded(Polygon([(f0+.012, side*inner*U), (f0-.004, side*1.2*U), (f1+.01, side*1.2*U), (f1-.004, side*(inner+.02)*U)]), .012)
        turn = LEFT if side < 0 else RIGHT
        layers.append(dict(shape=shape.buffer(.008), kind=TRIM, tone=BLACK, depth=.002))
        centre = lambda q, p, c0=((f0+f1)/2, side*(inner+.17)*U), c1=((f0+f1)/2, side*(inner+.43)*U), r=(f1-f0)*.46: np.where((np.abs(q[:, 1:]-c0[1]) < np.abs(q[:, 1:]-c1[1])), np.column_stack([q[:, 0]-c0[0], q[:, 1]-c0[1]])/r, np.column_stack([q[:, 0]-c1[0], q[:, 1]-c1[1]])/r)*.5+.5
        layers.append(dict(shape=shape, kind=HEAD, tone=LAMP, depth=-.002, uv=centre, param=1.0, step=.035, area=.002))
        layers.append(dict(shape=shape.intersection(sbox(f0-.02, f1+.02, *sorted((side*.93, side*1.2)))), kind=turn, tone=AMBER, depth=-.003))
        # Tail lamps with a separate amber and a clear reversing lens.
        ti = G['tail_inner']
        shape = rounded(Polygon([(r0, side*ti*U), (r0, side*1.2*U), (r1, side*1.2*U), (r1, side*(ti+.04)*U)]), .014)
        layers.append(dict(shape=shape.buffer(.007), kind=TRIM, tone=BLACK, depth=.002))
        layers.append(dict(shape=shape, kind=TAIL, tone=RED, depth=-.004))
        mid = r0+(r1-r0)*(.52 if not G.get('tall_tail') else .66)
        layers.append(dict(shape=shape.intersection(box(mid, -3, r1, 3)).buffer(-.012), kind=turn, tone=AMBER, depth=-.006))
        if not G.get('tall_tail'):
            layers.append(dict(shape=shape.intersection(box(mid, -3, r1, 3)).intersection(sbox(0, S, *sorted((side*ti, side*(ti+.13))))).buffer(-.010), kind=HEAD, tone=LAMP, depth=-.007, param=0.0))
    # Bumper joints and the boot line.
    for y, front in ((G['bumper'][0], True), (G['bumper'][1], False)):
        s = height(y, front)
        layers.insert(0, dict(shape=top_gap([(s, -1), (s, 1)]), kind=TRIM, tone=BLACK, depth=.006, area=.05, step=.17))
    if G.get('valance'):
        s = height(G['valance'])
        layers.insert(0, dict(shape=box(-1, -3, s, 3), kind=TRIM, tone=DARK))
        s = height(G['valance'], False)
        layers.insert(0, dict(shape=box(s, -3, S+1, 3), kind=TRIM, tone=DARK))
    for extra in G.get('top_layers', lambda *_: [])(shell, sbox, top_gap, height):
        layers.append(extra)
    sheet(body, box(0, -U, S, U), shell.top_lift(), layers, dict(kind=PAINT, tone=(1, 1, 1)), step=.105, area=.05, glass=glass)
    def style(s, z, y, side):
        if f0-.005 < s < f1+.005 and z < E[cowl][0]:
            return (LEFT if side < 0 else RIGHT), AMBER, 0.0
        if r0 < s < r1:
            return TAIL, RED, 0.0
        if G.get('valance') and (y < G['valance']) and (z < zf+.35 or z > zr-.35):
            return TRIM, DARK, 0.0
        if G.get('post_black') and s_cowl < s < s_top:
            return TRIM, BLACK, 0.0
        return PAINT, (1, 1, 1), 0.0
    shell.shoulder_strip(body, style)
    # Underside.
    z0, z1 = shell.edge[0, 0], shell.edge[-1, 0]
    zz = np.linspace(z0, z1, 12); ww = width(zz, np.full(12, G['sill']))
    rows = [np.column_stack([s*ww*.99, np.full(12, G['sill']), zz]) for s in (-1, 1)]
    body.grid(rows, TRIM, BLACK, out=V(0, 5, 0))
    # Wipers.
    lift = shell.top_lift()
    for u0, u1 in ((.62, -.02), (-.10, -.72)):
        p = lift(np.array([s_cowl+.012, s_cowl+.05, s_cowl+.075]), np.array([u0, (u0+u1)/2, u1])*U)
        body.tube(p+[0, .014, -.010], .007, TRIM, BLACK, 4)
    # Plates.
    fy, ry = G['plates']
    s = height(fy); p = lift(np.array([s]), np.array([0.0]))[0]; plate(body, fy, p[2]-.012, -1)
    s = height(ry, False); p = lift(np.array([s]), np.array([0.0]))[0]; plate(body, ry, p[2]+.012, 1)
    G.get('extra', lambda *_: None)(body, glass, shell, width)
    # Cabin.
    floor = G.get('floor', .42)
    front_row = G['cabin'][0]
    for s in (-1, 1):
        seat(body, s*half*.44, floor, front_row, half*.56)
    person(body, half*.44, floor+.10, front_row+.06, G.get('shirt', SHIRT))
    for row in G['cabin'][1:]:
        body.pad((0, floor, row-.05), (half*1.45, .18, .48), .07, FIXED, SEAT, 0, 1)
        body.pad((0, floor+.36, row+.22), (half*1.45, .62, .14), .06, FIXED, SEAT, 0, 1)
    dash_z = E[cowl][0]+.30
    body.pad((0, belt(dash_z)-.10, dash_z), (half*1.72, .26, .42), .08, TRIM, DARK, 0)
    steering(body, half*.44, belt(dash_z)-.02, dash_z+.30)
    body.box((0, floor-.10, (dash_z+G['glass'][1])/2), (half*1.7, .02, G['glass'][1]-dash_z+.4), TRIM, BLACK)
    # Wheels.
    near = wheel(R, G['tyre'], G['rim'], G['tone'], G.get('rim_tone', CHROME))
    far = wheel(R, G['tyre'], G['rim'], G['tone'], G.get('rim_tone', CHROME), .4)
    wheels = []
    for i, z in enumerate(axles):
        for side, tag in ((-1, 'l'), (1, 'r')):
            x = side*(float(width(z, R+.1))-G['tyre']/2-.012)
            wheels.append((f"wheel_{'front' if i == 0 else 'rear'}{i}_{tag}", (x, R, z), near, side))
    finish(name, body, glass, wheels, far)


def flat_belt(y, rise=.05, z0=-1.0, z1=1.6):
    return lambda z: y+rise*np.clip((np.asarray(z, float)-z0)/(z1-z0), 0, 1)


SPECS = {}
SPECS['sedan'] = dict(
    half=.86, belt=flat_belt(.925, .075, -.9, 1.5), marks=dict(hood=4, cowl=6, top=7, back=10, tail=11),
    profile=[(-2.02, .22), (-2.09, .30), (-2.115, .50), (-2.075, .665), (-1.985, .755), (-1.50, .865), (-.98, .945), (-.12, 1.385), (.30, 1.450), (.75, 1.435), (1.02, 1.385), (1.66, 1.075), (1.98, 1.045), (2.13, 1.010, 'sharp'), (2.165, .72), (2.155, .50), (2.10, .30), (2.06, .24)],
    wheel=.305, axles=(-1.30, 1.30), glass=(-.86, 1.42), pillars=[(.20, .22, .085), (1.10, 1.10, .035)], rail=.060,
    gaps=[[(-.86, .30), (-.90, .60), (-.82, .92)], [(.21, .27), (.20, .93)], [(.80, .27), (.86, .42), (1.04, .66), (1.19, .84), (1.17, .98)]],
    handles=[(.05, .80), (.93, .83)], mirror=(-.66, .955), lamp=(.615, .725), lamp_wrap=.34, lamp_inner=.50, tail_lamp=(.76, .965), tail_wrap=.22, tail_inner=.50,
    grille=(.615, .705, .40), intake=(.29, .42, .56), bumper=(.585, .66), plates=(.475, .84), bars=3, valance=.27,
    cabin=[-.12, .82], floor=.40)

SPECS['hatchback'] = dict(
    half=.85, belt=flat_belt(.945, .11, -.8, 1.4), marks=dict(hood=4, cowl=6, top=7, back=9, tail=11),
    profile=[(-1.80, .22), (-1.88, .30), (-1.905, .50), (-1.87, .68), (-1.77, .785), (-1.40, .895), (-.98, .985), (-.20, 1.440), (.25, 1.520), (1.05, 1.485), (1.42, 1.385), (1.74, 1.055), (1.86, .95), (1.90, .70), (1.895, .48), (1.84, .30), (1.80, .24)],
    wheel=.30, axles=(-1.17, 1.23), glass=(-.86, 1.50), pillars=[(.12, .12, .085), (.98, 1.03, .055)], rail=.060, rear_span=(None),
    gaps=[[(-.84, .30), (-.88, .60), (-.80, .94)], [(.13, .27), (.12, .95)], [(.72, .27), (.80, .44), (.97, .66), (1.06, .86), (1.02, 1.0)]],
    handles=[(-.03, .83), (.84, .87)], mirror=(-.66, .985), lamp=(.64, .775), lamp_wrap=.42, lamp_inner=.52, tail_lamp=(.86, 1.12), tail_wrap=.20, tail_inner=.62,
    grille=(.655, .735, .42), intake=(.29, .47, .60), bumper=(.60, .70), plates=(.50, .79), bars=1, valance=.27, chrome=False, tall_tail=True,
    cabin=[-.14, .76], floor=.42, crease=.80)
SPECS['suv'] = dict(
    half=.915, belt=flat_belt(1.12, .06, -1.0, 2.0), marks=dict(hood=4, cowl=6, top=7, back=9, tail=11),
    profile=[(-2.17, .34), (-2.24, .42), (-2.265, .66), (-2.245, .90), (-2.14, 1.015), (-1.70, 1.085), (-1.12, 1.135), (-.42, 1.665), (-.05, 1.735), (1.65, 1.745), (2.02, 1.700), (2.20, 1.165), (2.235, 1.09), (2.255, .80), (2.245, .60), (2.20, .42), (2.15, .36)],
    wheel=.375, axles=(-1.38, 1.38), rim=.245, tyre=.24, glass=(-.98, 1.96), pillars=[(.12, .12, .09), (1.12, 1.12, .07)], rail=.075, sill=.36, lean=.16, nose=.15, tail=.12,
    gaps=[[(-.98, .44), (-1.02, .75), (-.95, 1.11)], [(.13, .40), (.12, 1.12)], [(.82, .40), (.90, .62), (1.10, .84), (1.18, 1.0), (1.14, 1.16)]],
    handles=[(-.04, 1.0), (.98, 1.02)], mirror=(-.76, 1.165), lamp=(.83, .975), lamp_wrap=.32, lamp_inner=.56, tail_lamp=(.90, 1.30), tail_wrap=.16, tail_inner=.74,
    grille=(.74, .975, .47), intake=(.44, .58, .60), bumper=(.72, .80), plates=(.60, .93), bars=4, valance=.45, cladding=.46, roof_rails=True, tall_tail=True, arch=.075,
    cabin=[-.10, .85], floor=.60, crease=.98)
SPECS['pickup'] = dict(
    half=.90, belt=flat_belt(1.10, .02, -1.0, .9), marks=dict(hood=4, cowl=6, top=7, back=9, tail=11),
    profile=[(-2.42, .36), (-2.49, .44), (-2.515, .66), (-2.49, .88), (-2.39, .985), (-1.95, 1.060), (-1.36, 1.105), (-.72, 1.615), (-.30, 1.700), (.42, 1.690), (.62, 1.640), (.74, 1.130, 'sharp'), (1.4, 1.115), (2.42, 1.115, 'sharp'), (2.45, .80), (2.44, .56), (2.40, .42), (2.36, .38)],
    wheel=.365, axles=(-1.60, 1.42), rim=.22, tyre=.23, tone='steel', rim_tone=STEEL, glass=(-1.22, .60), pillars=[(-.28, -.28, .085)], rail=.070, sill=.38, lean=.17, nose=.15, tail=.07,
    gaps=[[(-1.18, .46), (-1.22, .75), (-1.16, 1.09)], [(-.27, .42), (-.28, 1.10)], [(.42, .42), (.44, .8), (.50, 1.12)], [(.70, .42), (.70, 1.12)]],
    handles=[(-.42, .97), (.30, .97)], mirror=(-1.00, 1.145), lamp=(.80, .945), lamp_wrap=.30, lamp_inner=.58, tail_lamp=(.74, 1.06), tail_wrap=.14, tail_inner=.80,
    grille=(.70, .945, .50), intake=(.44, .56, .60), bumper=(.68, .66), plates=(.56, .56), bars=3, valance=.44, arch=.075, tall_tail=True, rear_span='cab', cladding=.0,
    cabin=[-.42], floor=.58, crease=.95, top_layers=lambda *a: bed(*a))
SPECS['microbus'] = dict(
    half=.845, belt=flat_belt(1.10, .02, -1.8, 2.0), marks=dict(hood=4, cowl=5, top=6, back=9, tail=11),
    profile=[(-2.18, .26), (-2.25, .34), (-2.275, .58), (-2.25, .82), (-2.17, .98), (-1.93, 1.115), (-1.20, 1.800), (-.90, 1.880), (1.55, 1.905), (2.05, 1.885), (2.185, 1.76), (2.245, 1.13), (2.265, 1.05), (2.28, .70), (2.275, .50), (2.22, .32), (2.18, .28)],
    wheel=.315, axles=(-1.52, 1.18), rim=.20, tyre=.19, tone='steel', rim_tone=(.52, .54, .55), glass=(-1.72, 2.02), pillars=[(-.86, -.86, .10), (.22, .22, .09), (1.28, 1.28, .09)], rail=.075, sill=.28, lean=.10, nose=.13, tail=.055, crown=.04,
    gaps=[[(-1.66, .44), (-1.72, .78), (-1.66, 1.08)], [(-.87, .30), (-.87, 1.10)], [(.22, .30), (.22, 1.10)], [(.22, .985), (2.0, .985)]],
    handles=[(-1.02, .97), (.08, .97)], mirror=(-1.52, 1.18), lamp=(.72, .92), lamp_wrap=.26, lamp_inner=.58, tail_lamp=(.74, 1.12), tail_wrap=.10, tail_inner=.80,
    grille=(.74, .84, .48), intake=(.36, .50, .60), bumper=(.60, .62), plates=(.52, .74), bars=2, valance=.32, tall_tail=True, bonnet=False, rear_span='van',
    cabin=[-1.05, -.05, .85, 1.55], floor=.66, crease=.93, relief=.7, handle_kind=TRIM, handle_tone=DARK)
SPECS['ambulance'] = dict(SPECS['microbus'], bands=[(-1.62, 2.2, .74, .90, (.62, .02, .025))], extra=lambda *a: beacon(*a))


def bed(shell, sbox, top_gap, height):
    """Open load bed behind the cab with a ribbed floor."""
    a, b = shell.at(11)+.07, shell.at(13)-.06
    out = [dict(shape=sbox(a, b, -.90, .90), kind=TRIM, tone=DARK, depth=.42, wall=(TRIM, DARK))]
    for u in np.linspace(-.75, .75, 9):
        out.append(dict(shape=sbox(a+.05, b-.05, u-.035, u+.035), kind=TRIM, tone=(.07, .072, .075), depth=.405, area=.2))
    return out


def beacon(body, glass, shell, width):
    y = 1.93
    body.pad((0, y+.045, -.55), (1.05, .05, .24), .02, TRIM, DARK, 0)
    for x, tone in ((-.33, (.05, .12, .75)), (.33, (.75, .03, .03))):
        body.pad((x, y+.115, -.55), (.34, .10, .20), .04, FIXED, tone, 0, 3)



# ---- buses -----------------------------------------------------------------------------------
# Art sheet layout (see build_vehicle_art.py): sides on top, front and rear, name board and banner below.
def bus(name, decks=1, length=9.2, half=1.17, height=2.95, wheel_r=.47, axles=(-2.65, 2.15), floor=1.0):
    """Locally built Dhaka coachwork: flat sheet sides, black window band with sliding panes, roof domes."""
    zf, zr = -length/2+.10, length/2-.03
    H = height
    belt = 1.52
    top1 = 2.46 if decks == 1 else 2.18
    width = Width(half, zf, zr, belt, H, .075 if decks == 1 else .05, .085, .035, .86, .012, 2.0, relief=0.0)
    profile = [(zf+.05, .42), (zf, .50), (zf-.012, .80), (zf+.01, 1.22), (zf+.045, 1.42), (zf+.21 if decks == 1 else zf+.12, H-.32), (zf+.40, H-.055), (zf+.85, H-.005, 'sharp'), (zr-.75, H-.005, 'sharp'), (zr-.20, H-.05), (zr-.035, H-.26), (zr, 1.4), (zr+.01, .72), (zr-.02, .48), (zr-.05, .43)]
    def bow(s, z, y):
        return np.where(z < zf+1, -.10*np.clip((zf+1-z)/.7, 0, 1), np.where(z > zr-.6, .025, 0))
    shell = Shell(profile, width, lambda s, z, y: .055*np.clip((z-zf-.1)/.6, 0, 1)*np.clip((zr-.03-z)/.5, 0, 1), bow, .075, .14); shell.span = half
    S, at = shell.length, shell.at
    body, glass = Mesh(), Mesh()
    sill = .46
    outline = shell.side_outline(sill)
    arch = unary_union([rounded(Point(z, wheel_r).buffer(wheel_r+.11, 20).union(box(z-wheel_r-.11, 0, z+wheel_r+.11, wheel_r)), .02) for z in axles])
    outline = max(pieces(outline.difference(arch)), key=lambda q: q.area)
    # Side art: u along the bus, v from the roof edge down to the sill, both sides alike.
    def side_uv(q, p):
        return np.column_stack([(p[:, 2]+length/2)/length, np.clip((H-p[:, 1])/(H-.40), 0, 1)*.5])
    def end_uv(front):
        u0 = 0.0 if front else .1875
        def uv(q, p):
            x = p[:, 0]*(-1 if front else 1)
            return np.column_stack([u0+.1875*np.clip(x/half/2+.5, .01, .99), .505+.485*np.clip((H-p[:, 1])/(H-.40), 0, 1)])
        return uv
    gap = lambda pts, w=.004: LineString(pts).buffer(w, cap_style=2)
    door = (zf+.42, zf+1.30) if axles[0] > zf+1.9 else (zf+.45, zf+1.25)
    rows = [(belt, top1)] if decks == 1 else [(1.42, 2.12), (2.56, 3.32)]
    for side in (-1, 1):
        left = side < 0
        own = []
        # Panel joints and rub rails.
        for z in np.arange(zf+1.6, zr-.3, 1.15):
            own.append(dict(shape=gap([(z, .5), (z, rows[0][0]-.05)], .0025), kind=TRIM, tone=DARK, depth=.003, step=.4))
        for y in (.62, 1.02):
            own.append(dict(shape=box(zf+.02, y-.018, zr-.02, y+.018), kind=ART, tone=WHITE, depth=-.012, uv=side_uv, wall=(ART, WHITE), step=.5))
        own.append(dict(shape=box(zf-1, .40, zr+1, .50), kind=TRIM, tone=DARK, step=.5))
        for level, (y0, y1) in enumerate(rows):
            # One black band, then pairs of sliding panes with an aluminium meeting rail.
            start = zf+.30 if level == 0 and decks == 1 else zf+.22
            band = rounded(box(start, y0, zr-.24, y1), .05)
            own.append(dict(shape=band, kind=TRIM, tone=BLACK, depth=.006, step=.5))
            edge = (door[1]+.07) if left and level == 0 else zf+1.18
            first = Polygon([(start+.06, y0+.05), (edge-.09, y0+.05), (edge-.09, y1-.06), (start+.13, y1-.06)])
            if not (left and level == 0):
                own.append(dict(shape=rounded(first, .03), kind=FIXED, tone=(.02, .02, .02), depth=.014, glass=True, step=.4, area=.2))
            count = round((zr-.32-edge)/1.08)
            pitch = (zr-.32-edge)/count
            for k in range(count):
                a0 = edge+k*pitch+.035; a1 = a0+pitch-.07; mid = (a0+a1)/2
                own.append(dict(shape=box(a0-.012, y0+.045, a1+.012, y1-.050), kind=METAL, tone=(.30, .31, .32), depth=.004, step=.5))
                upper = y1-.24
                own.append(dict(shape=box(a0, upper+.012, a1, y1-.062), kind=FIXED, tone=(.02, .02, .02), depth=.018, glass=True, step=.5, area=.2))
                # One pane of each pair is pushed back; some stand open.
                own.append(dict(shape=box(a0, y0+.057, mid-.008, upper-.010), kind=FIXED, tone=(.02, .02, .02), depth=.016, glass=True, step=.5, area=.2))
                own.append(dict(shape=box(mid+.008, y0+.057, a1, upper-.010), kind=FIXED, tone=(.02, .02, .02), depth=.032, glass=True, step=.5, area=.2))
        turn = LEFT if left else RIGHT
        if left:
            # Passenger door: folding leaves, open step well behind them.
            y1 = rows[0][1]-.03
            own.append(dict(shape=box(door[0], .47, door[1], y1), kind=TRIM, tone=BLACK, depth=.05, step=.5, wall=(TRIM, DARK)))
            for k in range(2):
                a0 = door[0]+.03+k*(door[1]-door[0]-.06)/2; a1 = a0+(door[1]-door[0]-.06)/2-.015
                own.append(dict(shape=box(a0, .52, a1, y1-.03), kind=ART, tone=WHITE, depth=.034, uv=side_uv, step=.5, wall=(TRIM, BLACK)))
                own.append(dict(shape=rounded(box(a0+.045, 1.30, a1-.045, y1-.08), .03), kind=FIXED, tone=(.02, .02, .02), depth=.044, glass=True, step=.4, area=.2))
                own.append(dict(shape=rounded(box(a0+.045, .66, a1-.045, 1.20), .03), kind=FIXED, tone=(.02, .02, .02), depth=.044, glass=True, step=.4, area=.2))
        else:
            own.append(dict(shape=gap([(zf+.42, .56), (zf+.42, rows[0][0]+.0)]), kind=TRIM, tone=BLACK, depth=.006, step=.4))
            own.append(dict(shape=gap([(zf+1.12, .56), (zf+1.12, rows[0][0]+.0)]), kind=TRIM, tone=BLACK, depth=.006, step=.4))
        own.append(dict(shape=box(axles[0]+.80, 1.10, axles[0]+.92, 1.16), kind=turn, tone=AMBER, depth=-.02, step=.3))
        for z in (axles[0]+1.7, axles[1]-1.0):
            own.append(dict(shape=box(z, .56, z+.09, .60), kind=turn, tone=AMBER, depth=-.012, step=.3))
        sheet(body, outline, shell.side_lift(side), own, dict(kind=ART, tone=WHITE, uv=side_uv), step=.30, area=.35, glass=glass)
        # Grab rails across the open panes and the guard bars outside.
        for y0, y1 in rows:
            for h in (.17, .30):
                z = np.array([zf+1.35, zr-.35]); x = side*(width(z, np.full(2, y0+h))-.05)
                body.tube(np.column_stack([x, np.full(2, y0+h), z]), .011, METAL, (.45, .36, .07), 4)
        # Mirrors on bent arms.
        my = 2.18 if decks == 1 else 2.0
        base = V(side*(half*.95), my+.12, zf+.10)
        tip = base+V(side*.24, .05, -.34)
        body.tube([base, base+V(side*.14, .10, -.12), base+V(side*.25, .08, -.30), tip], .014, TRIM, BLACK, 5)
        body.pad(tip+V(0, -.20, 0), (.20, .36, .07), .03, TRIM, BLACK, 1, 2)
        body.pad(tip+V(0, -.20, .036), (.17, .32, .008), .003, METAL, (.45, .50, .55), 1, 1)
        for z in axles:
            r = wheel_r+.11; w = np.linspace(0, math.pi, 13)
            x = side*float(width(z, .8))
            ring = np.column_stack([np.full(13, x), wheel_r+np.sin(w)*r, z-np.cos(w)*r])
            rows2 = [ring, ring-[side*.42, 0, 0]]
            p = np.vstack(rows2); n = np.column_stack([p[:, 0]*0, wheel_r-p[:, 1], z-p[:, 2]])
            body.add(p, n, [q for i in range(12) for q in ((i, i+1, 13+i), (i+1, 14+i, 13+i))], TRIM, BLACK)
            body.fan(ring-[side*.44, 0, 0], V(side, 0, 0), TRIM, BLACK)
            body.box((side*(half-.20), .34, z+wheel_r+.10), (.36, .42, .015), TRIM, BLACK)
    # ---- ends and roof
    U = half; lift = shell.top_lift()
    sbox = lambda s0, s1, u0, u1: box(s0, u0*U, s1, u1*U)
    ys, zs = shell.curve[:, 1], shell.curve[:, 0]
    nose = zs < 0
    front_s = lambda y: float(np.interp(y, ys[nose][:np.argmax(ys[nose])+1], shell.s[nose][:np.argmax(ys[nose])+1]))
    tail = np.where(~nose)[0]; tail = tail[np.argmax(ys[tail]):]
    rear_s = lambda y: float(np.interp(-y, -ys[tail], shell.s[tail]))
    roof0, roof1 = front_s(H-.06), rear_s(H-.05)
    L = []
    screen = (1.46, 2.60) if decks == 1 else (1.30, 2.24)
    # Windscreen: black surround, two panes with a centre post, name board across its head.
    L.append(dict(shape=rounded(sbox(front_s(screen[0]-.05), front_s(screen[1]+.05), -.955, .955), .09), kind=TRIM, tone=BLACK, depth=.004, step=.3))
    for a, b in ((-.915, -.012), (.012, .915)) if decks == 1 else ((-.915, .915),):
        L.append(dict(shape=rounded(sbox(front_s(screen[0]), front_s(screen[1]), a, b), .06), kind=FIXED, tone=(.02, .02, .02), depth=.010, glass=True, step=.2, area=.1))
    if decks == 2:
        L.append(dict(shape=rounded(sbox(front_s(2.60), front_s(3.36), -.93, .93), .09), kind=TRIM, tone=BLACK, depth=.004, step=.3))
        for a, b in ((-.89, -.012), (.012, .89)):
            L.append(dict(shape=rounded(sbox(front_s(2.65), front_s(3.31), a, b), .06), kind=FIXED, tone=(.02, .02, .02), depth=.010, glass=True, step=.2, area=.1))
    # Grille between paired lamps.
    gs = (.86, 1.10)
    g = rounded(sbox(front_s(gs[0]), front_s(gs[1]), -.44, .44), .03)
    L.append(dict(shape=g.buffer(.02), kind=METAL, tone=CHROME, depth=-.008, step=.3))
    L.append(dict(shape=g, kind=TRIM, tone=BLACK, depth=.035, step=.3, wall=(TRIM, DARK)))
    for k in range(5):
        y = gs[0]+(gs[1]-gs[0])*(k+.5)/5
        L.append(dict(shape=sbox(front_s(y-.012), front_s(y+.012), -.42, .42), kind=METAL, tone=CHROME, depth=.006, step=.4, area=.2))
    ly = (.84, 1.06)
    for side in (-1, 1):
        turn = LEFT if side < 0 else RIGHT
        lens = rounded(sbox(front_s(ly[0]), front_s(ly[1]), *sorted((side*.50, side*.93))), .03)
        L.append(dict(shape=lens.buffer(.022), kind=METAL, tone=CHROME, depth=-.010, step=.3))
        L.append(dict(shape=lens, kind=TRIM, tone=BLACK, depth=.008, step=.3))
        mid = (front_s(ly[0])+front_s(ly[1]))/2; rr = (front_s(ly[1])-front_s(ly[0]))*.44
        for u in (.60, .755):
            c = (mid, side*u*U)
            L.append(dict(shape=Point(c).buffer(rr, 8), kind=HEAD, tone=LAMP, depth=-.004, param=1.0, step=.2, area=.01, uv=lambda q, p, c=c: (q-c)/rr*.5+.5))
        L.append(dict(shape=rounded(sbox(front_s(ly[0]+.015), front_s(ly[1]-.015), *sorted((side*.845, side*.925))), .012), kind=turn, tone=AMBER, depth=-.006, step=.2))
        # Marker lamps on the roof edge and fog lamps in the bumper.
        L.append(dict(shape=sbox(front_s(H-.16), front_s(H-.115), *sorted((side*.80, side*.88))), kind=turn, tone=AMBER, depth=-.02, step=.3))
        c = (front_s(.58), side*.70*U)
        L.append(dict(shape=Point(c).buffer(.055, 8), kind=HEAD, tone=LAMP, depth=-.004, param=.2, step=.2))
        # Tail lamps: round units stacked in a panel.
        L.append(dict(shape=rounded(box(rear_s(1.24), side*.80*U-.10, rear_s(.74), side*.80*U+.10), .03), kind=TRIM, tone=BLACK, depth=-.006, step=.3))
        for y, kind, tone in ((1.14, turn, AMBER), (.99, TAIL, RED), (.84, TAIL, RED)):
            L.append(dict(shape=Point(rear_s(y), side*.80*U).buffer(.064, 8), kind=kind, tone=tone, depth=-.022, step=.2, wall=(METAL, STEEL)))
        L.append(dict(shape=box(rear_s(H-.17), side*.80*U-.07, rear_s(H-.215), side*.80*U+.07), kind=TAIL, tone=RED, depth=-.02, step=.3))
    # Steel bumpers.
    L.append(dict(shape=sbox(-1, front_s(.76), -2, 2), kind=ART, tone=WHITE, depth=-.055, uv=end_uv(True), step=.3, wall=(TRIM, DARK)))
    L.insert(0, L.pop())
    L.insert(0, dict(shape=sbox(rear_s(.72), S+1, -2, 2), kind=TRIM, tone=(.07, .072, .076), depth=-.055, step=.3, wall=(TRIM, DARK)))
    # Rear window, emergency exit frame, engine louvres.
    y0, y1 = (1.62, 2.44) if decks == 1 else (2.62, 3.32)
    L.append(dict(shape=rounded(sbox(rear_s(y1+.04), rear_s(y0-.04), -.80, .80), .08), kind=TRIM, tone=BLACK, depth=.004, step=.3))
    for a, b in ((-.765, -.012), (.012, .765)):
        L.append(dict(shape=rounded(sbox(rear_s(y1), rear_s(y0), a, b), .05), kind=FIXED, tone=(.02, .02, .02), depth=.012, glass=True, step=.3, area=.2))
    # Base colours: painted ends, plain roof.
    L.insert(0, dict(shape=sbox(-1, roof0, -2, 2), kind=ART, tone=WHITE, uv=end_uv(True), step=.25, area=.08))
    L.insert(1, dict(shape=sbox(roof1, S+1, -2, 2), kind=ART, tone=WHITE, uv=end_uv(False), step=.25, area=.08))
    def fix(layer):
        if layer.get('depth', 0) == -.055 and layer['kind'] == ART:
            layer['depth'] = -.05
        return layer
    sheet(body, box(0, -U, S, U), lift, [fix(q) for q in L], dict(kind=FIXED, tone=(.52, .52, .50)), step=.30, area=.22, glass=glass)
    def style(s, z, y, side):
        if y < .76 and z > 0:
            return TRIM, (.07, .072, .076), 0.0
        return ART, WHITE, 0.0
    def strip_uv(p):
        front, rear = p[:, 2] < zf+.28, p[:, 2] > zr-.18
        return np.where(front[:, None] & (p[:, 1:2] < H-.2), end_uv(True)(None, p), np.where(rear[:, None] & (p[:, 1:2] < H-.2), end_uv(False)(None, p), side_uv(None, p)))
    shell.shoulder_strip(body, style, strip_uv)
    # Roof: ventilator domes and a luggage frame, as on most city buses.
    for z in np.linspace(zf+1.7, zr-1.2, 4):
        rings = [[(math.cos(a)*r, H+.030+h, z+math.sin(a)*r) for a in np.arange(12)*math.tau/12] for r, h in ((.27, 0), (.25, .055), (.18, .10), (.08, .12), (.002, .125))]
        body.grid(rings, FIXED, (.60, .60, .58), True, V(0, H-.5, z))
    if decks == 1:
        for x in (-.72, .72):
            body.tube([(x, H+.20, -.9), (x, H+.20, 1.5)], .018, FIXED, (.10, .22, .42), 5)
            for z in (-.9, .3, 1.5):
                body.tube([(x, H+.02, z), (x, H+.20, z)], .015, FIXED, (.10, .22, .42), 5)
        for z in (-.9, .3, 1.5):
            body.tube([(-.72, H+.20, z), (.72, H+.20, z)], .016, FIXED, (.10, .22, .42), 5)
    # Name board behind the head of the windscreen and names on both flanks (never mirrored).
    def decal(points, uv):
        a, b, c, d = [V(*p) for p in points]
        n = np.cross(b-a, d-a)
        body.add([a, b, c, d], np.tile(n, (4, 1)), [(0, 1, 2), (0, 2, 3)], ART, WHITE, [(uv[0], uv[3]), (uv[2], uv[3]), (uv[2], uv[1]), (uv[0], uv[1])])
    yb = (2.30, 2.585) if decks == 1 else (2.02, 2.235)
    q = lift(np.array([front_s(yb[0]), front_s(yb[1])]), np.array([0.0, 0.0]))
    cols = np.linspace(-.86, .86, 7)
    for i in range(6):
        u0, u1 = cols[i], cols[i+1]
        p = lift(np.array([front_s(yb[0]), front_s(yb[0]), front_s(yb[1]), front_s(yb[1])]), np.array([u1, u0, u0, u1])*U)+[0, 0, -.006]
        t0, t1 = .375+.625*(1-(u1+.86)/1.72), .375+.625*(1-(u0+.86)/1.72)
        decal(p, (t0, .755, t1, .995))
    yn = (1.13, 1.45) if decks == 1 else (2.17, 2.50)
    for side in (-1, 1):
        # Read from outside: the left flank runs rear to front, the right one front to rear.
        z0, z1 = (axles[0]+1.0, axles[1]-.35)
        a, b = (z0, z1) if side < 0 else (z1, z0)
        x = lambda y: side*(float(width(0, y))+.005)
        decal([(x(yn[0]), yn[0], a), (x(yn[0]), yn[0], b), (x(yn[1]), yn[1], b), (x(yn[1]), yn[1], a)], (.375, .505, 1, .745))
    # Underside, floor, dash, seats with a few people.
    rows3 = [np.column_stack([np.full(2, s*(half-.05)), np.full(2, sill), [zf+.05, zr-.05]]) for s in (-1, 1)]
    body.grid(rows3, TRIM, BLACK, out=V(0, 5, 0))
    rng = np.random.default_rng(3); people = Mesh()
    shirts = [(.42, .10, .09), (.12, .20, .42), (.50, .47, .40), (.10, .25, .16), (.40, .30, .12), (.24, .24, .26)]
    for level in range(decks):
        y = floor if level == 0 else 2.30
        body.box((0, y-.02, 0), (half*1.86, .03, length-.5), TRIM, (.06, .06, .062))
        for i, z in enumerate(np.arange(zf+1.75, zr-.5, .86)):
            for x in (-.72, .72):
                body.pad((x, y+.42, z), (.86, .10, .42), .04, FIXED, (.16, .03, .035), 0, 1)
                body.pad((x, y+.76, z+.20), (.86, .62, .07), .03, FIXED, (.16, .03, .035), 0, 1)
                if rng.random() < .55 and (x < 0 or i > 0):
                    person(people, x+rng.choice([-.21, .21]), y+.46, z, shirts[int(rng.integers(6))])
    body.pad((0, belt-.13, zf+.42), (half*1.75, .24, .44), .06, TRIM, DARK, 0, 1)
    dy = floor+.10
    seat(body, .56, dy+.30, zf+1.25, .5)
    person(people, .56, dy+.36, zf+1.25, (.20, .28, .36))
    steering(body, .56, belt+.10, zf+.80, .24)
    for s in (-1, 1):
        body.tube([(s*.25, floor, zf+1.3), (s*.25, floor+1.6 if decks == 1 else 2.2, zf+1.3)], .016, METAL, (.45, .36, .07), 5)
    for u0, u1 in ((-.80, -.12), (.80, .12)):
        p = lift(np.array([front_s(screen[0]-.03), front_s(screen[0]+.22), front_s(screen[0]+.42)]), np.array([(u0+u1)/2, (u0+u1*2)/3, u1])*U)
        body.tube(p+[0, 0, -.02], .009, TRIM, BLACK, 4)
    s = front_s(.66); plate(body, .66, lift(np.array([s]), np.array([0.0]))[0][2]-.066, -1, .50, .16)
    s = rear_s(.92); plate(body, .92, lift(np.array([s]), np.array([0.0]))[0][2]+.014, 1, .50, .16)
    near = wheel(wheel_r, .27, wheel_r*.60, 'truck', (.50, .50, .49)); far = wheel(wheel_r, .27, wheel_r*.60, 'truck', (.50, .50, .49), .4)
    wheels = [(f"wheel_{'front' if i == 0 else 'rear'}{i}_{tag}", (sd*(half-.19), wheel_r, z), near, sd) for i, z in enumerate(axles) for sd, tag in ((-1, 'l'), (1, 'r'))]
    finish(name, body, glass, wheels, far, people)


def truck(name='truck'):
    """Five-ton truck: pressed cab, painted plank bed, dual-tone paint."""
    half, zf, zr, H, wheel_r = 1.12, -3.62, -1.72, 2.52, .47
    axles = (-2.72, 1.75)
    width = Width(half, zf, zr+1.2, 1.55, H, .085, .10, .0, .5, .012, 2.0, relief=0.0)
    profile = [(zf+.04, .62), (zf, .70), (zf-.01, 1.0), (zf+.02, 1.42), (zf+.06, 1.52), (zf+.24, 2.28), (zf+.42, 2.47), (zf+.75, H, 'sharp'), (zr-.12, H, 'sharp'), (zr-.02, H-.08), (zr, 2.2), (zr, .75), (zr-.02, .66)]
    shell = Shell(profile, width, lambda s, z, y: .05*np.clip((z-zf-.1)/.6, 0, 1)*np.clip((zr-z)/.4, 0, 1), lambda s, z, y: np.where(z < zf+.8, -.07*np.clip((zf+.8-z)/.6, 0, 1), 0), .06, .10); shell.span = half
    S = shell.length; body, glass = Mesh(), Mesh(); lift = shell.top_lift(); U = half
    outline = shell.side_outline(.68).difference(Point(axles[0], wheel_r).buffer(wheel_r+.14, 20))
    outline = max(pieces(outline), key=lambda q: q.area)
    gap = lambda pts, w=.005: LineString(pts).buffer(w, cap_style=2)
    for side in (-1, 1):
        turn = LEFT if side < 0 else RIGHT
        win = Polygon([(zf+.42, 1.60), (zr-.42, 1.60), (zr-.42, 2.28), (zf+.60, 2.28)])
        own = [dict(shape=gap([(zf+.36, 1.08), (zf+.36, 1.58), (zf+.56, 2.33), (zr-.36, 2.33), (zr-.36, .74)]), kind=TRIM, tone=BLACK, depth=.007, step=.2),
               dict(shape=box(zf-1, 1.18, zr+1, 1.30), kind=FIXED, tone=(.66, .36, .02), step=.3),
               dict(shape=rounded(win, .06), kind=TRIM, tone=BLACK, depth=.006, step=.2),
               dict(shape=rounded(win.buffer(-.035), .05), kind=FIXED, tone=(.02, .02, .02), depth=.018, glass=True, step=.2),
               dict(shape=box(zf+.10, 1.34, zf+.22, 1.41), kind=turn, tone=AMBER, depth=-.02, step=.2)]
        sheet(body, outline, shell.side_lift(side), own, dict(kind=PAINT, tone=(1, 1, 1)), step=.16, area=.08, glass=glass)
        body.pad((side*(half*.985), 1.45, zr-.52), (.03, .035, .17), .012, METAL, CHROME, 2, 1)
        base = V(side*half*.95, 2.05, zf+.32); tip = base+V(side*.26, .0, -.12)
        body.tube([base, tip, tip+V(0, -.42, 0), base+V(0, -.40, 0)], .012, TRIM, BLACK, 5)
        body.pad(tip+V(0, -.20, 0), (.20, .36, .06), .03, TRIM, BLACK, 1); body.pad(tip+V(0, -.20, .032), (.17, .32, .008), .003, METAL, (.45, .5, .55), 1, 1)
        w = np.linspace(0, math.pi, 13); x = side*half
        ring = np.column_stack([np.full(13, x), wheel_r+np.sin(w)*(wheel_r+.14), axles[0]-np.cos(w)*(wheel_r+.14)]); p = np.vstack([ring, ring-[side*.4, 0, 0]])
        body.add(p, np.column_stack([p[:, 0]*0, wheel_r-p[:, 1], axles[0]-p[:, 2]]), [q for i in range(12) for q in ((i, i+1, 13+i), (i+1, 14+i, 13+i))], TRIM, BLACK)
    ys, zs = shell.curve[:, 1], shell.curve[:, 0]; top = np.argmax(ys)
    fs = lambda y: float(np.interp(y, ys[:top+1], shell.s[:top+1]))
    sb = lambda s0, s1, u0, u1: box(s0, u0*U, s1, u1*U)
    L = [dict(shape=sb(fs(1.18), fs(1.30), -2, 2), kind=FIXED, tone=(.66, .36, .02), step=.2),
         dict(shape=rounded(sb(fs(1.56), fs(2.32), -.95, .95), .08), kind=TRIM, tone=BLACK, depth=.005, step=.2)]
    for a, b in ((-.90, -.015), (.015, .90)):
        L.append(dict(shape=rounded(sb(fs(1.61), fs(2.27), a, b), .05), kind=FIXED, tone=(.02, .02, .02), depth=.014, glass=True, step=.2, area=.08))
    g = rounded(sb(fs(.84), fs(1.14), -.52, .52), .03)
    L += [dict(shape=g.buffer(.02), kind=METAL, tone=CHROME, depth=-.01, step=.2), dict(shape=g, kind=TRIM, tone=BLACK, depth=.04, step=.2, wall=(TRIM, DARK))]
    L += [dict(shape=sb(fs(y-.012), fs(y+.012), -.50, .50), kind=METAL, tone=CHROME, depth=.008, step=.3) for y in np.linspace(.88, 1.10, 5)]
    for side in (-1, 1):
        c = (fs(.99), side*.74*U)
        L += [dict(shape=Point(c).buffer(.135, 12), kind=METAL, tone=CHROME, depth=-.014, step=.2),
              dict(shape=Point(c).buffer(.105, 12), kind=HEAD, tone=LAMP, depth=-.004, param=1.0, step=.2, area=.01, uv=lambda q, p, c=c: (q-c)/.105*.5+.5),
              dict(shape=sb(fs(1.33), fs(1.40), *sorted((side*.62, side*.80))), kind=LEFT if side < 0 else RIGHT, tone=AMBER, depth=-.02, step=.2)]
    sheet(body, box(0, -U, S, U), lift, L, dict(kind=PAINT, tone=(1, 1, 1)), step=.18, area=.09, glass=glass)
    shell.shoulder_strip(body, lambda s, z, y, side: (FIXED, (.66, .36, .02), 0.0) if 1.18 < y < 1.30 else (PAINT, (1, 1, 1), 0.0))
    # Bumper, crest board, chassis.
    body.pad((0, .60, zf-.10), (2.2, .24, .14), .04, FIXED, (.60, .60, .56), 0)
    for k in range(6):
        body.box((-.92+k*.37, .60, zf-.172), (.16, .235, .004), FIXED, (.42, .02, .02))
    body.box((0, 2.68, zf+.55), (1.9, .30, .05), ART, WHITE, uv=(.51, .51, .99, .74), turn=-.12)
    for x in (-.42, .42):
        body.box((x, .72, .55), (.09, .20, 6.0), TRIM, DARK)
    for z in (-.6, .9, 2.4):
        body.box((0, .80, z), (2.1, .09, .09), TRIM, DARK)
    body.pad((.78, .62, -.55), (.42, .42, .95), .10, FIXED, (.30, .31, .32), 2)      # fuel tank
    body.pad((-.80, .64, -.60), (.40, .36, .60), .03, TRIM, DARK, 2, 1)             # battery box
    for s in (-1, 1):
        for z in (axles[1]-.62, axles[1]+.62):
            body.box((s*.86, .62, z), (.52, .50, .02), TRIM, BLACK)
        pts = [(s*.86, wheel_r+math.sin(a)*(wheel_r+.10), axles[1]-math.cos(a)*(wheel_r+.10)) for a in np.linspace(.25, 2.89, 10)]
        rows = [[(x+dx, y, z) for x, y, z in pts] for dx in (-.27, .27)]
        body.grid(rows, TRIM, BLACK, out=V(s*.86, wheel_r, axles[1])); body.grid(rows, TRIM, BLACK, out=V(s*.86, 9, axles[1]))
        body.box((s*1.05, .78, .2), (.04, .05, 1.5), METAL, STEEL); body.box((s*1.05, .56, .2), (.04, .05, 1.5), METAL, STEEL)
    # Load bed with ribs, painted sides and tailgate.
    z0, z1, y0, y1 = -1.55, 3.62, .98, 1.72
    body.box((0, y0, (z0+z1)/2), (2.30, .07, z1-z0), FIXED, (.13, .085, .05))
    for s in (-1, 1):
        x = s*1.15
        a, b = (z0, z1) if s < 0 else (z1, z0)
        body.add([(x+s*.022, y0, a), (x+s*.022, y0, b), (x+s*.022, y1, b), (x+s*.022, y1, a)], np.tile([s, 0, 0], (4, 1)), [(0, 1, 2), (0, 2, 3)], ART, WHITE, [(0, .49), (1, .49), (1, .01), (0, .01)])
        body.box((x, (y0+y1)/2, (z0+z1)/2), (.042, y1-y0, z1-z0), FIXED, (.14, .09, .05))
        for k in range(7):
            body.box((x+s*.035, (y0+y1)/2, z0+.04+k*(z1-z0-.08)/6), (.05, y1-y0+.06, .07), FIXED, (.36, .02, .025))
        body.box((x, y1+.02, (z0+z1)/2), (.10, .05, z1-z0+.06), FIXED, (.66, .36, .02))
        for z in (z0+.7, 1.0, z1-.7):
            body.box((x+s*.03, 1.03, z), (.02, .05, .10), RIGHT if s > 0 else LEFT, AMBER)
    body.box((0, (y0+y1)/2+.10, z0), (2.30, y1-y0+.20, .05), FIXED, (.05, .15, .36))
    for y in (y1+.30, y1+.52):
        body.tube([(-1.12, y, z0), (1.12, y, z0)], .025, FIXED, (.66, .36, .02), 5)
    for x in (-1.12, -.4, .4, 1.12):
        body.tube([(x, y1, z0), (x, y1+.52, z0)], .025, FIXED, (.66, .36, .02), 5)
    body.box((0, (y0+y1)/2, z1), (2.34, y1-y0, .045), ART, WHITE, uv=(.005, .51, .495, .99))
    body.box((0, .74, z1-.05), (2.2, .20, .06), TRIM, DARK)
    for s in (-1, 1):
        for k, (kind, tone) in enumerate(((TAIL, RED), (LEFT if s < 0 else RIGHT, AMBER))):
            body.pad((s*(.92-.17*k), .74, z1-.01), (.14, .13, .05), .02, kind, tone, 0)
    plate(body, .74, z1, 1, .44, .14); plate(body, .60, zf-.18, -1, .44, .14)
    # Sand heaped in the bed.
    xs, zz = np.meshgrid(np.linspace(-1.1, 1.1, 9), np.linspace(z0+.05, z1-.05, 15))
    r = np.random.default_rng(8); h = y0+.12+.62*(1-(np.abs(xs)/1.12)**2.2)*(1-(np.abs(zz-(z0+z1)/2)/2.7)**4)+r.random(xs.shape)*.05
    body.grid(np.dstack([xs, h, zz]), FIXED, (.36, .27, .15), out=V(0, -9, 0))
    seat(body, .5, 1.28, zf+1.15, .5); seat(body, -.5, 1.28, zf+1.15, .5); person(body, .5, 1.34, zf+1.15, (.36, .12, .08))
    steering(body, .5, 1.62, zf+.70, .22); body.pad((0, 1.44, zf+.42), (2.0, .20, .36), .05, TRIM, DARK, 0, 1)
    near = wheel(wheel_r, .26, wheel_r*.58, 'truck', (.55, .34, .06)); far = wheel(wheel_r, .26, wheel_r*.58, 'truck', (.55, .34, .06), .4)
    wheels = [(f"wheel_{'front' if i == 0 else 'rear'}{i}_{tag}", (sd*(half-(.18 if i == 0 else .20)), wheel_r, z), near, sd) for i, z in enumerate(axles) for sd, tag in ((-1, 'l'), (1, 'r'))]
    finish(name, body, glass, wheels, far)


def helmet():
    """Full-face helmet: shell with chin bar, sunk visor, gasket, vents and a lining."""
    m = Mesh()
    def lift(a, b):
        # a: angle round the head, 0 at the face; b: from chin (0) to crown (1).
        up = -.62+b*(math.pi/2+.62-.001)
        flat = np.maximum(np.cos(up), 1e-5)**.92; face = np.exp(-(a/.75)**2)
        x = np.sin(a)*flat*.128; z = -np.cos(a)*flat*(.158+.012*face*(up < .1))
        y = np.sin(up)*np.where(up > 0, .150, .176)
        return np.column_stack([x, y+.02, z+.012])
    lift.outward = lambda p: p-[0, 0, .012]
    whole = box(-math.pi, 0, math.pi, 1)
    visor = rounded(Polygon([(-1.05, .30), (1.05, .30), (1.12, .44), (1.0, .60), (-1.0, .60), (-1.12, .44)]), .05)
    L = [dict(shape=visor.buffer(.045), kind=TRIM, tone=BLACK, depth=-.002, step=.12, area=.01),
         dict(shape=visor, kind=METAL, tone=(.06, .07, .08), depth=-.0045, step=.12, area=.01),
         dict(shape=box(-.22, .10, .22, .17), kind=TRIM, tone=BLACK, depth=.005, step=.1, area=.01),
         dict(shape=box(-4, -.01, 4, .025), kind=TRIM, tone=BLACK, depth=-.003, step=.2, area=.02)]
    for s in (-1, 1):
        L.append(dict(shape=rounded(Polygon([(s*1.35, .36), (s*3.0, .52), (s*3.0, .60), (s*1.25, .50)]), .02), kind=FIXED, tone=(.62, .62, .60), step=.15, area=.02))
        L.append(dict(shape=Point(s*1.22, .44).buffer(.06, 8), kind=METAL, tone=STEEL, depth=-.005, area=.01))
        L.append(dict(shape=box(*sorted((s*.10, s*.24)), .74, 1).intersection(box(-1, .74, 1, .80)), kind=TRIM, tone=BLACK, depth=.004, area=.01))
    sheet(m, whole, lift, L, dict(kind=PAINT, tone=(1, 1, 1)), step=.16, area=.022)
    w = np.linspace(-math.pi, math.pi, 25)[:-1]; rim = lift(w, np.zeros(24))
    m.grid([rim, rim*[.72, 1, .72]+[0, .05, 0]], FIXED, (.03, .03, .032), True, V(0, 9, 0))
    m.fan(rim*[.72, 1, .72]+[0, .05, 0], V(0, -1, 0), FIXED, (.02, .02, .02))
    print('helmet', write_glb(OUT/'helmet.glb', [('body', None, [('body', m)])]), 'triangles')


SPECS['truck'] = truck
SPECS['helmet'] = helmet
SPECS['city_bus'] = lambda: bus('city_bus')
SPECS['double_decker'] = lambda: bus('double_decker', 2, 8.7, 1.20, 3.70, .47, (-2.45, 2.10), .82)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    for n in (sys.argv[1:] or SPECS):
        for LITE[0] in ((False,) if n == 'helmet' else (True, False)):
            if isinstance(SPECS[n], dict):
                car(n, SPECS[n])
            else:
                SPECS[n]()
        if n in FARAWAY:
            print('   from afar', sum(len(f) for f in FARAWAY[n].f))
