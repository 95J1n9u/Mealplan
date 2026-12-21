"""잇츠플랜 3D 이모지 렌더 (든든이와 같은 빛·재질 느낌). 토스페이스 대신 앱에서 써요.

app/tool/emoji3d 에서:
    uv run --python 3.11 --with bpy --with pillow python render.py --out raw [--only 1f957,2b50]
    uv run --with pillow python crop.py raw ../../assets/emoji

파일 이름은 이모지 코드포인트(FE0F 뺀 소문자 16진수)예요: 🥗 → 1f957.png.
새 이모지는 ICONS에 모델 함수를 더하고 위 두 줄을 다시 돌려요.
"""

import math
import sys
from pathlib import Path

import bpy

# isort: split
import bmesh
from mathutils import Vector

OUT = Path(sys.argv[sys.argv.index("--out") + 1])


def hex_rgb(h, a=1.0):
    h = h.lstrip("#")
    srgb = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (*lin, a)


def mat(name, color, rough=0.55, coat=0.3, sss=0.0, emit=0.0, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = hex_rgb(color)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.1
    b.inputs["Metallic"].default_value = metal
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.3, 0.25, 0.2)
        b.inputs["Subsurface Scale"].default_value = 0.1
    if emit:
        b.inputs["Emission Color"].default_value = hex_rgb(color)
        b.inputs["Emission Strength"].default_value = emit
    return m


def smooth(o, sub=2):
    for p in o.data.polygons:
        p.use_smooth = True
    if sub:
        m = o.modifiers.new("sub", "SUBSURF")
        m.levels = m.render_levels = sub
    return o


def give(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)
    return o


def sphere(loc, scale, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    o.rotation_euler = rot
    for p in o.data.polygons:
        p.use_smooth = True
    return give(o, m)


def cyl(loc, r, depth, m, rot=(0, 0, 0), bevel=0.04, verts=64, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc)
    else:
        bpy.ops.mesh.primitive_cone_add(
            vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc
        )
    o = bpy.context.active_object
    o.rotation_euler = rot
    if bevel:
        b = o.modifiers.new("bev", "BEVEL")
        b.width = bevel
        b.segments = 5
        b.limit_method = "ANGLE"
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.shade_auto_smooth() if hasattr(o.data, "shade_auto_smooth") else None
    return give(o, m)


def box(loc, size, m, bevel=0.12, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.active_object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True)
    b = o.modifiers.new("bev", "BEVEL")
    b.width = bevel
    b.segments = 6
    for p in o.data.polygons:
        p.use_smooth = True
    return give(o, m)


def torus(loc, R, r, m, rot=(0, 0, 0), scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=R, minor_radius=r, major_segments=64, minor_segments=24, location=loc
    )
    o = bpy.context.active_object
    o.rotation_euler = rot
    o.scale = scale
    for p in o.data.polygons:
        p.use_smooth = True
    return give(o, m)


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.curves):
        for x in list(block):
            if x.users == 0:
                block.remove(x)


def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = hex_rgb("#EEF3FB")
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = w
    return sc


def lights_camera(sc, elev=0.35, dist=11.0, lens=85, target_z=0.0):
    for name, loc, e, size, col in (
        ("key", (-4, -5, 6), 450, 8, "#FFFFFF"),
        ("fill", (5, -4, 1), 140, 8, "#EAF2FF"),
        ("rim", (2, 5, 4), 220, 6, "#FFFFFF"),
    ):
        d = bpy.data.lights.new(name, "AREA")
        d.energy = e
        d.size = size
        d.color = hex_rgb(col)[:3]
        o = bpy.data.objects.new(name, d)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -dist * math.cos(elev), dist * math.sin(elev) + target_z)
    co.rotation_euler = (
        (Vector((0, 0, target_z)) - co.location).to_track_quat("-Z", "Y").to_euler()
    )
    sc.collection.objects.link(co)
    sc.camera = co


# ---------------------------------------------------------------- 이모지


