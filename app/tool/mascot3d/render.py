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

# 그릇: 반지름 1인 구를 세로로 눌러 위를 넓게 자른 밥공기 모양. 입구는 z = CUT * SQ
SQ = 0.82
CUT = 0.22
# 얼굴은 그릇 배 가운데쯤에 둬요
FACE_DZ = -0.24


def hex_rgb(h: str, a: float = 1.0):
    h = h.lstrip("#")
    srgb = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (*lin, a)


# ---------------------------------------------------------------- 재질


def material(name, color, rough=0.75, coat=0.0, sss=0.0, emit=0.0, alpha=1.0, trans=0.0, sheen=0.0):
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
    if sheen:
        b.inputs["Sheen Weight"].default_value = sheen
        b.inputs["Sheen Roughness"].default_value = 0.6
    if emit:
        b.inputs["Emission Color"].default_value = hex_rgb(color)
        b.inputs["Emission Strength"].default_value = emit
    if trans:
        b.inputs["Transmission Weight"].default_value = trans
        b.inputs["IOR"].default_value = 1.33
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
    return m


def ceramic_material(name, color, glaze=True, speckle=1.0):
    """유약 바른 도자기: 색이 살짝 얼룩지고, 작은 점(철분 반점)과 미세한 굴곡이 있어요.

    glaze=False면 유약 없는 굽 바닥처럼 거칠고 광이 없어요.
    """
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    # 부품(그릇·팔·굽)마다 크기가 달라도 무늬 크기가 같게 월드 좌표를 써요
    geo = N.new("ShaderNodeNewGeometry")
    obj = geo.outputs["Position"]

    def ramp(src, a, b, ca, cb):
        r = N.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position = a
        r.color_ramp.elements[0].color = ca
        r.color_ramp.elements[1].position = b
        r.color_ramp.elements[1].color = cb
        L.new(src, r.inputs["Fac"])
        return r.outputs["Color"]

    base = hex_rgb(color)
    darker = tuple(c * 0.86 for c in base[:3]) + (1,)
    lighter = tuple(min(1, c * 1.1 + 0.01) for c in base[:3]) + (1,)

    # 유약이 고르지 않게 흐른 듯한 큰 얼룩
    cloud = N.new("ShaderNodeTexNoise")
    cloud.inputs["Scale"].default_value = 1.6
    cloud.inputs["Detail"].default_value = 6
    L.new(obj, cloud.inputs["Vector"])
    col = ramp(cloud.outputs["Fac"], 0.25, 0.75, darker, lighter)

    # 작은 반점
    vor = N.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 90
    vor.inputs["Randomness"].default_value = 1
    L.new(obj, vor.inputs["Vector"])
    dot = ramp(vor.outputs["Distance"], 0.0, 0.08, (1, 1, 1, 1), (0, 0, 0, 1))
    sel = N.new("ShaderNodeTexWhiteNoise")  # 반점은 일부 칸에만
    L.new(vor.outputs["Position"], sel.inputs["Vector"])
    pick = N.new("ShaderNodeMath")
    pick.operation = "GREATER_THAN"
    L.new(sel.outputs["Value"], pick.inputs[0])
    pick.inputs[1].default_value = 0.8
    mask = N.new("ShaderNodeMath")
    mask.operation = "MULTIPLY"
    L.new(dot, mask.inputs[0])
    L.new(pick.outputs[0], mask.inputs[1])
    amt = N.new("ShaderNodeMath")
    amt.operation = "MULTIPLY"
    L.new(mask.outputs[0], amt.inputs[0])
    amt.inputs[1].default_value = 0.45 * speckle
    mix = N.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    L.new(amt.outputs[0], mix.inputs["Factor"])
    a_in = next(x for x in mix.inputs if x.name == "A" and x.type == "RGBA")
    b_in = next(x for x in mix.inputs if x.name == "B" and x.type == "RGBA")
    L.new(col, a_in)
    b_in.default_value = hex_rgb("#0E2E6E")
    out = next(x for x in mix.outputs if x.name == "Result" and x.type == "RGBA")
    L.new(out, bsdf.inputs["Base Color"])

    # 표면의 미세한 굴곡
    fine = N.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 45
    fine.inputs["Detail"].default_value = 4
    L.new(obj, fine.inputs["Vector"])
    bump = N.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.05 if glaze else 0.3
    bump.inputs["Distance"].default_value = 0.01
    L.new(fine.outputs["Fac"], bump.inputs["Height"])
    L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    bsdf.inputs["Roughness"].default_value = 0.45 if glaze else 0.85
    if glaze:
        # 유약 층: 은은하게 반들반들 (너무 번쩍이지 않게)
        bsdf.inputs["Coat Weight"].default_value = 0.55
        bsdf.inputs["Coat Roughness"].default_value = 0.12
    return m


