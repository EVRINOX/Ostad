"""Shared modelling helpers for tools/build_vehicles.py: curved sheets with real cut-outs, wheels and a GLB writer.

A body is one closed curve seen from the side (nose, bonnet, roof, tail). A top sheet runs along it, two side
sheets close it, and a rounded shoulder joins them. Windows, lamps, grilles and shut lines are polygons cut
into those sheets, set in or out by a few millimetres, so edges stay crisp and catch real light.
Metres, ground at y=0, forward -Z, right +X. Needs numpy, shapely and triangle at build time only.
"""
import json
import math
import struct
import numpy as np
import triangle
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import unary_union

# What the shader does with a surface; kept in the second UV channel.
PAINT, FIXED, TRIM, METAL, TYRE, HEAD, TAIL, LEFT, RIGHT, SKIN, ART, PANE = range(12)
BLACK, DARK, GREY, WHITE = (.018, .019, .021), (.045, .047, .05), (.22, .23, .24), (.80, .80, .78)
CHROME, STEEL = (.72, .74, .76), (.36, .37, .39)
V = lambda *a: np.array(a, float)
# While set, everything is modelled for distant views: same shape and colours, a tenth of the triangles.
LITE = [False]


class Mesh:
    def __init__(self):
        self.p, self.n, self.t, self.k, self.c, self.f, self.size = [], [], [], [], [], [], 0

    def add(self, p, n, f, kind=FIXED, tone=WHITE, uv=None, param=0.0):
        p, n = np.asarray(p, float).reshape(-1, 3), np.asarray(n, float).reshape(-1, 3)
        f = np.asarray(f, int).reshape(-1, 3)
        if not len(f):
            return
        # Wind every face to agree with its normals.
        a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
        g = np.cross(b-a, c-a)
        keep = np.linalg.norm(g, axis=1) > 1e-10
        f, g = f[keep], g[keep]
        flip = np.einsum('ij,ij->i', g, n[f].mean(1)) < 0
        f[flip] = f[flip][:, ::-1]
        m = len(p)
        self.p.append(p); self.n.append(n/np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9))
        self.t.append(np.zeros((m, 2)) if uv is None else np.asarray(uv, float).reshape(-1, 2))
        self.k.append(np.tile([kind, param], (m, 1)))
        self.c.append(np.tile(tone, (m, 1)) if np.ndim(tone) == 1 else np.asarray(tone, float))
        self.f.append(f+self.size); self.size += m

    def grid(self, pts, kind=FIXED, tone=WHITE, close=False, out=None, uv=None, param=0.0):
        """Rows x columns of points as a smooth surface; out is a point the normals face away from."""
        pts = np.asarray(pts, float); r, c = pts.shape[:2]
        du = np.roll(pts, -1, 1)-np.roll(pts, 1, 1) if close else np.gradient(pts, axis=1)
        n = np.cross(du, np.gradient(pts, axis=0)).reshape(-1, 3)
        if out is not None:
            n[np.einsum('ij,ij->i', n, pts.reshape(-1, 3)-out) < 0] *= -1
        f = [(i*c+j, i*c+(j+1) % c, (i+1)*c+j, i*c+(j+1) % c, (i+1)*c+(j+1) % c, (i+1)*c+j) for i in range(r-1) for j in range(c if close else c-1)]
        self.add(pts, n, f, kind, tone, uv, param)

    def box(self, centre, size, kind=FIXED, tone=WHITE, uv=None, param=0.0, turn=0.0):
        """turn: pitch about x in radians. uv: rectangle put on the -Z and +Z faces."""
        c, h = np.asarray(centre, float), np.asarray(size, float)/2
        ca, sa = math.cos(turn), math.sin(turn)
        rot = np.array([[1, 0, 0], [0, ca, -sa], [0, sa, ca]])
        for axis in range(3):
            for s in (1, -1):
                e, g = (axis+1) % 3, (axis+2) % 3
                q = np.zeros((4, 3))
                q[:, axis] = s*h[axis]; q[:, e] = h[e]*np.array([-1, 1, 1, -1]); q[:, g] = h[g]*np.array([-1, -1, 1, 1])
                n = np.zeros(3); n[axis] = s
                t = None
                if uv is not None and axis == 2:
                    # As read by someone facing that side.
                    u = (q[:, 0]*s/h[0]+1)/2; v = (1-q[:, 1]/h[1])/2
                    t = np.column_stack([uv[0]+(uv[2]-uv[0])*u, uv[1]+(uv[3]-uv[1])*v])
                self.add(q@rot.T+c, np.tile(rot@n, (4, 1)), [(0, 1, 2), (0, 2, 3)], kind, tone, t, param)

    def pad(self, centre, size, radius, kind=FIXED, tone=WHITE, axis=0, steps=2, param=0.0):
        """A box with rounded edges: cushions, mirrors, tanks. axis runs through its length."""
        if LITE[0]:
            return self.box(centre, size, kind, tone, param=param) if max(size) > .15 else None
        c, h = np.asarray(centre, float), np.asarray(size, float)/2
        a, b = (axis+1) % 3, (axis+2) % 3
        radius = min(radius, h[a]*.99, h[b]*.99, h[axis]*.99)
        rows = []
        lengths = [(-1, t) for t in np.linspace(0, 1, steps+1)]+[(1, t) for t in np.linspace(1, 0, steps+1)]
        for side, t in lengths:
            shrink = radius*(1-math.sin(t*math.pi/2)); x = side*(h[axis]-radius*(1-math.cos(t*math.pi/2)))
            row = []
            for q in range(4):
                sx, sy = ((1, 1), (-1, 1), (-1, -1), (1, -1))[q]
                for k in range(steps+1):
                    w = (q+k/steps)*math.pi/2
                    p = np.zeros(3); p[axis] = x
                    p[a] = sx*(h[a]-radius)+math.cos(w)*max(radius-shrink, 1e-4); p[b] = sy*(h[b]-radius)+math.sin(w)*max(radius-shrink, 1e-4)
                    row.append(p+c)
            rows.append(row)
        self.grid(rows, kind, tone, True, c, param=param)
        for row, s in ((rows[0], -1), (rows[-1], 1)):
            n = np.zeros(3); n[axis] = s
            self.fan(row, n, kind, tone, param)

    def fan(self, rim, n, kind=FIXED, tone=WHITE, param=0.0, uv=None):
        rim = np.asarray(rim, float); m = len(rim)
        p = np.vstack([rim.mean(0), rim])
        self.add(p, np.tile(n, (m+1, 1)), [(0, 1+i, 1+(i+1) % m) for i in range(m)], kind, tone, uv, param)

    def tube(self, path, radius, kind=FIXED, tone=WHITE, sides=6):
        if LITE[0]:
            return
        path = np.asarray(path, float); rows = []; ref = None
        for i, p in enumerate(path):
            d = path[min(i+1, len(path)-1)]-path[max(i-1, 0)]; d /= np.linalg.norm(d)
            if ref is None:
                ref = np.cross(d, V(0, 1, 0) if abs(d[1]) < .9 else V(1, 0, 0))
            a = ref-d*ref.dot(d); a /= np.linalg.norm(a); ref = a; b = np.cross(d, a)
            w = np.arange(sides)*math.tau/sides
            rows.append(p+(np.outer(np.cos(w), a)+np.outer(np.sin(w), b))*radius)
        rows = np.array(rows)
        n = (rows-path[:, None]).reshape(-1, 3)
        c = sides
        f = [(i*c+j, i*c+(j+1) % c, (i+1)*c+j, i*c+(j+1) % c, (i+1)*c+(j+1) % c, (i+1)*c+j) for i in range(len(path)-1) for j in range(c)]
        self.add(rows, n, f, kind, tone)
        self.fan(rows[0], path[0]-path[1], kind, tone); self.fan(rows[-1], path[-1]-path[-2], kind, tone)

    def lathe(self, profile, centre=(0, 0, 0), ring=28, kind=FIXED, tone=WHITE, side=1, face='x'):
        """Profile of (x, radius) turned about the x axis. face: 'x' looks along +x, 'out' away from the profile's middle, 'in' at the axle."""
        w = np.arange(ring)*math.tau/ring
        rows = [[(x*side+centre[0], math.cos(a)*r+centre[1], math.sin(a)*r+centre[2]) for a in w] for x, r in profile]
        pts = np.array(rows, float)
        pr = np.array(profile, float); d = np.gradient(pr, axis=0)
        n2 = np.column_stack([-d[:, 1], d[:, 0]])
        middle = (pr.min(0)+pr.max(0))/2
        want = {'x': n2[:, 0], 'out': ((pr-middle)*n2).sum(1), 'in': -n2[:, 1]}[face]
        if want.sum() < 0:
            n2 = -n2
        n = np.array([[(n2[i, 0]*side, math.cos(a)*n2[i, 1], math.sin(a)*n2[i, 1]) for a in w] for i in range(len(pr))])
        c = ring
        f = [(i*c+j, i*c+(j+1) % c, (i+1)*c+j, i*c+(j+1) % c, (i+1)*c+(j+1) % c, (i+1)*c+j) for i in range(len(pr)-1) for j in range(c)]
        self.add(pts, n.reshape(-1, 3), f, kind, tone)

    def arrays(self):
        return [np.vstack(x) for x in (self.p, self.n, self.t, self.k, self.c, self.f)]


