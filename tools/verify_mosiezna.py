"""Check the estate's single vehicle entrance against exported collision walls.

Slice actual walls/fences at car-body height, then flood free space with a
1.8 m vehicle clearance. Closing only the building passage must isolate the
courtyard; reopening it must connect the courtyard to the public street.
This checks ground travel, not jumping over fences or surveyed dimensions.
"""
import argparse,json,math
from pathlib import Path
import numpy as np
import shapely as s
from shapely.geometry import box,Point,LineString

ROOT=Path(__file__).resolve().parents[1]

def run(city):
    roi=box(-2400,800,-2260,1060);segments=[];tiles=0
    for ix in range(math.floor(roi.bounds[0]/256),math.floor(roi.bounds[2]/256)+1):
        for iz in range(math.floor(roi.bounds[1]/256),math.floor(roi.bounds[3]/256)+1):
            folder=city/f'Clean-{ix}_{iz}'
            center=np.array(json.loads((folder/'meta.json').read_text())['center'])
            t=np.frombuffer((folder/'collision.wcol').read_bytes(),'<f4',offset=4).reshape(-1,3,3)+center
            mask=(t[:,:,0].max(1)>=roi.bounds[0])&(t[:,:,0].min(1)<=roi.bounds[2])&(t[:,:,2].max(1)>=roi.bounds[1])&(t[:,:,2].min(1)<=roi.bounds[3])&(t[:,:,1].min(1)<5.14)&(t[:,:,1].max(1)>5.14)
            for tri in t[mask]:
                points=[]
                for a,b in zip(tri,np.roll(tri,-1,axis=0)):
                    if (a[1]<5.14)!=(b[1]<5.14):
                        p=a+(b-a)*(5.14-a[1])/(b[1]-a[1]);points.append(p[[0,2]])
                if len(points)==2:segments.append(LineString(points))
            tiles+=1
    walls=s.union_all(segments)
    passage=json.loads((ROOT/'data/processed/mosiezna.json').read_text())['passage']
    a,b=np.array(passage['points']);v=(b-a)/np.linalg.norm(b-a);n=np.array([-v[1],v[0]])
    mid=(a+b)/2;seal=LineString([mid-n*(passage['width']/2+.5),mid+n*(passage['width']/2+.5)])
    def component(obstacles):
        free=roi.difference(obstacles.buffer(.9))
        return next((p for p in s.get_parts(free) if p.covers(Point(-2320,975))),None)
    opened=component(walls);closed=component(walls.union(seal))
    open_to_street=opened is not None and opened.covers(Point(-2319.14,1047.15))
    sealed_no_escape=closed is not None and not closed.intersects(roi.boundary)
    report=dict(passed=open_to_street and sealed_no_escape,collision_tiles=tiles,wall_slice_segments=len(segments),vehicle_width=1.8,open_passage_connects_street=open_to_street,sealed_passage_isolates_estate=sealed_no_escape,city=str(city),note='Actual collision cross-section at y=5.14; single ground-level vehicle access. Native tests separately drive/walk through the gate and check the ceiling/camera.')
    (ROOT/'data/mosiezna-validation.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report,indent=2));return report['passed']

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--city',type=Path,default=ROOT/'assets/city-clean');a=p.parse_args()
    raise SystemExit(0 if run(a.city) else 1)
