"""Shared: load the pack, repaint it, put one car at the origin facing +X."""
import bpy,sys,math,os
import numpy as np
from mathutils import Vector,Matrix
def srgb(h): return tuple(((c/12.92) if c<=.04045 else ((c+.055)/1.055)**2.4) for c in (int(h[i:i+2],16)/255 for i in (0,2,4)))+(1,)
cen=lambda o:sum(((o.matrix_world@Vector(v)) for v in o.bound_box),Vector())/8
class Kit:
    def __init__(s,glb,samples):
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=glb)
        s.sc=sc=bpy.context.scene; sc.render.engine='CYCLES'; pr=bpy.context.preferences.addons['cycles'].preferences
        pr.compute_device_type='METAL' if os.environ.get('DEV')=='GPU' else 'NONE'; sc.cycles.device=os.environ.get('DEV','CPU')
        sc.cycles.samples=samples; sc.cycles.use_denoising=True; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'
        sc.render.use_persistent_data=True; s.M=[o for o in bpy.data.objects if o.type=='MESH']; s.paint=[]; s.lamps=[]
        for o in s.M:
            if o.name.startswith('Cylinder001'): o.hide_render=True
            for p in o.data.polygons: p.use_smooth=True
        s.rest={o:o.matrix_world.copy() for o in s.M}
        for m in list(bpy.data.materials):
            if m.name.startswith('Body'): s.body(m)
            elif m.name.startswith('Glass'): s.flat(m,'0A0C0E',.05,0,1)
            elif m.name.startswith('Optics'): s.optics(m)
            elif m.name.startswith('Whee'): s.wheel(m)
    def tex(s,m):
        b=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); im=[n for n in m.node_tree.nodes if n.type=='TEX_IMAGE']
        col=next((l.from_node for l in b.inputs['Base Color'].links),None)
        while col and col.type!='TEX_IMAGE': col=next((l.from_node for i in col.inputs for l in i.links),None)
        orm=next((n for n in im if n!=col),None); return b,col,orm
    def flat(s,m,hexa,rough,metal,coat):
        b,_,_=s.tex(m); t=m.node_tree
        for k in ('Base Color','Roughness','Metallic','Alpha'):
            for l in list(b.inputs[k].links): t.links.remove(l)
        b.inputs['Base Color'].default_value=srgb(hexa); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Alpha'].default_value=1; b.inputs['Coat Weight'].default_value=coat
    def body(s,m):
        b,col,orm=s.tex(m); t=m.node_tree; W,H=col.image.size
        a=np.empty(W*H*4,np.float32); col.image.pixels.foreach_get(a); a=a.reshape(-1,4)[:,:3]
        o=np.empty(W*H*4,np.float32); orm.image.pixels.foreach_get(o); o=o.reshape(-1,4)
        mask=(o[:,1]<.3)&(o[:,2]<.5 if 'Sport' not in m.name else True)
        lum=a.max(1); chroma=lum-a.min(1); top=np.percentile(lum[mask],92) if mask.any() else 1
        k=np.clip(lum/max(top,1e-3),0,1.15); px=np.ones((W*H,4),np.float32); px[:,0]=mask; px[:,1]=np.clip(k,0,1); px[:,2]=0
        g=bpy.data.images.new('mask-'+m.name,W,H,float_buffer=True); g.colorspace_settings.name='Non-Color'; g.pixels.foreach_set(px.ravel()); g.update(); g.pack()
        n=t.nodes; ti=n.new('ShaderNodeTexImage'); ti.image=g; sp=n.new('ShaderNodeSeparateColor'); t.links.new(ti.outputs[0],sp.inputs[0])
        rgb=n.new('ShaderNodeRGB'); mul=n.new('ShaderNodeMix'); mul.data_type='RGBA'; mul.blend_type='MULTIPLY'; mul.inputs['Factor'].default_value=1
        cc=n.new('ShaderNodeCombineColor'); [t.links.new(sp.outputs[1],cc.inputs[i]) for i in range(3)]
        t.links.new(rgb.outputs[0],mul.inputs[6]); t.links.new(cc.outputs[0],mul.inputs[7])
        p=n.new('ShaderNodeBsdfPrincipled'); t.links.new(mul.outputs[2],p.inputs['Base Color']); p.inputs['Metallic'].default_value=.35; p.inputs['Roughness'].default_value=.32; p.inputs['Coat Weight'].default_value=1; p.inputs['Coat Roughness'].default_value=.03
        # everything that is not paint: dark trim, chrome
        for l in list(b.inputs['Alpha'].links): t.links.remove(l)
        mix=n.new('ShaderNodeMixShader'); t.links.new(sp.outputs[0],mix.inputs[0]); t.links.new(b.outputs[0],mix.inputs[1]); t.links.new(p.outputs[0],mix.inputs[2])
        out=next(x for x in n if x.type=='OUTPUT_MATERIAL'); t.links.new(mix.outputs[0],out.inputs[0]); s.paint.append((rgb,p))
        print('MASK',m.name,round(float(mask.mean()),2),'top',round(float(top),3))
    def wheel(s,m):
        b,col,orm=s.tex(m)
    def optics(s,m):
        b,col,_=s.tex(m); t=m.node_tree; b.inputs['Roughness'].default_value=.08; b.inputs['Coat Weight'].default_value=1
        for l in list(b.inputs['Alpha'].links): t.links.remove(l)
        t.links.new(col.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=0; s.lamps.append(b)
    def glaze(s,o,test):
        # faces of a glass part that pass the test get the body paint
        m=bpy.data.materials.new('panel'); m.use_nodes=True; t=m.node_tree; p=t.nodes['Principled BSDF']; rgb=t.nodes.new('ShaderNodeRGB'); t.links.new(rgb.outputs[0],p.inputs['Base Color'])
        p.inputs['Metallic'].default_value=.35; p.inputs['Roughness'].default_value=.32; p.inputs['Coat Weight'].default_value=1; p.inputs['Coat Roughness'].default_value=.03; s.paint.append((rgb,p))
        o.data.materials.append(m); i=len(o.data.materials)-1
        for f in o.data.polygons:
            if test(o.matrix_world@f.center,(o.matrix_world.to_3x3()@f.normal).normalized()): f.material_index=i
    def color(s,h,metal=.35):
        for r,p in s.paint: r.outputs[0].default_value=srgb(h); p.inputs['Metallic'].default_value=metal
    def lights(s,k):
        for b in s.lamps: b.inputs['Emission Strength'].default_value=k
    def group(s,name):
        for o in s.M: o.matrix_world=s.rest[o]
        bpy.context.view_layer.update()
        body=next(o for o in s.M if o.name.lower().startswith(name.lower()+' body_body')); c=cen(body)
        g=[o for o in s.M if o.parent==body.parent or (o.name.startswith('Wheel') and (cen(o)-c).xy.length<2.2)]
        ws=[cen(o).xy for o in g if o.name.startswith('Wheel') and '_Body_' not in o.name]; f=(-c).xy.normalized()
        d=max(((p-q) for p in ws for q in ws if 1.9<(p-q).length<4),key=lambda v:v.normalized().dot(f)).normalized()
        return g,Matrix.Rotation(-math.atan2(d.y,d.x),4,'Z')@Matrix.Translation((-sum(w.x for w in ws)/len(ws),-sum(w.y for w in ws)/len(ws),0))
    def tires(s,g):
        # the pack's tires have 14 corners: a round one goes over each
        made=[]
        for w in g:
            if not w.name.startswith('Wheel') or '_Body_' in w.name: continue
            c=[w.matrix_world@Vector(v) for v in w.bound_box]; lo=[min(q[i] for q in c) for i in range(3)]; hi=[max(q[i] for q in c) for i in range(3)]
            r=(hi[2]-lo[2])/2*1.012; wd=hi[1]-lo[1]; side=1 if (lo[1]+hi[1])>0 else -1
            pts=[(.70,.50),(.74,.515),(.86,.52),(.95,.49),(.985,.42),(1,.3),(1,-.3),(.985,-.42),(.9,-.5),(.7,-.5)]; n=96; v=[]; f=[]
            for i in range(n):
                a=2*math.pi*i/n
                for (q,h) in pts: v.append((math.cos(a)*q*r,h*wd*.98*side,math.sin(a)*q*r))
            m=len(pts)
            for i in range(n):
                for j in range(m-1): f.append((i*m+j,((i+1)%n)*m+j,((i+1)%n)*m+j+1,i*m+j+1))
            me=bpy.data.meshes.new('tire'); me.from_pydata(v,[],f); [setattr(p,'use_smooth',True) for p in me.polygons]; o=bpy.data.objects.new('tire',me); s.sc.collection.objects.link(o)
            o.location=((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,(lo[2]+hi[2])/2)
            mt=bpy.data.materials.new('rubber'); mt.use_nodes=True; b=mt.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.012,.012,.013,1); b.inputs['Roughness'].default_value=.62; me.materials.append(mt); made.append(o)
        return made
    def area(s,loc,size,power,to=(0,0,.6),col=(1,1,1)):
        l=bpy.data.lights.new('a','AREA'); l.shape='RECTANGLE'; l.size,l.size_y=size; l.energy=power; l.color=col; o=bpy.data.objects.new('a',l); s.sc.collection.objects.link(o)
        o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
    def world(s,v,k):
        w=bpy.data.worlds.new('w'); s.sc.world=w; w.use_nodes=True; b=w.node_tree.nodes['Background']; b.inputs[0].default_value=(v,v,v,1); b.inputs[1].default_value=k
    def camera(s,loc,to,lens):
        c=bpy.data.objects.new('c',bpy.data.cameras.new('c')); s.sc.collection.objects.link(c); s.sc.camera=c; c.data.lens=lens; c.location=loc; c.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return c
    def shoot(s,path,w,h,fmt='PNG'):
        r=s.sc.render; r.resolution_x,r.resolution_y=w,h; r.filepath=path; r.image_settings.file_format=fmt; bpy.ops.render.render(write_still=True)