# ---- curves and sheets ----------------------------------------------------------------------
def smooth(points, step=.05):
    """Curve through (a, b[, 'sharp']) points; sharp ones keep their corner."""
    pts = [np.array(p[:2], float) for p in points]; hard = [len(p) > 2 for p in points]
    out, marks = [pts[0]], [0]
    for i in range(len(pts)-1):
        p1, p2 = pts[i], pts[i+1]
        chord = np.linalg.norm(p2-p1)
        def slope(j):
            if j == 0 or j == len(pts)-1 or hard[j]:
                return None
            a, b = np.linalg.norm(pts[j]-pts[j-1]), np.linalg.norm(pts[j+1]-pts[j])
            t = (pts[j]-pts[j-1])/a*b/(a+b)+(pts[j+1]-pts[j])/b*a/(a+b)
            return t
        m1, m2 = slope(i), slope(i+1)
        straight = (p2-p1)/chord
        m1 = straight if m1 is None else m1; m2 = straight if m2 is None else m2
        # A short bend must not throw the long panel after it into a hump.
        c1 = min(chord, 1.2*np.linalg.norm(p1-pts[i-1])) if i else chord
        c2 = min(chord, 1.2*np.linalg.norm(pts[i+2]-p2)) if i+2 < len(pts) else chord
        n = max(1, math.ceil(chord/step))
        for k in range(1, n+1):
            t = k/n
            out.append((2*t**3-3*t**2+1)*p1+(t**3-2*t**2+t)*m1*c1+(-2*t**3+3*t**2)*p2+(t**3-t**2)*m2*c2)
        marks.append(len(out)-1)
    return np.array(out), marks


