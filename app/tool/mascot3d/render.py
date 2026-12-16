"""든든이 3D 모델을 만들고 표정별 PNG와 앱 아이콘을 렌더링해요.

Blender(bpy) 파이썬 모듈로 돌려요. 저장소 맨 위에서:

    uv run --python 3.11 --with bpy --with pillow python app/tool/mascot3d/render.py

결과:
    app/assets/mascot/{basic,cheer,proud,worried}.png  (투명 배경, 바닥 그림자 포함)
    app/assets/icon/icon.png, icon_foreground.png       (그 뒤 app/에서 dart run flutter_launcher_icons)

빠르게 모양만 볼 때는 --preview <폴더> (작게, 샘플 적게).
"""

import math
import sys
from pathlib import Path

# bpy를 먼저 불러야 bmesh·mathutils가 생겨요
import bpy

# isort: split
import bmesh
from mathutils import Euler, Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]  # app/
MOODS = ["basic", "cheer", "proud", "worried"]

# 그릇: 반지름 1인 구를 세로로 살짝 눌러요. 입구는 z = CUT * SQ
SQ = 0.88
CUT = 0.5


def hex_rgb(h: str, a: float = 1.0):
    h = h.lstrip("#")
    srgb = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (*lin, a)


# ---------------------------------------------------------------- 재질


def material(name, color, rough=0.35, coat=0.0, sss=0.0, emit=0.0, alpha=1.0, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = hex_rgb(color)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.08
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.25, 0.22, 0.2)
        b.inputs["Subsurface Scale"].default_value = 0.08
    if emit:
        b.inputs["Emission Color"].default_value = hex_rgb(color)
        b.inputs["Emission Strength"].default_value = emit
    if trans:
        b.inputs["Transmission Weight"].default_value = trans
        b.inputs["IOR"].default_value = 1.33
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
    return m


# ---------------------------------------------------------------- 도형 도우미


def shade_smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def link(obj, coll):
    for c in obj.users_collection:
        c.objects.unlink(obj)
    coll.objects.link(obj)
    return obj


def ellipsoid(name, loc, scale, mat, coll, rot=(0, 0, 0), seg=48):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.rotation_euler = rot
    shade_smooth(o)
    o.data.materials.append(mat)
    return link(o, coll)


def bowl_point(x, z, out=0.0):
    """그릇 바깥 면(타원체) 위 앞쪽 점과 바깥 방향."""
    y = -math.sqrt(max(1e-6, 1 - x * x - (z / SQ) ** 2))
    n = Vector((x, y, z / (SQ * SQ))).normalized()
    return Vector((x, y, z)) + n * out, n


def facing(n: Vector) -> Euler:
    """물체의 -Y 축이 n을 보게 돌려요."""
    return Vector((0, -1, 0)).rotation_difference(n).to_euler()


def on_bowl(name, x, z, scale, mat, coll, out=0.0, spin=0.0):
    p, n = bowl_point(x, z, out)
    o = ellipsoid(name, p, scale, mat, coll)
    rot = facing(n).to_quaternion() @ Euler((0, spin, 0)).to_quaternion()
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = rot
    return o


def tube(name, pts, radius, mat, coll, cyclic=False, taper_end=False):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 8
    cu.use_fill_caps = True
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*p, 1)
        if taper_end:
            sp.points[i].radius = 1.0 - 0.15 * i / (len(pts) - 1)
    sp.use_cyclic_u = cyclic
    sp.use_endpoint_u = not cyclic
    sp.order_u = 4
    sp.resolution_u = 24
    o = bpy.data.objects.new(name, cu)
    o.data.materials.append(mat)
    coll.objects.link(o)
    return o


def face_curve(name, xz_pts, radius, mat, coll, out=0.012):
    pts = [tuple(bowl_point(x, z, out)[0]) for x, z in xz_pts]
    return tube(name, pts, radius, mat, coll)


