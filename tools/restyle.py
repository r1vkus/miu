# Restyles the VRoid base model into "Iskra" (Claude-like palette): repaints textures with masks computed from
# the 3D mesh (where a pixel lies on the body), then writes a new .vrm. Base model: VRM1_Constraint_Twist_Sample
# (c) pixiv Inc., VRM Public License 1.0: modification + redistribution + commercial use allowed, credit unnecessary.
# usage: python tools/restyle.py <in.vrm> <out.vrm>
import io, json, struct, sys, colorsys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC, DST = sys.argv[1], sys.argv[2]

# ------------------------------------------------------------------ glb io
raw = open(SRC, 'rb').read()
jl = struct.unpack('<I', raw[12:16])[0]
J = json.loads(raw[20:20 + jl])
binstart = 20 + jl + 8
BIN = raw[binstart:binstart + struct.unpack('<I', raw[20 + jl:24 + jl])[0]]

def view_bytes(i):
    bv = J['bufferViews'][i]; o = bv.get('byteOffset', 0)
    return BIN[o:o + bv['byteLength']]

CT = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def acc(i):
    a = J['accessors'][i]; bv = J['bufferViews'][a['bufferView']]
    dt = np.dtype(CT[a['componentType']]); n = NC[a['type']]
    o = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', dt.itemsize * n)
    buf = np.frombuffer(BIN, dtype=np.uint8, count=stride * (a['count'] - 1) + dt.itemsize * n, offset=o)
    out = np.lib.stride_tricks.as_strided(buf, shape=(a['count'], dt.itemsize * n), strides=(stride, 1)).copy()
    return out.view(dt).reshape(a['count'], n)

images = {}
def img(i):
    if i not in images:
        images[i] = Image.open(io.BytesIO(view_bytes(J['images'][i]['bufferView']))).convert('RGB')
    return images[i]

def tex_of(mat_name):
    for m in J['materials']:
        if m['name'] == mat_name:
            return J['textures'][m['pbrMetallicRoughness']['baseColorTexture']['index']]['source']
    raise KeyError(mat_name)

def prims_of(mat_name):
    mi = [i for i, m in enumerate(J['materials']) if m['name'] == mat_name][0]
    out = []
    for mesh in J['meshes']:
        for p in mesh['primitives']:
            if p['material'] == mi:
                out.append((acc(p['attributes']['POSITION']), acc(p['attributes']['TEXCOORD_0']),
                            acc(p['attributes']['NORMAL']), acc(p['indices']).reshape(-1, 3)))
    return out

# node global positions (for eyes / bones)
def node_globals():
    G = {}
    def mat(n):
        M = np.eye(4)
        if 'matrix' in n: return np.array(n['matrix']).reshape(4, 4).T
        t = n.get('translation', [0, 0, 0]); r = n.get('rotation', [0, 0, 0, 1]); s = n.get('scale', [1, 1, 1])
        x, y, z, w = r
        R = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
        M[:3, :3] = R * np.array(s); M[:3, 3] = t
        return M
    def walk(i, P):
        M = P @ mat(J['nodes'][i]); G[J['nodes'][i].get('name', str(i))] = M
        for c in J['nodes'][i].get('children', []): walk(c, M)
    for r in J['scenes'][J.get('scene', 0)]['nodes']: walk(r, np.eye(4))
    return G
NG = node_globals()
def bone(n): return NG[n][:3, 3]

