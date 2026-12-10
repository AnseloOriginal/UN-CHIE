"""Minimal reader/writer helpers for the Blitz3D (.b3d) format used by Luanti models.
Reader is used by tools/gen_player_model.py's self-check and for inspecting reference models."""
import struct

class R:
    def __init__(s, b): s.b = b; s.p = 0
    def i(s): v = struct.unpack_from('<i', s.b, s.p)[0]; s.p += 4; return v
    def f(s): v = struct.unpack_from('<f', s.b, s.p)[0]; s.p += 4; return v
    def str(s):
        e = s.b.index(b'\0', s.p); v = s.b[s.p:e].decode('latin1'); s.p = e + 1; return v

def parse(data):
    """Returns a tree: dict(tag, ...). Only the chunks Luanti models use."""
    r = R(data)
    assert data[:4] == b'BB3D'
    r.p = 4; length = r.i(); version = r.i()
    out = {'version': version, 'texs': [], 'brushes': [], 'nodes': []}
    end = 8 + length
    while r.p < end:
        tag = data[r.p:r.p+4].decode(); r.p += 4; ln = r.i(); cend = r.p + ln
        if tag == 'TEXS':
            while r.p < cend:
                out['texs'].append((r.str(), [r.i(), r.i()] + [r.f() for _ in range(5)]))
        elif tag == 'BRUS':
            n = r.i()
            while r.p < cend:
                name = r.str(); col = [r.f() for _ in range(5)]; blend = r.i(); fx = r.i()
                out['brushes'].append((name, col, blend, fx, [r.i() for _ in range(n)]))
        elif tag == 'NODE':
            out['nodes'].append(_node(r, cend))
        r.p = cend
    return out

def _node(r, end):
    n = {'name': r.str(), 'pos': [r.f() for _ in range(3)], 'scale': [r.f() for _ in range(3)],
         'rot': [r.f() for _ in range(4)], 'children': [], 'verts': [], 'tris': [], 'bone': [], 'keys': [], 'anim': None}
    d = r.b
    while r.p < end:
        tag = d[r.p:r.p+4].decode(); r.p += 4; ln = r.i(); cend = r.p + ln
        if tag == 'MESH':
            n['brush'] = r.i()
            while r.p < cend:
                t2 = d[r.p:r.p+4].decode(); r.p += 4; l2 = r.i(); c2 = r.p + l2
                if t2 == 'VRTS':
                    flags = r.i(); nsets = r.i(); size = r.i()
                    while r.p < c2:
                        v = {'p': [r.f() for _ in range(3)]}
                        if flags & 1: v['n'] = [r.f() for _ in range(3)]
                        if flags & 2: v['c'] = [r.f() for _ in range(4)]
                        v['uv'] = [[r.f() for _ in range(size)] for _ in range(nsets)]
                        n['verts'].append(v)
                elif t2 == 'TRIS':
                    bid = r.i()
                    while r.p < c2: n['tris'].append((bid, r.i(), r.i(), r.i()))
                r.p = c2
        elif tag == 'BONE':
            while r.p < cend: n['bone'].append((r.i(), r.f()))
        elif tag == 'KEYS':
            flags = r.i()
            while r.p < cend:
                k = {'frame': r.i()}
                if flags & 1: k['pos'] = [r.f() for _ in range(3)]
                if flags & 2: k['scale'] = [r.f() for _ in range(3)]
                if flags & 4: k['rot'] = [r.f() for _ in range(4)]
                n['keys'].append(k)
        elif tag == 'ANIM':
            n['anim'] = (r.i(), r.i(), r.f())
        elif tag == 'NODE':
            n['children'].append(_node(r, cend))
        r.p = cend
    return n

def dump(n, depth=0):
    ind = '  ' * depth
    print(f"{ind}{n['name']} pos={[round(x,2) for x in n['pos']]} rot={[round(x,2) for x in n['rot']]} "
          f"verts={len(n['verts'])} tris={len(n['tris'])} bone={len(n['bone'])} keys={len(n['keys'])} anim={n['anim']}")
    for c in n['children']: dump(c, depth + 1)

if __name__ == '__main__':
    import sys
    t = parse(open(sys.argv[1], 'rb').read())
    print('texs', t['texs']); print('brushes', [(b[0], b[4]) for b in t['brushes']])
    for n in t['nodes']: dump(n)