# ---------------------------------------------------------------- 장면


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    base = bpy.data.collections.new("base")
    scene.collection.children.link(base)
    moods = {}
    for m in MOODS:
        c = bpy.data.collections.new(m)
        scene.collection.children.link(c)
        moods[m] = c

    M = {
        "bowl": material("bowl", "#3D8BFF", rough=0.28, coat=0.6),
        "bowl_in": material("bowl_in", "#2A6BE0", rough=0.35),
        "rim": material("rim", "#A8CFFF", rough=0.25, coat=0.5),
        "rice": material("rice", "#EEEBE4", rough=0.6, sss=0.3),
        "grain": material("grain", "#F7F5F0", rough=0.35, sss=0.4),
        "band": material("band", "#FF9419", rough=0.3, coat=0.4),
        "ink": material("ink", "#141B28", rough=0.12, coat=1.0),
        "white": material("white", "#FFFFFF", rough=0.2, emit=2.5),
        "mouth": material("mouth", "#3A1824", rough=0.3, coat=0.6),
        "tongue": material("tongue", "#FF6F86", rough=0.3, sss=0.3),
        "cheek": material("cheek", "#FF7F9C", rough=0.5, alpha=0.75),
        "star": material("star", "#FFC83D", rough=0.3, emit=1.2),
        "drop": material("drop", "#9CCBFF", rough=0.05, trans=0.7),
    }

    # 그릇: 위를 잘라낸 구 + 두께 + 매끈하게
    me = bpy.data.meshes.new("bowl")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=48, radius=1.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > CUT], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    bowl = bpy.data.objects.new("bowl", me)
    base.objects.link(bowl)
    bowl.scale = (1, 1, SQ)
    shade_smooth(bowl)
    me.materials.append(M["bowl"])
    me.materials.append(M["bowl_in"])
    sol = bowl.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.07
    sol.offset = -1
    sol.material_offset = 1
    sub = bowl.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2

    r_open = math.sqrt(1 - CUT * CUT)
    bpy.ops.mesh.primitive_torus_add(
        major_radius=r_open - 0.03,
        minor_radius=0.055,
        major_segments=96,
        minor_segments=24,
        location=(0, 0, CUT * SQ),
    )
    rim = link(bpy.context.active_object, base)
    rim.scale = (1, 1, 0.8)
    shade_smooth(rim)
    rim.data.materials.append(M["rim"])

    # 밥: 메타볼로 폭신한 봉우리를 만든 뒤 메시로
    mb = bpy.data.metaballs.new("rice")
    mb.resolution = mb.render_resolution = 0.035
    mb.threshold = 0.6
    for x, y, z, r in [
        (0, 0, 0.5, 1.05),
        (-0.5, -0.05, 0.72, 0.62),
        (0.5, -0.05, 0.72, 0.62),
        (-0.25, -0.1, 0.98, 0.6),
        (0.25, -0.1, 0.98, 0.6),
        (0.0, 0.1, 1.08, 0.58),
        (-0.3, 0.35, 0.82, 0.6),
        (0.3, 0.35, 0.82, 0.6),
        (0.0, -0.35, 0.78, 0.6),
        *[
            (0.6 * math.cos(a), 0.6 * math.sin(a), 0.55, 0.5)
            for a in [i * math.pi / 3 + 0.3 for i in range(6)]
        ],
    ]:
        e = mb.elements.new()
        e.co = (x, y, z)
        e.radius = r
        e.stiffness = 2.6
    mobj = bpy.data.objects.new("rice_mb", mb)
    base.objects.link(mobj)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    rice_me = bpy.data.meshes.new_from_object(mobj.evaluated_get(dg))
    bpy.data.objects.remove(mobj)
    # 그릇 밖으로 삐져나온 아래쪽은 잘라요 (입구보다 아래는 그릇 안)
    bm = bmesh.new()
    bm.from_mesh(rice_me)
    bmesh.ops.delete(
        bm,
        geom=[v for v in bm.verts if v.co.z < CUT * SQ - 0.12],
        context="VERTS",
    )
    for v in bm.verts:  # 입구 안쪽으로 오므려요
        lim = r_open + 0.01
        rr = math.hypot(v.co.x, v.co.y)
        if v.co.z < CUT * SQ + 0.1 and rr > lim:
            v.co.x *= lim / rr
            v.co.y *= lim / rr
    bm.to_mesh(rice_me)
    bm.free()
    rice = bpy.data.objects.new("rice", rice_me)
    base.objects.link(rice)
    shade_smooth(rice)
    rice_me.materials.append(M["rice"])
    sm = rice.modifiers.new("smooth", "CORRECTIVE_SMOOTH")
    sm.iterations = 4

    # 밥알: 표면에 쌀알을 흩뿌려요
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8)
    grain = bpy.context.active_object
    grain.name = "grain"
    grain.scale = (0.062, 0.032, 0.028)
    bpy.ops.object.transform_apply(scale=True)
    shade_smooth(grain)
    grain.data.materials.append(M["grain"])
    grain.hide_render = True
    link(grain, base)
    ps = rice.modifiers.new("grains", "PARTICLE_SYSTEM").particle_system
    st = ps.settings
    st.type = "HAIR"
    st.use_advanced_hair = True
    st.count = 1900
    st.hair_length = 1.0
    st.render_type = "OBJECT"
    st.instance_object = grain
    st.particle_size = 1.25
    st.size_random = 0.35
    st.use_rotations = True
    st.rotation_mode = "NOR"
    st.phase_factor_random = 2.0
    st.rotation_factor_random = 0.12
    st.emit_from = "FACE"
    st.use_even_distribution = True
    st.distribution = "JIT"
    st.use_emit_random = True
    # 그릇 테 근처에는 밥알을 뿌리지 않아요 (테 밖으로 흘러내린 것처럼 보여서)
    vg = rice.vertex_groups.new(name="top")
    for v in rice_me.vertices:
        w = min(1.0, max(0.0, (v.co.z - (CUT * SQ + 0.04)) / 0.08))
        vg.add([v.index], w, "REPLACE")
    ps.vertex_group_density = "top"

    # 머리띠: 밥 표면을 따라 도는 튜브 (앞이 살짝 아래로 기울어요)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    rice_eval = rice.evaluated_get(dg)
    tree = BVHTree.FromObject(rice_eval, dg)

    def rice_r(theta, z):
        d = Vector((math.cos(theta), math.sin(theta), 0))
        hit = tree.ray_cast(Vector((0, 0, z)), d)
        return (hit[0] - Vector((0, 0, z))).length if hit[0] else 0.8

    band_pts = []
    n = 40
    for i in range(n):
        t = 2 * math.pi * i / n
        z = 0.86 + 0.1 * math.sin(t) + 0.03 * math.cos(t)  # 앞(-y)이 낮게
        r = rice_r(t, z) + 0.035
        band_pts.append((r * math.cos(t), r * math.sin(t), z))
    tube("band", band_pts, 0.09, M["band"], base, cyclic=True)

    # 매듭과 꼬리 (오른쪽 앞)
    tk = -0.45
    zk = 0.86 + 0.1 * math.sin(tk) + 0.03 * math.cos(tk)
    rk = rice_r(tk, zk) + 0.07
    knot = Vector((rk * math.cos(tk), rk * math.sin(tk), zk))
    ellipsoid("knot", knot, (0.14, 0.12, 0.13), M["band"], base)
    out = Vector((math.cos(tk), math.sin(tk), 0))
    tube(
        "tail_up",
        [
            tuple(knot),
            tuple(knot + out * 0.18 + Vector((0.05, 0, 0.12))),
            tuple(knot + out * 0.32 + Vector((0.1, 0.02, 0.2))),
        ],
        0.085,
        M["band"],
        base,
        taper_end=True,
    )
    tube(
        "tail_down",
        [
            tuple(knot),
            tuple(knot + out * 0.18 + Vector((0.05, 0, -0.06))),
            tuple(knot + out * 0.3 + Vector((0.08, 0.04, -0.16))),
        ],
        0.08,
        M["band"],
        base,
        taper_end=True,
    )

    # 발
    for x in (-0.42, 0.42):
        ellipsoid("foot", (x, -0.08, -0.84), (0.25, 0.27, 0.13), M["bowl"], base)

    # 볼
    for x in (-0.55, 0.55):
        on_bowl("cheek", x, -0.16, (0.13, 0.02, 0.08), M["cheek"], base, out=0.0)

    # 표정별 부품
    for mood, coll in moods.items():
        build_mood(mood, coll, M)

    # 바닥 (그림자만 받아요)
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, -0.95))
    ground = link(bpy.context.active_object, base)
    ground.is_shadow_catcher = True

    return scene, moods


