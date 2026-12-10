#!/usr/bin/env python3
"""Generates the UN & CHIE base player model and starter skins. Stdlib only.

    python3 tools/gen_player_model.py

Writes:
  mods/unchie_player/models/unchie_character.b3d      rigged model WITH elbow and knee joints
  mods/unchie_player/textures/character.png           default skin (64x32, Minecraft 1.0 layout)
  mods/unchie_player/textures/character_*.png         starter skins registered into SkinDB
  mods/unchie_player/meta/character_*.txt             their SkinDB metadata (name, author, license)

Rig (names follow the Minetest Game player model where one exists):
  Body -> Head
       -> Arm_Right  -> Elbow_Right      (Elbow_* bends the forearm)
       -> Arm_Left   -> Elbow_Left
       -> Leg_Right  -> Knee_Right       (Knee_* bends the shin)
       -> Leg_Left   -> Knee_Left
Units: 10 model units = 1 node. Front = +Z, character's right = +X. Every bone's rest rotation is
identity; vertices are in model space, each bound to exactly one bone with weight 1.
Animation frame ranges match player_api/skinsdb: stand 0-79, sit 81-160, walk 168-187,
mine 189-198, walk_mine 200-219.
"""
import math, os, struct, sys, zlib
sys.path.insert(0, os.path.dirname(__file__))
import b3d

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
S = 0.55                      # model units per skin pixel -> 17.6 units (1.76 nodes) tall
TEX_W, TEX_H = 64, 32

# ------------------------------------------------------------------ geometry
# Bone pivots (absolute model space). Rest rotations are identity, so child offset = child - parent.
HIP_Y, KNEE_Y = 6.6, 3.3
SHOULDER_Y, ELBOW_Y, NECK_Y = 12.1, 9.9, 13.2
PIV = {
    'Body': (0, HIP_Y, 0), 'Head': (0, NECK_Y, 0),
    'Arm_Right': (3.3, SHOULDER_Y, 0), 'Arm_Left': (-3.3, SHOULDER_Y, 0),
    'Elbow_Right': (3.3, ELBOW_Y, 0), 'Elbow_Left': (-3.3, ELBOW_Y, 0),
    'Leg_Right': (1.1, HIP_Y, 0), 'Leg_Left': (-1.1, HIP_Y, 0),
    'Knee_Right': (1.1, KNEE_Y, 0), 'Knee_Left': (-1.1, KNEE_Y, 0),
}
PARENT = {'Body': None, 'Head': 'Body', 'Arm_Right': 'Body', 'Arm_Left': 'Body',
          'Elbow_Right': 'Arm_Right', 'Elbow_Left': 'Arm_Left',
          'Leg_Right': 'Body', 'Leg_Left': 'Body',
          'Knee_Right': 'Leg_Right', 'Knee_Left': 'Leg_Left'}
ORDER = list(PIV)

# Skin layout (Minecraft 1.0, 64x32): face -> pixel rect (x0, y0, x1, y1)
def faces(x, y, w, h, d):
    return {'top': (x + d, y, x + d + w, y + d), 'bottom': (x + d + w, y, x + 2*d + w, y + d),
            'right': (x, y + d, x + d, y + d + h), 'front': (x + d, y + d, x + d + w, y + d + h),
            'left': (x + d + w, y + d, x + 2*d + w, y + d + h), 'back': (x + 2*d + w, y + d, x + 2*d + 2*w, y + d + h)}
UV_HEAD = faces(0, 0, 8, 8, 8)
UV_BODY = faces(16, 16, 8, 12, 4)
UV_ARM = faces(40, 16, 4, 12, 4)
UV_LEG = faces(0, 16, 4, 12, 4)

def corners(f, x0, y0, z0, x1, y1, z1):
    """World corners (TL, TR, BR, BL) of a face as seen from outside, and its outward normal."""
    return {
        'front':  ([(x1,y1,z1),(x0,y1,z1),(x0,y0,z1),(x1,y0,z1)], (0,0,1)),
        'back':   ([(x0,y1,z0),(x1,y1,z0),(x1,y0,z0),(x0,y0,z0)], (0,0,-1)),
        'right':  ([(x1,y1,z0),(x1,y1,z1),(x1,y0,z1),(x1,y0,z0)], (1,0,0)),
        'left':   ([(x0,y1,z1),(x0,y1,z0),(x0,y0,z0),(x0,y0,z1)], (-1,0,0)),
        'top':    ([(x1,y1,z0),(x0,y1,z0),(x0,y1,z1),(x1,y1,z1)], (0,1,0)),
        'bottom': ([(x1,y0,z1),(x0,y0,z1),(x0,y0,z0),(x1,y0,z0)], (0,-1,0)),
    }[f]

