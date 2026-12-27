"""final.py -- pack cover.npz out W samples what...   what: Shape:paint,paint,lit | Cover:cloth,lit | Laptop | Adapter"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from kit import *; import shapes
a=sys.argv[sys.argv.index('--')+1:]; glb,cov,out,W,S=a[0],a[1],a[2],int(a[3]),int(a[4]); what=sorted(a[5:],key=lambda x:x in("Laptop","Adapter"))   # those two move the camera and the lights
P=dict(blue='2F5D8C',white='F2EFE8',silver='B4B8BB',gray='6B6F73',black='1B1B1D',red='A8322A',orange='D9772B',green='3F5E4A')
NAME=dict(Sedan='Sedan',Hatchback='Hatchback',Suv='SUV',Pickup='Pickup',Coupe='Coupe',Mpv='Minivan',Van='Minivan')
k=Kit(glb,S); sc=k.sc; sc.render.film_transparent=True; k.world(1,.5); wb=sc.world.node_tree.nodes['Background'].inputs[1]
L=[k.area((.5,-1,6),(9,2.2),620),k.area((1,-9,3.6),(10,1.1),330),k.area((8,-3,2.2),(1.2,4),230),k.area((-7,1,2.6),(1.6,3.4),190)]
bpy.ops.mesh.primitive_plane_add(size=80); floor=bpy.context.object; floor.is_shadow_catcher=True
y=math.radians(28); d=26; cam=k.camera((math.sin(y)*d,-math.cos(y)*d,3.0),(0,0,.80),36/6.04*d)
from bpy_extras.object_utils import world_to_camera_view as wv
def mat(name,hexa,rough,metal,coat=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=srgb(hexa); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Coat Weight'].default_value=coat; return m
def lit(path,h):   # only the lamps, on black
    v=wb.default_value; wb.default_value=0; floor.hide_render=True; [setattr(l,'hide_render',True) for l in L]; k.lights(7); k.shoot(path,W,h)
    k.lights(0); wb.default_value=v; floor.hide_render=False; [setattr(l,'hide_render',False) for l in L]
def box(size,loc,bev,m,seg=8):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc); o=bpy.context.object; o.scale=size; bpy.ops.object.transform_apply(location=False,scale=True)
    b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=seg; o.data.materials.append(m); [setattr(p,'use_smooth',True) for p in o.data.polygons]; return o
def product(path,w,h,span,z):
    for o in k.M: o.hide_render=True
    c=cam.data; c.type='ORTHO'; c.ortho_scale=span; e=math.radians(8); cam.location=(0,-10*math.cos(e),z+10*math.sin(e)); cam.rotation_euler=(math.pi/2-e,0,0); k.shoot(path,w,h)
for x in what:
    n,_,ps=x.partition(':'); ps=ps.split(',')
    if n=='Laptop':
        [setattr(l,'hide_render',True) for l in L]; wb.default_value=.55; alu=mat('alu','A9ABAE',.34,.9); dark=mat('scr','050506',.12,0,1); key=mat('key','141416',.5,0)
        k.area((-2.5,-3,3.5),(2.4,1.2),95,(0,0,.5)); k.area((2.8,-2,2.2),(.8,2.4),45,(0,0,.5)); k.area((0,1.6,2.6),(3,.5),40,(0,0,.9))
        made=[box((1.72,1.12,.055),(0,-.56,.0275),.022,alu),box((1.60,.42,.012),(0,-.40,.053),.004,key),box((.62,.34,.006),(0,-.86,.055),.002,mat('pad','8E9093',.3,.8)),box((1.62,.03,1.08),(0,.02,.60),.014,alu),box((1.58,.01,1.04),(0,.001,.60),.004,dark)]
        product(f'{out}/Laptop.png',W,int(W*.74),2.10,.47)
        p=lambda v:[round(c,4) for c in wv(sc,cam,Vector(v))][:2]; print('SCREEN',p((-.75,0,.12)),p((.75,0,1.09)),'FOOT',p((0,-1.12,0)))
        for o in made: bpy.data.objects.remove(o)
    elif n=='Adapter':
        [setattr(l,'hide_render',True) for l in L]; wb.default_value=.5; pl=mat('pl','17181A',.38,0,.25); ne=mat('ne','0B0B0C',.55,0); pin=mat('pin','D8C08A',.22,1)
        k.area((-1.2,-2,2.2),(1.6,.6),26,(0,0,.2)); k.area((1.4,-1.4,1.2),(.5,1.2),9,(0,0,.2))
        made=[box((.60,.30,.38),(.06,0,.19),.075,pl,14),box((.10,.24,.29),(-.27,0,.19),.03,ne)]+[box((.09,.03,.026),(-.35,-.05,.11+i*.08),.008,pin) for i in range(3)]+[box((.012,.302,.30),(-.17,0,.19),.004,ne)]
        product(f'{out}/Adapter.png',int(W*.6),int(W*.36),.92,.19)
        for o in made: bpy.data.objects.remove(o)
    elif n=='Cover':
        for o in k.M: o.hide_render=True
        q=np.load(cov); me=bpy.data.meshes.new('cover'); me.from_pydata(q['v'].tolist(),[],q['f'].tolist()); [setattr(p,'use_smooth',True) for p in me.polygons]; o=bpy.data.objects.new('cover',me); sc.collection.objects.link(o)
        m=mat('cloth','8D8F92',.78,0); m.node_tree.nodes['Principled BSDF'].inputs['Sheen Weight'].default_value=.35; me.materials.append(m); u=o.modifiers.new('s','SUBSURF'); u.render_levels=1; so=o.modifiers.new('t','SOLIDIFY'); so.thickness=.008
        k.shoot(f'{out}/cover.png',W,int(W*.48)); bpy.data.objects.remove(o)
    else:
        g,T=k.group(NAME[n])
        for o in k.M: o.hide_render=o not in g
        for o in g: o.matrix_world=T@k.rest[o]
        bpy.context.view_layer.update()
        if n=='Sedan': shapes.sedan(g)
        if n=='Pickup' : shapes.badge(g,mat('grille','0C0C0D',.5,0))
        if n=='Van':
            for o in g:
                if '_Glass_' in o.name: k.glaze(o,lambda c,nn:(c.x<.1 and abs(nn.y)>.5))
            shapes.van(g)
        bpy.context.view_layer.update(); t=k.tires(g)
        for p in ps:
            if p=='lit': lit(f'{out}/{n.lower()}-lit.png',int(W*.48)); continue
            k.color(P[p],.1 if p in('white','black') else .35); k.shoot(f'{out}/{n.lower()}-{p}.png',W,int(W*.48))
        for o in t: bpy.data.objects.remove(o)
q=[wv(sc,cam,Vector(v)) for v in ((1.35,-.8,0),(-1.35,-.8,0))] if cam.data.type=='PERSP' else []; print('GROUND',[(round(p.x,4),round(1-p.y,4)) for p in q])
