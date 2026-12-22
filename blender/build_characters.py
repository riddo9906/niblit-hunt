import bpy, os, math, zlib, struct
import numpy as np
from mathutils import Vector, Euler, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'characters')
TEX = os.path.join(OUT, 'textures')
os.makedirs(TEX, exist_ok=True)
S = 2048
RX90 = Matrix.Rotation(math.pi / 2.0, 3, 'X')

def bpos(p):
    return Vector((p[0], -p[2], p[1]))

def write_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b''.join(b'\x00' + rgb[y].tobytes() for y in range(h))
    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b'')
    with open(path, 'wb') as f:
        f.write(png)

def tile_noise(grid, rng):
    g = rng.random((grid, grid)).astype(np.float32)
    c = np.arange(S, dtype=np.float32) * (grid / float(S))
    i = np.floor(c).astype(np.int32)
    f = c - i
    u = f * f * (3.0 - 2.0 * f)
    i0 = i % grid
    i1 = (i + 1) % grid
    a = g[np.ix_(i0, i0)]
    b = g[np.ix_(i0, i1)]
    cc = g[np.ix_(i1, i0)]
    d = g[np.ix_(i1, i1)]
    ux = u[None, :]
    uy = u[:, None]
    top = a * (1.0 - ux) + b * ux
    bot = cc * (1.0 - ux) + d * ux
    return top * (1.0 - uy) + bot * uy

def fbm(seed, base=4, octaves=5, persistence=0.5):
    rng = np.random.default_rng(seed)
    out = np.zeros((S, S), dtype=np.float32)
    amp = 1.0
    total = 0.0
    grid = base
    for _ in range(octaves):
        out += amp * tile_noise(int(grid), rng)
        total += amp
        amp *= persistence
        grid *= 2
    return out / total

def normal_from_height(h, strength=2.0):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    nx = -dx * strength * 14.0
    ny = dy * strength * 14.0
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack((nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5), axis=-1)
    return (np.clip(rgb, 0.0, 1.0) * 255.0).astype(np.uint8)

def make_surface(name, seed, c_dark, c_base, c_light, grain=0.06, bump=2.0, kind='noise'):
    n1 = fbm(seed, 4, 6, 0.56)
    n2 = fbm(seed + 17, 16, 4, 0.52)
    n3 = fbm(seed + 41, 64, 3, 0.5)
    n4 = fbm(seed + 77, 128, 2, 0.55)
    n5 = fbm(seed + 99, 256, 2, 0.5)
    t = n1 * 0.44 + n2 * 0.24 + n3 * 0.15 + n4 * 0.10 + n5 * 0.07
    t = (t - t.min()) / (t.max() - t.min() + 1e-6)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / float(S)
    h = t.copy()
    if kind == 'cloth':
        w = 0.5 + 0.5 * np.sin(xx * math.pi * 2.0 * 64.0) * np.sin(yy * math.pi * 2.0 * 64.0)
        w2 = 0.5 + 0.5 * np.sin(xx * math.pi * 2.0 * 128.0) * np.sin(yy * math.pi * 2.0 * 128.0)
        w = w * 0.78 + w2 * 0.22
        h = h * 0.34 + w * 0.66
        t = t * 0.68 + w * 0.32
    elif kind == 'leather':
        cr = 1.0 - np.abs(2.0 * tile_noise(32, np.random.default_rng(seed + 91)) - 1.0)
        cr = np.clip((cr - 0.55) / 0.45, 0.0, 1.0)
        pores = tile_noise(192, np.random.default_rng(seed + 92))
        pores = np.clip((pores - 0.56) * 5.0, 0.0, 1.0)
        t = t * 0.72 + (1.0 - cr) * 0.22 + pores * 0.06
        h = h * 0.58 + cr * 0.32 + pores * 0.10
    elif kind == 'metal':
        sc = np.zeros((S, S), dtype=np.float32)
        rng = np.random.default_rng(seed + 7)
        for _ in range(72):
            x0 = int(rng.integers(0, S)); y0 = int(rng.integers(0, S))
            ln = int(rng.integers(32, 280)); ang = rng.random() * math.pi
            for j in range(ln):
                px = int(x0 + math.cos(ang) * j) % S
                py = int(y0 + math.sin(ang) * j) % S
                sc[py, px] += 0.14
                if (j % 3) == 0:
                    sc[(py + 1) % S, px] += 0.05
        sc = np.clip(sc, 0.0, 1.0)
        micro = tile_noise(160, np.random.default_rng(seed + 9))
        t = np.clip(t * 0.80 + sc * 0.16 + (micro - 0.5) * 0.06, 0.0, 1.0)
        h = h * 0.74 + sc * 0.20 + micro * 0.06
    elif kind == 'bark' or kind == 'hide':
        cr = 1.0 - np.abs(2.0 * tile_noise(10, np.random.default_rng(seed + 33)) - 1.0)
        cr = np.clip((cr - 0.35) / 0.65, 0.0, 1.0)
        fine = 1.0 - np.abs(2.0 * tile_noise(40, np.random.default_rng(seed + 34)) - 1.0)
        fine = np.clip((fine - 0.40) / 0.60, 0.0, 1.0)
        if kind == 'bark':
            t = t * 0.56 + cr * 0.34 + fine * 0.10
            h = h * 0.46 + cr * 0.40 + fine * 0.14
        else:
            scales = np.clip((tile_noise(64, np.random.default_rng(seed + 35)) - 0.38) * 3.0, 0.0, 1.0)
            wrinkles = 0.5 + 0.5 * np.sin((xx * 2.0 + yy * 3.0) * math.pi * 2.0 * 28.0 + n1 * 9.0)
            t = t * 0.74 + cr * 0.13 + scales * 0.07 + wrinkles * 0.06
            h = h * 0.68 + cr * 0.13 + scales * 0.10 + wrinkles * 0.09
    elif kind == 'moss':
        cl = np.clip((t - 0.36) * 2.4, 0.0, 1.0)
        tufts = np.clip((tile_noise(96, np.random.default_rng(seed + 36)) - 0.42) * 2.6, 0.0, 1.0)
        t = cl * 0.68 + n2 * 0.22 + tufts * 0.10
        h = h * 0.62 + cl * 0.24 + tufts * 0.14
    elif kind == 'skin':
        pores = tile_noise(256, np.random.default_rng(seed + 201))
        pores = np.clip((pores - 0.52) * 4.0, 0.0, 1.0)
        veins = 1.0 - np.abs(2.0 * tile_noise(40, np.random.default_rng(seed + 202)) - 1.0)
        veins = np.clip((veins - 0.72) / 0.28, 0.0, 1.0)
        t = t * 0.80 + veins * 0.12 + pores * 0.08
        h = h * 0.78 + veins * 0.12 + pores * 0.10
    elif kind == 'ivory':
        st = 0.5 + 0.5 * np.sin(yy * math.pi * 2.0 * 16.0 + n1 * 8.0)
        rings = 0.5 + 0.5 * np.sin(yy * math.pi * 2.0 * 48.0 + n2 * 5.0)
        st = st * 0.76 + rings * 0.24
        t = t * 0.68 + st * 0.32
        h = h * 0.58 + st * 0.42
    grids = {'leather': (5, 4), 'cloth': (8, 6), 'metal': (4, 3), 'bark': (5, 4), 'hide': (6, 4)}
    if kind in grids:
        cols, rows = grids[kind]
        gx = xx * cols
        gy = yy * rows
        fx = np.abs(gx - np.round(gx))
        fy = np.abs(gy - np.round(gy))
        seam = np.clip(1.0 - np.minimum(fx, fy) * 60.0, 0.0, 1.0)
        bx = np.abs(gx - cols * 0.5) / (cols * 0.5)
        by = np.abs(gy - rows * 0.5) / (rows * 0.5)
        bevel = np.clip((np.maximum(bx, by) - 0.86) / 0.14, 0.0, 1.0)
        t = np.clip(t - seam * 0.16 - bevel * 0.08, 0.0, 1.0)
        h = np.clip(h - seam * 0.30 - bevel * 0.10, 0.0, 1.0)
    micro = tile_noise(256, np.random.default_rng(seed + 303))
    t = np.clip(t * 0.94 + micro * 0.06, 0.0, 1.0)
    h = h * 0.90 + micro * 0.10
    rgb = np.zeros((S, S, 3), dtype=np.float32)
    for i in range(3):
        rgb[..., i] = np.where(t < 0.5, c_dark[i] + (c_base[i] - c_dark[i]) * (t / 0.5), c_base[i] + (c_light[i] - c_base[i]) * ((t - 0.5) / 0.5))
    rng = np.random.default_rng(seed + 123)
    rgb += ((rng.random((S, S, 1)).astype(np.float32) - 0.5) * grain)
    rgb = (np.clip(rgb, 0.0, 1.0) * 255.0).astype(np.uint8)
    alb = os.path.join(TEX, name + '_albedo.png')
    nrm = os.path.join(TEX, name + '_normal.png')
    write_png(alb, rgb)
    write_png(nrm, normal_from_height(h, bump))
    return alb, nrm