class Mesh:
    def __init__(self): self.verts = []; self.tris = []; self.bone_of = []
    def box(self, bone, mn, mx, rects, mirror=False):
        """rects: face -> (x0,y0,x1,y1) px. mirror=True flips the image (left limbs)."""
        for f in ('front', 'back', 'right', 'left', 'top', 'bottom'):
            cs, n = corners(f, *mn, *mx)
            src = f
            if mirror and f == 'right': src = 'left'      # outer side of a left limb = inner region, flipped
            elif mirror and f == 'left': src = 'right'
            ux0, uy0, ux1, uy1 = rects[src]
            if mirror: ux0, ux1 = ux1, ux0
            uvs = [(ux0, uy0), (ux1, uy0), (ux1, uy1), (ux0, uy1)]
            base = len(self.verts)
            for c, (u, v) in zip(cs, uvs):
                self.verts.append({'p': c, 'n': n, 'uv': (u / TEX_W, v / TEX_H)}); self.bone_of.append(bone)
            quads = [(0, 1, 2), (0, 2, 3)]
            for a, b, c in quads:
                pa, pb, pc = (self.verts[base + k]['p'] for k in (a, b, c))
                u = [pb[i] - pa[i] for i in range(3)]; w = [pc[i] - pa[i] for i in range(3)]
                cr = (u[1]*w[2]-u[2]*w[1], u[2]*w[0]-u[0]*w[2], u[0]*w[1]-u[1]*w[0])
                if sum(cr[i] * n[i] for i in range(3)) < 0: b, c = c, b   # winding: cross . normal > 0
                self.tris.append((base + a, base + b, base + c))

def limb_rects(full, upper):
    """Split a 12px-tall limb's side faces into upper/lower halves; the cut face reuses the bottom cap."""
    r = dict(full); (_, y0, _, y1) = full['front']; mid = (y0 + y1) // 2
    for f in ('right', 'front', 'left', 'back'):
        a, b, c, d = full[f]
        r[f] = (a, b, c, mid) if upper else (a, mid, c, d)
    if not upper: r['top'] = full['bottom']
    else: r['bottom'] = full['bottom']
    return r

def build_mesh():
    m = Mesh()
    m.box('Head', (-2.2, NECK_Y, -2.2), (2.2, NECK_Y + 4.4, 2.2), UV_HEAD)
    m.box('Body', (-2.2, HIP_Y, -1.1), (2.2, NECK_Y, 1.1), UV_BODY)
    for side, sx, mirror in (('Right', 1, False), ('Left', -1, True)):
        x0, x1 = (2.2, 4.4) if sx > 0 else (-4.4, -2.2)
        m.box('Arm_' + side, (x0, ELBOW_Y, -1.1), (x1, NECK_Y, 1.1), limb_rects(UV_ARM, True), mirror)
        m.box('Elbow_' + side, (x0, HIP_Y, -1.1), (x1, ELBOW_Y, 1.1), limb_rects(UV_ARM, False), mirror)
        x0, x1 = (0.0, 2.2) if sx > 0 else (-2.2, 0.0)
        m.box('Leg_' + side, (x0, KNEE_Y, -1.1), (x1, HIP_Y, 1.1), limb_rects(UV_LEG, True), mirror)
        m.box('Knee_' + side, (x0, 0.0, -1.1), (x1, KNEE_Y, 1.1), limb_rects(UV_LEG, False), mirror)
    return m

# ------------------------------------------------------------------ animation
def qx(deg):
    a = math.radians(deg) / 2; return (math.cos(a), math.sin(a), 0.0, 0.0)   # (w, x, y, z)

IDENT = (1.0, 0.0, 0.0, 0.0)
FRAMES = 220                      # ANIM length; keys exist for frames 0..220 (stored as 1..221)