def salad():
    bowl_m = mat("bowl", "#F4F8FF", rough=0.3, coat=0.6)
    band_m = mat("band", "#3182F6", rough=0.35, coat=0.5)
    # 그릇: 아래 반구를 두께 있게
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1.25)
    o = bpy.context.active_object
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.05], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.scale = (1, 1, 0.85)
    sol = o.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.08
    smooth(o, 2)
    give(o, bowl_m)
    torus((0, 0, -0.55), 1.05, 0.06, band_m, scale=(1, 1, 1))
    # 잎채소
    greens = [mat("g1", "#5CC463", rough=0.5, sss=0.2), mat("g2", "#8EDB6B", rough=0.5, sss=0.2)]
    leaves = [
        (-0.6, 0.15, 0.15, 20, 35), (0.55, 0.25, 0.18, -25, -35), (0.0, 0.45, 0.3, 5, -20),
        (-0.2, -0.3, 0.25, 40, 40), (0.6, -0.35, 0.12, -50, 30), (-0.75, -0.35, 0.05, 70, 45),
        (0.1, 0.0, 0.42, 15, 10), (-0.35, 0.35, 0.38, -30, -25),
    ]  # fmt: skip
    for i, (x, y, z, a, tilt) in enumerate(leaves):
        sphere(
            (x, y, z), (0.6, 0.36, 0.1), greens[i % 2],
            rot=(math.radians(tilt), math.radians(a / 2), math.radians(a)),
        )  # fmt: skip
    red = mat("tom", "#F04452", rough=0.2, coat=0.8)
    for x, y, z in ((0.2, -0.5, 0.45), (-0.45, -0.55, 0.38), (0.55, -0.05, 0.5)):
        sphere((x, y, z), (0.2, 0.2, 0.2), red)
    corn = mat("corn", "#FFC83D", rough=0.4, coat=0.4)
    for x, y in ((-0.2, 0.05), (-0.05, 0.12), (-0.3, -0.05), (0.25, 0.35), (0.35, 0.2)):
        sphere((x, y, 0.55), (0.08, 0.08, 0.07), corn)
    return dict(elev=0.7, dist=12, target_z=-0.05)


def egg():
    pan = mat("pan", "#3B4351", rough=0.35, coat=0.6)
    cyl((0, 0, -0.1), 1.3, 0.22, pan, bevel=0.08)
    inner = mat("inner", "#2A303B", rough=0.5)
    cyl((0, 0, 0.0), 1.15, 0.04, inner, bevel=0.0)
    box((1.45, 1.25, -0.05), (1.1, 0.28, 0.16), mat("handle", "#2B6BD9", rough=0.4, coat=0.5),
        bevel=0.07, rot=(0, 0, math.radians(45)))  # fmt: skip
    white = mat("white", "#FFFFFF", rough=0.35, coat=0.3, sss=0.3)
    for x, y, s in ((0.0, 0.0, (0.82, 0.72, 0.1)), (0.25, 0.3, (0.5, 0.45, 0.1)),
                    (-0.3, -0.2, (0.55, 0.5, 0.1))):  # fmt: skip
        sphere((x, y, 0.08), s, white)
    sphere((0.05, 0.02, 0.2), (0.34, 0.34, 0.24), mat("yolk", "#FFB21E", rough=0.12, coat=1.0))
    return dict(elev=0.75, dist=12, target_z=0.0)


def bulb():
    glass = mat("glass", "#FFD54A", rough=0.15, coat=1.0, emit=0.25)
    sphere((0, 0, 0.45), (0.85, 0.85, 0.85), glass)
    cyl((0, 0, -0.3), 0.42, 0.62, glass, bevel=0.0, r2=0.66)
    metal = mat("base", "#B7C1CF", rough=0.3, metal=0.8)
    cyl((0, 0, -0.85), 0.42, 0.5, metal, bevel=0.03)
    for z in (-0.68, -0.85, -1.02):
        torus((0, 0, z), 0.42, 0.045, metal)
    cyl((0, 0, -1.17), 0.2, 0.14, mat("tip", "#4E5968", rough=0.4), bevel=0.04)
    fil = mat("fil", "#FF9F1C", emit=3.0)
    torus((0, -0.2, 0.3), 0.18, 0.025, fil, rot=(math.radians(80), 0, 0))
    return dict(elev=0.2, dist=12, target_z=-0.15)


