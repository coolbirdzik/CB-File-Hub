"""Builds PC VR mode's cinema (windows/vr_mode/environment.cpp) in Blender and
renders the pictures the shader draws it from: a private theatre with one
lounge chair, seen from the viewer's eyes.

  blender -b --factory-startup -P bake_cinema.py -- <mode> <work dir> <out dir>

<mode> still: two perspective pictures, to judge the look;
       bake:  cinema_room_*.jpg, the room without the chair, 360 degrees;
              cinema_chair_*.jpg, the chair alone, the half below the horizon;
              each lit by the room's lamps (lamps) and by a white screen
              (screen); cinema_chair_depth.png, the chair's 0.25 m / distance
              (red) and where it is (green).
<work dir> holds the chair and the material photographs (bake_cinema.sh).

Metres. X right, Y ahead (the app's -Z), Z up, the eyes at the origin.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

MODE, WORK, OUT = sys.argv[sys.argv.index('--') + 1:][:3]
WORK, OUT = os.path.abspath(WORK), os.path.abspath(OUT)

# The room. Keep SCREEN_* in step with kCinemaScreen* in layout.h, the rest with
# cinema() in environment.cpp.
SCREEN_Y, SCREEN_Z, SCREEN_W, SCREEN_H = 6.5, 0.75, 10.6, 5.96
HALF_W, FRONT, BACK, TOP = 7.2, 6.75, -4.4, 4.5
FLOOR = -1.2
STEPS = [(1.7, -1.6), (2.15, -2.0), (2.6, -2.45)]  # (from y, floor height)
EXPOSURE = 1.5  # the shader's kExposure[1]
DEPTH_UNIT = 0.25

random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = scene.collection


# ------------------------------------------------------------- materials
def image(path, colour=True):
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = 'sRGB' if colour else 'Non-Color'
    return img


def material(name, colour=(0.5, 0.5, 0.5), rough=0.8, photo=None, tile=1.0, gain=1.0, sat=1.0,
             bump=1.0, sheen=0.0, metal=0.0, tint=None, turn=False):
    """A surface; [photo]: <WORK>/<photo>_diff.jpg and _nor.jpg, [tile] metres wide."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value = (*colour, 1)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    if sheen:
        p.inputs['Sheen Weight'].default_value = sheen
        p.inputs['Sheen Roughness'].default_value = 0.45
    if photo:
        uv = nt.nodes.new('ShaderNodeUVMap')
        mp = nt.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = (1 / tile, 1 / tile, 1)
        if turn:
            mp.inputs['Rotation'].default_value = (0, 0, math.pi / 2)
        nt.links.new(uv.outputs[0], mp.inputs['Vector'])
        tex = nt.nodes.new('ShaderNodeTexImage')
        tex.image = image(os.path.join(WORK, photo + '_diff.jpg'))
        nt.links.new(mp.outputs[0], tex.inputs[0])
        hsv = nt.nodes.new('ShaderNodeHueSaturation')
        hsv.inputs['Saturation'].default_value = sat
        hsv.inputs['Value'].default_value = gain
        nt.links.new(tex.outputs['Color'], hsv.inputs['Color'])
        out = hsv.outputs[0]
        if tint:
            mix = nt.nodes.new('ShaderNodeMix')
            mix.data_type = 'RGBA'
            mix.blend_type = 'MULTIPLY'
            mix.inputs['Factor'].default_value = 1
            mix.inputs['B'].default_value = (*tint, 1)
            nt.links.new(out, mix.inputs['A'])
            out = mix.outputs['Result']
        nt.links.new(out, p.inputs['Base Color'])
        nor = nt.nodes.new('ShaderNodeTexImage')
        nor.image = image(os.path.join(WORK, photo + '_nor.jpg'), False)
        nt.links.new(mp.outputs[0], nor.inputs[0])
        nm = nt.nodes.new('ShaderNodeNormalMap')
        nm.inputs['Strength'].default_value = bump
        nt.links.new(nor.outputs['Color'], nm.inputs['Color'])
        nt.links.new(nm.outputs[0], p.inputs['Normal'])
    return m