# ------------------------------------------------------------------ rasterizer: per-pixel interpolated attribute
def raster(mat_name, fn, size):
    """fn(pos, nrm) -> per-vertex float array. Returns (value image, coverage) at texture size."""
    W, H = size
    val = np.zeros((H, W), np.float32); cov = np.zeros((H, W), np.float32)
    for P, UV, N, T in prims_of(mat_name):
        v = fn(P, N).astype(np.float32)
        px = UV * np.array([W, H])
        for tri in T:
            a, b, c = px[tri]
            x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
            x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
            x0 = max(x0, 0); y0 = max(y0, 0); x1 = min(x1, W - 1); y1 = min(y1, H - 1)
            if x1 < x0 or y1 < y0: continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(d) < 1e-9: continue
            l1 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / d
            l2 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / d
            l3 = 1 - l1 - l2
            ins = (l1 >= -0.02) & (l2 >= -0.02) & (l3 >= -0.02)
            if not ins.any(): continue
            vv = l1 * v[tri[0]] + l2 * v[tri[1]] + l3 * v[tri[2]]
            sub = val[y0:y1 + 1, x0:x1 + 1]; sc = cov[y0:y1 + 1, x0:x1 + 1]
            sub[ins] = vv[ins]; sc[ins] = 1.0
    return val, cov

def ss(e0, e1, x): t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)
def hexc(h): h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
def arr(im): return np.asarray(im, np.float32) / 255.0
def lum(a): return a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
def put(i, a): images[i] = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
def mix(a, b, t): return a + (b - a) * t[..., None]

TERRA = hexc('d97757'); TERRA_D = hexc('b65a3c'); CREAM = hexc('f7efe3'); CHAR = hexc('2d2830'); PLUM = hexc('3d3040')
GOLD = hexc('e9b44c')

# ------------------------------------------------------------------ shirt: cream, terracotta rib collar + cuffs + hem, sparkle emblem
ti = tex_of('Tops_01_CLOTH'); A = arr(img(ti)); H, W = A.shape[:2]
P_all = np.concatenate([p[0] for p in prims_of('Tops_01_CLOTH')])
ymax, ymin, xmax = P_all[:, 1].max(), P_all[:, 1].min(), np.abs(P_all[:, 0]).max()
neck = bone('J_Bip_C_Neck')
collar, cv = raster('Tops_01_CLOTH', lambda P, N: np.linalg.norm((P - neck)[:, [0, 2]], axis=1) * 0.7 + np.maximum(0, neck[1] - P[:, 1]), (W, H))
cuff, _ = raster('Tops_01_CLOTH', lambda P, N: np.abs(P[:, 0]), (W, H))
hem, _ = raster('Tops_01_CLOTH', lambda P, N: P[:, 1], (W, H))
L = lum(A); shade = (L / max(L[cv > 0].mean(), 1e-3)) ** 0.9
base = CREAM[None, None, :] * shade[..., None]
m_collar = (1 - ss(0.085, 0.095, collar)) * cv
m_cuff = ss(xmax - 0.045, xmax - 0.04, cuff) * cv
m_hem = (1 - ss(ymin + 0.03, ymin + 0.036, hem)) * cv
# thin cream pinstripe inside the bands for a "ribbed" look
rib = 0.92 + 0.08 * np.sin(np.arange(W)[None, :] * 0.9)
out = mix(base, TERRA[None, None, :] * shade[..., None] * rib[..., None], np.maximum(np.maximum(m_collar, m_cuff), m_hem))
line_c = ((1 - ss(0.097, 0.101, collar)) - (1 - ss(0.095, 0.097, collar))) * cv
out = mix(out, TERRA_D[None, None, :], np.clip(line_c, 0, 1) * 0.0)
A2 = out

def find_uv(mat_name, x, y, front=True):
    """UV + local Jacobian (uv per meter in x,y) of the front-most surface point at (x,y)."""
    best = None
    for P, UV, N, T in prims_of(mat_name):
        for tri in T:
            a, b, c = P[tri][:, :2]
            d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(d) < 1e-12: continue
            def bary(px, py):
                l1 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / d
                l2 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / d
                return np.array([l1, l2, 1 - l1 - l2])
            l = bary(x, y)
            if (l < -1e-4).any(): continue
            z = l @ P[tri][:, 2]
            if N[tri][:, 2].mean() < 0.3: continue
            if best is None or z > best[0]:
                uv = l @ UV[tri]
                ux = bary(x + 0.01, y) @ UV[tri]; uy = bary(x, y + 0.01) @ UV[tri]
                best = (z, uv, (ux - uv) / 0.01, (uy - uv) / 0.01)
    return best

