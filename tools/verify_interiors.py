"""Independent audit of the exported collision, including all access wheel tracks."""
import argparse,json,math,collections
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[1]

def run(city):
    catalog=json.load(open(ROOT/'data/processed/interiors.json'));cache={};errors=[];count=0;head=0;worst=0
    def hits(p):
        key=f'Clean-{math.floor(p[0]/256)}_{math.floor(p[2]/256)}'
        if key not in cache:
            folder=city/key
            if not (folder/'meta.json').exists():return np.array([])
            center=np.array(json.load(open(folder/'meta.json'))['center'])
            t=np.frombuffer((folder/'collision.wcol').read_bytes(),'<f4',offset=4).reshape(-1,3,3)+center
            a=t[:,0][:,[0,2]];u=t[:,1][:,[0,2]]-a;v=t[:,2][:,[0,2]]-a;det=u[:,0]*v[:,1]-u[:,1]*v[:,0];good=np.abs(det)>1e-8
            cache[key]=(t[good],a[good],u[good],v[good],det[good])
        t,a,u,v,det=cache[key];w=np.array([p[0],p[2]])-a
        alpha=(w[:,0]*v[:,1]-w[:,1]*v[:,0])/det;beta=(u[:,0]*w[:,1]-u[:,1]*w[:,0])/det
        good=(alpha>=-1e-5)&(beta>=-1e-5)&(alpha+beta<=1+1e-5)
        return (t[:,0,1]+alpha*(t[:,1,1]-t[:,0,1])+beta*(t[:,2,1]-t[:,0,1]))[good]
    for site in catalog['sites']:
        for entrance in site['entrances']+site.get('level_routes',[])+site.get('connections',[]):
            route=np.array(entrance['route']);failed=[]
            for i,p in enumerate(route):
                direction=route[min(len(route)-1,i+1)]-route[max(0,i-1)];direction[1]=0;direction/=max(1e-6,np.linalg.norm(direction));normal=np.array([-direction[2],0,direction[0]])
                for offset in [-.74,0,.74] if entrance['kind'] in ['car','road'] else [0]:
                    q=p+normal*offset;ys=hits(q);count+=1
                    floor=ys[(ys<q[1]+.35)&(ys>q[1]-.4)]
                    error=abs(float(floor.max())-q[1]) if len(floor) else 999;worst=max(worst,error)
                    ceiling=ys[(ys>q[1]+.4)&(ys<q[1]+2.4)]
                    if len(ceiling):head+=1
                    if error>.12 or len(ceiling):failed.append(dict(point=q.tolist(),floor_error=error,blocked_headroom=ceiling.tolist()))
            if failed:errors.append(dict(site=site['id'],entrance=entrance['id'],failures=len(failed),samples=failed[:8]))
    structural=0
    for site in catalog['sites']:
        for anchor in site['anchors']:
            if anchor['kind']!='parking':continue
            p=np.array(anchor['point']);ys=hits(p);structural+=1
            if not np.any(np.abs(ys-(p[1]-.35))<.015):errors.append(dict(site=site['id'],anchor=anchor['id'],error='floor slab has no 35 cm soffit'))
        for flight in site.get('level_routes',[]):
            p=np.array(flight['route'][len(flight['route'])//2]);ys=hits(p);structural+=1
            if not np.any(np.abs(ys-(p[1]-.32))<.015):errors.append(dict(site=site['id'],flight=flight['id'],error='ramp has no 32 cm soffit'))
    report=dict(passed=not errors,route_samples=count,structural_samples=structural,headroom_failures=head,maximum_floor_error=worst,errors=errors,city=str(city))
    (ROOT/'data/interior-validation.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2));return not errors
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--city',type=Path,default=ROOT/'assets/city-clean');a=p.parse_args();raise SystemExit(0 if run(a.city) else 1)