MAT = {}

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def tex_mat(name, alb, nrm, rough=0.7, metal=0.0, emit=None, energy=0.0, nstr=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metal
    ta = mat.node_tree.nodes.new('ShaderNodeTexImage')
    ta.image = bpy.data.images.load(alb)
    mat.node_tree.links.new(ta.outputs['Color'], bsdf.inputs['Base Color'])
    tn = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tn.image = bpy.data.images.load(nrm)
    tn.image.colorspace_settings.name = 'Non-Color'
    nm = mat.node_tree.nodes.new('ShaderNodeNormalMap')
    nm.inputs['Strength'].default_value = nstr
    mat.node_tree.links.new(tn.outputs['Color'], nm.inputs['Color'])
    mat.node_tree.links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    if emit is not None:
        bsdf.inputs['Emission Color'].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs['Emission Strength'].default_value = energy
    return mat

def plain_mat(name, color, rough=0.4, metal=0.0, emit=None, energy=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metal
    if emit is not None:
        bsdf.inputs['Emission Color'].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs['Emission Strength'].default_value = energy
    return mat

def build_materials(which):
    MAT.clear()
    if which == 'hunter':
        specs = {
            'leather': (101, (0.06, 0.03, 0.014), (0.24, 0.14, 0.07), (0.43, 0.27, 0.15), 0.05, 2.1, 'leather', 0.58, 0.0, 1.0),
            'leather_dark': (102, (0.025, 0.014, 0.007), (0.12, 0.075, 0.04), (0.23, 0.15, 0.085), 0.04, 2.0, 'leather', 0.66, 0.0, 1.0),
            'cloth': (103, (0.015, 0.06, 0.06), (0.045, 0.20, 0.19), (0.09, 0.34, 0.31), 0.04, 1.7, 'cloth', 0.84, 0.0, 1.0),
            'cloth_dark': (104, (0.01, 0.018, 0.02), (0.035, 0.06, 0.06), (0.08, 0.13, 0.13), 0.03, 1.6, 'cloth', 0.88, 0.0, 1.0),
            'orange': (105, (0.24, 0.055, 0.01), (0.76, 0.24, 0.045), (0.98, 0.50, 0.14), 0.04, 1.6, 'cloth', 0.8, 0.0, 1.0),
            'metal': (106, (0.09, 0.10, 0.12), (0.40, 0.44, 0.48), (0.78, 0.82, 0.86), 0.03, 1.2, 'metal', 0.30, 0.88, 1.0),
            'brass': (107, (0.20, 0.10, 0.02), (0.62, 0.40, 0.11), (0.92, 0.74, 0.32), 0.03, 1.2, 'metal', 0.30, 0.85, 1.0),
            'skin': (108, (0.30, 0.17, 0.10), (0.57, 0.36, 0.24), (0.74, 0.52, 0.38), 0.030, 1.8, 'skin', 0.56, 0.0, 1.0),
        }
    else:
        specs = {
            'hide': (201, (0.028, 0.036, 0.02), (0.105, 0.13, 0.07), (0.23, 0.26, 0.14), 0.05, 2.6, 'hide', 0.78, 0.0, 1.25),
            'moss': (202, (0.035, 0.07, 0.015), (0.13, 0.24, 0.055), (0.40, 0.50, 0.12), 0.06, 2.8, 'moss', 0.94, 0.0, 1.2),
            'bark': (203, (0.035, 0.024, 0.012), (0.16, 0.105, 0.06), (0.32, 0.23, 0.14), 0.05, 2.8, 'bark', 0.82, 0.0, 1.25),
            'ivory': (204, (0.32, 0.24, 0.11), (0.78, 0.69, 0.46), (0.98, 0.93, 0.75), 0.03, 1.6, 'ivory', 0.40, 0.0, 1.0),
            'claw': (205, (0.03, 0.028, 0.025), (0.15, 0.13, 0.11), (0.36, 0.33, 0.28), 0.04, 2.0, 'noise', 0.52, 0.05, 1.0),
        }
    for key, sp in specs.items():
        seed, cd, cb, cl, grain, bump, kind, rough, metal, nstr = sp
        alb, nrm = make_surface(key, seed, cd, cb, cl, grain, bump, kind)
        MAT[key] = tex_mat(key, alb, nrm, rough, metal, None, 0.0, nstr)
    if which == 'hunter':
        MAT['eye'] = plain_mat('HunterEye', (1.0, 0.62, 0.22), 0.2, 0.0, (1.0, 0.55, 0.16), 3.5)
        MAT['gem'] = plain_mat('HunterGem', (0.3, 0.9, 0.75), 0.2, 0.0, (0.2, 0.9, 0.72), 2.5)
    else:
        MAT['eye'] = plain_mat('BeastEye', (1.0, 0.38, 0.06), 0.18, 0.0, (1.0, 0.34, 0.05), 6.0)

def bshape(o, pos, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0)):
    o.location = bpos(pos)
    if rot != (0.0, 0.0, 0.0):
        rg = Euler((math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2])), 'XYZ').to_matrix()
        rb = RX90 @ rg @ RX90.transposed()
        o.rotation_euler = rb.to_euler()
    o.scale = Vector((scale[0], scale[2], scale[1]))
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

def ensure_uv(o):
    if len(o.data.uv_layers) == 0:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=1.0, island_margin=0.02)
        bpy.ops.object.mode_set(mode='OBJECT')
        o.select_set(False)

def set_smooth(o, smooth):
    for p in o.data.polygons:
        p.use_smooth = smooth

def _mat(key):
    return MAT[key] if isinstance(key, str) else key

def add_sphere(parts, pos, scale, mat, rot=(0, 0, 0), seg=22, rings=14, smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1.0)
    o = bpy.context.object
    bshape(o, pos, scale, rot)
    set_smooth(o, smooth)
    o.data.materials.append(_mat(mat))
    ensure_uv(o)
    parts.append(o)
    return o