def eye(coll, M, x, z, w=0.11, h=0.14):
    on_bowl("eye", x, z, (w, 0.05, h), M["ink"], coll, out=-0.01)
    # 반짝이는 빛 둘
    p, _ = bowl_point(x + w * 0.35, z + h * 0.35, 0.04)
    ellipsoid("hl", p, (0.035, 0.02, 0.035), M["white"], coll, seg=16)
    p, _ = bowl_point(x - w * 0.3, z - h * 0.4, 0.035)
    ellipsoid("hl2", p, (0.016, 0.01, 0.016), M["white"], coll, seg=16)


def open_mouth(coll, M, z=-0.27):
    # 위가 평평한 D 모양 입: 타원체 위쪽 절반을 잘라요
    m = on_bowl("mouth", 0, z, (0.18, 0.045, 0.16), M["mouth"], coll, out=-0.015)
    bpy.ops.mesh.primitive_cube_add(size=1, location=bowl_point(0, z + 0.19, 0)[0])
    cutter = bpy.context.active_object
    cutter.scale = (0.5, 0.5, 0.4)
    cutter.rotation_euler = facing(bowl_point(0, z, 0)[1])
    cutter.hide_render = True
    cutter.hide_viewport = True
    link(cutter, coll)
    b = m.modifiers.new("cut", "BOOLEAN")
    b.operation = "DIFFERENCE"
    b.object = cutter
    t = on_bowl("tongue", 0, z - 0.1, (0.1, 0.03, 0.05), M["tongue"], coll, out=0.008)
    return m, t


