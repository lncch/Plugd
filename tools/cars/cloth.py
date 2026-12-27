"""A dust cover: a real cloth falls over the sedan. Saves the settled cloth as an .obj style numpy file."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from kit import *; import shapes
a=sys.argv[sys.argv.index('--')+1:]; k=Kit(a[0],8); g,T=k.group('Sedan')
for o in list(k.M):
    if o not in g: bpy.data.objects.remove(o)
for o in g: o.matrix_world=T@k.rest[o]
bpy.context.view_layer.update(); shapes.sedan(g)
for o in g:
    o.modifiers.new('c','COLLISION'); o.collision.thickness_outer=.02; o.collision.cloth_friction=12
bpy.ops.mesh.primitive_plane_add(size=30); f=bpy.context.object; f.modifiers.new('c','COLLISION'); f.collision.thickness_outer=.01; f.collision.cloth_friction=30
bpy.ops.mesh.primitive_grid_add(x_subdivisions=180,y_subdivisions=118,size=1,location=(0,0,1.62)); c=bpy.context.object; c.scale=(6.35,4.15,1); bpy.ops.object.transform_apply(location=False,scale=True)
for v in c.data.vertices:   # round the corners so they do not pile up
    x,y=v.co.x/3.175,v.co.y/2.075; r=(abs(x)**6+abs(y)**6)**(1/6); m=max(abs(x),abs(y))
    if r>1e-6: v.co.x*=m/r; v.co.y*=m/r
m=c.modifiers.new('cloth','CLOTH'); q=m.settings; q.quality=6; q.mass=.35; q.tension_stiffness=18; q.compression_stiffness=18; q.shear_stiffness=6; q.bending_stiffness=.6; q.air_damping=2
m.collision_settings.distance_min=.015; m.collision_settings.collision_quality=3; m.collision_settings.use_self_collision=False
sc=bpy.context.scene; sc.frame_end=70; m.point_cache.frame_end=70
for i in range(1,71): sc.frame_set(i)
e=c.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
v=np.array([c.matrix_world@x.co for x in e.vertices]); fs=np.array([list(p.vertices) for p in e.polygons]); np.savez(a[1],v=v,f=fs); print('CLOTH',v.min(0),v.max(0))