def add_box(parts, pos, size, mat, rot=(0, 0, 0), bevel=0.025, smooth=False):
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    o = bpy.context.object
    bshape(o, pos, size, rot)
    if bevel > 0.0:
        m = o.modifiers.new('Bevel', 'BEVEL')
        m.width = bevel
        m.segments = 2
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=m.name)
    set_smooth(o, smooth)
    o.data.materials.append(_mat(mat))
    ensure_uv(o)
    parts.append(o)
    return o

def add_cyl(parts, pos, r, h, mat, rot=(0, 0, 0), r2=None, seg=22, smooth=True, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    o = bpy.context.object
    bshape(o, pos, scale, rot)
    set_smooth(o, smooth)
    o.data.materials.append(_mat(mat))
    ensure_uv(o)
    parts.append(o)
    return o

def add_torus(parts, pos, major, minor, mat, rot=(0, 0, 0), scale=(1, 1, 1), mseg=28, nseg=12):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=mseg, minor_segments=nseg)
    o = bpy.context.object
    bshape(o, pos, scale, rot)
    set_smooth(o, True)
    o.data.materials.append(_mat(mat))
    ensure_uv(o)
    parts.append(o)
    return o

def add_taper(parts, p0, p1, r0, r1, mat, seg=14, smooth=True):
    v0 = bpos(p0)
    v1 = bpos(p1)
    d = v1 - v0
    if d.length < 1e-5:
        return None
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r0, radius2=r1, depth=d.length)
    o = bpy.context.object
    o.location = (v0 + v1) * 0.5
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = d.to_track_quat('Z', 'Y')
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.rotation_mode = 'XYZ'
    set_smooth(o, smooth)
    o.data.materials.append(_mat(mat))
    ensure_uv(o)
    parts.append(o)
    return o

def finish(parts, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        if o is not None:
            o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.location = (0.0, 0.0, 0.0)
    o.rotation_euler = (0.0, 0.0, 0.0)
    o.scale = (1.0, 1.0, 1.0)
    bpy.ops.object.select_all(action='DESELECT')
    return o

def add_cape(parts, top_y, bot_y, top_w, bot_w, z_top, z_back, mat, trim_mat, folds=4.0):
    nx = 14
    ny = 16
    verts = []
    uvs = []
    for j in range(ny):
        t = j / float(ny - 1)
        for i in range(nx):
            u = i / float(nx - 1)
            w = (1.0 - t) * top_w + t * bot_w
            x = (u - 0.5) * w
            ragged = 0.055 * math.sin(u * math.pi * 8.0) + 0.025 * math.sin(u * math.pi * 19.0)
            y = top_y + (bot_y + t * ragged - top_y) * t
            z = z_top + (z_back - z_top) * (t * t) + 0.050 * math.sin(u * math.pi * 2.0 * folds + t * 1.2) * t
            verts.append((x, -z, y))
            uvs.append((u * 1.5, 0.75 - t * 1.15))
    faces = []
    rows = []
    for j in range(ny - 1):
        for i in range(nx - 1):
            a = j * nx + i
            b = a + 1
            c = a + nx
            d = c + 1
            faces.append((a, b, d, c))
            rows.append(j)
    mesh = bpy.data.meshes.new('cape_mesh')
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    uvl = mesh.uv_layers.new(name='UVMap')
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            uvl.data[li].uv = uvs[mesh.loops[li].vertex_index]
        poly.use_smooth = True
    mesh.materials.append(_mat(mat))
    mesh.materials.append(_mat(trim_mat))
    for idx, row in enumerate(rows):
        if row >= ny - 4:
            mesh.polygons[idx].material_index = 1
    o = bpy.data.objects.new('cape_mesh', mesh)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    m = o.modifiers.new('Solidify', 'SOLIDIFY')
    m.thickness = 0.022
    m.offset = -1.0
    bpy.ops.object.modifier_apply(modifier=m.name)
    o.select_set(False)
    parts.append(o)

def hunter_torso(name):
    p = []
    add_sphere(p, (0, 0.02, 0), (0.30, 0.32, 0.21), 'cloth')
    add_sphere(p, (0, -0.16, 0), (0.27, 0.18, 0.19), 'leather_dark')
    add_sphere(p, (0, 0.10, 0), (0.32, 0.23, 0.23), 'leather')
    add_sphere(p, (-0.13, 0.13, -0.18), (0.14, 0.18, 0.065), 'leather_dark')
    add_sphere(p, (0.13, 0.13, -0.18), (0.14, 0.18, 0.065), 'leather_dark')
    add_box(p, (-0.075, 0.12, -0.232), (0.050, 0.38, 0.020), 'leather_dark', rot=(0, 0, 24))
    add_box(p, (0.085, 0.08, -0.232), (0.045, 0.30, 0.020), 'leather', rot=(0, 0, -24))
    add_sphere(p, (-0.010, 0.205, -0.245), (0.032, 0.032, 0.020), 'brass')
    add_sphere(p, (0.040, 0.105, -0.245), (0.028, 0.028, 0.020), 'brass')
    add_torus(p, (0, 0.32, 0.0), 0.165, 0.045, 'cloth_dark', scale=(1.0, 0.85, 0.90))
    add_torus(p, (0, 0.305, 0.015), 0.172, 0.032, 'orange', scale=(1.0, 0.90, 0.95))
    add_cyl(p, (0, 0.135, -0.232), 0.060, 0.028, 'brass', rot=(90, 0, 0), seg=20)
    add_sphere(p, (0, 0.135, -0.252), (0.027, 0.027, 0.018), 'gem')
    add_box(p, (0.18, -0.08, 0.195), (0.22, 0.24, 0.10), 'leather', rot=(0, 0, -8), bevel=0.03)
    add_sphere(p, (0.18, -0.005, 0.235), (0.115, 0.09, 0.035), 'leather_dark')
    add_sphere(p, (0.17, -0.03, 0.255), (0.022, 0.022, 0.015), 'brass')
    add_cyl(p, (0, 0.31, 0), 0.085, 0.11, 'cloth_dark', seg=14)
    add_box(p, (-0.29, 0.02, 0), (0.04, 0.24, 0.26), 'metal', bevel=0.02)
    add_box(p, (0.29, 0.02, 0), (0.04, 0.24, 0.26), 'metal', bevel=0.02)
    # Muscle groups: pectorals, abs, obliques, lats and traps.
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.10, 0.14, -0.225), (0.13, 0.095, 0.050), 'cloth')
        add_sphere(p, (side * 0.19, 0.04, -0.10), (0.085, 0.16, 0.12), 'leather_dark')
        add_sphere(p, (side * 0.09, 0.27, 0.005), (0.085, 0.075, 0.10), 'cloth_dark')
        add_sphere(p, (side * 0.08, 0.01, -0.205), (0.050, 0.060, 0.035), 'cloth')
        add_sphere(p, (side * 0.08, -0.06, -0.195), (0.050, 0.055, 0.035), 'cloth')
        add_sphere(p, (side * 0.08, -0.13, -0.18), (0.050, 0.050, 0.035), 'cloth')
        add_sphere(p, (side * 0.17, 0.02, -0.16), (0.055, 0.09, 0.04), 'cloth')
        add_sphere(p, (side * 0.085, 0.04, 0.17), (0.060, 0.18, 0.060), 'leather_dark')
        add_sphere(p, (side * 0.12, -0.18, -0.03), (0.070, 0.10, 0.10), 'cloth_dark')
        add_box(p, (side * 0.17, 0.12, -0.205), (0.10, 0.10, 0.025), 'leather_dark', rot=(0, 0, side * 10), bevel=0.012)
        add_box(p, (side * 0.10, -0.01, -0.215), (0.045, 0.065, 0.022), 'leather', rot=(0, 0, side * 8), bevel=0.008)
        add_box(p, (side * 0.10, -0.09, -0.205), (0.045, 0.060, 0.022), 'leather', rot=(0, 0, side * 8), bevel=0.008)
    return finish(p, name)