def sparkle(img_a, uv, jx, jy, r, col, W, H):
    """4-point sparkle star drawn through the local surface mapping (so it is not distorted on the body)."""
    pil = Image.fromarray((np.clip(img_a, 0, 1) * 255).astype(np.uint8))
    mask = Image.new('L', (W, H), 0); dr = ImageDraw.Draw(mask)
    pts = []
    for k in range(16):
        ang = k * np.pi / 8
        rr = r if k % 4 == 0 else (r * 0.2 if k % 2 == 0 else r * 0.33)
        if k % 4 == 2: rr = r * 0.55
        ox, oy = np.cos(ang) * rr, np.sin(ang) * rr
        p = uv + jx * ox + jy * oy
        pts.append((p[0] * W, p[1] * H))
    dr.polygon(pts, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(0.6))
    m = np.asarray(mask, np.float32) / 255
    return mix(img_a, col[None, None, :], m)

chest = bone('J_Bip_C_UpperChest')
hit = find_uv('Tops_01_CLOTH', 0.055, chest[1] - 0.015)
if hit:
    _, uv, jx, jy = hit
    pass   # chest sparkle removed (18.12): the maid dress has a collar + gold buttons instead
    print('emblem at uv', uv)
put(ti, A2)

# ------------------------------------------------------------------ shorts: plum charcoal + terracotta side stripe
bi = tex_of('Bottoms_01_CLOTH'); A = arr(img(bi)); H, W = A.shape[:2]
side, cv = raster('Bottoms_01_CLOTH', lambda P, N: np.abs(N[:, 0]), (W, H))
L = lum(A); shade = 0.75 + 0.5 * (L - L[cv > 0].mean())
out = PLUM[None, None, :] * np.clip(shade, 0.5, 1.4)[..., None]
out = mix(out, TERRA[None, None, :] * np.clip(shade, 0.6, 1.3)[..., None], ss(0.9, 0.95, side) * cv)
put(bi, out)

# ------------------------------------------------------------------ body skin: thigh-high stockings (charcoal + terracotta band + cream edge)
ki = tex_of('Body_00_SKIN'); A = arr(img(ki)); H, W = A.shape[:2]
yv, cv = raster('Body_00_SKIN', lambda P, N: P[:, 1], (W, H))
xv, _ = raster('Body_00_SKIN', lambda P, N: np.abs(P[:, 0]), (W, H))
knee = bone('J_Bip_L_LowerLeg')[1]
top = knee + 0.15
legs = (1 - ss(top - 0.002, top + 0.002, yv)) * cv * (xv > 0.02)
L = lum(A); detail = np.clip(L / max(L[legs > 0.5].mean() if (legs > 0.5).any() else 1, 1e-3), 0.7, 1.2)
st = CHAR[None, None, :] * detail[..., None]
band = ((1 - ss(top - 0.002, top + 0.002, yv)) - (1 - ss(top - 0.024, top - 0.02, yv))) * cv
edge = ((1 - ss(top - 0.002, top + 0.002, yv)) - (1 - ss(top - 0.008, top - 0.005, yv))) * cv
out = mix(A, st, legs)
out = mix(out, TERRA[None, None, :] * detail[..., None], np.clip(band, 0, 1) * (xv > 0.02))
out = mix(out, CREAM[None, None, :], np.clip(edge, 0, 1) * (xv > 0.02))
put(ki, out)

# ------------------------------------------------------------------ shoes: dark (mary-jane look after the accent swap) with cream sole
si = tex_of('Shoes_01_CLOTH'); A = arr(img(si)); L = lum(A)
dark = 1 - ss(0.35, 0.6, L)
put(si, mix(A * 0 + CREAM * np.clip(L * 1.05, 0.6, 1.0)[..., None], TERRA * (0.3 + L * 0.7)[..., None], dark))