def gift():
    blue = mat("box", "#3182F6", rough=0.4, coat=0.5)
    box((0, 0, -0.35), (1.7, 1.7, 1.3), blue, bevel=0.12)
    box((0, 0, 0.42), (1.95, 1.95, 0.38), mat("lid", "#4D94F8", rough=0.4, coat=0.5),
        bevel=0.1)  # fmt: skip
    rib = mat("rib", "#FFD43B", rough=0.3, coat=0.6)
    box((0, 0, -0.18), (0.36, 1.99, 1.64), rib, bevel=0.05)
    box((0, 0, -0.18), (1.99, 0.36, 1.64), rib, bevel=0.05)
    for a in (-1, 1):
        torus((a * 0.38, 0, 0.82), 0.36, 0.11, rib,
              rot=(math.radians(90), math.radians(a * 25), 0), scale=(1.0, 0.75, 1.0))  # fmt: skip
    sphere((0, 0, 0.72), (0.2, 0.2, 0.18), rib)
    return dict(elev=0.35, dist=12.5, target_z=0.0)


def star():
    pts = []
    for i in range(10):
        r = 1.25 if i % 2 == 0 else 0.56
        a = math.pi / 2 + i * math.pi / 5
        pts.append((r * math.cos(a), r * math.sin(a)))
    mesh = bpy.data.meshes.new("star")
    bm = bmesh.new()
    vs = [bm.verts.new((x, 0, z)) for x, z in pts]
    f = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y += 0.45
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, -0.225, 0))
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("star", mesh)
    bpy.context.scene.collection.objects.link(o)
    b = o.modifiers.new("bev", "BEVEL")
    b.width = 0.16
    b.segments = 8
    for p in o.data.polygons:
        p.use_smooth = True
    sub = o.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    give(o, mat("star", "#FFC83D", rough=0.25, coat=0.8))
    o.rotation_euler = (0, 0, math.radians(-8))
    return dict(elev=0.15, dist=12, target_z=0.0)


def scale_icon():
    """⚖️ 저울 (몸 유지하기)."""
    gold = mat("gold", "#FFC83D", rough=0.25, coat=0.8)
    blue = mat("blue", "#3182F6", rough=0.35, coat=0.6)
    cyl((0, 0, -1.05), 0.75, 0.2, blue, bevel=0.07)
    cyl((0, 0, -0.2), 0.09, 1.6, gold, bevel=0.0)
    box((0, 0, 0.6), (2.5, 0.16, 0.14), gold, bevel=0.06)
    sphere((0, 0, 0.72), (0.18, 0.18, 0.18), gold)
    for x in (-1.15, 1.15):
        for dx in (-0.28, 0.28):
            cyl((x + dx / 2, 0, 0.3), 0.025, 0.62, gold, rot=(0, math.radians(dx * 50), 0), bevel=0)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=0.5)
        o = bpy.context.active_object
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.02], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        o.location = (x, 0, 0.02)
        o.scale = (1, 1, 0.45)
        o.modifiers.new("sol", "SOLIDIFY").thickness = 0.05
        smooth(o, 2)
        give(o, blue)
    return dict(elev=0.25, dist=12, target_z=-0.1)