def dense(poly, step):
    """Polygon rings with no edge longer than step."""
    def ring(r):
        q = np.array(r.coords)[:-1]; out = []
        for i in range(len(q)):
            a, b = q[i], q[(i+1) % len(q)]; n = max(1, math.ceil(np.linalg.norm(b-a)/step-1e-6))
            out += [a+(b-a)*k/n for k in range(n)]
        return np.array(out)
    return [ring(poly.exterior)]+[ring(h) for h in poly.interiors]


def pieces(shape):
    if shape.is_empty:
        return []
    return [g for g in (shape.geoms if hasattr(shape, 'geoms') else [shape]) if isinstance(g, Polygon) and g.area > 1e-6]


def sheet(mesh, outline, lift, layers, base, step=.09, area=.02, glass=None, coarse=None):
    """Triangulate outline, minus its cut-outs, and lift it into space.

    lift(a, b) -> points; layers: dicts(shape, kind, tone, depth, uv, param, glass), later ones on top.
    """
    e = 1e-3
    if LITE[0]:
        flat = []
        for q in layers:
            shape = q['shape'].buffer(-.013).buffer(.013).simplify(.012)
            if shape.is_empty or shape.area < .006 and q['kind'] not in (LEFT, RIGHT, TAIL, HEAD):
                continue
            q = dict(q, shape=shape, depth=0.0 if abs(q.get('depth', 0)) < .2 else q['depth'], step=.6, area=1.0)
            if q.pop('glass', None):
                q.update(kind=PANE, tone=(.012, .016, .018))
            flat.append(q)
        layers, base, step, area = flat, dict(base, step=.45, area=.5), .45, .5
    def surface(q):
        p = lift(q[:, 0], q[:, 1])
        n = np.cross(lift(q[:, 0]+e, q[:, 1])-lift(q[:, 0]-e, q[:, 1]), lift(q[:, 0], q[:, 1]+e)-lift(q[:, 0], q[:, 1]-e))
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        return p, n
    middle = np.array([outline.representative_point().coords[0]])
    away = lift.outward if hasattr(lift, 'outward') else None
    rest = outline
    todo = []
    for layer in reversed(layers):
        shape = layer['shape'].intersection(rest)
        rest = rest.difference(layer['shape'])
        todo.append((shape, layer))
    todo.append((rest, base))
    for shape, layer in todo:
        for part in pieces(shape.buffer(0)):
            part = part.simplify(.0006)
            rings = dense(part, layer.get('step', step))
            pts, seg, holes = [], [], []
            for r in rings:
                k = len(pts); pts += list(r); seg += [(k+i, k+(i+1) % len(r)) for i in range(len(r))]
            for h in part.interiors:
                holes.append(Polygon(h).representative_point().coords[0])
            data = dict(vertices=np.array(pts), segments=np.array(seg))
            if holes:
                data['holes'] = np.array(holes)
            mesh2 = triangle.triangulate(data, 'pYYa%.5f' % layer.get('area', area))
            if 'triangles' not in mesh2:
                continue
            q = mesh2['vertices']; p, n = surface(q)
            if away is not None:
                sign = np.sign(np.einsum('ij,ij->i', n, away(p))); sign[sign == 0] = 1; n *= sign[:, None]
            depth = layer.get('depth', 0.0)
            target = glass if layer.get('glass') and glass is not None else mesh
            uv = layer['uv'](q, p) if 'uv' in layer else None
            target.add(p-n*depth, n, mesh2['triangles'], layer['kind'], layer['tone'], uv, layer.get('param', 0.0))
            if abs(depth) > .0015:
                # Side walls of the recess (or raised rim).
                for r in rings:
                    p, n = surface(r)
                    if away is not None:
                        sign = np.sign(np.einsum('ij,ij->i', n, away(p))); sign[sign == 0] = 1; n *= sign[:, None]
                    side = np.cross(n, np.roll(p, -1, 0)-np.roll(p, 1, 0))
                    m = len(r); wall = layer.get('wall', (TRIM, BLACK))
                    f = [(i, (i+1) % m, m+i, (i+1) % m, m+(i+1) % m, m+i) for i in range(m)]
                    # Seen from both sides, the cheap way.
                    if layer.get('both'):
                        mesh.add(np.vstack([p, p-n*depth]), np.vstack([-side, -side]), f, *wall)
                    mesh.add(np.vstack([p, p-n*depth]), np.vstack([side, side]), f, *wall)