# ------------------------------------------------------------------ hair: warmer chocolate + terracotta ombre tips (by texture V)
def hair_v_dir(mat):
    P = np.concatenate([p[0] for p in prims_of(mat)]); UV = np.concatenate([p[1] for p in prims_of(mat)])
    return np.corrcoef(P[:, 1], UV[:, 1])[0, 1]
for mat in ['Hair_00_HAIR', 'HairBack_00_HAIR']:
    hi = tex_of(mat); A = arr(img(hi)); H, W = A.shape[:2]
    corr = hair_v_dir(mat)
    v = np.linspace(0, 1, H)[:, None] * np.ones((1, W))
    tip = v if corr < 0 else 1 - v          # tips = lower in the world
    t = ss(0.55, 0.98, tip) * 0.85
    L = lum(A)
    base = np.stack([L * 1.05, L * 0.78, L * 0.68], -1) * 0.95
    out = mix(base, TERRA[None, None, :] * (0.45 + L * 1.1)[..., None], t)
    put(hi, out)
    print(mat, 'v-y corr', round(float(corr), 2))

# ------------------------------------------------------------------ eyes: warm amber iris
ii = tex_of('EyeIris_00_EYE'); A = arr(img(ii))
hsv = np.asarray(img(ii).convert('HSV'), np.float32) / 255
hsv[..., 0] = 0.055; hsv[..., 1] = np.clip(hsv[..., 1] * 1.25 + 0.05, 0, 1); hsv[..., 2] = np.clip(hsv[..., 2] * 1.12, 0, 1)
images[ii] = Image.fromarray((hsv * 255).astype(np.uint8), 'HSV').convert('RGB')