def dumbbell():
    """🏋️ 아령 (근육 늘리기). 부품을 빈 물체 하나에 묶어 통째로 기울여요."""
    bar = mat("bar", "#B7C1CF", rough=0.25, metal=0.8)
    grip = mat("grip", "#8B95A1", rough=0.5, metal=0.6)
    blue = mat("plate", "#3182F6", rough=0.35, coat=0.6)
    dark = mat("plate2", "#1B64DA", rough=0.35, coat=0.6)
    rot = (0, math.radians(90), 0)
    parts = [cyl((0, 0, 0), 0.12, 2.6, bar, rot=rot, bevel=0.03),
             cyl((0, 0, 0), 0.16, 0.9, grip, rot=rot, bevel=0.04)]  # fmt: skip
    for x in (-1, 1):
        parts += [
            cyl((x * 0.62, 0, 0), 0.24, 0.12, bar, rot=rot, bevel=0.04),  # 안쪽 고정 링
            cyl((x * 0.82, 0, 0), 0.7, 0.28, blue, rot=rot, bevel=0.08),
            cyl((x * 1.08, 0, 0), 0.52, 0.24, dark, rot=rot, bevel=0.07),
            cyl((x * 1.3, 0, 0), 0.2, 0.18, bar, rot=rot, bevel=0.05),  # 끝 마개
        ]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in parts:
        o.parent = pivot
    # 오른쪽 끝을 위로 25° 들고, 30° 돌려 원판 앞면이 조금 보이게
    pivot.rotation_euler = (0, math.radians(-25), math.radians(30))
    return dict(elev=0.3, dist=12, target_z=0.0)


def chart_card(bars: bool):
    card = mat("card", "#FFFFFF", rough=0.4, coat=0.4)
    box((0, 0.1, 0), (2.4, 0.2, 2.2), card, bevel=0.18)
    grid = mat("grid", "#E5E8EB", rough=0.6)
    for z in (-0.45, 0.05, 0.55):
        box((0, -0.01, z), (1.9, 0.02, 0.03), grid, bevel=0.0)
    if bars:
        for x, h, c in ((-0.6, 0.7, "#90C2FF"), (0.0, 1.15, "#4D94F8"), (0.6, 1.6, "#1B64DA")):
            box((x, -0.12, -0.85 + h / 2), (0.42, 0.25, h), mat(c, c, rough=0.35, coat=0.6),
                bevel=0.08)  # fmt: skip
        return
    line = mat("line", "#3182F6", rough=0.3, coat=0.6)
    pts = [(-0.85, -0.6), (-0.3, -0.15), (0.1, -0.35), (0.75, 0.45)]
    for (x1, z1), (x2, z2) in zip(pts, pts[1:], strict=False):
        length = math.hypot(x2 - x1, z2 - z1)
        ang = math.atan2(z2 - z1, x2 - x1)
        cyl(((x1 + x2) / 2, -0.15, (z1 + z2) / 2), 0.09, length, line,
            rot=(0, math.pi / 2 - ang, 0), bevel=0)  # fmt: skip
        sphere((x1, -0.15, z1), (0.09, 0.09, 0.09), line)
    tip = mat("tip", "#F04452", rough=0.3, coat=0.6)
    ang = math.atan2(0.8, 0.65)
    cyl((0.85, -0.15, 0.6), 0.24, 0.32, tip, rot=(0, math.pi / 2 - ang, 0), bevel=0.02, r2=0.0)


def chart_up():
    """📈 오르는 그래프 (체중 늘리기)."""
    chart_card(False)
    return dict(elev=0.12, dist=12, target_z=0.0)


def chart_bars():
    """📊 막대 그래프 (7일 식단)."""
    chart_card(True)
    return dict(elev=0.12, dist=12, target_z=0.0)