def hunter_belt(name):
    p = []
    add_cyl(p, (0, 0, 0), 0.255, 0.11, 'leather', seg=24, scale=(1.0, 1.0, 0.78))
    add_torus(p, (0, 0.045, 0), 0.250, 0.022, 'brass', scale=(1.0, 1.0, 0.78))
    add_box(p, (0, 0.0, -0.222), (0.14, 0.12, 0.045), 'brass', bevel=0.02)
    add_box(p, (0, 0.0, -0.245), (0.075, 0.065, 0.035), 'leather_dark', bevel=0.015)
    for side in (-1.0, 1.0):
        add_box(p, (side * 0.235, -0.02, -0.045), (0.10, 0.14, 0.10), 'leather', rot=(0, 0, side * 10), bevel=0.025)
        add_sphere(p, (side * 0.248, 0.03, -0.085), (0.035, 0.04, 0.025), 'leather_dark')
        add_sphere(p, (side * 0.250, 0.03, -0.100), (0.015, 0.015, 0.012), 'brass')
        add_cyl(p, (side * 0.285, -0.04, 0.01), 0.020, 0.12, 'brass', seg=10, rot=(8, 0, side * 15))
        add_sphere(p, (side * 0.14, -0.06, 0.14), (0.13, 0.12, 0.12), 'leather')
        add_sphere(p, (side * 0.21, -0.02, 0.08), (0.080, 0.10, 0.10), 'leather')
        add_box(p, (side * 0.16, 0.0, 0.215), (0.09, 0.09, 0.035), 'leather', rot=(0, 0, side * 8), bevel=0.015)
        add_box(p, (side * 0.245, 0.0, 0.04), (0.075, 0.09, 0.035), 'brass', rot=(0, 0, side * 12), bevel=0.010)
    add_box(p, (0, 0.0, 0.22), (0.16, 0.11, 0.04), 'leather_dark', bevel=0.018)
    return finish(p, name)

def hunter_shoulder(name, side):
    p = []
    add_sphere(p, (0, 0, 0), (0.16, 0.15, 0.16), 'cloth')
    add_sphere(p, (0, 0.04, 0), (0.20, 0.13, 0.19), 'leather')
    add_sphere(p, (side * 0.03, 0.10, -0.01), (0.19, 0.075, 0.17), 'metal', rot=(0, 0, -8 * side))
    add_sphere(p, (side * 0.11, 0.02, 0.0), (0.13, 0.10, 0.16), 'metal', rot=(0, 0, -18 * side))
    add_sphere(p, (side * 0.14, -0.07, 0.0), (0.095, 0.10, 0.15), 'metal', rot=(0, 0, -22 * side))
    add_torus(p, (side * 0.04, 0.112, -0.01), 0.155, 0.022, 'brass', rot=(10 * side, 0, 0), scale=(1.0, 1.0, 0.86))
    add_sphere(p, (side * 0.10, 0.15, -0.005), (0.032, 0.032, 0.032), 'brass')
    add_box(p, (0, -0.11, 0.0), (0.28, 0.045, 0.22), 'leather_dark', bevel=0.02)
    add_sphere(p, (0, -0.03, 0), (0.125, 0.11, 0.14), 'cloth')
    add_sphere(p, (side * 0.05, -0.10, -0.04), (0.10, 0.09, 0.11), 'leather')
    add_sphere(p, (0, 0.16, 0.06), (0.085, 0.075, 0.075), 'cloth')
    add_sphere(p, (side * 0.09, 0.04, 0.08), (0.07, 0.08, 0.075), 'cloth')
    add_box(p, (side * 0.08, 0.09, -0.11), (0.16, 0.11, 0.04), 'metal', rot=(18, 0, -side * 16), bevel=0.018)
    add_box(p, (side * 0.12, 0.03, -0.13), (0.13, 0.08, 0.035), 'brass', rot=(10, 0, -side * 20), bevel=0.014)
    return finish(p, name)

def hunter_cape(name):
    p = []
    add_cape(p, 0.05, -0.64, 0.44, 0.66, 0.02, 0.105, 'cloth', 'orange', 4.0)
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.18, 0.04, 0.01), (0.055, 0.055, 0.045), 'brass')
    return finish(p, name)

def hunter_head(name):
    p = []
    add_cyl(p, (0, -0.03, 0), 0.090, 0.13, 'skin', seg=14)
    add_sphere(p, (0, 0.06, 0.065), (0.245, 0.245, 0.225), 'cloth_dark')
    add_sphere(p, (0, 0.02, -0.075), (0.155, 0.19, 0.145), 'skin')
    add_torus(p, (0, 0.02, -0.14), 0.168, 0.036, 'cloth_dark', rot=(90, 0, 0), scale=(0.95, 1.08, 1.0))
    add_sphere(p, (0, -0.055, -0.165), (0.12, 0.060, 0.045), 'leather')
    add_box(p, (0, -0.08, -0.20), (0.09, 0.035, 0.030), 'brass', bevel=0.01)
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.063, 0.035, -0.198), (0.024, 0.020, 0.018), 'eye')
        add_sphere(p, (side * 0.070, 0.070, -0.175), (0.045, 0.022, 0.025), 'leather_dark')
    add_sphere(p, (0, 0.00, -0.215), (0.036, 0.048, 0.038), 'skin')
    add_torus(p, (0, -0.11, 0.01), 0.165, 0.055, 'orange', scale=(1.0, 0.9, 0.95))
    add_sphere(p, (0, 0.25, 0.04), (0.18, 0.08, 0.19), 'cloth_dark')
    add_sphere(p, (0, 0.215, -0.02), (0.06, 0.045, 0.04), 'brass')
    add_taper(p, (0.05, 0.29, 0.08), (0.16, 0.40, 0.17), 0.035, 0.015, 'orange')
    for side in (-1.0, 1.0):
        add_box(p, (side * 0.12, 0.02, -0.17), (0.05, 0.06, 0.025), 'brass', rot=(0, 0, side * 10), bevel=0.008)
        add_box(p, (side * 0.085, 0.08, -0.19), (0.045, 0.035, 0.02), 'leather_dark', rot=(0, 0, side * 8), bevel=0.006)
    add_box(p, (0, 0.17, -0.195), (0.13, 0.045, 0.025), 'leather_dark', bevel=0.01)
    return finish(p, name)