# ------------------------------------------------------------------ eyes v2 (reference style): bright amber-gold iris with a dark rim
# and a deep pupil, near-black heavy lash line (the old brown gradient read as "stock VRoid")
A = arr(images[ii]); H, W = A.shape[:2]
L = lum(A)
yy, xx = np.mgrid[0:H, 0:W]
out = A.copy()
for half in (0, 1):
    m = (L > 0.04) & ((xx < W // 2) if half == 0 else (xx >= W // 2))
    ys, xs = np.nonzero(m)
    cx, cy = xs.mean(), ys.mean(); rx = (xs.max() - xs.min()) / 2; ry = (ys.max() - ys.min()) / 2
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    sel = d < 1.05
    v = np.clip((yy - (cy - ry)) / (2 * ry), 0, 1)                      # 0 top .. 1 bottom of the iris
    gold = mix(np.broadcast_to(hexc('b4541c'), A.shape), np.broadcast_to(hexc('f6c04e'), A.shape), ss(0.15, 0.85, v))
    col = gold * (0.55 + 0.75 * L[..., None] / max(L[m].max(), 1e-3))
    col = mix(col, np.broadcast_to(hexc('3a1a10'), A.shape), ss(0.83, 0.97, d))          # dark rim
    pd = np.sqrt(((xx - cx) / (rx * 0.36)) ** 2 + ((yy - cy + ry * 0.05) / (ry * 0.4)) ** 2)
    col = mix(col, np.broadcast_to(hexc('2a120c'), A.shape), 1 - ss(0.85, 1.05, pd))     # pupil
    col = mix(col, np.broadcast_to(hexc('2a120c'), A.shape), (1 - ss(0.0, 0.32, v)) * 0.55)  # lid shadow on top
    hl = L / max(L[m].max(), 1e-3)
    col = np.where((hl > 0.82)[..., None], np.maximum(col, A * 1.1), col)                  # keep the painted glints
    out[sel] = col[sel]
put(ii, out)
ei = tex_of('FaceEyeline_00_FACE'); A = arr(img(ei)); L = lum(A)
line = L < 0.45
heavy = hexc('1c0f0e')[None, None, :] + (A - 0.1) * 0.22
put(ei, np.where(line[..., None], np.clip(heavy, 0, 1), A))

# ------------------------------------------------------------------ eyes v3 (anime): bigger iris, clean painted gradient,
# pupil, dark rim, glowing lower crescent, two big glints; near-black lashes. Runtime hue shift recolours per AI model.
BIN = bytearray(BIN)
def scale_prims(mat_name, k):
    mi = [i for i, m in enumerate(J['materials']) if m['name'] == mat_name][0]
    done = set()
    for mesh in J['meshes']:
        for pr in mesh['primitives']:
            if pr['material'] != mi: continue
            pa = pr['attributes']['POSITION']
            a_ = J['accessors'][pa]; bv = J['bufferViews'][a_['bufferView']]
            o = bv.get('byteOffset', 0) + a_.get('byteOffset', 0); stride = bv.get('byteStride', 12)
            P = acc(pa); idx = np.unique(acc(pr['indices']).reshape(-1))
            for side in (1, -1):
                sel = [i for i in idx if np.sign(P[i][0]) == side]
                if not sel: continue
                c = P[sel].mean(axis=0)
                for i in sel:
                    if (pa, i) in done: continue
                    done.add((pa, i))
                    v = P[i].copy(); v[0] = c[0] + (v[0] - c[0]) * k; v[1] = c[1] + (v[1] - c[1]) * k
                    struct.pack_into('<3f', BIN, o + stride * int(i), float(v[0]), float(v[1]), float(v[2]))
scale_prims('EyeIris_00_EYE', 1.15)
scale_prims('EyeHighlight_00_EYE', 1.15)

src = arr(Image.open(io.BytesIO(view_bytes(J['images'][ii]['bufferView']))).convert('RGB'))
H, W = src.shape[:2]; L0 = lum(src)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
out = np.zeros_like(src)
C = lambda h: np.broadcast_to(hexc(h), src.shape)
for half in (0, 1):
    m = (L0 > 0.04) & ((xx < W // 2) if half == 0 else (xx >= W // 2))
    ys, xs = np.nonzero(m)
    cx, cy = xs.mean(), ys.mean(); rx = (xs.max() - xs.min()) / 2; ry = (ys.max() - ys.min()) / 2
    dx = (xx - cx) / rx; dy = (yy - cy) / ry
    d = np.sqrt(dx ** 2 + dy ** 2); v = np.clip((dy + 1) / 2, 0, 1)
    ang = np.arctan2(dy, dx)
    col = mix(C('4a1608'), C('b9531b'), ss(0.12, 0.55, v))
    col = mix(col, C('ffb347'), ss(0.5, 0.82, v))
    col = mix(col, C('ffe08a'), ss(0.8, 1.0, v) * 0.8)
    col = col * (0.9 + 0.1 * np.sin(ang * 26.0 + np.sin(ang * 7.0) * 2.0))[..., None] * (0.85 + 0.15 * ss(0.2, 0.9, d))[..., None]
    col = mix(col, C('2e0d06'), ss(0.84, 0.98, d))                                      # rim
    pd = np.sqrt((dx / 0.34) ** 2 + ((dy + 0.08) / 0.44) ** 2)
    col = mix(col, C('230904'), 1 - ss(0.86, 1.0, pd))                                 # pupil
    col = mix(col, C('1c0703'), (1 - ss(0.0, 0.34, v)) * 0.6)                         # lid shadow
    cres = ss(0.5, 0.62, d) * (1 - ss(0.74, 0.86, d)) * ss(0.62, 0.86, v)
    col = mix(col, C('ffeab0'), cres * 0.55)                                          # lower glow crescent
    def blob(ox, oy, sx, sy, a=1.0):
        e = np.sqrt(((dx - ox) / sx) ** 2 + ((dy - oy) / sy) ** 2)
        return (1 - ss(0.75, 1.0, e)) * a
    col = mix(col, C('ffffff'), blob(-0.34, -0.36, 0.3, 0.22))                        # big glint
    col = mix(col, C('ffffff'), blob(0.4, 0.32, 0.11, 0.09, 0.95))                    # small glint
    col = mix(col, C('fff4d6'), blob(-0.05, 0.5, 0.06, 0.05, 0.8))                    # sparkle dot
    sel = d < 1.04
    out[sel] = col[sel]
put(ii, out)
A = arr(Image.open(io.BytesIO(view_bytes(J['images'][ei]['bufferView']))).convert('RGB')); L = lum(A)
line = ss(0.5, 0.3, L)                                                              # the painted lash strokes
put(ei, mix(A, np.clip(C('150908')[:A.shape[0], :A.shape[1]] if False else np.broadcast_to(hexc('150908'), A.shape) + A * 0.08, 0, 1), line * 0.95))

# ------------------------------------------------------------------ face: soft permanent cheek blush
fi = tex_of('Face_00_SKIN'); A = arr(img(fi)); H, W = A.shape[:2]
le, re = bone('J_Adj_L_FaceEye'), bone('J_Adj_R_FaceEye')
def cheek(P, N):
    d = np.inf * np.ones(len(P))
    for e in (le, re):
        c = e + np.array([0.0, -0.032, 0.0]) + np.array([np.sign(e[0]) * 0.006, 0, 0])
        dd = np.linalg.norm((P - c)[:, :2], axis=1) + np.where(N[:, 2] > 0.3, 0, 1)
        d = np.minimum(d, dd)
    return d
cd, cv = raster('Face_00_SKIN', cheek, (W, H))
blush = np.exp(-(cd / 0.013) ** 2) * cv * 0.32
put(fi, mix(A, hexc('ff8f8f')[None, None, :], blush))

# ------------------------------------------------------------------ meta + write glb
meta = J['extensions']['VRMC_vrm']['meta']
meta['name'] = 'Iskra'
meta['version'] = 'iskra-1'
meta['authors'] = meta.get('authors', []) + ['Iskra restyle (towarzyszka)']

newbin = bytearray()
views = J['bufferViews']
# runtime budget: the character is ~350 px tall on screen -> 1024 px textures are plenty,
# normal/specular maps and the thumbnail are unused by the toon shader -> 8 px stubs (saves ~150 MB RAM)
for i, im in enumerate(J['images']):
    if i not in images: images[i] = Image.open(io.BytesIO(view_bytes(im['bufferView'])))
    nm = im.get('name', '')
    pic = images[i]
    if 'nml' in nm or '_spe' in nm or 'Thumbnail' in nm: pic = pic.resize((8, 8))
    elif max(pic.size) > 1024:
        k = 1024 / max(pic.size); pic = pic.resize((max(8, int(pic.width * k)), max(8, int(pic.height * k))), Image.LANCZOS)
    images[i] = pic
img_views = {J['images'][i]['bufferView']: i for i in images}
for vi, bv in enumerate(views):
    while len(newbin) % 4: newbin.append(0)
    if vi in img_views:
        b = io.BytesIO(); images[img_views[vi]].save(b, 'PNG', optimize=True); data = b.getvalue()
        J['images'][img_views[vi]]['mimeType'] = 'image/png'
    else:
        data = view_bytes(vi)
    bv['byteOffset'] = len(newbin); bv['byteLength'] = len(data)
    newbin += data
while len(newbin) % 4: newbin.append(0)
J['buffers'][0]['byteLength'] = len(newbin)
js = json.dumps(J, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
out = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(newbin))
out += struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(newbin), 0x004E4942) + bytes(newbin)
open(DST, 'wb').write(out)

print('wrote', DST, len(out) // 1024, 'KB')