def memo():
    """📝 메모장과 연필 (무제한 바꾸기)."""
    paper = mat("paper", "#FFFFFF", rough=0.45, coat=0.3)
    box((0, 0, -0.1), (1.8, 0.16, 2.2), paper, bevel=0.14, rot=(0, math.radians(-6), 0))
    clip = mat("clip", "#3182F6", rough=0.35, coat=0.6)
    box((-0.1, -0.05, 1.0), (1.9, 0.26, 0.32), clip, bevel=0.1, rot=(0, math.radians(-6), 0))
    line = mat("line", "#D1D6DB", rough=0.6)
    for i, z in enumerate((0.5, 0.1, -0.3, -0.7)):
        w = 1.2 if i < 3 else 0.7
        box((-0.05 - (1.2 - w) / 2, -0.09, z), (w, 0.02, 0.08), line, bevel=0.0,
            rot=(0, math.radians(-6), 0))  # fmt: skip
    # 원뿔은 아래 반지름(r)이 먼저, 위 반지름(r2)이 나중이에요
    # 연필: 세로(z축)로 부품을 쌓아 빈 물체에 묶고 통째로 기울여요 (심은 왼쪽 아래, 지우개는 오른쪽 위)
    parts = [
        cyl((0, 0, 0), 0.16, 1.5, mat("pencil", "#FFC83D", rough=0.35, coat=0.6), bevel=0.02, verts=6),
        cyl((0, 0, -0.95), 0.05, 0.4, mat("wood", "#F3D2A2", rough=0.6), bevel=0, r2=0.16, verts=6),
        cyl((0, 0, -1.21), 0.004, 0.12, mat("lead", "#4E5968", rough=0.4), bevel=0, r2=0.05),
        cyl((0, 0, 0.83), 0.165, 0.16, mat("band", "#C9D1DB", rough=0.25, metal=0.8), bevel=0.02),
        cyl((0, 0, 1.03), 0.16, 0.24, mat("eraser", "#F7A1A9", rough=0.6), bevel=0.05),
    ]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in parts:
        o.parent = pivot
    pivot.location = (0.55, -0.45, -0.05)
    pivot.rotation_euler = (math.radians(-10), math.radians(40), 0)
    return dict(elev=0.15, dist=12, target_z=0.0)


def sparkles():
    """✨ 반짝임 (AI 식단)."""
    def spark(loc, r, color):
        pts = []
        for i in range(8):
            rr = r if i % 2 == 0 else r * 0.28
            a = math.pi / 2 + i * math.pi / 4
            pts.append((rr * math.cos(a), rr * math.sin(a)))
        mesh = bpy.data.meshes.new("sp")
        bm = bmesh.new()
        f = bm.faces.new([bm.verts.new((x, 0, z)) for x, z in pts])
        ext = bmesh.ops.extrude_face_region(bm, geom=[f])
        for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
            v.co.y += r * 0.3
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, -r * 0.15, 0))
        bm.to_mesh(mesh)
        bm.free()
        o = bpy.data.objects.new("sp", mesh)
        bpy.context.scene.collection.objects.link(o)
        o.location = loc
        b = o.modifiers.new("bev", "BEVEL")
        b.width = r * 0.1
        b.segments = 6
        for p in o.data.polygons:
            p.use_smooth = True
        give(o, mat("sp" + color, color, rough=0.2, coat=0.9))

    spark((-0.25, 0, -0.15), 1.15, "#FFC83D")
    spark((0.85, 0.1, 0.8), 0.55, "#4D94F8")
    spark((0.8, 0.1, -0.85), 0.38, "#FFC83D")
    return dict(elev=0.1, dist=12, target_z=0.0)


def parcel():
    """📦 택배 상자 (오프라인)."""
    kraft = mat("kraft", "#D9A066", rough=0.7, coat=0.1)
    box((0, 0, -0.1), (1.9, 1.7, 1.5), kraft, bevel=0.1)
    tape = mat("tape", "#B88049", rough=0.4, coat=0.4)
    box((0, 0, 0.66), (0.42, 1.72, 0.03), tape, bevel=0.0)
    box((0, -0.86, 0.45), (0.42, 0.03, 0.45), tape, bevel=0.0)
    label = mat("label", "#FFFFFF", rough=0.5)
    box((0.55, -0.86, -0.35), (0.55, 0.03, 0.38), label, bevel=0.03)
    for i, z in enumerate((-0.27, -0.37, -0.45)):
        box((0.52, -0.885, z), (0.38 if i else 0.3, 0.01, 0.04), mat("ln", "#8B95A1"), bevel=0)
    return dict(elev=0.4, dist=12.5, target_z=-0.1)