class Shell:
    """The body: profile points front to back, half width across height and length."""
    def __init__(self, profile, width, crown, bow, shoulder=.05, step=.05):
        self.curve, self.marks = smooth(profile, step*(3 if LITE[0] else 1))
        self.width, self.crown, self.bow, self.r = width, crown, bow, shoulder
        d = np.gradient(self.curve, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
        self.inward = np.column_stack([d[:, 1], -d[:, 0]])
        # The body lies on the right of the direction of travel (nose at -z, going up and over).
        if ((self.curve+self.inward*.05)-self.curve.mean(0)).dot([0, 0]) is None:
            pass
        test = Polygon(self.curve)
        if not test.contains(Point(self.curve[len(self.curve)//2]+self.inward[len(self.curve)//2]*.05)):
            self.inward *= -1
        self.s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.curve, axis=0), axis=1))])
        self.edge = self.curve+self.inward*shoulder
        self.top_x = width(self.edge[:, 0], self.edge[:, 1])-shoulder
        self.length = self.s[-1]

    def at(self, mark, offset=0.0):
        return self.s[self.marks[mark]]+offset

    def side_outline(self, floor):
        a = np.vstack([self.edge, [self.edge[-1, 0], floor], [self.edge[0, 0], floor]])
        return Polygon(a).buffer(0)

    def side_lift(self, side):
        def lift(z, y):
            return np.column_stack([side*self.width(z, y), y, z])
        lift.outward = lambda p: np.tile([side, 0, 0], (len(p), 1))
        return lift

    def top_lift(self):
        def lift(s, u):
            z, y = np.interp(s, self.s, self.curve[:, 0]), np.interp(s, self.s, self.curve[:, 1])
            x = np.interp(s, self.s, self.top_x)
            # u runs over the half width at the widest place so shapes keep their size.
            t = u/self.span
            arch = 1-t*t
            return np.column_stack([t*x, y+self.crown(s, z, y)*arch, z+self.bow(s, z, y)*arch])
        z0, z1 = self.curve[:, 0].min(), self.curve[:, 0].max(); rim = min(.25, (z1-z0)*.12)
        lift.outward = lambda p: np.column_stack([p[:, 0]*0, np.interp(p[:, 2], [z0, z0+rim, z1-rim, z1], [.15, 1, 1, .15]), np.interp(p[:, 2], [z0, (z0+z1)/2, z1], [-1, 0, 1])])
        return lift

    span = 1.0

    def shoulder_strip(self, mesh, style, uv=None):
        """Quarter-round joint between top and sides. style(s, z, y) -> (kind, tone, param)."""
        steps = 2 if LITE[0] else 4
        for side in (-1, 1):
            rows, normals = [], []
            for i in range(len(self.s)):
                c = V(side*self.top_x[i], self.edge[i, 1], self.edge[i, 0])
                out = V(0, -self.inward[i, 1], -self.inward[i, 0]); x = V(side, 0, 0)
                w = np.linspace(0, math.pi/2, steps)
                n = np.outer(np.cos(w), x)+np.outer(np.sin(w), out)
                rows.append(c+n*self.r); normals.append(n)
            for i in range(len(rows)-1):
                p = np.vstack([rows[i], rows[i+1]]); n = np.vstack([normals[i], normals[i+1]])
                z, y = (self.curve[i]+self.curve[i+1])/2
                kind, tone, param = style((self.s[i]+self.s[i+1])/2, z, y, side)
                f = [(j, j+1, steps+j, j+1, steps+j+1, steps+j) for j in range(steps-1)]
                mesh.add(p, n, f, kind, tone, uv(p) if uv else None, param)


