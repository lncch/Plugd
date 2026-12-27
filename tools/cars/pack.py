"""pack.py in out -- the renders become the app's HEIC pictures: soft edges, lamps as a light layer."""
import sys,glob,os,subprocess
import numpy as np
from PIL import Image,ImageFilter
I,O=sys.argv[1:3]; os.makedirs(O,exist_ok=True)
for f in sorted(glob.glob(I+'/*.png')):
    n=os.path.basename(f)[:-4].lower(); a=np.asarray(Image.open(f).convert('RGBA')).astype(np.float32)/255; h,w=a.shape[:2]
    if n.endswith('-lit'):
        g=a[...,:3]*a[...,3:]; g[g.max(2)<.03]=0                                   # light only, black falls away
        b=lambda r:np.asarray(Image.fromarray((g.clip(0,1)*255).astype('uint8')).filter(ImageFilter.GaussianBlur(r))).astype(np.float32)/255
        g=1-(1-g)*(1-.9*b(6))*(1-.8*b(18)); al=g.max(2); a=np.dstack([g/np.maximum(al,1e-4)[...,None],al])
    else:
        e=np.minimum(np.minimum(np.arange(w)/(w*.09),(w-1-np.arange(w))/(w*.09)),1).clip(0,1); e=e*e*(3-2*e); v=np.minimum((h-1-np.arange(h))/(h*.07),1).clip(0,1); v=v*v*(3-2*v)
        a[...,3]*=e[None,:]*v[:,None]                                               # the shadow never ends in a line
    t=f'{O}/{n}.tmp.png'; Image.fromarray((a.clip(0,1)*255+.5).astype('uint8'),'RGBA').save(t)
    subprocess.run(['sips','-s','format','heic','-s','formatOptions','72',t,'--out',f'{O}/{n}.heic'],check=True,capture_output=True); os.remove(t)
print(len(glob.glob(O+'/*.heic')),sum(os.path.getsize(x) for x in glob.glob(O+'/*.heic'))//1024,'KB')