def folder():
    """🗂️ 폴더 (지난 식단)."""
    back = mat("back", "#1B64DA", rough=0.35, coat=0.5)
    box((0, 0.15, 0), (2.3, 0.14, 1.7), back, bevel=0.12)
    box((-0.6, 0.15, 0.85), (0.9, 0.14, 0.4), back, bevel=0.1)
    paper = mat("paper", "#FFFFFF", rough=0.45)
    box((0.05, 0.03, 0.2), (1.9, 0.05, 1.4), paper, bevel=0.05, rot=(0, math.radians(-3), 0))
    front = mat("front", "#4D94F8", rough=0.35, coat=0.6)
    box((0, -0.1, -0.2), (2.4, 0.14, 1.45), front, bevel=0.12, rot=(math.radians(8), 0, 0))
    return dict(elev=0.2, dist=12, target_z=0.0)


# ---------------------------------------------------------------- 요리 (요리 탭 메뉴 아이콘)


def open_bowl(radius, color, band, z=0.0, depth=0.85):
    """위가 뚫린 그릇 (아래 반구에 두께를 줘요)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=radius, location=(0, 0, z))
    o = bpy.context.active_object
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.05], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.scale = (1, 1, depth)
    o.modifiers.new("sol", "SOLIDIFY").thickness = 0.08
    smooth(o, 2)
    give(o, mat("bowl" + color, color, rough=0.3, coat=0.6))
    if band:
        torus((0, 0, z - radius * depth * 0.45), radius * 0.86, 0.06, mat("band" + band, band, rough=0.35, coat=0.5))
    return o


def prism(pts, thick, z, m, bevel=0.06):
    """바닥 모양(pts, x·y)을 z 위로 thick만큼 세운 판."""
    mesh = bpy.data.meshes.new("pr")
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((x, y, z)) for x, y in pts])
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += thick
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("pr", mesh)
    bpy.context.scene.collection.objects.link(o)
    b = o.modifiers.new("bev", "BEVEL")
    b.width = bevel
    b.segments = 5
    for p in o.data.polygons:
        p.use_smooth = True
    return give(o, m)


def rice_bowl():
    """🍚 밥 (밥·덮밥·죽)."""
    open_bowl(1.2, "#3182F6", "#FFFFFF")
    rice = mat("rice", "#E4EAF3", rough=0.5, coat=0.2, sss=0.3)
    grain = mat("grain", "#FFFFFF", rough=0.3, coat=0.6)
    sphere((0, 0, 0.1), (1.08, 1.08, 0.62), rice)
    import random

    rnd = random.Random(3)
    for _ in range(60):
        a, r = rnd.uniform(0, 2 * math.pi), math.sqrt(rnd.uniform(0, 1)) * 0.9
        x, y = r * math.cos(a), r * math.sin(a)
        zz = 0.1 + 0.62 * math.sqrt(max(0.0, 1 - (r / 1.08) ** 2))
        sphere((x, y, zz), (0.13, 0.065, 0.06), grain, rot=(0.3, 0.2, rnd.uniform(0, math.pi)))
    return dict(elev=0.3, dist=12, target_z=-0.1)


def noodles():
    """🍜 면 (국수·라면·파스타)."""
    open_bowl(1.25, "#F4F8FF", "#3182F6")
    cyl((0, 0, -0.05), 1.12, 0.06, mat("broth", "#F2A65A", rough=0.15, coat=0.8), bevel=0)
    nood = mat("nood", "#FFE08A", rough=0.4, coat=0.3)
    for i in range(7):
        a = i * 0.9
        torus((0.25 * math.cos(a) - 0.1, 0.25 * math.sin(a), 0.0), 0.45, 0.05, nood,
              rot=(math.radians(8), math.radians(-6), a))  # fmt: skip
    white = mat("ew", "#FFFFFF", rough=0.35, sss=0.3)
    sphere((0.55, -0.35, 0.08), (0.32, 0.26, 0.1), white)
    sphere((0.55, -0.35, 0.14), (0.15, 0.13, 0.07), mat("yolk", "#FFB21E", rough=0.15, coat=1.0))
    green = mat("onion", "#5CC463", rough=0.4)
    for x, y in ((-0.5, -0.45), (-0.3, -0.6), (-0.65, -0.2)):
        cyl((x, y, 0.08), 0.07, 0.06, green, bevel=0.01)
    stick = mat("stick", "#C98A4B", rough=0.5, coat=0.3)
    for dx in (0.0, 0.16):
        cyl((0.35 + dx, 0.55, 0.9), 0.045, 2.2, stick, rot=(math.radians(-25), math.radians(35), 0), bevel=0.01)
    return dict(elev=0.5, dist=12.5, target_z=0.0)


def stew_pot():
    """🍲 찌개·국·조림·찜."""
    pot = mat("pot", "#3182F6", rough=0.35, coat=0.6)
    cyl((0, 0, -0.35), 1.15, 0.95, pot, bevel=0.12)
    for x in (-1, 1):
        torus((x * 1.2, 0, -0.05), 0.2, 0.07, pot, rot=(math.radians(90), 0, 0))
    cyl((0, 0, 0.1), 1.02, 0.06, mat("soup", "#E8553D", rough=0.15, coat=0.8), bevel=0)
    tofu = mat("tofu", "#FFF8EC", rough=0.5, sss=0.2)
    for x, y, a in ((-0.35, 0.1, 10), (0.25, 0.3, -20), (0.1, -0.35, 30)):
        box((x, y, 0.16), (0.34, 0.34, 0.2), tofu, bevel=0.04, rot=(0, 0, math.radians(a)))
    green = mat("onion", "#5CC463", rough=0.4)
    for x, y in ((0.5, -0.1), (-0.5, -0.35), (0.6, 0.45), (-0.2, 0.55)):
        cyl((x, y, 0.15), 0.08, 0.06, green, bevel=0.01)
    return dict(elev=0.45, dist=12.5, target_z=-0.05)


def meat():
    """🍖 고기 구이·스테이크·튀김."""
    brown = mat("meat", "#B85A2E", rough=0.35, coat=0.6)
    bone = mat("bone", "#FFF8EC", rough=0.4, coat=0.3)
    rot = (0, math.radians(90), 0)
    parts = [
        sphere((0.4, 0, 0), (0.8, 0.66, 0.66), brown),
        cyl((-0.3, 0, 0), 0.2, 0.9, brown, rot=rot, bevel=0, r2=0.6),  # 뼈 쪽으로 좁아지는 살
        sphere((0.55, -0.35, 0.3), (0.3, 0.15, 0.14), mat("shine", "#D4733F", rough=0.3, coat=0.7)),
        cyl((-1.0, 0, 0), 0.14, 0.9, bone, rot=rot, bevel=0.02),
        sphere((-1.5, 0.0, 0.13), (0.22, 0.22, 0.22), bone),
        sphere((-1.5, 0.0, -0.13), (0.22, 0.22, 0.22), bone),
    ]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in parts:
        o.parent = pivot
    pivot.rotation_euler = (0, math.radians(35), 0)
    return dict(elev=0.3, dist=12, target_z=0.0)


def fish():
    """🐟 생선 구이·조림."""
    body = mat("fish", "#5B9BEA", rough=0.3, coat=0.7)
    belly = mat("belly", "#DCEBFF", rough=0.35, coat=0.5)
    sphere((0, 0, 0), (1.15, 0.42, 0.68), body)
    sphere((0.05, -0.08, -0.2), (0.95, 0.36, 0.42), belly)
    prism([(-1.0, 0), (-1.65, 0.6), (-1.5, 0), (-1.65, -0.6)], 0.16, -0.08, body, bevel=0.05).rotation_euler = (
        math.radians(90), 0, 0)  # fmt: skip
    prism([(-0.4, 0.55), (0.2, 0.9), (0.4, 0.55)], 0.1, -0.05, body, bevel=0.04).rotation_euler = (
        math.radians(90), 0, 0)  # fmt: skip
    sphere((0.7, -0.33, 0.18), (0.16, 0.1, 0.16), mat("eye", "#FFFFFF", rough=0.3))
    sphere((0.73, -0.41, 0.18), (0.08, 0.05, 0.08), mat("pupil", "#191F28", rough=0.2, coat=1.0))
    return dict(elev=0.1, dist=12, target_z=0.0)


def sandwich():
    """🥪 샌드위치·토스트·빵."""
    tri = [(-1.1, -0.75), (1.1, -0.75), (0.0, 1.0)]
    big = [(-1.2, -0.82), (1.2, -0.82), (0.0, 1.1)]
    layers = [
        (tri, 0.28, -0.5, mat("bread", "#F3C98B", rough=0.6, coat=0.2), 0.1),
        (big, 0.08, -0.22, mat("lettuce", "#5CC463", rough=0.5), 0.04),
        (tri, 0.1, -0.14, mat("tomato", "#F04452", rough=0.25, coat=0.7), 0.04),
        (big, 0.06, -0.04, mat("cheese", "#FFC83D", rough=0.35, coat=0.5), 0.03),
        (tri, 0.28, 0.02, mat("bread2", "#F3C98B", rough=0.6, coat=0.2), 0.1),
    ]
    parts = [prism(p, t, z, m, bevel=b) for p, t, z, m, b in layers]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in parts:
        o.parent = pivot
    pivot.rotation_euler = (math.radians(30), 0, math.radians(-35))
    return dict(elev=0.35, dist=12, target_z=0.0)


def plate():
    """🍽️ 접시와 포크·나이프 (그 밖의 메뉴)."""
    white = mat("plate", "#FFFFFF", rough=0.3, coat=0.6)
    cyl((0, 0, 0), 1.1, 0.12, white, bevel=0.05)
    torus((0, 0, 0.08), 0.95, 0.07, mat("rim", "#3182F6", rough=0.35, coat=0.5))
    cyl((0, 0, 0.07), 0.7, 0.02, mat("in", "#F2F4F6", rough=0.4), bevel=0)
    steel = mat("steel", "#B7C1CF", rough=0.25, metal=0.8)
    box((-1.45, 0, 0.0), (0.16, 1.6, 0.06), steel, bevel=0.03)
    for dx in (-0.06, 0.0, 0.06):
        box((-1.45 + dx, 0.95, 0.0), (0.035, 0.35, 0.05), steel, bevel=0.01)
    box((1.45, -0.15, 0.0), (0.16, 1.3, 0.06), steel, bevel=0.03)
    box((1.45, 0.7, 0.0), (0.24, 0.6, 0.05), steel, bevel=0.06)
    return dict(elev=0.8, dist=12.5, target_z=0.0)


ICONS = {
    "1f957": salad, "1f373": egg, "1f4a1": bulb, "1f381": gift, "2b50": star,
    "2696": scale_icon, "1f3cb": dumbbell, "1f4c8": chart_up, "1f4ca": chart_bars,
    "1f4dd": memo, "2728": sparkles, "1f4e6": parcel, "1f5c2": folder,
    "1f35a": rice_bowl, "1f35c": noodles, "1f372": stew_pot, "1f356": meat, "1f41f": fish,
    "1f96a": sandwich, "1f37d": plate,
}  # fmt: skip
ONLY = set(sys.argv[sys.argv.index("--only") + 1].split(",")) if "--only" in sys.argv else None


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for key, fn in ICONS.items():
        if ONLY and key not in ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sc = scene_setup()
        cam = fn()
        lights_camera(sc, **cam)
        sc.render.filepath = str(OUT / f"{key}.png")
        bpy.ops.render.render(write_still=True)
        print("렌더:", key, flush=True)


main()
