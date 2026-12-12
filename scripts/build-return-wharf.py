"""Build the civilian postal wharf with Blender 5.2 in factory-startup mode.

blender -b --factory-startup --python-exit-code 1 -P scripts/build-return-wharf.py
Use "-- --no-render" for an asset-only rebuild. Metres. Blender +Y becomes Godot -Z.
"""
from pathlib import Path
from math import cos, sin, tau, pi, radians
import hashlib
import json
import random
import shutil
import struct
import sys

import bpy
import bmesh
from mathutils import Euler, Quaternion, Vector


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output/return-wharf-20261212"
MODELS = ROOT / "godot/assets/world3d/return_wharf"
for folder in (OUT, MODELS):
    folder.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"

# Reuse the material vocabulary recognised by HarborLandmarks.apply_finishes.
PALETTE = dict(
    porcelain="F5EBCF", ivory="FFECC2", coral="CD5941", rust="853E34",
    teal="327979", mint="77B6A2", navy="204853", brass="D4A460", iron="394F56",
    cedar="97613E", wood_light="DAA66E", wood="BF824F", dark_wood="704C37",
    rope="DEC08A", canvas="E1BB7B", mailbag="C09663", glass="8FC8C6",
    paving="C0B19B", stone="AD9B86", granite="71847F", ink="203638",
    water="479FA0", wake="B8E4CB", crest="7FC1B5", grass="799357", leaf="ADC163",
    backdrop="DFD5BC", pine="347663",
)


def linear(code):
    def channel(a):
        c = int(a, 16) / 255.0
        return c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4
    return tuple(channel(code[i:i + 2]) for i in (0, 2, 4)) + (1.0,)


MATERIALS = {}
for key, value in PALETTE.items():
    mat = bpy.data.materials.new(key)
    mat.diffuse_color = linear(value)
    mat.roughness = .78
    if not mat.node_tree:
        mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = .78
    MATERIALS[key] = mat


