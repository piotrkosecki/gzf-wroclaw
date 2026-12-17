import json,math
from pathlib import Path
src=Path('../../data/source/street-features.json')
nodes=json.loads(src.read_bytes().split(b'"protected":',1)[1].split(b',"rails":',1)[0].decode())
print(len(nodes))
cuts = json.loads(Path('../../.tools/integra/cameras.json').read_text())
trees={}
for c in cuts:
    name=c['id'];poses=c['poses']; cam=poses[len(poses)//2]; eye,goal=cam[:2]
    dx,dz=goal[0]-eye[0],goal[2]-eye[2]; length=math.hypot(dx,dz); dx/=length; dz/=length
    scene=[]
    for p in nodes:
        if p['tags'].get('natural')!='tree':continue
        x,z=p['point']; xx,zz=x-eye[0],z-eye[2]
        if abs(xx)>540 or abs(zz)>540 or xx**2+zz**2>540**2:continue
        dist=xx*dx+zz*dz
        off=abs(xx*dz-zz*dx)
        if dist< -80:continue
        # Keep the path free and protect the main subject from a nearby crown.
        if any(math.hypot(x-v[0][0],z-v[0][2])<8.5 for v in poses[::12]):continue
        if dist>0 and dist<length+1 and off<4+0.15*dist:continue
        seed=p['id']%65521; scale=.73+.52*(seed%101)/100
        try:scale=max(0.45,min(1.75,float(p['tags']['height'])/9))
        except (ValueError,KeyError):pass
        scene.append([x,z,scale,seed])
    print(name,len(scene),sum(1 for x,z,*_ in scene if math.hypot(x-eye[0],z-eye[2])<75))
    trees[name]=scene
Path('../../.tools/integra/mapped.json').write_text(json.dumps(trees,separators=(',',':')))