def hunter_arm(name, side):
    p = []
    add_sphere(p, (0, 0.20, 0), (0.115, 0.16, 0.115), 'cloth')
    add_sphere(p, (0, 0.08, 0), (0.120, 0.21, 0.120), 'cloth')
    add_sphere(p, (0, -0.06, 0), (0.115, 0.15, 0.115), 'cloth')
    add_sphere(p, (0, -0.09, 0), (0.130, 0.13, 0.130), 'leather')
    add_cyl(p, (0, -0.17, 0), 0.108, 0.20, 'leather', seg=14)
    add_cyl(p, (0, -0.19, 0), 0.112, 0.12, 'metal', seg=14)
    add_torus(p, (0, -0.12, 0), 0.108, 0.018, 'brass')
    add_torus(p, (0, -0.26, 0), 0.104, 0.018, 'brass')
    add_sphere(p, (0, -0.32, -0.01), (0.10, 0.12, 0.11), 'leather_dark')
    add_sphere(p, (side * 0.02, -0.34, -0.07), (0.055, 0.06, 0.065), 'leather')
    add_box(p, (side * 0.112, -0.19, 0), (0.018, 0.14, 0.10), 'metal', bevel=0.01)
    add_sphere(p, (side * 0.02, 0.05, -0.055), (0.070, 0.13, 0.065), 'cloth')
    add_sphere(p, (side * 0.01, 0.06, 0.055), (0.065, 0.12, 0.060), 'cloth')
    add_sphere(p, (-side * 0.04, -0.16, -0.02), (0.060, 0.11, 0.055), 'leather')
    add_sphere(p, (side * 0.03, -0.15, 0.04), (0.055, 0.11, 0.050), 'leather')
    add_sphere(p, (side * 0.02, -0.02, -0.04), (0.055, 0.10, 0.050), 'cloth')
    add_sphere(p, (side * 0.02, -0.25, -0.02), (0.045, 0.08, 0.040), 'leather_dark')
    add_box(p, (side * 0.07, -0.12, -0.10), (0.09, 0.10, 0.035), 'metal', rot=(0, 0, -side * 8), bevel=0.012)
    add_box(p, (0, -0.17, -0.02), (0.095, 0.11, 0.035), 'leather_dark', bevel=0.012)
    return finish(p, name)

def hunter_leg(name, side):
    p = []
    add_sphere(p, (0, 0.12, 0), (0.14, 0.24, 0.15), 'cloth_dark')
    add_sphere(p, (side * 0.05, 0.18, -0.01), (0.12, 0.14, 0.14), 'leather')
    add_cyl(p, (0, -0.12, 0), 0.125, 0.26, 'leather', seg=14)
    add_sphere(p, (0, -0.10, -0.085), (0.135, 0.13, 0.11), 'metal')
    add_torus(p, (0, -0.04, 0), 0.132, 0.022, 'leather_dark')
    add_cyl(p, (0, -0.25, 0), 0.120, 0.18, 'leather_dark', seg=14)
    add_sphere(p, (side * 0.10, -0.06, 0), (0.04, 0.10, 0.12), 'metal', rot=(0, 0, -12 * side))
    add_sphere(p, (side * 0.035, 0.09, -0.075), (0.085, 0.15, 0.075), 'cloth_dark')
    add_sphere(p, (-side * 0.055, 0.10, -0.045), (0.065, 0.14, 0.070), 'cloth_dark')
    add_sphere(p, (side * 0.03, 0.07, 0.07), (0.085, 0.13, 0.065), 'cloth_dark')
    add_sphere(p, (0, -0.14, 0.065), (0.080, 0.125, 0.055), 'leather')
    add_sphere(p, (side * 0.03, -0.16, 0.045), (0.060, 0.10, 0.050), 'leather')
    add_sphere(p, (-side * 0.06, 0.0, 0.0), (0.050, 0.13, 0.060), 'cloth_dark')
    add_sphere(p, (0, -0.22, 0.04), (0.055, 0.09, 0.045), 'leather')
    add_sphere(p, (side * 0.035, -0.20, -0.03), (0.045, 0.10, 0.045), 'leather')
    add_box(p, (side * 0.02, 0.06, -0.12), (0.11, 0.14, 0.04), 'metal', rot=(8, 0, 0), bevel=0.015)
    add_box(p, (0, -0.08, -0.14), (0.10, 0.12, 0.035), 'leather_dark', bevel=0.012)
    add_box(p, (0, -0.20, -0.11), (0.085, 0.10, 0.03), 'metal', bevel=0.012)
    return finish(p, name)

def hunter_boot(name, side):
    p = []
    add_sphere(p, (0, 0.05, 0), (0.115, 0.14, 0.115), 'leather_dark')
    add_cyl(p, (0, 0.02, 0.01), 0.108, 0.16, 'leather', seg=14)
    add_sphere(p, (0, -0.03, -0.10), (0.12, 0.11, 0.21), 'leather')
    add_sphere(p, (0, -0.04, -0.25), (0.115, 0.095, 0.105), 'metal')
    add_box(p, (0, -0.11, -0.08), (0.21, 0.055, 0.42), 'leather_dark', bevel=0.025)
    add_torus(p, (0, 0.03, 0), 0.110, 0.020, 'brass')
    add_box(p, (side * 0.11, 0.02, -0.04), (0.022, 0.12, 0.20), 'leather_dark', bevel=0.01)
    add_box(p, (0, -0.08, -0.27), (0.17, 0.06, 0.16), 'metal', bevel=0.015)
    add_box(p, (0, -0.04, 0.09), (0.14, 0.09, 0.05), 'leather', bevel=0.012)
    return finish(p, name)

def add_edge_detail():
    polys_before = 0
    polys_after = 0
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH' or 'cape' in o.name.lower():
            continue
        polys_before += len(o.data.polygons)
        try:
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            m = o.modifiers.new('CurveBevel', 'BEVEL')
            m.width = 0.008
            m.segments = 3
            m.limit_method = 'ANGLE'
            m.angle_limit = 0.5236
            bpy.ops.object.modifier_apply(modifier=m.name)
            m2 = o.modifiers.new('TriangulateDetail', 'TRIANGULATE')
            m2.keep_custom_normals = True
            bpy.ops.object.modifier_apply(modifier=m2.name)
        except Exception as e:
            print('DETAIL_SKIP', o.name, e)
        finally:
            o.select_set(False)
        polys_after += len(o.data.polygons)
    print('DETAIL_GEOMETRY polys_before=%d polys_after=%d' % (polys_before, polys_after))


def export_glb(name):
    add_edge_detail()
    path = os.path.join(OUT, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=True, export_materials='EXPORT', export_image_format='AUTO', export_texcoords=True, export_normals=True, export_tangents=True, export_cameras=False, export_lights=False, use_selection=False, export_yup=True)
    print('EXPORTED', path, os.path.getsize(path))

def build_hunter():
    clear()
    build_materials('hunter')
    hunter_torso('Torso')
    hunter_belt('Belt')
    hunter_shoulder('ShoulderL', -1.0)
    hunter_shoulder('ShoulderR', 1.0)
    hunter_cape('Cape')
    hunter_head('Head')
    hunter_arm('ArmL', -1.0)
    hunter_arm('ArmR', 1.0)
    hunter_leg('LegL', -1.0)
    hunter_leg('LegR', 1.0)
    hunter_boot('BootL', -1.0)
    hunter_boot('BootR', 1.0)
    export_glb('hunter.glb')

def roughen(o, amount=0.02, freq=3.0, seed=0.0):
    off = Vector((seed, seed * 0.7, seed * 1.3))
    for v in o.data.vertices:
        n = noise.noise_vector(v.co * freq + off)
        v.co += n * amount
    o.data.update()

def bramble_hide_blob(p, pos, scale, mat='hide', seg=16, rings=10, rough=0.018):
    o = add_sphere(p, pos, scale, mat, seg=seg, rings=rings)
    roughen(o, rough, 3.0, pos[0] * 2.1 + pos[2] * 1.7)
    return o