class Mesh:
    """Closed, independent flat-shaded solids, batched per prop and material."""

    def __init__(self):
        self.verts, self.faces, self.colors = [], [], []

    def face(self, row, color):
        self.faces.append(tuple(row))
        self.colors.append(color)

    def loft(self, rings, color, loop=False):
        start = len(self.verts)
        width = len(rings[0])
        for ring in rings:
            self.verts.extend(ring)
        last = len(rings) if loop else len(rings) - 1
        for r in range(last):
            a, b = start + width * r, start + width * ((r + 1) % len(rings))
            for i in range(width):
                j = (i + 1) % width
                self.face([a+i, a+j, b+j, b+i], color(r, i) if callable(color) else color)
        if not loop:
            self.face(reversed(range(start, start + width)), color(0, 0) if callable(color) else color)
            self.face(range(start + last * width, start + (last + 1) * width),
                      color(last - 1, 0) if callable(color) else color)

    def box(self, at, dims, color, rot=(0, 0, 0), trim=0.0):
        x, y, z = (v / 2 for v in dims)
        corners = [(-x, -y), (x, -y), (x, y), (-x, y)]
        if trim > 0:
            d = min(trim, x*.7, y*.7)
            corners = [(-x+d, -y), (x-d, -y), (x, -y+d), (x, y-d),
                       (x-d, y), (-x+d, y), (-x, y-d), (-x, -y+d)]
        rotation = rot if isinstance(rot, Quaternion) else Euler(rot)
        self.loft([[Vector(at) + rotation.to_matrix() @ Vector((u, v, h))
                    for u, v in corners] for h in (-z, z)], color)

    def beam(self, a, b, width, color, depth=None):
        direction = Vector(b) - Vector(a)
        self.box((Vector(a) + Vector(b)) / 2, (width, depth or width, direction.length),
                 color, direction.to_track_quat('Z', 'Y'))

    def rod(self, a, b, radius, color, n=8, end=None):
        rot = (Vector(b)-Vector(a)).to_track_quat('Z', 'Y')
        self.loft([[Vector(at) + rot @ Vector((r*cos(tau*i/n), r*sin(tau*i/n), 0))
                    for i in range(n)] for at, r in [(a, radius), (b, end or radius)]], color)

    def hoop(self, at, radius, tube, color, rot=(0, 0, 0), count=20):
        rings = []
        rotation = Euler(rot).to_matrix()
        for i in range(count):
            a = tau * i / count
            ring = []
            for j in range(6):
                d = radius + tube * cos(tau*j/6)
                ring.append(Vector(at) + rotation @ Vector((d*cos(a), d*sin(a), tube*sin(tau*j/6))))
            rings.append(ring)
        self.loft(rings, color, loop=True)

    def make(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        keys = list(dict.fromkeys(self.colors))
        for key in keys:
            mesh.materials.append(MATERIALS[key])
        for poly, key in zip(mesh.polygons, self.colors):
            poly.material_index = keys.index(key)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if any(not edge.is_manifold for edge in bm.edges) or any(f.calc_area() < 1e-8 for f in bm.faces):
            raise ValueError(f"Invalid geometry in {name}")
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        return obj


def letter(m, x, y, z, s):
    m.box((x, y, z), (.45*s, .036*s, .29*s), "porcelain", trim=.01*s)
    for sign in (-1, 1):
        m.rod((x + sign*.21*s, y+.021*s, z+.12*s), (x, y+.021*s, z-.025*s), .014*s, "rust", 6)
    m.rod((x, y+.017*s, z-.025*s), (x, y+.050*s, z-.025*s), .043*s, "brass")


def mailbox():
    m = Mesh()
    m.box((0, 0, .06), (.85, .71, .12), "iron", trim=.09)
    m.box((0, 0, .20), (.64, .56, .18), "rust", trim=.07)
    m.box((0, 0, .85), (.72, .56, 1.22), "coral", trim=.075)
    for z in (.31, 1.4):
        m.box((0, 0, z), (.755, .60, .048), "brass", trim=.075)
    m.box((0, 0, 1.48), (.84, .68, .10), "rust", trim=.09)
    m.box((0, 0, 1.55), (.83, .67, .10), "coral", trim=.09)
    m.box((0, 0, 1.65), (.65, .51, .13), "coral", trim=.11)
    m.box((0, .291, 1.14), (.52, .055, .14), "iron")
    m.box((0, .349, 1.234), (.60, .19, .051), "brass", (-.23, 0, 0))
    m.box((0, .293, .73), (.54, .045, .52), "rust")
    letter(m, 0, .322, .755, .89)
    for sign in (-1, 1):
        m.box((sign*.356, 0, .975), (.03, .34, .20), "porcelain")
        m.box((sign*.38, 0, .98), (.031, .22, .035), "teal")
    return m


def sacks():
    m = Mesh()
    for x in (-.61, 0, .61):
        m.box((x, 0, .064), (.16, 1.12, .128), "dark_wood")
    for i in range(5):
        m.box((0, (i-2)*.23, .158), (1.52, .214, .08), "wood")
    for ix, (x, y, height) in enumerate([(-.34, -.225, 1.05), (.29, -.245, .95), (.06, .278, .79)]):
        rings = []
        for radius, z, dx in [(.22, 0, 0), (.328, .14, 0), (.34, .52, .02),
                             (.225, .73, .005), (.09, .79, -.035), (.157, .93, -.06)]:
            rings.append([(x+dx+radius*cos(tau*j/9), y+radius*.79*sin(tau*j/9),
                           .198+height*z+(.027*sin(7*j) if z > .9 else 0)) for j in range(9)])
        m.loft(rings, "canvas" if ix != 1 else "mailbag")
        m.hoop((x-.035, y, .198+height*.79), .111, .031, "teal", count=12)
        m.box((x-.03, y+.151, .198+height*.725), (.16, .048, .184), "porcelain", (.42, 0, 0))
        m.box((x-.03, y+.185, .198+height*.704), (.11, .024, .047), "coral", (.42, 0, 0))
    return m


def shelter():
    m = Mesh()
    for x in (-1.46, 1.46):
        for y in (-.78, .78):
            m.box((x, y, .129), (.31, .31, .258), "iron", trim=.05)
            m.box((x, y, 1.27), (.16, .16, 2.34), "teal", trim=.022)
            m.box((x, y, 2.17), (.21, .21, .10), "brass")
            m.beam((x, y, 1.9), (x*.7, y, 2.37), .108, "wood")
            m.beam((x, y, 1.93), (x, y*.43, 2.32), .093, "wood")
        m.box((x, 0, 2.39), (.213, 2.2, .15), "wood")
    for y in (-.78, .78):
        m.box((0, y, 2.38), (3.50, .186, .18), "dark_wood")
    for sign in (-1, 1):
        angle = -sign*.43
        m.box((0, sign*.585, 2.709), (3.58, 1.32, .148), "teal", (angle, 0, 0))
        for i in range(-5, 6):
            m.box((i*.34, sign*.595, 2.792), (.038, 1.30, .045), "mint", (angle, 0, 0))
        m.box((0, sign*1.185, 2.423), (3.62, .10, .108), "porcelain")
        for x in (-1.76, 1.76):
            m.box((x, sign*.585, 2.70), (.09, 1.38, .19), "porcelain", (angle, 0, 0))
    m.box((0, 0, 3.018), (3.67, .188, .143), "brass", trim=.04)
    for i in range(-5, 6):
        paint = "coral" if i%2 else "porcelain"
        m.box((i*.32, 1.17, 2.239), (.32, .068, .30), paint)
        m.rod((i*.32, 1.133, 2.115), (i*.32, 1.206, 2.115), .156, paint, 10)
    m.box((0, -.782, 1.035), (2.95, .118, 1.7), "wood_light")
    for i in range(-4, 5):
        m.box((i*.30, -.71, 1.04), (.021, .033, 1.65), "wood")
    m.box((0, -.527, .736), (2.94, .51, .112), "dark_wood")
    m.box((0, -.666, 1.391), (1.20, .09, .76), "teal", trim=.028)
    letter(m, 0, -.603, 1.391, 1.79)
    for x in (-1.11, 1.11):
        m.box((x, .827, 1.88), (.106, .156, .39), "brass")
        m.box((x, .885, 1.86), (.224, .218, .22), "ivory", trim=.043)
        m.box((x, .885, 2.01), (.312, .30, .088), "iron", trim=.053)
    return m


def pier():
    m = Mesh()
    for x in (-.76, .76):
        m.box((x, 0, .183), (.42, 4.26, .596), "teal", trim=.16)
        m.box((x, 0, .445), (.215, 4.34, .17), "dark_wood")
    for i in range(17):
        m.box((0, (i-8)*.256, .557), (2.04, .244, .152), ("wood", "wood_light", "wood")[i%3], trim=.019)
    for x in (-.941, .941):
        for y in (-1.953, 0, 1.953):
            m.rod((x, y, -.04), (x, y, .858), .115, "dark_wood", 10)
            m.rod((x, y, .739), (x, y, .825), .125, "porcelain", 10)
            m.rod((x, y, .821), (x, y, .89), .124, "teal", 10)
    for y in (-1.83, 0, 1.83):
        m.box((-.909, y, 1.146), (.108, .13, 1.0), "teal")
    for z in (1.14, 1.645):
        m.box((-.909, 0, z), (.104, 3.87, .092), "porcelain")
    # Life ring, handline and a short ladder on the seaward end.
    m.hoop((-.769, .83, 1.254), .314, .110, lambda i, _: "porcelain" if i%6 < 2 else "coral",
           (0, pi/2, 0), 24)
    m.hoop((-.766, .83, 1.254), .450, .021, "rope", (0, pi/2, 0), 24)
    for x in (-.255, .255):
        m.rod((x, 2.208, -.21), (x, 2.208, .823), .034, "iron")
        m.rod((x, 2.208, .823), (x, 2.007, .823), .034, "iron")
        m.rod((x, 2.007, .823), (x, 2.007, .61), .034, "iron")
    for z in (.121, .373, .614):
        m.rod((-.255, 2.208, z), (.255, 2.208, z), .032, "iron")
    for r in (.123, .195, .267):
        m.hoop((.474, -.754, .678), r, .039, "rope", count=14)
    return m


def gauge():
    m = Mesh()
    m.rod((0, 0, -.49), (0, 0, 1.76), .123, "dark_wood", 10)
    m.box((0, .099, .791), (.365, .093, 1.958), "porcelain")
    for i in range(10):
        m.box((-.066 if i%2 else .006, .155, .034+.175*i),
              (.203 if i%2 else .344, .031, .081), "coral" if i<8 else "teal")
    m.box((0, .07, 1.83), (.48, .34, .13), "teal", trim=.056)
    m.rod((0, .05, 1.892), (0, .05, 2.06), .117, "brass", 8, .047)
    return m


def skiff():
    m = Mesh()
    edge = [(-.51, -1.61), (.51, -1.61), (.724, -1.1), (.741, .34), (.56, 1.09),
            (.26, 1.54), (0, 1.762), (-.26, 1.54), (-.56, 1.09), (-.741, .34), (-.724, -1.1)]
    def course(scale, z):
        return [(x*scale, y*scale, z+.12*abs(y/1.76)**3) for x, y in edge]
    m.loft([course(s, z) for s, z in [(.651, -.312), (.934, .067), (.985, .252), (1, .364),
             (1.014, .447), (.884, .447), (.754, .077)]],
           lambda i, _: ["navy", "teal", "porcelain", "coral", "wood_light", "wood"][i])
    for y, width in [(-1.09, 1.26), (-.181, 1.365), (.778, 1.19)]:
        m.box((0, y, .365), (width, .269, .083), "wood_light", trim=.032)
    for x in (-.379, .379):
        m.rod((x, -1.335, .483), (x, .799, .483), .037, "dark_wood")
        m.box((x, 1.023, .484), (.164, .545, .065), "wood_light", trim=.054)
    m.box((0, -.728, .199), (.56, .442, .327), "canvas", trim=.045)
    for x in (-.15, .15):
        m.box((x, -.728, .204), (.053, .449, .338), "teal")
    for y in (-.88, .306):
        m.hoop((.744, y, .212), .166, .061, "navy", (0, pi/2, 0), 14)
    return m


def export(kind, model):
    obj = model.make(kind)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = OUT / f"{kind}.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_animations=False, export_texcoords=False, export_yup=True)
    raw = path.read_bytes()
    chunk_size = struct.unpack_from("<I", raw, 12)[0]
    data = json.loads(raw[20:20+chunk_size])
    prims = [p for mesh in data["meshes"] for p in mesh["primitives"]]
    triangles = sum(data["accessors"][p["indices"]]["count"] // 3 for p in prims)
    assert len(data["meshes"]) == 1 and triangles < 5000 and not data.get("images")
    manifest["props"][kind] = {
        "triangles": triangles, "surfaces": len(prims), "bytes": len(raw),
        "pivot": "waterline" if kind in ("post_skiff", "floating_pier", "tide_gauge") else "pavement",
        "godot_size_m": [round(obj.dimensions[i], 3) for i in (0, 2, 1)],
        "sha256": hashlib.sha256(raw).hexdigest(),
    }
    shutil.copyfile(path, MODELS / path.name)
    return obj


manifest = {
    "tool": f"Blender {bpy.app.version_string}", "source": "scripts/build-return-wharf.py",
    "rights": "Original CAS procedural meshes. Repository LICENSE applies. No external assets.",
    "status": "candidate", "display_only": True, "collision": False, "textures": 0,
    "scale": "metres, Godot Y up, front -Z", "props": {},
}
layout = {
    "post_shelter": (shelter, (.80, -2.30, .65)),
    "mail_box": (mailbox, (-.94, -.82, .65)),
    "mail_sacks": (sacks, (1.19, -1.64, .65)),
    "floating_pier": (pier, (0, 2.32, 0)),
    "tide_gauge": (gauge, (-2.23, .90, 0)),
    "post_skiff": (skiff, (2.22, 2.73, 0)),
}
for kind, (builder, location) in layout.items():
    export(kind, builder()).location = location
(OUT / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")


def preview():
    # Model photography only. No preview scenery, lights or cameras are exported.
    m = Mesh()
    m.box((.44, .52, -.585), (8.9, 10.3, .858), "teal", trim=.29)
    m.box((.44, .52, -.178), (8.92, 10.32, .356), "water", trim=.29)
    m.box((.44, -2.265, .218), (8.88, 4.53, .68), "granite", trim=.27)
    for i in range(9):
        x = .44 + (i-4)*.968
        m.box((x, -.232, .467), (.953, .503, .361), "porcelain", trim=.04)
        for j in range(6):
            m.box((x, -.819-j*.658, .55), (.955, .643, .20),
                  "paving" if (i+j*2)%4 else "stone", trim=.032)
    rng = random.Random(619)
    for _ in range(170):
        x, y = rng.uniform(-3.73, 4.6), rng.uniform(.03, 5.51)
        if (-1.18 < x < 1.18 and y < 4.52) or (1.45 < x < 3.01 and .946 < y < 4.34):
            continue
        m.box((x, y, .005), (rng.uniform(.11, .48), rng.uniform(.018, .062), .011),
              "wake" if rng.random() < .19 else "crest", (0, 0, .035), .022)
    for x, y in [(-2.89, -3.45), (-3.27, -2.78), (3.993, -3.745), (3.81, -.87)]:
        m.box((x, y, .753), (.72, .73, .257), "granite", trim=.10)
        for _ in range(12):
            dx, dy = rng.uniform(-.29, .29), rng.uniform(-.29, .29)
            m.rod((x+dx, y+dy, .838), (x+dx*1.67, y+dy*1.67, 1.09+rng.random()*.58),
                  .117, rng.choice(["pine", "grass", "leaf"]), 5, .01)
    m.make("Studio quay")
    ground = Mesh()
    ground.box((0, 0, -1.129), (65, 65, .22), "backdrop")
    ground.make("Paper")
    world = bpy.data.worlds.new("Sky")
    scene.world = world
    if not world.node_tree:
        world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs[0].default_value = (.72, .849, 1.0, 1.0)
    world.node_tree.nodes.get("Background").inputs[1].default_value = .68
    bpy.ops.object.light_add(type="AREA", location=(7.55, 2.91, 10.82))
    sun = bpy.context.object
    sun.data.energy = 1620
    sun.data.color = (1.0, .85, .682)
    sun.data.shape = 'DISK'
    sun.data.size = 5.0
    sun.rotation_euler = (-sun.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add(location=(9.6, 13.7, 11.9))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (Vector((.44, .49, .57)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 15.2
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 18
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 1200
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.render.filepath = "//wharf.png"
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "return-wharf.blend"))
    if "--no-render" not in sys.argv:
        bpy.ops.render.render(write_still=True)


preview()
