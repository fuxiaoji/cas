"""Blender 5.2 / 24 original diorama meshes and six relief portraits.
blender -b --factory-startup --python-exit-code 1 -P scripts/build-island-studies.py
Only the Godot bake (tests/bake_island_studies.gd) writes into res://.
"""
import bpy
import json
import os
import random
import sys
import tempfile
from math import sin, cos, tau, pi, radians
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(os.environ.get("CAS_ART_STAGE", Path(tempfile.gettempdir()) / "cas-island-studies"))
OUT.mkdir(parents=True, exist_ok=True)
DATA = ROOT / "godot/data/compact-islands"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
# Field, evergreen, crown, shaded stone, sunlit stone, strand, accent, coastal water.
PALETTES = {
    'shoal_watch': '91B963 247F68 78B548 B67E58 DDAE76 FAD78D EE7354 218F98',
    'rust_quay': 'DA9A59 6C874D A2A554 A34F39 D87A48 F7CE80 55B6AD 257887',
    'cloudbreak': 'DBE9EB 315D71 578891 687B96 B4C6DC FFECD4 EE6443 3C7894',
    'iron_citadel': '8DAA85 245864 609682 465675 8086A0 DABF99 F0B655 2D6179',
    'storm_relay': '79AA93 1D6665 60A27A 586B75 899D9B EAD398 F8CB51 257D86',
    'old_arsenal': 'D7AB60 A64628 E7882F 835F53 B9987E F5DDA5 BE3828 366878'
}
NAVY, IVORY, WOOD, CEDAR, IRON, RED = '263F50','FFF0CD','AB724B','69463B','516672','C84A38'
def rgb(code):
    return tuple(((int(code[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))
def tint(code, k):
    return tuple(min(1,c*k) for c in (rgb(code) if isinstance(code,str) else code))

paint = bpy.data.materials.new('Harbour gouache')
paint.use_nodes = True
nt = paint.node_tree
node = nt.nodes.new('ShaderNodeVertexColor')
node.layer_name = 'Wash'
bs = nt.nodes['Principled BSDF']
nt.links.new(node.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = .94
bs.inputs['Specular IOR Level'].default_value = .14

class Form:
    def __init__(self, seed):
        self.v, self.faces, self.col = [],[],[]
        self.rng = random.Random(seed)
    def face(self, idx, color, value=1):
        self.faces.append(idx)
        self.col.append((*tint(color, value),1))
    def rings(self, x, y, tiers, color, n=8, rot=0, jag=0):
        start=len(self.v)
        scales=[self.rng.uniform(1-jag,1+jag) for _ in range(n)]
        for r in tiers:
            z,w,d,*shift=r
            dx,dy=shift or (0,0)
            for i in range(n):
                a=rot+i*tau/n
                self.v.append((x+dx+w*cos(a)*scales[i],y+dy+d*sin(a)*scales[i],z))
        self.face(tuple(reversed(range(start,start+n))),color,.65)
        for k in range(len(tiers)-1):
            for i in range(n):
                a=start+k*n+i
                b=start+k*n+(i+1)%n
                self.face((a,b,b+n,a+n),color,(.82+.2*k/max(1,len(tiers)-2))*self.rng.uniform(.89,1.06))
        self.face(tuple(range(len(self.v)-n,len(self.v))),color,1.06)
    def pipe(self,x,y,z,h,r,top,c,n=10):
        self.rings(x,y,[(z,r,r),(z+h,top,top)],c,n)
    def beam(self,a,b,width,depth,c):
        up=(Vector(b)-Vector(a)).normalized()
        x=up.cross(Vector((0,0,1)) if abs(up.z)<.98 else Vector((0,1,0))).normalized()*(width/2)
        y=up.cross(x).normalized()*(depth/2)
        j=len(self.v)
        for p in (a,b):
            for u,v in ((-1,-1),(1,-1),(1,1),(-1,1)):
                self.v.append(tuple(Vector(p)+x*u+y*v))
        for f in ((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)):
            self.face(tuple(j+i for i in f),c)
    def box(self,x,y,z,w,d,h,c):
        self.beam((x,y,z),(x,y,z+h),w,d,c)
    def build(self,name):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(self.v,[],self.faces)
        mesh.materials.append(paint)
        colors=mesh.color_attributes.new(name="Wash",type="BYTE_COLOR",domain="CORNER")
        colors.data.foreach_set('color',[v for face,c in zip(self.faces,self.col) for _ in face for v in c])
        mesh.update()
        obj=bpy.data.objects.new(name,mesh)
        scene.collection.objects.link(obj)
        return obj

def landmark(i,p):
    m=Form(i+75)
    accent=p[6]
    # Deliberately small civilian silhouettes. Root extends below the supporting slope.
    if i==0:
        m.pipe(0,0,-1.6,2.2,3.35,3.12,NAVY,12)
        for j in range(4):
            m.pipe(0,0,.6+j*2.7,2.7,2.76-.28*j,2.76-.28*(j+1),[IVORY,RED][j%2],12)
        m.box(0,-2.64,.5,1.18,.37,2.26,NAVY)
        for j in range(3):
            m.box(0,-2.33+.28*j,3.82+2.62*j,.54,.24,.93,NAVY)
        m.pipe(0,0,11.4,.62,2.14,2.48,NAVY,12)
        m.pipe(0,0,12,2.04,1.45,1.45,'FFCC69',10)
        for k in range(10):
            a=k*tau/10
            m.pipe(1.45*cos(a),1.45*sin(a),12,2.08,.097,.097,NAVY,5)
            m.pipe(2.29*cos(a),2.29*sin(a),12,.87,.067,.067,IRON,4)
            m.beam((2.29*cos(a),2.29*sin(a),12.85),(2.29*cos(a+tau/10),2.29*sin(a+tau/10),12.85),.11,.11,IVORY)
        m.pipe(0,0,14,.24,1.94,1.94,NAVY)
        m.pipe(0,0,14.24,1.41,1.95,.28,RED)
        m.pipe(0,0,15.61,1,.105,.07,NAVY)
    elif i==1:
        for x in [-1,1]:
            for y in [-1,1]:
                m.beam((2.47*x,2.47*y,-1.6),(1.7*x,1.7*y,7.9),.42,.42,IRON)
                m.beam((2.28*x,2.28*y,.6),(-1.74*x,1.74*y,7.35),.21,.22,CEDAR)
                m.beam((2.28*x,2.28*y,.6),(1.74*x,-1.74*y,7.35),.21,.22,CEDAR)
        m.pipe(0,0,7.4,.48,3.66,3.66,NAVY,12)
        m.pipe(0,0,7.88,4.3,3.13,3.28,accent,12)
        for h in (8.3,9.8,11.65):m.pipe(0,0,h,.21,3.37,3.37,IVORY,12)
        m.pipe(0,0,12.18,1.78,3.64,.32,RED,12)
        m.pipe(0,0,-1.2,8.7,.37,.37,'BD6238')
    elif i==2:
        m.box(0,0,-1.5,6.9,5.9,2.6,IRON)
        m.box(0,0,1,6.75,5.7,3.77,RED)
        for side in [-1,1]:
            m.beam((side*3.94,0,4.27),(0,0,9.05),6.7,.52,NAVY)
            m.beam((side*4.05,0,4.66),(0,0,9.56),6.99,.49,'EFFAFF')
            m.box(side*2,-2.9,2.31,1.55,.21,1.55,IVORY)
            m.box(side*2,-3.04,2.44,1.25,.14,1.26,'EEAE4A')
        m.rings(0,0,[(4.5,4.87,4.01),(9.05,.05,4.01)],WOOD,4,pi/4)
        m.box(0,-2.94,1,1.52,.39,2.86,NAVY)
        m.box(1.92,1.7,5.82,1,1,3.4,CEDAR)
        m.box(1.92,1.7,9.22,1.24,1.21,.32,IVORY)
        for h in range(3):m.box(0,-4+h*.4,h*.32,2.48,.76,.35,WOOD)
    elif i==3:
        for j,(r,h) in enumerate([(3.75,2.39),(2.88,1.58),(2.11,1.6),(1.35,1.13)]):
            z=[-1.3,1.03,2.55,4.11][j]
            m.rings(.18*j,-.23,[(z,r*.92,r*.82),(z+h*.73,r,r*.95),(z+h,r*.78,r*.77)],p[3+j%2],7,j,.21)
        m.pipe(.35,0,4.95,6.6,.18,.10,WOOD)
        for k in range(3):
            m.box(1+k*1.27,.28*sin(k*2),9.19+.28*k,1.32,.24,2.1-.32*k,[accent,IVORY,accent][k])
    elif i==4:
        m.pipe(0,0,-1.4,9.64,3.63,2.26,IVORY,12)
        m.pipe(0,0,7.92,.57,2.69,2.74,WOOD)
        m.pipe(0,0,8.46,3.44,2.87,.22,'335972',12)
        m.box(0,-3.27,0,1.5,.38,2.72,CEDAR)
        for k in range(4):
            a=k*pi*.5+.56
            def pt(r,dx=0):
                return (r*cos(a)-dx*sin(a),-3.23,8.32+r*sin(a)+dx*cos(a))
            m.beam(pt(0),pt(6.88),.23,.26,CEDAR)
            m.beam(pt(1.72,.64),pt(6.8,.64),1.26,.16,'FFE7A4')
            m.beam(pt(5.88,.64),pt(6.75,.64),1.25,.2,RED)
        m.box(0,-3.42,7.83,1.07,.82,1.04,RED)
    else:
        m.box(0,0,-1.2,5.63,5.22,3.56,'82443C')
        m.box(0,0,2.36,5.86,5.42,.53,IVORY)
        m.pipe(0,0,2.89,12.74,2.37,1.4,'B35036',12)
        for j,z in enumerate((4,7.5,11,13.2,15.3)):
            r=2.43-.076*(z-3)
            m.pipe(0,0,z,.39 if j<3 else .63,r+.17,r+.17,IVORY if j>=3 else IRON,12)
        m.pipe(0,0,15.94,.12,1.25,1.26,NAVY)
        for j in range(5):m.box(-2.7+j*.68,-2.99,.21,.47,.63,.92+j*.14,WOOD)
    return m

def tree(i,p):
    m=Form(i+58)
    if i in (2,3):
        m.pipe(0,0,-.76,6.36,.35,.17,CEDAR,6)
        for j in range(3):
            z=1.58+2.13*j
            r=3.0-j*.54
            m.rings(0,0,[(z,r*.79,r*.8),(z+.48,r,r),(z+4.36,.09,.1)],p[1+j%2],7,.52*j,.14)
            if i==2:m.pipe(0,0,z+1.1,3.5,r*.94,.092,'DAEAF4',7)
    else:
        lean=[1.8,.7,0,0,3.55,.31][i]
        m.beam((0,0,-1.05),(.23*lean,0,3.1),.85,.76,CEDAR)
        m.beam((.23*lean,0,2.91),(lean,0,6.76),.67,.62,WOOD)
        for j,(x,y,z,w) in enumerate([(-1.78,.4,5.3,2.43),(1.83,-.47,5.67,2.86),(0,1.26,6.8,2.33),(.1,-.43,7.73,2.43)]):
            if i==1:z*=.78
            x+=lean
            m.beam((.23*lean,0,3.1),(x,y,z),.28,.28,CEDAR)
            h=.83 if i in (1,4) else 1.89
            m.rings(x,y,[(z-h,.49*w,.52*w),(z-.24,w,w*.84),(z+h*.8,.74*w,.59*w),(z+h,w*.31,w*.39)],p[1+(j==3 or j==1)],7,j,.13)
    return m

def rocks(i,p):
    m=Form(418+i)
    for j in range(4):
        x,y=((0,0),(-1.94,-1.41),(2.16,.35),(-.6,1.93))[j]
        r=2.14 if j==0 else m.rng.uniform(.92,1.63)
        h=(1.44,1.74,1.61,2.83,1.3,1.4)[i]*r
        m.rings(x,y,[(-1.52,r,r*.86),(.24*h,r,r*.89),(.86*h,r*.86,r*.76),(h,r*.59,r*.56)],p[3+j%2],6,j*.4,.13)
        if i in (0,2,4):
            m.rings(x,y,[(h*.91,r*.82,r*.73),(h+.24,r*.49,r*.51)],p[0],6,j*.4,.08)
        if i==1:
            m.pipe(x,y,.58*h,.27,r*.98,r*.95,'EBAD77',6)
    return m

def patch(i,p):
    m=Form(11+i)
    for j in range(8):
        a=j*2.41
        x,y=cos(a)*j*.235,sin(a)*j*.235
        h=m.rng.uniform(.76,1.67)
        m.rings(x,y,[(-.74,.27,.21),(h*.42,.57,.52),(h,.08,.09,.42*x,.39*y)],p[1+j%2],5,a,.13)
        if j%2==0:
            m.pipe(1.42*x,1.39*y,h*.89,.34,.28,.16,p[6] if i!=2 else IVORY,5)
    return m

def kit():
    rows=[]
    for i,(key,palette) in enumerate(PALETTES.items()):
        for fn in (landmark,tree,rocks,patch):
            name=key+'_'+fn.__name__
            obj=fn(i,palette.split()).build(name)
            obj.select_set(True)
            obj['species']=name
            rows.append(dict(id=name,triangles=sum(len(f.vertices)-2 for f in obj.data.polygons),
                             dimensions=[round(v,3) for v in obj.dimensions]))
    bpy.ops.export_scene.gltf(filepath=str(OUT/'islands.glb'),export_format='GLB',
        export_yup=True,export_cameras=False,export_lights=False,export_vertex_color='ACTIVE',
        export_materials='NONE',export_all_vertex_colors=True)
    (OUT/'mesh-manifest.json').write_text(json.dumps(rows,indent=2),encoding='utf-8')
    for i,obj in enumerate(scene.objects):
        obj.location=((i%4)*14,(i//4)*-16,0)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'islands.blend'),compress=True)
    return rows

def lighting():
    scene.render.engine='CYCLES'
    scene.cycles.samples=5
    scene.cycles.max_bounces=2
    scene.cycles.use_denoising=True
    scene.render.image_settings.file_format='PNG'
    scene.view_settings.view_transform='Standard'
    world=bpy.data.worlds.new('Salt air')
    scene.world=world
    world.use_nodes=True
    world.node_tree.nodes['Background'].inputs['Color'].default_value=(.71,.85,1,1)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value=.64
    light=bpy.data.lights.new('Coastal sun','SUN')
    light.energy=2.55
    light.color=(1,.93,.81)
    light.angle=.15
    sun=bpy.data.objects.new('Coastal sun',light)
    scene.collection.objects.link(sun)
    sun.rotation_euler=(radians(30),radians(-22),radians(-23))
    cam=bpy.data.cameras.new('Atlas')
    cam.type='ORTHO'
    cam.clip_end=5000
    scene.camera=bpy.data.objects.new('Atlas',cam)
    scene.collection.objects.link(scene.camera)

def render(name,size,width,dir,focus=(0,0,0)):
    camera=scene.camera
    camera.data.ortho_scale=width
    camera.location=Vector(dir).normalized()*width*1.6+Vector(focus)
    camera.rotation_euler=(-Vector(dir)).to_track_quat('-Z','Y').to_euler()
    scene.render.resolution_x,scene.render.resolution_y=size
    scene.render.filepath=str(OUT/(name+'.png'))
    bpy.ops.render.render(write_still=True)

def gallery():
    for i,(key,palette) in enumerate(PALETTES.items()):
        x=(i%3-1)*37
        y=(.5-i//3)*34
        for k,(fn,u,v) in enumerate([('landmark',-4.8,1.78),('tree',5.12,2.3),('rocks',2.21,-4.2),('patch',-4.84,-4.3)]):
            obj=bpy.data.objects[key+'_'+fn]
            obj.location=(x+u,y+v,0)
            obj.rotation_euler.z=.54 if i!=4 else -.23
        base=Form(i+1)
        for j,(r,z,c) in enumerate([(13.67,-2.2,'1A394B'),(13.6,-1.91,'E5C289'),(13.52,-1.66,palette.split()[-1]),(11.77,-.46,'96D5C4'),(11.17,-.31,palette.split()[5]),(10.8,-.14,palette.split()[0])]):
            base.pipe(x,y,z, -z if j==5 else .26 if j==1 else .33 if j==0 else 1.27 if j==2 else .17 if j==3 else .20, r,r,c,40)
        base.build('Inlay')
    floor=Form(7)
    floor.box(0,0,-3,225,180,.3,'153346')
    floor.build('Backdrop')
    render('gallery',(1536,888),110,(0,-1,.97),(0,0,3))

def relief(key,p):
    # The relief is a menu illustration. Only vertical relief and tree icons are exaggerated.
    record=json.loads((DATA/(key+'.json')).read_text(encoding='utf8'))
    g=record['heightfield']
    w,h=g['columns'],g['rows']
    dx=g['cell_size_m']
    seed=record['seed']
    form=Form(seed)
    rng=form.rng
    canopy=Form(seed+1)
    area=[]
    for j,z in enumerate(g['heights']):
        x,y=((j%w-w/2)*dx,(h/2-j//w)*dx)
        form.v.append((x,y,z*1.36))
        if z>0:area.append((x,y))
        b=record['biomes'][j]
        if b=='forest' and z>2 and rng.random()<.052:
            k=rng.uniform(6,11)
            c=p[rng.choice([1,2])]
            if key in ['iron_citadel','cloudbreak']:
                canopy.pipe(x,y,z*1.36-2,2.42*k,k,.24,c,5)
                if key=='cloudbreak':canopy.pipe(x,y,z*1.36+.95*k,1.63*k,k*.69,.32,'F4F5F2',5)
            else:
                canopy.rings(x,y,[(z*1.36-3,.54*k,.63*k),(z*1.36+.69*k,k,k),(z*1.36+1.44*k,k*.47,k*.58)],c,6,x,.16)
    for j,z in enumerate(g['heights']):
        if j%w==w-1 or j//w==h-1:continue
        biome=record['biomes'][j]
        tone={'sand':p[5],'forest':p[1],'sea_cliff':p[3],'mountain':p[4],'swamp':p[2],'river':'5AA5AA'}.get(biome,p[0])
        if z<0:tone=p[5]
        v=.93+.08*sin((j%w)*.12+(j//w)*.07)+rng.random()*.13
        form.face((j,j+w,j+1),tone,v)
        form.face((j+w,j+w+1,j+1),tone,v)
        if record['water_levels'][j]>z and record['water_levels'][j]>.08:
            wet=[(form.v[q][0],form.v[q][1],1.36*record['water_levels'][q]) for q in [j,j+w,j+w+1,j+1]]
            start=len(form.v)
            form.v.extend(wet)
            form.face(tuple(range(start,start+4)),'63BDB7')
    form.build('Native shore')
    canopy.build('Grove')
    water=Form(seed+2)
    water.box(0,0,-6,5000,5000,6,p[7])
    # Draw shallow depth bands only over the submerged portion of the native grid.
    for j,z in enumerate(g['heights']):
        if j%w==w-1 or j//w==h-1 or z>1 or z<-12:continue
        start=len(water.v)
        for q in [j,j+w,j+w+1,j+1]:
            water.v.append((*form.v[q][:2],.08))
        tone='C2EBD0' if z>-1.25 else '57BDB5' if z>-4 else '329D9D' if z>-8 else tint(p[7],1.23)
        water.face(tuple(range(start,start+4)),tone)
    for _ in range(340):
        x,y=rng.uniform(-w*2.8,w*2.8),rng.uniform(-h*2.8,h*2.8)
        length=rng.uniform(3,18)
        water.beam((x,y,.13),(x+length,y+.61*length,.13),rng.uniform(.68,1.44),.14,'86D0C6')
    water.build('Lagoon')
    direction=Vector((.61,-1,.96))
    view=(-direction).to_track_quat('-Z','Y').inverted()
    projected=[view@Vector((x,y,0)) for x,y in area]
    xs,ys=[q.x for q in projected],[q.y for q in projected]
    center=view.inverted()@Vector(((min(xs)+max(xs))*.5,(min(ys)+max(ys))*.5+11,0))
    span=max(max(xs)-min(xs),(max(ys)-min(ys))*1.54)*1.12
    render(key,(792,372),span*792/576,direction,center)

def clear_meshes():
    for o in list(scene.objects):
        if o.type=='MESH':bpy.data.objects.remove(o,do_unlink=True)
    for m in list(bpy.data.meshes):
        if not m.users:bpy.data.meshes.remove(m)

if __name__ == '__main__':
    print('CAS ART STAGE',OUT)
    manifest=kit()
    print('CAS MODELS',len(manifest),sum(row['triangles'] for row in manifest))
    if '--kit' not in sys.argv:
        lighting()
        gallery()
        for name,palette in PALETTES.items():
            clear_meshes()
            relief(name,palette.split())