def glow(name, colour, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    e = nt.nodes.new('ShaderNodeEmission')
    e.inputs[0].default_value = (*colour, 1)
    e.inputs[1].default_value = strength
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(e.outputs[0], o.inputs[0])
    return m


WARM = (1.0, 0.60, 0.30)
FABRIC = material('fabric', photo='velour_velvet', tile=1.3, sat=0.0, gain=0.55,
                  tint=(0.40, 0.25, 0.21), sheen=0.25)
WINE = material('wine', photo='velour_velvet', tile=1.1, sat=0.8, gain=0.42, sheen=0.12)
WALNUT = material('walnut', photo='dark_wood', tile=1.6, rough=0.42, gain=1.0, sat=0.62, bump=0.6)
SLAT = material('slat', photo='dark_wood', tile=1.6, rough=0.45, gain=1.3, sat=0.62, bump=0.5, turn=True)
CARPET = material('carpet', photo='dirty_carpet', tile=1.1, rough=1.0, sat=0.15, gain=0.75,
                  tint=(0.52, 0.27, 0.25), bump=1.5, sheen=0.15)
PLASTER = material('ceiling', photo='plastered_wall_02', tile=2.5, rough=0.9, sat=0.2, gain=0.13)
BLACK = material('black', (0.006, 0.006, 0.007), 0.9)
METAL = material('metal', (0.035, 0.026, 0.018), 0.45, metal=0.9)


# -------------------------------------------------------------- geometry
def box(name, lo, hi, mat, bevel=0.0, segments=3):
    """A box with UVs in metres, so every material keeps its scale."""
    lo, hi = Vector(lo), Vector(hi)
    me = bpy.data.meshes.new(name)
    v = [(x, y, z) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me.from_pydata(v, [], f)
    uv = me.uv_layers.new()
    shift = (random.random() * 3, random.random() * 3)
    for poly in me.polygons:
        a = max(range(3), key=lambda i: abs(poly.normal[i]))
        for li in poly.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co
            s, t = ((c.y, c.z), (c.x, c.z), (c.x, c.y))[a]
            uv.data[li].uv = (s + shift[0], t + shift[1])
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)
    me.materials.append(mat)
    if bevel:
        b = o.modifiers.new('bevel', 'BEVEL')
        b.width, b.segments = bevel, segments
        me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
        o.modifiers.new('wn', 'WEIGHTED_NORMAL')
    return o


def curtain(name, x0, x1, y, z0, z1, mat):
    """Gathered velvet: folds that deepen and wander towards the hem."""
    nx, nz = int((x1 - x0) * 90), 40
    verts, faces, uvs = [], [], []
    ph = random.random() * 9
    arc = 0.0
    for i in range(nx + 1):
        x = x0 + (x1 - x0) * i / nx
        for j in range(nz + 1):
            h = j / nz  # 0 at the hem
            a = x * 17 + ph + 0.9 * math.sin(x * 3.1 + ph) + 0.35 * math.sin(h * 3 + x * 5) * (1 - h)
            d = (0.105 + 0.035 * math.sin(x * 4.7 + ph)) * (math.sin(a) + 0.28 * math.sin(2 * a + 1))
            verts.append((x + 0.02 * math.cos(a), y + d * (1.0 - 0.25 * h), z0 + (z1 - z0) * h))
            uvs.append((arc, (z1 - z0) * h))
        arc += (x1 - x0) / nx * 1.8
    for i in range(nx):
        for j in range(nz):
            k = i * (nz + 1) + j
            faces.append((k, k + nz + 1, k + nz + 2, k + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    uv = me.uv_layers.new()
    for l in me.loops:
        uv.data[l.index].uv = uvs[l.vertex_index]
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)


def cylinder(name, centre, radius, height, mat):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=radius, depth=height, location=centre)
    o = bpy.context.object
    o.data.materials.append(mat)
    b = o.modifiers.new('bevel', 'BEVEL')
    b.width, b.segments = 0.004, 2
    bpy.ops.object.shade_smooth_by_angle(angle=0.6)
    return o


house = []  # the room's own lamps


def spot(at, to, watts, angle, blend=0.6, size=0.03, colour=WARM):
    d = bpy.data.lights.new('spot', 'SPOT')
    d.energy, d.spot_size, d.spot_blend, d.shadow_soft_size, d.color = watts, math.radians(angle), blend, size, colour
    o = bpy.data.objects.new('spot', d)
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(o)
    house.append(o)


def strip(lo, hi, strength, colour=WARM):
    o = box('strip', lo, hi, glow('led', colour, strength))
    house.append(o)
    return o


LOW = STEPS[-1][1]
# Floor: the chair's platform and the steps down to the screen.
box('platform', (-HALF_W, BACK, LOW - 1), (HALF_W, STEPS[0][0], FLOOR), CARPET, 0.015)
for i, (y, z) in enumerate(STEPS):
    end = STEPS[i + 1][0] if i + 1 < len(STEPS) else FRONT + 0.5
    box('step', (-HALF_W, y - 0.02, LOW - 1), (HALF_W, end, z), CARPET, 0.015)
    above = STEPS[i - 1][1] if i else FLOOR
    # A light under each nosing.
    strip((-HALF_W + 0.9, y + 0.001, above - 0.055), (HALF_W - 0.9, y + 0.012, above - 0.045), 30.0)
    box('nosing', (-HALF_W + 0.85, y - 0.03, above - 0.042), (HALF_W - 0.85, y + 0.03, above + 0.006),
        METAL, 0.004)

# Outer shell.
for s in (-1, 1):
    box('side', (s * HALF_W, BACK - 0.5, LOW - 1), (s * (HALF_W + 0.3), FRONT + 0.5, TOP + 1), BLACK)
box('backwall', (-HALF_W - 1, BACK - 0.3, LOW - 1), (HALF_W + 1, BACK, TOP + 1), BLACK)
box('frontwall', (-HALF_W - 1, FRONT, LOW - 1), (HALF_W + 1, FRONT + 0.3, TOP + 1), BLACK)
box('slab', (-HALF_W - 1, BACK - 1, TOP + 0.45), (HALF_W + 1, FRONT + 1, TOP + 0.7), PLASTER)


# Walls: padded fabric panels between columns of walnut slats, each column
# with an up-and-down lamp.
def wall(point, length, columns, low_at):
    """[point](u, out, z) -> position: [u] along the wall, [out] into the room."""
    def wbox(name, u0, u1, d0, d1, z0, z1, mat, bevel=0.0, segments=3):
        a, b = point(u0, d0, z0), point(u1, d1, z1)
        return box(name, [min(p, q) for p, q in zip(a, b)], [max(p, q) for p, q in zip(a, b)],
                   mat, bevel, segments)
    edges = [0.0]
    for c in columns:
        edges += [c - 0.32, c + 0.32]
    edges.append(length)
    for i in range(0, len(edges), 2):
        u0, u1 = edges[i], edges[i + 1]
        if u1 - u0 < 0.1:
            continue
        n = max(1, round((u1 - u0) / 1.35))
        w = (u1 - u0) / n
        for k in range(n):
            a, b = u0 + k * w + 0.012, u0 + (k + 1) * w - 0.012
            base = low_at((a + b) / 2)
            wbox('dado', a, b, 0.0, 0.05, base, FLOOR + 0.75, WALNUT, 0.004)
            z = FLOOR + 0.80
            for h in (1.55, 1.55, 1.75):
                wbox('panel', a, b, 0.0, 0.075, z + 0.012, z + h - 0.012, FABRIC, 0.022, 4)
                z += h
        wbox('rail', u0, u1, 0.0, 0.075, FLOOR + 0.75, FLOOR + 0.79, WALNUT, 0.006)
    for c in columns:
        base = low_at(c)
        for k in range(11):
            u = c - 0.29 + k * 0.058
            wbox('slat', u - 0.017, u + 0.017, 0.0, 0.06, base, TOP + 0.4, SLAT, 0.004, 2)
        z = FLOOR + 2.05
        cylinder('lamp', point(c, 0.145, z), 0.055, 0.30, METAL)
        wbox('arm', c - 0.02, c + 0.02, 0.05, 0.11, z - 0.03, z + 0.03, METAL, 0.004)
        for s in (-1, 1):
            disc = cylinder('bulb', point(c, 0.145, z + s * 0.1505), 0.042, 0.002, glow('bulb', WARM, 20))
            house.append(disc)
            spot(point(c, 0.145, z + s * 0.16), point(c, 0.10, z + s * 2), 85 if s > 0 else 60, 84)


def floor_at(y):
    z = FLOOR
    for a, b in STEPS:
        if y > a - 0.7:
            z = b
    return z


span = FRONT - BACK - 1.0  # up to the curtains
cols = [1.35, 4.05, 6.75, 9.3]
for s in (-1, 1):
    wall(lambda u, d, z, s=s: (s * (HALF_W - d), BACK + u, z), span, cols, lambda u: floor_at(BACK + u))
wall(lambda u, d, z: (-HALF_W + u, BACK + d, z), 2 * HALF_W, [2.2, 2 * HALF_W - 2.2], lambda u: FLOOR)
# The projection window.
box('port', (-0.55, BACK + 0.05, 1.95), (0.55, BACK + 0.11, 2.55), METAL, 0.012)
box('portglass', (-0.48, BACK + 0.10, 2.02), (0.48, BACK + 0.115, 2.48), material('glass', (0.01, 0.012, 0.016), 0.08))

# Ceiling: a dropped border around a raised middle, lit from the gap.
bx, b0, b1 = 5.1, BACK + 2.1, FRONT - 2.4
for lo, hi in (((-HALF_W, BACK, TOP), (-bx, FRONT, TOP + 0.12)), ((bx, BACK, TOP), (HALF_W, FRONT, TOP + 0.12)),
               ((-bx, BACK, TOP), (bx, b0, TOP + 0.12)), ((-bx, b1, TOP), (bx, FRONT, TOP + 0.12))):
    box('soffit', lo, hi, PLASTER, 0.006)
for lo, hi in (((-bx - 0.12, b0, TOP + 0.13), (-bx - 0.08, b1, TOP + 0.15)), ((bx + 0.08, b0, TOP + 0.13), (bx + 0.12, b1, TOP + 0.15)),
               ((-bx, b0 - 0.12, TOP + 0.13), (bx, b0 - 0.08, TOP + 0.15)), ((-bx, b1 + 0.08, TOP + 0.13), (bx, b1 + 0.12, TOP + 0.15))):
    strip(lo, hi, 45.0)
for x in (-6.15, 6.15):
    for y in (-2.4, 0.4, 3.2):
        cylinder('trim', (x, y, TOP), 0.06, 0.012, METAL)
        house.append(cylinder('down', (x, y, TOP - 0.005), 0.042, 0.006, glow('down', WARM, 8)))
        spot((x, y, TOP - 0.02), (x, y, 0), 70, 66)

# A soft pool of light on the chair.
house.append(cylinder('down', (0, 0.5, TOP + 0.445), 0.05, 0.006, glow('down', WARM, 8)))
spot((0, 0.5, TOP + 0.42), (0, 0.25, -1), 130, 34, 1.0, 0.05)

# The screen's wall: curtains, a velvet header, black masking.
for s in (-1, 1):
    a, b = sorted((s * (SCREEN_W / 2 + 0.12), s * HALF_W))
    curtain('curtain', a, b, FRONT - 0.42, LOW + 0.02, TOP + 0.02, WINE)
    # Lamps in the ceiling that graze the folds.
    for k in (0.28, 0.72):
        x = a + (b - a) * k
        house.append(cylinder('down', (x, FRONT - 1.15, TOP - 0.005), 0.042, 0.006, glow('down', WARM, 8)))
        spot((x, FRONT - 1.15, TOP - 0.02), (x, FRONT - 0.35, -0.6), 120, 64, 1.0)
box('masking', (-SCREEN_W / 2 - 0.35, FRONT - 0.2, LOW), (SCREEN_W / 2 + 0.35, FRONT - 0.15, TOP), BLACK)
box('header', (-SCREEN_W / 2 - 0.3, FRONT - 0.32, SCREEN_Z + SCREEN_H / 2 + 0.1), (SCREEN_W / 2 + 0.3, FRONT - 0.2, TOP + 0.05), FABRIC, 0.02)
# A low stage under the screen.
box('stage', (-HALF_W, FRONT - 0.75, LOW - 0.1), (HALF_W, FRONT, SCREEN_Z - SCREEN_H / 2 - 0.1), WALNUT, 0.012)

# The chair.
with bpy.data.libraries.load(os.path.join(WORK, 'chair', 'chair.blend')) as (src, dst):
    dst.objects = [n for n in src.objects if 'chair' in n]
chair = list(dst.objects)
for o in chair:
    col.objects.link(o)
    o.rotation_euler = (0, 0, math.pi)
    o.location = (0, 0.12, FLOOR + 0.001)
for img in bpy.data.images:
    if 'lounge_chair' in img.name:
        img.filepath = os.path.join(WORK, 'chair', 'textures', os.path.basename(img.filepath.replace('\\', '/')))

# The light of the app's picture: a white rectangle the camera does not see.
d = bpy.data.lights.new('screen', 'AREA')
d.shape, d.size, d.size_y, d.energy, d.color = 'RECTANGLE', SCREEN_W * 0.92, SCREEN_H * 0.92, 420, (0.88, 0.93, 1.0)
screen = bpy.data.objects.new('screen', d)
screen.location = (0, SCREEN_Y - 0.05, SCREEN_Z)
screen.rotation_euler = (-math.pi / 2, 0, 0)  # shines towards -Y
screen.visible_camera = False
col.objects.link(screen)

# ---------------------------------------------------------------- render
world = bpy.data.worlds.new('w')
scene.world = world
world.use_nodes = True
for n in world.node_tree.nodes:
    if n.type == 'BACKGROUND':
        n.inputs[1].default_value = 0.0
scene.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
prefs.compute_device_type = 'OPTIX'
prefs.get_devices()
for dev in prefs.devices:
    dev.use = dev.type == 'OPTIX'
c = scene.cycles
c.device = 'GPU'
c.use_denoising = True
c.denoiser = 'OPENIMAGEDENOISE'
c.max_bounces, c.diffuse_bounces, c.glossy_bounces = 10, 8, 4
c.sample_clamp_indirect = 4.0
scene.view_settings.view_transform = 'Raw'
scene.render.image_settings.file_format = 'OPEN_EXR'
scene.render.image_settings.color_depth = '32'
cam_data = bpy.data.cameras.new('cam')
cam = bpy.data.objects.new('cam', cam_data)
col.objects.link(cam)
scene.camera = cam
cam_data.clip_start = 0.01


def render(name, w, h, samples):
    c.samples = samples
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = os.path.join(OUT, name + '.exr')
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(scene.render.filepath, check_existing=False)
    img.colorspace_settings.name = 'Non-Color'
    a = np.empty(len(img.pixels), np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(-1, w, 4)


def light(lamps, projector):
    for o in house:
        o.hide_render = not lamps
    screen.hide_render = not projector


def tonemap(x):
    """The shader's aces() and sRGB, at its exposure."""
    x = np.maximum(x, 0) * EXPOSURE
    y = np.clip((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0, 1)
    return np.where(y <= 0.0031308, y * 12.92, 1.055 * np.power(np.maximum(y, 1e-9), 1 / 2.4) - 0.055)


def save(name, a, kind):
    h, w = a.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    out = np.ones((h, w, 4), np.float32)
    out[:, :, :3] = a
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(OUT, name)
    img.file_format = kind
    img.save(quality=95)
    bpy.data.images.remove(img)


if MODE == 'still':
    cam_data.lens_unit = 'FOV'
    cam_data.angle = math.radians(100)
    for name, yaw, pitch in (('ahead', 0, -8), ('down', 0, -45), ('side', -70, 5), ('back', 180, -8)):
        cam.rotation_euler = (math.radians(90 + pitch), 0, math.radians(yaw))
        light(True, False)
        a = render('still_house', 1200, 846, 160)
        light(False, True)
        b = render('still_screen', 1200, 846, 160)
        save(f'still_{name}.png', tonemap((a + b)[:, :, :3]), 'PNG')
        save(f'still_{name}_dim.png', tonemap((a + 0.35 * b)[:, :, :3]), 'PNG')
elif MODE == 'bake':
    # Keep room, seat and depth at the same angular resolution. Doubling
    # both axes gives four times as many pixels for the denoiser to work with.
    width, height, samples = 8192, 4096, 192

    def spread(rgba, steps=24):
        """Colour without its coverage, continued outwards past the edges, so
        that filtering there does not pull in black."""
        a = rgba[:, :, 3:]
        known = a[:, :, 0] > 0.3
        c3 = np.where(known[:, :, None], rgba[:, :, :3] / np.maximum(a, 1e-3), 0)
        for _ in range(steps):
            total, count = np.zeros_like(c3), np.zeros(known.shape, np.float32)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                k = np.roll(known, (dy, dx), (0, 1))
                total += np.roll(c3, (dy, dx), (0, 1)) * k[:, :, None]
                count += k
            new = ~known & (count > 0)
            c3[new] = total[new] / count[new][:, None]
            known |= new
        return c3

    cam_data.type = 'PANO'
    cam_data.panorama_type = 'EQUIRECTANGULAR'
    cam.rotation_euler = (math.pi / 2, 0, 0)
    for o in chair:
        o.visible_camera = False
    for name, lamps in (('lamps', True), ('screen', False)):
        light(lamps, not lamps)
        save(f'cinema_room_{name}.jpg', tonemap(render('room', width, height, samples)[:, :, :3]), 'JPEG')
    # The chair by itself: the room lights it but is not in the picture.
    for o in scene.objects:
        o.visible_camera = o in chair
    scene.render.film_transparent = True
    r = scene.render
    r.use_border = r.use_crop_to_border = True
    r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = 0, 1, 0, 0.5
    for name, lamps in (('lamps', True), ('screen', False)):
        light(lamps, not lamps)
        save(f'cinema_chair_{name}.jpg', tonemap(spread(render('chair', width, height, samples))), 'JPEG')
    # Distances: an emission of DEPTH_UNIT / distance.
    m = bpy.data.materials.new('distance')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    cd = nt.nodes.new('ShaderNodeCameraData')
    dv = nt.nodes.new('ShaderNodeMath')
    dv.operation = 'DIVIDE'
    dv.inputs[0].default_value = DEPTH_UNIT
    nt.links.new(cd.outputs['View Distance'], dv.inputs[1])
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(dv.outputs[0], em.inputs[0])
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(em.outputs[0], o.inputs[0])
    scene.view_layers[0].material_override = m
    c.use_denoising = False
    c.max_bounces = 0
    a = render('depth', width, height, 32)
    out = spread(a)
    out[:, :, 1] = a[:, :, 3]
    out[:, :, 2] = 0
    print('chair', a.shape, DEPTH_UNIT / out[:, :, 0].max(), 'm near')
    save('cinema_chair_depth.png', np.clip(out, 0, 1), 'PNG')
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'cinema.blend'))