def arms(coll, M, spots):
    for x, z, tilt in spots:
        ellipsoid(
            "arm",
            (x, -0.05, z),
            (0.17, 0.15, 0.22),
            M["bowl"],
            coll,
            rot=(0, tilt, 0),
        )


def build_mood(mood, coll, M):
    if mood in ("basic", "cheer"):
        for x in (-0.3, 0.3):
            eye(coll, M, x, 0.0)
    if mood == "basic":
        face_curve(
            "smile",
            [(-0.12, -0.2), (-0.06, -0.255), (0.0, -0.27), (0.06, -0.255), (0.12, -0.2)],
            0.024,
            M["ink"],
            coll,
        )
        arms(coll, M, [(-1.02, -0.12, 0.35), (1.02, -0.12, -0.35)])
    if mood == "cheer":
        open_mouth(coll, M)
        arms(coll, M, [(-1.08, 0.5, -0.45), (1.08, 0.5, 0.45)])
    if mood == "proud":
        for x in (-0.3, 0.3):
            face_curve(
                "happy_eye",
                [(x - 0.1, -0.02), (x - 0.05, 0.06), (x, 0.08), (x + 0.05, 0.06), (x + 0.1, -0.02)],
                0.03,
                M["ink"],
                coll,
            )
        open_mouth(coll, M)
        arms(coll, M, [(-1.02, -0.12, 0.35), (1.02, -0.12, -0.35)])
        for loc, s in [
            ((-1.3, -0.4, 1.05), 0.16),
            ((1.32, -0.4, 0.35), 0.11),
            ((-1.0, -0.4, 1.4), 0.09),
        ]:
            star(coll, M, loc, s)
    if mood == "worried":
        for x in (-0.3, 0.3):
            eye(coll, M, x, -0.04, w=0.095, h=0.12)
        face_curve("brow_l", [(-0.42, 0.1), (-0.3, 0.13), (-0.2, 0.19)], 0.022, M["ink"], coll)
        face_curve("brow_r", [(0.42, 0.1), (0.3, 0.13), (0.2, 0.19)], 0.022, M["ink"], coll)
        face_curve(
            "wavy",
            [(-0.13, -0.27), (-0.065, -0.22), (0.0, -0.25), (0.065, -0.28), (0.13, -0.23)],
            0.022,
            M["ink"],
            coll,
        )
        arms(coll, M, [(-0.98, -0.22, 0.55), (0.98, -0.22, -0.55)])
        drop(coll, M, (0.86, -0.55, 0.4))


