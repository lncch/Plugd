"""photo.py -- pack out W samples what...   what: off:<screen.png> | on:<screen.png> | tail     The website's studio photos."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from kit import *; import shapes
a=sys.argv[sys.argv.index('--')+1:]; glb,out,W,S=a[0],a[1],int(a[2]),int(a[3]); what=a[4:]
k=Kit(glb,S); sc=k.sc; k.world(0,0); sc.cycles.sample_clamp_indirect=6
def mat(n,h,r,m,coat=0,glow=0):
    x=bpy.data.materials.new(n); x.use_nodes=True; b=x.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=srgb(h); b.inputs['Roughness'].default_value=r; b.inputs['Metallic'].default_value=m; b.inputs['Coat Weight'].default_value=coat; return x
bpy.ops.mesh.primitive_plane_add(size=120); bpy.context.object.data.materials.append(mat('floor','0E0E0F',.24,0))
g,T=k.group('SUV')
for o in k.M: o.hide_render=o not in g
for o in g: o.matrix_world=T@k.rest[o]
bpy.context.view_layer.update(); ts=k.tires(g); k.color('6B6F73',.5); k.lights(0)
back=bool(what) and what[0]=='tail'
def spot(loc,to,p,col,ang=62):
    l=bpy.data.lights.new('s','SPOT'); l.energy=p; l.color=col; l.spot_size=math.radians(ang); l.spot_blend=.9; l.shadow_soft_size=.08; o=bpy.data.objects.new('s',l); sc.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
if back:
    k.area((0,0,4.6),(8,1.1),620); k.area((-7,-4,2.4),(.8,5),260,(-1,0,.7)); k.area((1,-7,2.4),(7,.6),220); k.lights(3)
    for y in (-.62,.62): spot((-2.3,y,.72),(-6,y*1.5,0),45,(1,.06,.03),110)
    y=math.radians(34); d=15; k.camera((-math.cos(y)*d,-math.sin(y)*d,1.25),(-.3,0,.72),36/7.6*d); k.shoot(f'{out}/tail.png',W,W//2); sys.stdout.flush(); os._exit(0)
# car behind on the left, the laptop close to the lens on the right
k.area((.2,-.3,4.6),(8,1.3),760); k.area((-1.5,-8,2.6),(9,.8),420); k.area((6.5,1.5,2.4),(.6,4),190,(1,0,.7)); k.area((-6,1,2.2),(.6,4),200,(-1,0,.7))
heads=[spot((2.12,y,.60),(7.5,y*1.6,-.25),0,(1,.86,.66)) for y in (-.62,.62)]
y=math.radians(33); d=15; C=Vector((math.sin(y)*d,-math.cos(y)*d,1.55)); aim=Vector((1.12,0,.62)); cam=k.camera(C,aim,36/8.0*d)
alu=mat('alu','8F9194',.3,.95); key=mat('key','0B0B0C',.5,0)
def box(size,loc,bev,m):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc); o=bpy.context.object; o.scale=size; bpy.ops.object.transform_apply(location=False,scale=True); b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=6; o.data.materials.append(m); [setattr(p,'use_smooth',True) for p in o.data.polygons]; return o
R=bpy.data.objects.new('lap',None); sc.collection.objects.link(R); tilt=math.radians(-12)
parts=[box((1.62,1.12,.05),(0,-.57,.025),.02,alu),box((1.46,.5,.01),(0,-.42,.049),.003,key),box((.56,.34,.004),(0,-.88,.051),.002,mat('pad','7A7C7F',.28,.9))]
H=bpy.data.objects.new('hinge',None); sc.collection.objects.link(H); H.location=(0,0,.05); H.rotation_euler=(tilt,0,0); H.parent=R
lid=[box((1.62,.028,1.09),(0,.014,.545),.013,alu),box((1.58,.006,1.05),(0,-.001,.548),.003,key)]
bpy.ops.mesh.primitive_plane_add(size=1,location=(0,-.0065,.548),rotation=(math.pi/2,0,0)); scr=bpy.context.object; scr.scale=(1.50,1.50*1224/1760,1)
sm=bpy.data.materials.new('screen'); sm.use_nodes=True; nt=sm.node_tree; b=nt.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(0,0,0,1); b.inputs['Roughness'].default_value=.3; b.inputs['Specular IOR Level'].default_value=.2
im=nt.nodes.new('ShaderNodeTexImage'); nt.links.new(im.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=1.55; scr.data.materials.append(sm)
for o in parts: o.parent=R
for o in lid+[scr]: o.parent=H
R.scale=(1.05,)*3; f=(C-aim); f.z=0; f.normalize(); side=Vector((-f.y,f.x,0)); p=aim+f*3.2+side*1.92; R.location=(p.x,p.y,0); R.rotation_euler=(0,0,math.atan2(f.y,f.x)+math.pi/2+math.radians(-9))
TALL=os.environ.get('TALL')   # for phones: the laptop stands in front of the car
if TALL:
    C=Vector((math.sin(y)*d,-math.cos(y)*d,3.9)); aim=Vector((0,0,-.22)); cam.location=C; cam.rotation_euler=(aim-C).to_track_quat('-Z','Y').to_euler(); cam.data.lens=36/5.3*d; cam.data.sensor_fit='HORIZONTAL'
    p=f*5.5+side*.62; R.location=(p.x,p.y,0); R.rotation_euler=(0,0,math.atan2(f.y,f.x)+math.pi/2+math.radians(-6)); R.scale=(1.22,)*3
for w in what:
    n,_,s=w.partition(':'); im.image=bpy.data.images.load(s); k.lights(6 if n=='on' else 0)
    for h in heads: h.data.energy=420 if n=='on' else 0
    k.shoot(f'{out}/{n}.png',W,W*11//10 if TALL else W*9//16)