def add_fur_tufts(parts, bases, dirs, length=0.28, base_r=0.045, mats=('hide', 'bark', 'moss')):
    for i, base in enumerate(bases):
        bx, by, bz = base
        d = dirs[i % len(dirs)]
        tx = bx + d[0] * length
        ty = by + d[1] * length
        tz = bz + d[2] * length
        mat = mats[i % len(mats)]
        add_taper(parts, (bx, by, bz), (tx, ty, tz), base_r, 0.006, mat, seg=8)


def build_hips():
    p = []
    bramble_hide_blob(p, (0, -0.06, 0.04), (0.68, 0.56, 0.58))
    bramble_hide_blob(p, (0, -0.25, -0.10), (0.52, 0.30, 0.46))
    add_sphere(p, (0, 0.16, 0.20), (0.46, 0.34, 0.34), 'bark')
    add_sphere(p, (-0.44, 0.08, 0.10), (0.22, 0.30, 0.30), 'bark')
    add_sphere(p, (0.44, 0.08, 0.10), (0.22, 0.30, 0.30), 'bark')
    for side in (-1.0, 1.0):
        add_taper(p, (side * 0.40, 0.25, 0.12), (side * 0.62, 0.48, 0.20), 0.070, 0.012, 'bark')
        add_sphere(p, (side * 0.50, -0.16, 0.0), (0.14, 0.20, 0.24), 'moss')
    add_sphere(p, (0, 0.44, 0.12), (0.32, 0.12, 0.26), 'moss')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.57, -0.10, 0.12), (0.36, 0.40, 0.42), 'hide')
        add_sphere(p, (side * 0.36, -0.20, 0.26), (0.24, 0.26, 0.28), 'hide')
        add_sphere(p, (side * 0.53, 0.22, 0.16), (0.28, 0.26, 0.38), 'hide')
    add_sphere(p, (0, -0.34, 0.02), (0.38, 0.18, 0.30), 'hide')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.56, 0.02, 1.18), (0.30, 0.34, 0.38), 'hide')
        add_sphere(p, (side * 0.26, 0.02, 1.12), (0.20, 0.28, 0.30), 'hide')
        add_box(p, (side * 0.58, 0.22, 0.22), (0.26, 0.10, 0.32), 'bark', rot=(0, 0, side * 15), bevel=0.025)
    add_box(p, (0, 0.10, 0.42), (0.30, 0.09, 0.26), 'bark', bevel=0.022)
    return finish(p, 'BrambleHips')

def build_spine():
    p = []
    bramble_hide_blob(p, (0, 0.02, 0.0), (0.78, 0.60, 0.68))
    add_sphere(p, (0, 0.50, 0.0), (0.58, 0.25, 0.54), 'moss')
    add_sphere(p, (-0.50, 0.16, 0.0), (0.25, 0.34, 0.40), 'bark')
    add_sphere(p, (0.50, 0.16, 0.0), (0.25, 0.34, 0.40), 'bark')
    add_sphere(p, (0, 0.10, 0.45), (0.42, 0.34, 0.22), 'bark')
    for i, z in enumerate([-0.42, -0.18, 0.06, 0.30, 0.48]):
        x = 0.26 if i % 2 == 0 else -0.26
        base_y = 0.58 + 0.06 * (i % 2)
        add_taper(p, (x * 0.6, base_y, z), (x, base_y + 0.34, z + 0.10), 0.062, 0.010, 'bark')
        add_sphere(p, (x * 0.6, base_y - 0.02, z), (0.16, 0.10, 0.16), 'moss')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.56, 0.34, -0.28), (0.16, 0.18, 0.20), 'moss')
        add_sphere(p, (side * 0.44, 0.16, 0.02), (0.30, 0.32, 0.46), 'hide')
        add_sphere(p, (side * 0.22, 0.48, 0.22), (0.22, 0.18, 0.34), 'hide')
    add_sphere(p, (0, 0.30, 0.32), (0.34, 0.24, 0.40), 'hide')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.18, 0.42, 0.18), (0.16, 0.30, 0.34), 'hide')
        add_sphere(p, (side * 0.52, 0.02, 0.20), (0.22, 0.20, 0.40), 'hide')
        add_sphere(p, (side * 0.48, -0.22, 0.55), (0.20, 0.24, 0.34), 'hide')
        add_box(p, (side * 0.36, 0.42, 0.18), (0.26, 0.10, 0.34), 'bark', rot=(0, 0, side * 14), bevel=0.025)
    add_box(p, (0, 0.54, 0.30), (0.28, 0.09, 0.40), 'bark', bevel=0.025)
    return finish(p, 'BrambleSpine')

def build_chest():
    p = []
    bramble_hide_blob(p, (0, 0.0, 0.0), (0.86, 0.72, 0.68))
    for side in (-1.0, 1.0):
        bramble_hide_blob(p, (side * 0.56, 0.24, 0.02), (0.40, 0.44, 0.46))
        add_sphere(p, (side * 0.70, 0.26, 0.03), (0.22, 0.30, 0.34), 'bark')
        add_sphere(p, (side * 0.50, 0.50, 0.12), (0.24, 0.16, 0.26), 'moss')
        add_taper(p, (side * 0.66, 0.30, 0.08), (side * 0.95, 0.64, 0.22), 0.085, 0.012, 'bark')
        add_taper(p, (side * 0.74, 0.16, -0.10), (side * 1.02, 0.26, -0.28), 0.060, 0.010, 'bark')
    add_sphere(p, (0, 0.48, 0.16), (0.58, 0.24, 0.44), 'moss')
    add_sphere(p, (0, -0.42, -0.10), (0.50, 0.22, 0.42), 'bark')
    add_sphere(p, (0, 0.12, -0.52), (0.46, 0.34, 0.18), 'bark')
    for x in (-0.22, 0.0, 0.22):
        add_taper(p, (x, 0.62, -0.26), (x * 1.5, 0.96, -0.38), 0.055, 0.009, 'bark')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.38, 0.32, -0.78), (0.34, 0.30, 0.34), 'hide')
        add_sphere(p, (side * 0.82, 0.46, -0.92), (0.36, 0.40, 0.40), 'hide')
        add_sphere(p, (side * 0.96, 0.02, -1.02), (0.28, 0.32, 0.30), 'hide')
        add_sphere(p, (side * 0.30, 0.58, -1.32), (0.24, 0.26, 0.24), 'hide')
        add_sphere(p, (side * 0.34, -0.02, -1.10), (0.24, 0.20, 0.24), 'hide')
        add_sphere(p, (side * 0.58, 0.02, -1.16), (0.18, 0.20, 0.26), 'hide')
        add_sphere(p, (side * 1.03, 0.16, -0.92), (0.24, 0.28, 0.26), 'hide')
        add_box(p, (side * 0.78, 0.58, -0.92), (0.34, 0.12, 0.30), 'bark', rot=(0, 0, side * 18), bevel=0.03)
        add_box(p, (side * 0.62, -0.08, -1.02), (0.26, 0.10, 0.24), 'bark', rot=(0, 0, side * 12), bevel=0.025)
    add_box(p, (0, 0.64, -0.78), (0.34, 0.10, 0.44), 'bark', bevel=0.03)
    return finish(p, 'BrambleChest')