# ---- wheels ---------------------------------------------------------------------------------
def wheel(radius, wide, rim, style='alloy', tone=CHROME, detail=1.0):
    """One wheel about the origin, outer face towards +x."""
    m = Mesh(); h = wide/2; ring = max(12, int(24*detail)); wall = radius-rim
    tyre = [(-h*.72, rim), (-h*.98, rim+wall*.4), (-h*.80, radius*.975), (-h*.5, radius), (h*.5, radius), (h*.80, radius*.975), (h*.96, rim+wall*.62), (h*.98, rim+wall*.35), (h*.80, rim+.002)]
    m.lathe(tyre, ring=ring, kind=TYRE, tone=(.022, .022, .024), face='out')
    if detail < .6:
        m.lathe([(h*.5, 0.001), (h*.55, rim*.55), (h*.72, rim)], ring=ring, kind=METAL, tone=np.array(tone)*.8)
        return m
    m.lathe([(h*.80, rim+.006), (h*.86, rim-.002), (h*.80, rim-.016), (h*.30, rim-.03), (-h*.1, rim-.03)], ring=ring, kind=METAL, tone=tone, face='in')
    # Dark drum and disc behind the spokes.
    m.lathe([(h*.05, .001), (h*.05, rim*.80)], ring=ring, kind=METAL, tone=(.10, .10, .105))
    m.lathe([(h*.02, rim*.80), (h*.02, rim-.02)], ring=ring, kind=TRIM, tone=BLACK)
    m.lathe([(h*.72, .001), (h*.72, rim*.14), (h*.62, rim*.20)], ring=12, kind=METAL, tone=np.array(tone)*.9)
    if style == 'alloy':
        for k in range(10):
            a = k//2*math.tau/5+(-.17 if k % 2 else .17)
            inner, outer = a*1.0, a
            r = np.linspace(rim*.13, rim-.02, 5)
            rows = []
            for i, q in enumerate(r):
                w = np.interp(i, [0, 4], [.10, .055])*rim
                x = h*np.interp(i, [0, 2, 4], [.64, .60, .74])
                d = V(0, math.cos(inner), math.sin(inner)); e = V(0, -math.sin(inner), math.cos(inner))
                rows.append([d*q-e*w+V(x-.03, 0, 0), d*q-e*w*.7+V(x, 0, 0), d*q+e*w*.7+V(x, 0, 0), d*q+e*w+V(x-.03, 0, 0)])
            rows = np.array(rows)
            for j in range(3):
                m.grid(rows[:, j:j+2], METAL, tone, out=V(-1, 0, 0) if j == 1 else rows.reshape(-1, 3).mean(0))
        nuts, at = 5, .085
    else:
        # Pressed steel: dished centre with hand holes, bulging hub.
        dish = [(h*.40, .001), (h*.45, rim*.30), (h*.55, rim*.42), (h*.42, rim*.62), (h*.40, rim*.74), (h*.52, rim*.90), (h*.55, rim-.018)]
        m.lathe(dish, ring=ring, kind=METAL, tone=tone)
        holes = 8 if style == 'truck' else 6
        for k in range(holes):
            a = k*math.tau/holes; q = rim*.70
            d = V(0, math.cos(a), math.sin(a)); e = V(0, -math.sin(a), math.cos(a))
            rimp = [V(h*.43, 0, 0)+d*(q+math.cos(b)*rim*.085)+e*math.sin(b)*rim*.13 for b in np.arange(10)*math.tau/10]
            m.fan(rimp, V(1, 0, 0), TRIM, BLACK)
        if style == 'truck':
            m.lathe([(h*1.02, .001), (h*1.0, rim*.13), (h*.92, rim*.20), (h*.50, rim*.22)], ring=14, kind=METAL, tone=np.array(tone)*.75)
        nuts, at = (8, .33) if style == 'truck' else (5, .24)
    for k in range(nuts):
        a = k*math.tau/nuts+.3; q = rim*at if style != 'alloy' else rim*.10
        c = V(0, math.cos(a)*q, math.sin(a)*q); x = h*(.60 if style == 'truck' else (.74 if style == 'alloy' else .52))
        m.tube([c+V(x-.012, 0, 0), c+V(x+.012, 0, 0)], .010 if style != 'truck' else .016, METAL, STEEL, 6)
    return m


