"""Art direction. Scatter supplementary trees only inside large soft-ground patches."""
import json, random, math, struct
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
from functools import lru_cache
root=Path('../../assets/city-clean')
centres={t['id']:t['center'] for t in json.load(open(root/'manifest.json'))['tiles']}
@lru_cache(None)
def mask(key):
    b=(root/key/'low.wmesh').read_bytes()
    n,m=struct.unpack_from('<II',b,4)
    xyz=np.frombuffer(b,'<f4',n*3,12).reshape(n,3)
    norm=np.frombuffer(b,'<f4',n*3,12+12*n).reshape(n,3)
    uv=np.frombuffer(b,'<f4',n*2,12+24*n).reshape(n,2)
    ix=np.frombuffer(b,'<u4',m,12+32*n).reshape(-1,3)
    at=ix[:,2]
    k,v=(uv[at]*[8,16]).astype(int).T
    lawn=(k==1)&(v<11)&(norm[at,1]>.85)
    if not lawn.any():return []
    im=Image.new("L",(256,256));d=ImageDraw.Draw(im)
    for select,color in [(lawn,255),(np.isin(k,[2,3,4,5,6,7]),0)]:
        corners=xyz[ix[select]][:,:,[0,2]]+128
        for tri in corners.reshape(-1,6).tolist(): d.polygon(tri,color)
    valid=np.array(im.filter(ImageFilter.MinFilter(7)))
    rng=random.Random(key)
    cx,_,cz=centres[key]
    out=[]
    for a in range(0,256,11):
        for b in range(0,256,11):
            x,z=a+rng.uniform(1,10),b+rng.uniform(1,10)
            seed=rng.randrange(65521)
            if x>=253 or z>=253 or not valid[int(z),int(x)]:continue
            if rng.random()<.54+.18*math.sin(x*.076+z*.051):
                out.append((cx+x-128,cz+z-128,rng.uniform(.75,1.51),seed))
    return out
cuts=json.load(open('../../.tools/integra/cameras.json')); trees=json.load(open('../../.tools/integra/mapped.json'))
for c,scene in zip(cuts,json.load(open('scene.json'))):
    name=c['id']; poses=c['poses']; cam=poses[len(poses)//2];eye,goal=cam[:2]
    dx,dz=goal[0]-eye[0],goal[2]-eye[2]; length=math.hypot(dx,dz); dx/=length; dz/=length
    items=trees[name];before=len(items)
    cell=lambda x,z:(math.floor(x/7),math.floor(z/7))
    seen={}
    def add(x,z):seen.setdefault(cell(x,z),[]).append((x,z))
    for x,z,*_ in items:add(x,z)
    for tile in scene['tiles']:
        cx,_,cz=centres[tile]
        if math.hypot(cx-eye[0],cz-eye[2])>585: continue
        for x,z,scale,seed in mask(tile):
            xx,zz=x-eye[0],z-eye[2]
            dist=xx*dx+zz*dz
            off=abs(xx*dz-zz*dx)
            if dist < -40 or math.hypot(xx,zz)>390 or off > 90+1.4*dist:continue
            if dist < length + 23 and off < max(11,dist*.55):continue
            if any(math.hypot(x-v[0][0],z-v[0][2])<16 for v in poses[::10]):continue
            a,b=cell(x,z)
            if any((x-qx)**2+(z-qz)**2<45 for i in range(a-1,a+2) for j in range(b-1,b+2) for qx,qz in seen.get((i,j),[])):continue
            items.append([round(x,3),round(z,3),scale,seed]);add(x,z)
    print(name,before,len(items))
Path('trees.json').write_text(json.dumps(trees,separators=(',',':')))