def build_neck():
    p = []
    bramble_hide_blob(p, (0, 0.02, 0.06), (0.44, 0.42, 0.48))
    add_sphere(p, (0, 0.28, 0.14), (0.36, 0.26, 0.38), 'moss')
    add_sphere(p, (-0.34, 0.10, 0.10), (0.18, 0.26, 0.28), 'moss')
    add_sphere(p, (0.34, 0.10, 0.10), (0.18, 0.26, 0.28), 'moss')
    add_sphere(p, (0, -0.26, 0.04), (0.28, 0.18, 0.34), 'bark')
    for side in (-1.0, 1.0):
        add_taper(p, (side * 0.26, 0.22, 0.24), (side * 0.44, 0.48, 0.38), 0.060, 0.010, 'bark')
        add_sphere(p, (side * 0.24, 0.06, 0.10), (0.20, 0.28, 0.22), 'hide')
        add_sphere(p, (side * 0.16, -0.18, 0.16), (0.18, 0.20, 0.24), 'hide')
    add_sphere(p, (0, 0.10, 0.26), (0.26, 0.24, 0.28), 'hide')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.16, 0.20, 0.24), (0.14, 0.16, 0.20), 'hide')
        add_sphere(p, (side * 0.28, -0.14, 0.12), (0.16, 0.26, 0.20), 'hide')
    nb = []
    nd = []
    for i in range(18):
        a = math.pi * (0.12 + 1.76 * float(i) / 17.0)
        nb.append((math.cos(a) * 0.30, 0.13 + math.sin(a) * 0.24, 0.22 + math.sin(a) * 0.16))
        nd.append((math.cos(a) * 0.42, 0.48 + math.sin(a) * 0.40, 0.72))
    for i in range(10):
        t = float(i) / 9.0
        nb.append((-0.26 + 0.52 * t, 0.02 + 0.04 * math.sin(i * 2.1), 0.34))
        nd.append((-0.18 + 0.36 * t, 0.22, 0.85))
    add_fur_tufts(p, nb, nd, 0.32, 0.052, ('hide', 'hide', 'bark', 'hide', 'moss'))
    return finish(p, 'BrambleNeck')

def build_head():
    p = []
    bramble_hide_blob(p, (0, 0.02, 0.02), (0.39, 0.35, 0.42))
    bramble_hide_blob(p, (0, -0.08, -0.42), (0.25, 0.22, 0.36))
    add_sphere(p, (0, -0.10, -0.72), (0.16, 0.12, 0.11), 'hide')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.105, -0.07, -0.78), (0.045, 0.035, 0.030), 'claw')
        add_sphere(p, (side * 0.18, 0.18, -0.24), (0.19, 0.10, 0.19), 'bark', rot=(0, 0, side * 14))
        add_sphere(p, (side * 0.31, 0.0, -0.14), (0.14, 0.22, 0.22), 'bark')
        add_sphere(p, (side * 0.23, 0.10, -0.29), (0.085, 0.080, 0.080), 'hide')
        add_sphere(p, (side * 0.21, 0.085, -0.34), (0.058, 0.055, 0.050), 'eye')
        add_taper(p, (side * 0.27, 0.20, -0.05), (side * 0.46, 0.44, 0.10), 0.105, 0.020, 'bark')
        add_taper(p, (side * 0.20, 0.09, -0.55), (side * 0.17, 0.03, -0.66), 0.035, 0.008, 'ivory')
        add_sphere(p, (side * 0.24, 0.26, 0.04), (0.11, 0.10, 0.15), 'moss')
    for x in (-0.11, 0.0, 0.11):
        add_taper(p, (x, -0.13, -0.55), (x, -0.23, -0.62), 0.030, 0.008, 'ivory')
    add_sphere(p, (0, 0.28, 0.02), (0.24, 0.12, 0.26), 'moss')
    add_sphere(p, (0, 0.20, -0.35), (0.14, 0.08, 0.22), 'bark')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.25, 0.02, -0.30), (0.14, 0.18, 0.18), 'hide')
        add_sphere(p, (side * 0.20, 0.16, -0.10), (0.13, 0.16, 0.18), 'hide')
    add_sphere(p, (0, 0.08, 0.22), (0.24, 0.18, 0.22), 'hide')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.30, -0.04, -0.18), (0.12, 0.16, 0.16), 'hide')
        add_sphere(p, (side * 0.16, 0.20, -0.26), (0.11, 0.13, 0.12), 'hide')
        add_box(p, (side * 0.24, 0.16, -0.32), (0.10, 0.08, 0.12), 'bark', rot=(0, 0, side * 12), bevel=0.014)
    add_box(p, (0, 0.26, -0.10), (0.22, 0.075, 0.24), 'bark', bevel=0.022)
    hb = []
    hd = []
    for side in (-1.0, 1.0):
        for i in range(7):
            hb.append((side * (0.27 + 0.03 * math.cos(i * 1.3)), -0.04 + 0.11 * i / 6.0 + 0.04 * math.sin(i * 1.7), 0.06 + 0.035 * i))
            hd.append((side * 0.62, 0.12 + 0.10 * math.cos(i), 0.78))
        hb.append((side * 0.32, 0.20, -0.10))
        hd.append((side * 0.55, 0.55, 0.35))
    add_fur_tufts(p, hb, hd, 0.27, 0.040, ('hide', 'bark', 'hide', 'moss'))
    return finish(p, 'BrambleHead')

def build_jaw():
    p = []
    bramble_hide_blob(p, (0, -0.02, -0.30), (0.25, 0.13, 0.35))
    add_sphere(p, (0, -0.09, -0.52), (0.20, 0.09, 0.16), 'bark')
    for side in (-1.0, 1.0):
        add_taper(p, (side * 0.19, 0.00, -0.42), (side * 0.27, 0.20, -0.61), 0.075, 0.050, 'ivory')
        add_taper(p, (side * 0.27, 0.20, -0.61), (side * 0.23, 0.43, -0.55), 0.050, 0.012, 'ivory')
        add_sphere(p, (side * 0.16, 0.08, -0.33), (0.10, 0.09, 0.14), 'bark')
    for x in (-0.14, -0.05, 0.05, 0.14):
        add_taper(p, (x, 0.04, -0.50), (x, 0.14, -0.55), 0.028, 0.007, 'ivory')
    for side in (-1.0, 1.0):
        add_sphere(p, (side * 0.20, 0.02, -0.24), (0.12, 0.14, 0.16), 'hide')
    return finish(p, 'BrambleJaw')

def build_crest():
    p = []
    add_sphere(p, (0, 0.05, 0.02), (0.23, 0.13, 0.25), 'moss')
    add_taper(p, (0, 0.00, 0.02), (0, 0.36, 0.12), 0.085, 0.050, 'bark')
    add_taper(p, (0, 0.36, 0.12), (0, 0.62, -0.02), 0.050, 0.009, 'ivory')
    add_taper(p, (0.02, 0.28, 0.10), (0.18, 0.42, 0.19), 0.040, 0.008, 'bark')
    for side in (-1.0, 1.0):
        add_taper(p, (side * 0.13, -0.02, 0.06), (side * 0.32, 0.27, 0.16), 0.075, 0.045, 'bark')
        add_taper(p, (side * 0.32, 0.27, 0.16), (side * 0.40, 0.50, 0.04), 0.045, 0.008, 'ivory')
        add_taper(p, (side * 0.25, 0.17, 0.13), (side * 0.44, 0.24, 0.24), 0.035, 0.007, 'bark')
        add_sphere(p, (side * 0.24, 0.07, 0.04), (0.13, 0.09, 0.16), 'moss')
    return finish(p, 'BrambleCrest')