def pose_at(f):
    """Bone rotations (degrees about X) for animation frame f. +X swings a hanging limb backward."""
    rot = {b: 0.0 for b in ORDER}
    def walk(t, arm=35.0, leg=32.0, arms=True):
        s = math.sin(2 * math.pi * t)
        if arms: rot['Arm_Right'], rot['Arm_Left'] = -arm * s, arm * s
        rot['Leg_Right'], rot['Leg_Left'] = leg * s, -leg * s
    if 81 <= f <= 160:                                  # sit: thighs forward, shins down
        rot['Leg_Right'] = rot['Leg_Left'] = -90.0
        rot['Knee_Right'] = rot['Knee_Left'] = 90.0
        rot['Arm_Right'] = rot['Arm_Left'] = -25.0
    elif 168 <= f <= 187: walk((f - 168) / 20.0)
    elif 189 <= f <= 198:                               # mine: right arm swing
        rot['Arm_Right'] = -50.0 - 40.0 * math.sin(math.pi * (f - 189) / 9.0)
    elif 200 <= f <= 219:                               # walk + mine
        walk((f - 200) / 20.0, arms=False)
        rot['Arm_Right'] = -50.0 - 40.0 * math.sin(math.pi * ((f - 200) % 10) / 9.0)
        rot['Arm_Left'] = 20.0 * math.sin(2 * math.pi * (f - 200) / 20.0)
    return rot

# ------------------------------------------------------------------ b3d writer
def chunk(tag, payload): return tag.encode() + struct.pack('<i', len(payload)) + payload
def cstr(s): return s.encode('latin1') + b'\0'
def fl(*v): return struct.pack('<%df' % len(v), *v)

def node_chunk(name, pos, rot, mesh_payload=b'', bone=None, keys=None, children=(), anim=None):
    body = cstr(name) + fl(*pos) + fl(1, 1, 1) + fl(*rot) + mesh_payload
    if bone is not None:
        body += chunk('BONE', b''.join(struct.pack('<if', i, 1.0) for i in bone))
    if keys:
        body += chunk('KEYS', struct.pack('<i', 7) + b''.join(
            struct.pack('<i', fr) + fl(*p) + fl(1, 1, 1) + fl(*q) for fr, p, q in keys))
    if anim: body += chunk('ANIM', struct.pack('<iif', 0, anim[0], anim[1]))
    body += b''.join(children)
    return chunk('NODE', body)

def build_b3d():
    m = build_mesh()
    vrts = struct.pack('<iii', 1, 1, 2) + b''.join(fl(*v['p'], *v['n'], *v['uv']) for v in m.verts)
    tris = struct.pack('<i', 0) + b''.join(struct.pack('<iii', *t) for t in m.tris)
    mesh = chunk('MESH', struct.pack('<i', -1) + chunk('VRTS', vrts) + chunk('TRIS', tris))
    poses = [pose_at(f) for f in range(FRAMES + 1)]

    def bone_node(b):
        p, par = PIV[b], PARENT[b]
        rel = tuple(p[i] - (PIV[par][i] if par else 0) for i in range(3))
        keys = [(f + 1, rel, qx(poses[f][b]) if poses[f][b] else IDENT) for f in range(FRAMES + 1)]
        idx = [i for i, bb in enumerate(m.bone_of) if bb == b]
        kids = [bone_node(c) for c in ORDER if PARENT[c] == b]
        return node_chunk(b, rel, IDENT, bone=idx, keys=keys, children=kids)

    root = node_chunk('Player', (0, 0, 0), IDENT, mesh_payload=mesh,
                      children=[bone_node('Body')], anim=(FRAMES, 60.0))
    texs = chunk('TEXS', b'')
    brus = chunk('BRUS', struct.pack('<i', 1) + cstr('Skin') + fl(0.8, 0.8, 0.8, 1.0, 0.0)
                 + struct.pack('<iii', 1, 0, -1))
    payload = struct.pack('<i', 1) + texs + brus + root
    return b'BB3D' + struct.pack('<i', len(payload)) + payload

# ------------------------------------------------------------------ self-check
def self_check(data):
    t = b3d.parse(data)
    root = t['nodes'][0]
    n = len(root['verts'])
    assert n == 10 * 4 * 6, n
    for (_, a, b, c) in root['tris']:
        assert 0 <= a < n and 0 <= b < n and 0 <= c < n
        pa, pb, pc = (root['verts'][k]['p'] for k in (a, b, c))
        u = [pb[i]-pa[i] for i in range(3)]; w = [pc[i]-pa[i] for i in range(3)]
        cr = (u[1]*w[2]-u[2]*w[1], u[2]*w[0]-u[0]*w[2], u[0]*w[1]-u[1]*w[0])
        assert sum(cr[i] * root['verts'][a]['n'][i] for i in range(3)) > 0, 'winding'
    for v in root['verts']:
        assert all(0.0 <= x <= 1.0 for x in v['uv'][0]), 'uv range'
    names, bound = [], []
    def walk(nd):
        for ch in nd['children']:
            names.append(ch['name'])
            bound.extend(i for i, _ in ch['bone']); walk(ch)
    walk(root)
    assert sorted(names) == sorted(ORDER), names
    assert sorted(bound) == list(range(n)), 'every vertex is bound to exactly one bone'
    return names