def star(coll, M, loc, s):
    me = bpy.data.meshes.new("star")
    bm = bmesh.new()
    pts = []
    for i in range(8):
        a = math.pi / 2 + i * math.pi / 4
        r = s if i % 2 == 0 else s * 0.32
        pts.append(bm.verts.new((r * math.cos(a), 0, r * math.sin(a))))
    f = bm.faces.new(pts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y += s * 0.25
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("star", me)
    o.location = loc
    o.data.materials.append(M["star"])
    bev = o.modifiers.new("bev", "BEVEL")
    bev.width = s * 0.08
    bev.segments = 3
    coll.objects.link(o)


def drop(coll, M, loc):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, location=loc)
    o = bpy.context.active_object
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.x *= 1 - v.co.z * 0.9
            v.co.y *= 1 - v.co.z * 0.9
            v.co.z *= 1.8
    o.scale = (0.08, 0.06, 0.08)
    shade_smooth(o)
    o.data.materials.append(M["drop"])
    link(o, coll)


# ---------------------------------------------------------------- 빛·카메라·렌더


def lights_camera(scene):
    def area(name, loc, energy, size, color="#FFFFFF"):
        d = bpy.data.lights.new(name, "AREA")
        d.energy = energy
        d.size = size
        d.color = hex_rgb(color)[:3]
        o = bpy.data.objects.new(name, d)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, 0.3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(o)

    area("key", (-3, -4, 7), 380, 3)
    area("fill", (5, -4, 1.5), 90, 5, "#EAF2FF")
    area("rim", (2, 5, 4), 300, 3, "#FFF4E8")
    area("top", (0, -1, 7), 60, 6)

    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = hex_rgb("#F2F5FA")
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
    scene.world = world

    cam = bpy.data.cameras.new("cam")
    cam.lens = 118
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -10.5, 1.9)
    co.rotation_euler = (Vector((0, 0, 0.28)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(co)
    scene.camera = co
    return co


def render(scene, moods, out_dir: Path, size: int, samples: int, icon: bool):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0

    out_dir.mkdir(parents=True, exist_ok=True)
    for m in MOODS:
        for k, c in moods.items():
            c.hide_render = k != m
        scene.render.filepath = str(out_dir / f"{m}.png")
        bpy.ops.render.render(write_still=True)
        print("렌더:", scene.render.filepath, flush=True)

    if icon:
        for k, c in moods.items():
            c.hide_render = k != "cheer"
        scene.render.resolution_x = scene.render.resolution_y = 1024
        bpy.data.objects["cam"].data.lens = 112
        scene.render.filepath = str(out_dir / "_icon_raw.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[1:]
    preview = "--preview" in args
    scene, moods = build()
    lights_camera(scene)
    if preview:
        out = Path(args[args.index("--preview") + 1])
        render(scene, moods, out, 512, 32, icon=False)
    else:
        out = ROOT / "assets" / "mascot"
        render(scene, moods, out, 768, 160, icon=True)
        make_icons(out / "_icon_raw.png")


def make_icons(raw: Path):
    """렌더한 든든이를 흰 배경 아이콘과 안드로이드 adaptive 앞그림으로 만들어요."""
    from PIL import Image

    im = Image.open(raw).convert("RGBA")
    icon = Image.new("RGBA", im.size, "#FFFFFF")
    icon.alpha_composite(im)
    icon.convert("RGB").save(ROOT / "assets" / "icon" / "icon.png")
    # adaptive 아이콘: 가운데 안전 영역(약 66%) 안에 들어가게 작게
    fg = Image.new("RGBA", im.size, (0, 0, 0, 0))
    small = im.resize((int(im.width * 0.64), int(im.height * 0.64)), Image.LANCZOS)
    fg.alpha_composite(small, ((im.width - small.width) // 2, (im.height - small.height) // 2))
    fg.save(ROOT / "assets" / "icon" / "icon_foreground.png")
    raw.unlink()


if __name__ == "__main__":
    main()