def build_upper(name, out, front):
    p = []
    bramble_hide_blob(p, (0, -0.02, 0.0), (0.33, 0.42, 0.36))
    add_sphere(p, (out * 0.17, 0.06, 0.02), (0.18, 0.28, 0.30), 'bark')
    add_sphere(p, (0, 0.30, 0.04), (0.22, 0.13, 0.24), 'moss')
    add_taper(p, (out * 0.20, 0.14, 0.10), (out * 0.44, 0.38, 0.22), 0.060, 0.010, 'bark')
    add_sphere(p, (0, -0.20, 0.0), (0.28, 0.22, 0.30), 'hide')
    add_taper(p, (out * 0.10, -0.24, 0.12), (out * 0.24, -0.38, 0.30), 0.040, 0.008, 'bark')
    add_sphere(p, (0, -0.10, -0.04), (0.25, 0.30, 0.22), 'hide')
    add_sphere(p, (out * 0.10, -0.02, 0.12), (0.18, 0.24, 0.18), 'hide')
    add_sphere(p, (-out * 0.06, -0.10, -0.10), (0.18, 0.24, 0.16), 'hide')
    add_sphere(p, (out * 0.06, -0.16, 0.02), (0.15, 0.20, 0.16), 'hide')
    return finish(p, name)

def build_lower(name, out, front):
    p = []
    bramble_hide_blob(p, (0, -0.18, 0.02), (0.23, 0.36, 0.25))
    add_sphere(p, (0, -0.18, -0.17), (0.17, 0.26, 0.12), 'bark')
    add_sphere(p, (out * 0.12, -0.20, 0.08), (0.10, 0.16, 0.16), 'moss')
    bramble_hide_blob(p, (0, -0.51, -0.14), (0.27, 0.15, 0.38))
    for x in (-0.16, 0.0, 0.16):
        add_taper(p, (x, -0.54, -0.42), (x, -0.58, -0.70), 0.060, 0.014, 'claw')
        add_taper(p, (x, -0.54, -0.41), (x, -0.56, -0.53), 0.068, 0.040, 'ivory')
    add_taper(p, (out * 0.17, -0.45, -0.10), (out * 0.30, -0.48, -0.34), 0.045, 0.010, 'claw')
    add_taper(p, (0, -0.36, 0.12), (0, -0.42, 0.34), 0.050, 0.010, 'bark')
    add_sphere(p, (0, -0.18, 0.02), (0.20, 0.28, 0.20), 'hide')
    add_sphere(p, (out * 0.08, -0.26, 0.10), (0.14, 0.20, 0.14), 'hide')
    add_sphere(p, (0, -0.22, 0.08), (0.14, 0.22, 0.13), 'hide')
    return finish(p, name)

def build_tail(name, delta, r0, r1, club=False):
    p = []
    dx, dy, dz = delta
    add_sphere(p, (0, 0, 0), (r0 * 1.06, r0 * 1.06, r0 * 1.06), 'hide')
    add_taper(p, (0, 0, 0), (dx * 0.92, dy * 0.92, dz * 0.92), r0, r1, 'hide', seg=14)
    add_sphere(p, (dx * 0.42, dy * 0.42 + 0.10, dz * 0.42), (r0 * 0.72, 0.12, r1 * 0.85), 'bark')
    add_sphere(p, (dx * 0.38, dy * 0.38 + 0.16, dz * 0.38), (0.13, 0.08, 0.16), 'moss')
    add_sphere(p, (dx * 0.30, dy * 0.30, dz * 0.30), (r0 * 0.85, r0 * 0.75, r1 * 1.0), 'hide')
    add_sphere(p, (dx * 0.62, dy * 0.62, dz * 0.62), (r0 * 0.62, r0 * 0.55, r1 * 0.80), 'hide')
    add_sphere(p, (dx * 0.18, dy * 0.18, dz * 0.18), (r0 * 0.92, r0 * 0.86, r1 * 1.05), 'hide')
    add_sphere(p, (dx * 0.48, dy * 0.48, dz * 0.48), (r0 * 0.70, r0 * 0.62, r1 * 0.86), 'hide')
    add_box(p, (dx * 0.30, dy * 0.30 + 0.22, dz * 0.30), (r0 * 1.10, 0.07, r1 * 0.55), 'bark', bevel=0.018)
    add_box(p, (dx * 0.62, dy * 0.62 + 0.14, dz * 0.62), (r0 * 0.75, 0.06, r1 * 0.45), 'bark', bevel=0.015)
    for side in (-1.0, 1.0):
        add_taper(p, (side * r0 * 0.5, 0.04, dz * 0.45), (side * r0 * 1.35, 0.26, dz * 0.60), 0.038, 0.008, 'bark')
    for side in (-1.0, 1.0):
        for frac in (0.18, 0.42, 0.66, 0.88):
            bx = dx * frac + side * r0 * 0.40
            by = dy * frac + 0.05
            bz = dz * frac
            add_taper(p, (bx, by, bz), (bx + side * 0.22, by + 0.12, bz + 0.16), 0.038, 0.006, 'hide' if frac < 0.5 else 'bark', seg=8)
    if club:
        bramble_hide_blob(p, (0, -0.18, 0.33), (0.37, 0.30, 0.41))
        add_sphere(p, (0, -0.10, 0.34), (0.30, 0.22, 0.32), 'bark')
        add_sphere(p, (0, -0.34, 0.34), (0.22, 0.14, 0.26), 'moss')
        dirs = [
            (0.0, 0.30, 0.15), (0.30, 0.18, 0.10), (-0.30, 0.18, 0.10),
            (0.24, 0.06, 0.34), (-0.24, 0.06, 0.34), (0.0, 0.00, 0.42),
            (0.0, 0.18, -0.34), (0.28, 0.02, -0.18), (-0.28, 0.02, -0.18),
        ]
        for dx2, dy2, dz2 in dirs:
            bx = dx2 * 0.45
            by = -0.18 + dy2 * 0.45
            bz = 0.33 + dz2 * 0.45
            tx = dx2 * 1.20
            ty = -0.18 + dy2 * 1.20
            tz = 0.33 + dz2 * 1.20
            add_taper(p, (bx, by, bz), (tx, ty, tz), 0.062, 0.010, 'bark')
            add_taper(p, ((bx + tx) * 0.5, (by + ty) * 0.5, (bz + tz) * 0.5), (tx, ty, tz), 0.034, 0.006, 'ivory')
    return finish(p, name)

def build_monster():
    clear()
    build_materials('monster')
    build_hips()
    build_spine()
    build_chest()
    build_neck()
    build_head()
    build_jaw()
    build_crest()
    build_upper('BrambleLegFLUpper', -1.0, True)
    build_lower('BrambleLegFLLower', -1.0, True)
    build_upper('BrambleLegFRUpper', 1.0, True)
    build_lower('BrambleLegFRLower', 1.0, True)
    build_upper('BrambleLegBLUpper', -1.0, False)
    build_lower('BrambleLegBLLower', -1.0, False)
    build_upper('BrambleLegBRUpper', 1.0, False)
    build_lower('BrambleLegBRLower', 1.0, False)
    build_tail('BrambleTail1', (0.0, -0.16, 0.57), 0.26, 0.20, False)
    build_tail('BrambleTail2', (0.0, -0.26, 0.55), 0.20, 0.15, False)
    build_tail('BrambleTail3', (0.0, -0.30, 0.52), 0.15, 0.11, False)
    build_tail('BrambleTail4', (0.0, 0.0, 0.0), 0.11, 0.11, True)
    export_glb('brambletusk.glb')

if __name__ == '__main__':
    build_hunter()
    build_monster()
    print('CHARACTER_BUILD_OK')