def merged(meshes):
    """[(Mesh, side, offset)] -> one Mesh; side -1 mirrors left to right."""
    out = Mesh()
    for m, side, at in meshes:
        p, n, t, k, c, f = m.arrays()
        p, n = p*[side, 1, 1]+at, n*[side, 1, 1]
        out.p.append(p); out.n.append(n); out.t.append(t); out.k.append(k); out.c.append(c)
        out.f.append((f[:, ::-1] if side < 0 else f)+out.size); out.size += len(p)
    return out


def write_glb(path, nodes, extras=None):
    """nodes: (name, translation or None, [(material name, Mesh)])."""
    blob, views, access, meshes, out, names = bytearray(), [], [], [], [], []
    def store(a, kind, comp, target):
        while len(blob) % 4:
            blob.append(0)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=a.nbytes, target=target)); blob.extend(a.tobytes())
        item = dict(bufferView=len(views)-1, componentType=comp, count=len(a) if kind != 'SCALAR' else a.size, type=kind)
        if kind == 'VEC3' and comp == 5126:
            item.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        access.append(item); return len(access)-1
    total = 0
    for name, at, parts in nodes:
        prims = []
        for material, m in parts:
            if not m.size:
                continue
            p, n, t, k, c, f = m.arrays()
            # Weld identical corners.
            key = np.round(np.hstack([p*2e4, n*200, t*8192, k*1000, c*255])).astype(np.int64)
            _u, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
            f = back.reshape(-1)[f]; p, n, t, k, c = p[first], n[first], t[first], k[first], c[first]
            f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]; total += len(f)
            if material not in names:
                names.append(material)
            rgba = np.column_stack([np.clip(c, 0, 1), np.ones(len(c))]).astype('<f4')
            prims.append(dict(material=names.index(material), indices=store(f.astype('<u4').reshape(-1), 'SCALAR', 5125, 34963), attributes=dict(
                POSITION=store(p.astype('<f4'), 'VEC3', 5126, 34962), NORMAL=store(n.astype('<f4'), 'VEC3', 5126, 34962),
                TEXCOORD_0=store(t.astype('<f4'), 'VEC2', 5126, 34962), TEXCOORD_1=store(k.astype('<f4'), 'VEC2', 5126, 34962), COLOR_0=store(rgba, 'VEC4', 5126, 34962))))
        meshes.append(dict(name=name, primitives=prims))
        node = dict(name=name, mesh=len(meshes)-1)
        if at is not None:
            node['translation'] = [float(v) for v in at]
        out.append(node)
    doc = dict(asset=dict(version='2.0', generator='OSTAD tools/build_vehicles.py'), scene=0, scenes=[dict(nodes=list(range(len(out))))], nodes=out, meshes=meshes,
               materials=[dict(name=n, doubleSided=False) for n in names], accessors=access, bufferViews=views, buffers=[dict(byteLength=len(blob))])
    while len(blob) % 4:
        blob.append(0)
    text = json.dumps(doc, separators=(',', ':')).encode(); text += b' '*(-len(text) % 4)
    path.write_bytes(struct.pack('<4sII', b'glTF', 2, 28+len(text)+len(blob))+struct.pack('<I4s', len(text), b'JSON')+text+struct.pack('<I4s', len(blob), b'BIN\0')+blob)
    return total
