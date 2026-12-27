"""Changes to the pack's bodies. Cars face +X, sizes in meters."""
from mathutils import Vector
def ease(t): t=max(0,min(1,t)); return t*t*(3-2*t)
def each(g,fn,wheels=False):
    for o in g:
        if o.name.startswith('Wheel') and not wheels: continue
        m=o.matrix_world.copy(); inv=m.inverted()
        for v in o.data.vertices: p=m@v.co; fn(p,o); v.co=inv@p
        o.data.update()
def wheels(g,k):
    for o in g:
        if not o.name.startswith('Wheel') or '_Body_' in o.name: continue
        m=o.matrix_world.copy(); inv=m.inverted(); c=[m@v.co for v in o.data.vertices]
        cx=(min(p.x for p in c)+max(p.x for p in c))/2; cz=(min(p.z for p in c)+max(p.z for p in c))/2; lo=min(p.z for p in c)
        for v,p in zip(o.data.vertices,c): p.x=cx+(p.x-cx)*k; p.z=cz+(p.z-cz)*k+(cz-lo)*(k-1); v.co=inv@p
def sedan(g):
    def f(p,o):
        t=ease((p.z-.86)/.5)
        p.x+=.34*t*ease((-.25-p.x)/.9)       # rear window lies down toward the trunk
        p.x-=.20*t*ease((p.x-.05)/.7)        # windshield lies down too
        p.z-=.05*t
        if p.z>.5: p.z+=.05*ease((-1.2-p.x)/.8)   # higher tail
        if p.z>.45: p.z-=.05*ease((p.x-1.3)/.8)   # lower nose
    each(g,f); wheels(g,1.07)
def van(g):
    # panel van: taller body, straighter back
    def f(p,o):
        t=ease((p.z-.95)/.75); p.z+=.34*t*ease((1.15-p.x)/.7)
        p.x-=.10*t*ease((-1.2-p.x)/.8)
    each(g,f)
def badge(g,m):
    # the maker's emblem on the pickup's grille turns as dark as the bars around it
    for o in g:
        if '_Body_' not in o.name or o.name.startswith('Wheel'): continue
        o.data.materials.append(m); i=len(o.data.materials)-1; n=0
        for f in o.data.polygons:
            c=o.matrix_world@f.center
            if c.x>1.9 and abs(c.y)<.17 and .66<c.z<.98 and max(((o.matrix_world@o.data.vertices[a].co)-c).length for a in f.vertices)<.16: f.material_index=i; n+=1
        print('BADGE',n)