# ------------------------------------------------------------------ skins (PNG, stdlib only)
def png(w, h, px):
    raw = b''.join(b'\0' + b''.join(bytes(px[y][x]) for x in range(w)) for y in range(h))
    def c(tag, d):
        return struct.pack('>I', len(d)) + tag + d + struct.pack('>I', zlib.crc32(tag + d) & 0xffffffff)
    return b'\x89PNG\r\n\x1a\n' + c(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + \
        c(b'IDAT', zlib.compress(raw, 9)) + c(b'IEND', b'')

def make_skin(skin, hair, shirt, pants, shoes=(60, 40, 30, 255)):
    px = [[(0, 0, 0, 0)] * TEX_W for _ in range(TEX_H)]
    def fill(r, col):
        for y in range(r[1], r[3]):
            for x in range(r[0], r[2]): px[y][x] = col
    for f, r in UV_HEAD.items(): fill(r, skin)
    for f in ('top', 'back', 'right', 'left'): fill(UV_HEAD[f], hair)
    fx0, fy0, fx1, fy1 = UV_HEAD['front']
    fill((fx0, fy0, fx1, fy0 + 3), hair)                     # fringe
    for ex in (fx0 + 1, fx1 - 3):                            # eyes
        fill((ex, fy0 + 4, ex + 2, fy0 + 5), (255, 255, 255, 255)); fill((ex + (1 if ex < fx0 + 4 else 0), fy0 + 4, ex + 1 + (1 if ex < fx0 + 4 else 0), fy0 + 5), (40, 60, 160, 255))
    fill((fx0 + 3, fy0 + 6, fx1 - 3, fy0 + 7), (170, 90, 80, 255))   # mouth
    for r in UV_BODY.values(): fill(r, shirt)
    for r in UV_ARM.values(): fill(r, skin)
    for f in ('right', 'front', 'left', 'back'):
        x0, y0, x1, y1 = UV_ARM[f]; fill((x0, y0, x1, y0 + 4), shirt)   # sleeves
    for f in ('top',): fill(UV_ARM[f], shirt)
    for r in UV_LEG.values(): fill(r, pants)
    for f in ('right', 'front', 'left', 'back'):
        x0, y0, x1, y1 = UV_LEG[f]; fill((x0, y1 - 2, x1, y1), shoes)
    fill(UV_LEG['bottom'], shoes)
    return png(TEX_W, TEX_H, px)

SKINS = [  # name, skin, hair, shirt, pants
    ('character_1', (232, 190, 160, 255), (70, 45, 25, 255), (200, 50, 50, 255), (50, 60, 110, 255)),
    ('character_2', (198, 140, 100, 255), (20, 20, 20, 255), (60, 130, 200, 255), (60, 60, 60, 255)),
    ('character_3', (140, 95, 65, 255), (30, 25, 20, 255), (240, 200, 60, 255), (40, 90, 60, 255)),
    ('character_4', (245, 214, 190, 255), (200, 160, 60, 255), (90, 170, 90, 255), (110, 70, 40, 255)),
    ('character_5', (110, 70, 50, 255), (15, 15, 15, 255), (160, 90, 200, 255), (30, 30, 50, 255)),
    ('character_6', (222, 170, 140, 255), (150, 50, 30, 255), (240, 240, 240, 255), (30, 30, 30, 255)),
]
SKIN_NAMES = ['Crimson', 'Skyline', 'Sunrise', 'Meadow', 'Violet', 'Snowfield']

def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f: f.write(data)

def main():
    mod = os.path.join(ROOT, 'mods', 'unchie_player')
    data = build_b3d(); self_check(data)
    write(os.path.join(mod, 'models', 'unchie_character.b3d'), data)
    d = SKINS[0]
    write(os.path.join(mod, 'textures', 'character.png'), make_skin(*d[1:]))
    for (key, *cols), nice in zip(SKINS, SKIN_NAMES):
        write(os.path.join(mod, 'textures', key + '.png'), make_skin(*cols))
        write(os.path.join(mod, 'meta', key + '.txt'),
              (nice + '\nUN & CHIE\nMIT\n').encode())
    print('ok:', len(data), 'bytes model;', len(SKINS), 'skins')

if __name__ == '__main__':
    main()