def spam_material():
    """노릇하게 구운 햄: 윗면·모서리는 갈색으로 눋고 굽기 자국이 나고, 옆면은 분홍 단면."""
    m = bpy.data.materials.new("spam")
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]

    def node(kind, **props):
        n = N.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def sock(n, name, kind, out=False):
        group = n.outputs if out else n.inputs
        return next(x for x in group if x.name == name and x.type == kind)

    def remap(src, a, b, lo=0.0, hi=1.0):
        r = node("ShaderNodeMapRange", clamp=True)
        L.new(src, r.inputs["Value"])
        r.inputs["From Min"].default_value = a
        r.inputs["From Max"].default_value = b
        r.inputs["To Min"].default_value = lo
        r.inputs["To Max"].default_value = hi
        return r.outputs["Result"]

    def mix(fac, a, b):
        x = node("ShaderNodeMix", data_type="RGBA")
        if isinstance(fac, float):
            x.inputs["Factor"].default_value = fac
        else:
            L.new(fac, sock(x, "Factor", "VALUE"))
        for name, v in (("A", a), ("B", b)):
            t = sock(x, name, "RGBA")
            if isinstance(v, tuple):
                t.default_value = v
            else:
                L.new(v, t)
        return sock(x, "Result", "RGBA", out=True)

    def math_op(op, a, b):
        x = node("ShaderNodeMath", operation=op)
        L.new(a, x.inputs[0])
        L.new(b, x.inputs[1])
        return x.outputs[0]

    tc = node("ShaderNodeTexCoord")
    obj = tc.outputs["Object"]
    pos = node("ShaderNodeSeparateXYZ")
    L.new(obj, pos.inputs[0])
    nrm = node("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Normal"], nrm.inputs[0])

    # 얼마나 눋었나: 윗면은 많이, 옆면은 위아래 모서리 쪽만
    top = remap(nrm.outputs["Z"], 0.35, 0.95)
    edge_up = remap(pos.outputs["Z"], 0.1, 1.0, 0.0, 0.8)
    neg = node("ShaderNodeMath", operation="MULTIPLY")
    L.new(pos.outputs["Z"], neg.inputs[0])
    neg.inputs[1].default_value = -1
    edge_down = remap(neg.outputs[0], 0.4, 1.0, 0.0, 0.5)
    brown = math_op("MAXIMUM", math_op("MAXIMUM", top, edge_up), edge_down)

    noise = node("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.5
    noise.inputs["Detail"].default_value = 8
    noise.inputs["Roughness"].default_value = 0.6
    L.new(obj, noise.inputs["Vector"])
    fine = node("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 28
    fine.inputs["Detail"].default_value = 4
    L.new(obj, fine.inputs["Vector"])

    pink = mix(remap(fine.outputs["Fac"], 0.3, 0.7), hex_rgb("#EC9384"), hex_rgb("#F5AE9F"))
    seared = mix(remap(noise.outputs["Fac"], 0.38, 0.66), hex_rgb("#E4A066"), hex_rgb("#A2502A"))
    # 윗면 군데군데 덜 익은 분홍이 비쳐요
    blot = node("ShaderNodeTexNoise")
    blot.inputs["Scale"].default_value = 2.2
    blot.inputs["Detail"].default_value = 3
    L.new(obj, blot.inputs["Vector"])
    seared = mix(remap(blot.outputs["Fac"], 0.56, 0.7, 0.0, 0.55), seared, hex_rgb("#E99A84"))
    color = mix(brown, pink, seared)

    # 굽기 자국: 비스듬한 줄무늬를 가늘게, 윗면에만
    wave = node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="DIAGONAL")
    wave.inputs["Scale"].default_value = 0.62
    wave.inputs["Distortion"].default_value = 0.25
    wave.inputs["Detail"].default_value = 3
    L.new(obj, wave.inputs["Vector"])
    stripe = math_op("MULTIPLY", remap(wave.outputs["Fac"], 0.84, 0.97, 0.0, 0.85), top)
    color = mix(stripe, color, hex_rgb("#4E2210"))
    L.new(color, bsdf.inputs["Base Color"])

    # 눋은 곳은 기름기로 살짝 반들반들
    L.new(remap(brown, 0.0, 1.0, 0.62, 0.38), bsdf.inputs["Roughness"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.15
    bsdf.inputs["Subsurface Radius"].default_value = (0.4, 0.15, 0.1)
    bsdf.inputs["Subsurface Scale"].default_value = 0.05

    # 바삭한 결과 굽기 자국 홈
    height = math_op("SUBTRACT", fine.outputs["Fac"], math_op("MULTIPLY", stripe, stripe))
    bump = node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.02
    L.new(height, bump.inputs["Height"])
    L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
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
    """그릇 바깥 면(타원체) 위 앞쪽 점과 바깥 방향. 얼굴 좌표라 FACE_DZ만큼 내려요."""
    z += FACE_DZ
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

    # 토스 파랑 한 가지 계열 + 머리띠만 주황. 광택 없는 말랑한 점토 재질
    M = {
        # 그릇은 유약 바른 도자기: 밥알·햄처럼 실제 질감이 있어야 서로 어울려요
        "bowl": ceramic_material("bowl", "#1F6FF2"),
        "bowl_in": ceramic_material("bowl_in", "#1554C4"),
        "rim": ceramic_material("rim", "#8CBAFA", speckle=0.5),
        "rice": material("rice", "#D3DAE4", rough=0.8, sss=0.3, sheen=0.1),
        "spam": spam_material(),
        "foot": ceramic_material("foot", "#1959CC", glaze=False),
        "ink": material("ink", "#1A2436", rough=0.3, coat=0.3),
        "white": material("white", "#FFFFFF", rough=0.3, emit=1.5),
        "grain": material("grain", "#F0F3F7", rough=0.42, sss=0.55, sheen=0.1),
        "star": material("star", "#FFD15C", rough=0.7, sheen=0.4, emit=0.3),
        "drop": material("drop", "#BCD9FF", rough=0.45, sss=0.4),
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
        minor_radius=0.07,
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
        # 처음 만든 둥근 그릇(입구 z 0.44, 반지름 0.87) 기준 좌표를 넓은 밥공기에 맞춰 옮겨요
        e.co = (x * 1.12, y * 1.12, CUT * SQ + (z - 0.44) * 0.58)
        e.radius = r * 1.06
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
    sm.iterations = 8

    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    rice_eval = rice.evaluated_get(dg)
    tree = BVHTree.FromObject(rice_eval, dg)

    # 굽: 밥공기 바닥의 동그란 받침
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=64, radius=0.46, depth=0.14, location=(0, 0, -SQ - 0.02)
    )
    foot = link(bpy.context.active_object, base)
    shade_smooth(foot)
    foot.data.materials.append(M["foot"])
    fb = foot.modifiers.new("bev", "BEVEL")
    fb.width = 0.05
    fb.segments = 5
    # 그릇 아래쪽을 두르는 옅은 줄무늬 (밥공기 무늬)
    zl = -0.6
    bpy.ops.mesh.primitive_torus_add(
        major_radius=math.sqrt(1 - (zl / SQ) ** 2),
        minor_radius=0.022,
        major_segments=96,
        minor_segments=12,
        location=(0, 0, zl),
    )
    stripe = link(bpy.context.active_object, base)
    shade_smooth(stripe)
    stripe.data.materials.append(M["rim"])

    rice_grains(base, M, tree)

    spam(base, M, tree)

    # 표정별 부품
    for mood, coll in moods.items():
        build_mood(mood, coll, M)

    return scene, moods


def grain_template():
    """쌀알 하나: 통통한 타원에 한쪽 끝이 살짝 좁고, 길이 방향으로 조금 휘어요."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=1.0)
    for v in bm.verts:
        x = v.co.x
        taper = 1 - 0.18 * max(0.0, x)  # +x 끝(씨눈 쪽)이 좁아요
        v.co.y *= taper
        v.co.z *= taper
        v.co.z += 0.18 * (1 - x * x)  # 가운데가 살짝 솟게 휘어요
        v.co.x *= 0.045
        v.co.y *= 0.024
        v.co.z *= 0.02
    return bm


def rice_grains(coll, M, tree, count=5200):
    """밥 표면을 쌀알로 촘촘히 덮어요. 두 겹으로 쌓아서 밥 더미처럼 도톰하게.

    쌀알마다 물체를 만들면 느려서, 한 메시에 모두 모아 넣어요. 같은 그림이 나오게 정해진 난수만 써요.
    """
    from mathutils import Matrix, Quaternion

    def h(i, k):
        v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
        return v - math.floor(v)

    tbm = grain_template()
    tpl_me = bpy.data.meshes.new("grain_tpl")
    tbm.to_mesh(tpl_me)
    tbm.free()
    out = bmesh.new()
    golden = math.pi * (3 - math.sqrt(5))
    origin = Vector((0, 0, 0.15))
    placed = 0
    for i in range(count):
        zc = 1 - 1.2 * (i + 0.5) / count
        if zc < -0.2:
            break
        rr = math.sqrt(max(0.0, 1 - zc * zc))
        a = golden * i + (h(i, 1) - 0.5) * 0.4
        d = Vector((rr * math.cos(a), rr * math.sin(a), zc * 1.2)).normalized()
        hit = tree.ray_cast(origin, d)
        if not hit[0] or hit[0].z < CUT * SQ + 0.04:
            continue
        layer = 1 if h(i, 2) > 0.55 else 0  # 일부는 한 겹 위에 얹어요
        n = hit[1]
        loc = hit[0] + n * (-0.008 + layer * 0.022)
        align = Vector((0, 0, 1)).rotation_difference(n)
        spin = Quaternion((0, 0, 1), h(i, 3) * math.tau)
        tilt = Quaternion((1, 0, 0), (h(i, 4) - 0.5) * 0.7)
        scale = 0.85 + h(i, 5) * 0.35
        mat = Matrix.Translation(loc) @ (align @ spin @ tilt).to_matrix().to_4x4()
        mat = mat @ Matrix.Scale(scale, 4)
        start = len(out.verts)
        out.from_mesh(tpl_me)  # 기존 내용 뒤에 쌀알 하나를 덧붙여요
        out.verts.ensure_lookup_table()
        bmesh.ops.transform(out, matrix=mat, verts=out.verts[start:])
        placed += 1
    me = bpy.data.meshes.new("grains")
    out.to_mesh(me)
    out.free()
    bpy.data.meshes.remove(tpl_me)
    o = bpy.data.objects.new("grains", me)
    shade_smooth(o)
    me.materials.append(M["grain"])
    coll.objects.link(o)
    print("밥알", placed, flush=True)
    return o


def spam(coll, M, tree):
    """밥 위에 올린 구운 햄 한 장 (상표 없이). 살짝 앞으로 기울여 윗면이 보이게."""
    hit = tree.ray_cast(Vector((0, -0.18, 3)), Vector((0, 0, -1)))
    top = hit[0] if hit[0] else Vector((0, 0, 0.9))
    bpy.ops.mesh.primitive_cube_add(size=2, location=top + Vector((0, 0, 0.0)))
    o = link(bpy.context.active_object, coll)
    o.name = "spam"
    o.scale = (0.56, 0.38, 0.1)
    o.rotation_euler = (0.5, -0.05, 0.14)
    o.data.materials.append(M["spam"])
    b = o.modifiers.new("bev", "BEVEL")
    b.width = 0.08
    b.segments = 6
    b.affect = "EDGES"
    shade_smooth(o)


def eye(coll, M, x, z, w=0.075, h=0.125):
    on_bowl("eye", x, z, (w, 0.045, h), M["ink"], coll, out=-0.008)
    p, _ = bowl_point(x + w * 0.25, z + h * 0.42, 0.03)
    ellipsoid("hl", p, (0.022, 0.012, 0.03), M["white"], coll, seg=16)


def arms(coll, M, spots, y=-0.05):
    for x, z, tilt in spots:
        ellipsoid(
            "arm",
            (x, y, z),
            (0.2, 0.18, 0.24),
            M["bowl"],
            coll,
            rot=(0, tilt, 0),
        )


EYE_X = 0.2


def build_mood(mood, coll, M):
    if mood in ("basic", "cheer"):
        for x in (-EYE_X, EYE_X):
            eye(coll, M, x, 0.02)
    if mood == "basic":
        # 팔을 배 앞에 살포시 모아요
        arms(coll, M, [(-0.86, -0.42, 0.5), (0.86, -0.42, -0.5)], y=-0.42)
    if mood == "cheer":
        arms(coll, M, [(-1.12, 0.3, -0.45), (1.12, 0.3, 0.45)])
    if mood == "proud":
        for x in (-EYE_X, EYE_X):
            face_curve(
                "happy_eye",
                [
                    (x - 0.07, -0.0),
                    (x - 0.035, 0.06),
                    (x, 0.075),
                    (x + 0.035, 0.06),
                    (x + 0.07, 0.0),
                ],
                0.026,
                M["ink"],
                coll,
            )
        arms(coll, M, [(-0.86, -0.42, 0.5), (0.86, -0.42, -0.5)], y=-0.42)
        for loc, sz in [
            ((-1.25, -0.4, 1.0), 0.17),
            ((1.3, -0.4, 0.35), 0.12),
            ((-0.95, -0.4, 1.38), 0.09),
        ]:
            star(coll, M, loc, sz)
    if mood == "worried":
        for x in (-EYE_X, EYE_X):
            eye(coll, M, x, -0.03, w=0.068, h=0.105)
        face_curve("brow_l", [(-0.3, 0.12), (-0.21, 0.14), (-0.13, 0.18)], 0.018, M["ink"], coll)
        face_curve("brow_r", [(0.3, 0.12), (0.21, 0.14), (0.13, 0.18)], 0.018, M["ink"], coll)
        arms(coll, M, [(-0.78, -0.3, 0.7), (0.78, -0.3, -0.7)], y=-0.5)
        drop(coll, M, (0.74, -0.68, 0.02))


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

    area("key", (-4, -5, 6), 420, 9)
    area("fill", (5, -4, 1), 120, 9, "#EAF2FF")
    area("rim", (2, 5, 4), 200, 6, "#FFFFFF")

    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = hex_rgb("#EEF3FB")
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world

    cam = bpy.data.cameras.new("cam")
    cam.lens = 112
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -10.5, 1.9)
    co.rotation_euler = (Vector((0, 0, 0.1)) - co.location).to_track_quat("-Z", "Y").to_euler()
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


def sticker(path: Path, border: float = 0.028):
    """렌더한 그림에 흰 스티커 테두리와 옅은 그림자를 둘러요."""
    from PIL import Image, ImageChops, ImageFilter

    im = Image.open(path).convert("RGBA")
    a = im.getchannel("A")
    r = max(2, int(im.width * border))
    # 흐린 뒤 문턱을 넘긴 곳 = 둥글게 넓힌 외곽
    grown = a.filter(ImageFilter.GaussianBlur(r * 0.6)).point(lambda v: 255 if v > 6 else 0)
    grown = grown.filter(ImageFilter.GaussianBlur(1.2))
    shadow_a = grown.filter(ImageFilter.GaussianBlur(r * 0.8)).point(lambda v: int(v * 0.22))
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    shadow = Image.new("RGBA", im.size, (27, 58, 122, 0))
    shadow.putalpha(ImageChops.offset(shadow_a, 0, int(r * 0.5)))
    out.alpha_composite(shadow)
    white = Image.new("RGBA", im.size, (255, 255, 255, 0))
    white.putalpha(grown)
    out.alpha_composite(white)
    out.alpha_composite(im)
    out.save(path)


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
    for m in MOODS:
        sticker(out / f"{m}.png")
    if not preview:
        make_icons(out / "_icon_raw.png")


ICON_BG = "#3182F6"  # pubspec의 adaptive_icon_background와 같아요


def make_icons(raw: Path):
    """렌더한 든든이를 토스 파랑 배경 아이콘과 안드로이드 adaptive 앞그림으로 만들어요."""
    from PIL import Image

    sticker(raw, border=0.022)
    im = Image.open(raw).convert("RGBA")
    icon = Image.new("RGBA", im.size, ICON_BG)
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
