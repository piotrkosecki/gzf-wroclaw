"""Audit actual generated collision and mapped junction interiors, independent of generator."""
import argparse,json,math,struct,collections
from pathlib import Path
import numpy as np
import shapely as s
from shapely.geometry import LineString,Point,shape,box
ROOT=Path(__file__).resolve().parents[1]
GROUND=4.24

def load_mesh(folder,center):
    data=(folder/'high.wmesh').read_bytes();_,n,ni=struct.unpack_from('<4sII',data)
    v=np.frombuffer(data,'<f4',n*3,12).reshape(-1,3)+center
    uv=np.frombuffer(data,'<f4',n*2,12+n*24).reshape(-1,2)
    ids=np.frombuffer(data,'<i4',ni,12+n*32).reshape(-1,3)
    return v[ids],np.floor(uv[ids[:,0]]*np.array([8,16])).astype(int)

def height_at(faces,points):
    # Restrict below bridge decks, as a car's short wheel rays do.
    t=faces[(faces[:,:,1].min(1)<GROUND+1.5)&(faces[:,:,1].max(1)>GROUND-.1)]
    a=t[:,0][:,[0,2]];u=t[:,1][:,[0,2]]-a;v=t[:,2][:,[0,2]]-a
    det=u[:,0]*v[:,1]-u[:,1]*v[:,0];good=np.abs(det)>1e-9
    t=t[good];a=a[good];u=u[good];v=v[good];det=det[good]
    output=[]
    for chunk in np.array_split(np.asarray(points),max(1,math.ceil(len(points)/64))):
        if not len(chunk):continue
        w=chunk[:,None,:]-a
        alpha=(w[:,:,0]*v[:,1]-w[:,:,1]*v[:,0])/det
        beta=(u[:,0]*w[:,:,1]-u[:,1]*w[:,:,0])/det
        hit=(alpha>=-1e-6)&(beta>=-1e-6)&(alpha+beta<=1+1e-6)
        y=t[:,0,1]+alpha*(t[:,1,1]-t[:,0,1])+beta*(t[:,2,1]-t[:,0,1])
        hit&=(y<=GROUND+1.5)&(y>=GROUND-.1)
        output.extend(np.max(np.where(hit,y,-999),axis=1).tolist())
    return output

def run(city):
    manifest=json.load(open(city/'manifest.json'));tiles={t['id']:t for t in manifest['tiles']}
    profiles=json.load(open(ROOT/'data/processed/road-profiles.json'))
    errors=[];points=collections.defaultdict(list);counts=collections.Counter();native=[];drives=[]
    for road in profiles['legnicka']:
        line=LineString(road['points'])
        if max(road['heights'])>.001:errors.append({'road':road['id'],'profile':road['heights']})
        for distance in np.arange(.5,line.length,.9):
            p=np.array(line.interpolate(distance).coords[0]);a=np.array(line.interpolate(max(0,distance-.1)).coords[0]);b=np.array(line.interpolate(min(line.length,distance+.1)).coords[0]);tangent=b-a;tangent/=max(.001,np.linalg.norm(tangent));normal=np.array([-tangent[1],tangent[0]])
            for offset in [-.74,0,.74]:
                q=p+normal*offset;tile=f'Clean-{math.floor(q[0]/256)}_{math.floor(q[1]/256)}'
                if tile in tiles:points[tile].append((q,'legnicka'))
        # Straight mapped road segment, including one under the pedestrian bridge.
        for a,b in zip(road['points'],road['points'][1:]):
            if math.dist(a,b)>90 and -2100<(a[0]+b[0])/2<-600:
                v=(np.array(b)-a)/math.dist(a,b)
                drives.append({'road':road['id'],'start':(np.array(a)+v*10).tolist(),'end':(np.array(b)-v*10).tolist()})
    # Include the short, almost straight section directly below the Legnicka
    # pedestrian bridge; long-segment selection alone would miss this regression.
    underpass=min(profiles['legnicka'],key=lambda r:LineString(r['points']).distance(Point(-979,-302)))
    line=LineString(underpass['points'])
    if line.length>75:
        drives.insert(0,{'road':underpass['id'],'start':list(line.interpolate(3).coords[0]),'end':list(line.interpolate(line.length-5).coords[0])})
    raw=json.load(open(ROOT/'data/source/clean-features.json'))
    islands=s.union_all([shape(poly) for e in raw['features'] if e['tags'].get('area:highway') in ['traffic_island','island'] for poly in e['polygons']])
    junctions=0
    for e in raw['features']:
        t=e['tags']
        if t.get('junction')!='yes' or t.get('area:highway') not in ['secondary','primary','tertiary','residential']:continue
        for poly in e['polygons']:
            g=shape(poly).difference(islands)
            if not g.intersects(box(-2500,-750,-500,-100)):continue
            junctions+=1
            x0,z0,x1,z1=g.bounds
            for x in np.arange(x0+1,x1,2):
                for z in np.arange(z0+1,z1,2):
                    if not g.buffer(-.35).covers(Point(x,z)):continue
                    tile=f'Clean-{math.floor(x/256)}_{math.floor(z/256)}'
                    if tile in tiles:points[tile].append((np.array([x,z]),'junction'))
    # River bridge decks intentionally sit 15 mm above the working ground datum.
    # Use source classification for those six junction-edge samples; a pedestrian
    # bridge must never change the expected level of Legnicka's wheel tracks.
    water=s.union_all([shape(poly) for e in raw['features'] if e['kind']=='water' for poly in e['polygons']])
    water_bridges=[]
    for e in json.load(open(ROOT/'data/source/street-features.json'))['roads']:
        tags=e['tags']
        if tags.get('bridge') in [None,'no'] or tags.get('highway') not in ['primary','secondary','tertiary','residential','service'] or len(e['points'])<2:continue
        line=LineString(e['points'])
        if not line.intersects(box(-2500,-750,-500,-100)) or not line.intersects(water):continue
        try:width=float(tags.get('width',float(tags.get('lanes',2))*3.1))
        except ValueError:width=6.2
        water_bridges.append(line.buffer(width/2,quad_segs=3))
    water_bridges=s.union_all(water_bridges)
    def expected(point,kind):return GROUND+.015 if kind=='junction' and water_bridges.covers(Point(point)) else GROUND
    max_delta=0;max_datum=0;curbs=[];lowered=[]
    for tile,probes in points.items():
        center=np.array(tiles[tile]['center']);folder=city/tile
        faces,kinds=load_mesh(folder,center)
        col=np.frombuffer((folder/'collision.wcol').read_bytes(),'<f4',offset=4).reshape(-1,3,3)+center
        # Asphalt-only ray plus real collision ray catches paving painted over the road.
        xy=[p for p,k in probes];ys=height_at(col,xy);asphalt=height_at(faces[kinds[:,0]==2],xy)
        for (point,kind),y,ya in zip(probes,ys,asphalt):
            counts[kind]+=1;target=expected(point,kind);delta=abs(y-target);max_delta=max(max_delta,delta);max_datum=max(max_datum,abs(y-GROUND))
            if delta>.005 or abs(ya-target)>.005:
                if len(errors)<100:errors.append({'tile':tile,'kind':kind,'point':point.tolist(),'collision_y':y,'asphalt_y':ya,'expected_y':target})
        # Native fixtures are taken from actual curb tops, not guessed coordinates.
        for tri in faces[(kinds[:,0]==7)&(kinds[:,1]==4)]:
            ys=tri[:,1];p=tri.mean(0)
            if np.ptp(ys)>.0001 or abs(np.cross(tri[1]-tri[0],tri[2]-tri[0])[1])<.004:continue
            if not -2050<p[0]<-700 or not -550<p[2]<-250:continue
            if abs(p[1]-GROUND-.12)<.001:curbs.append(p.tolist())
            if abs(p[1]-GROUND-.02)<.001:lowered.append(p.tolist())
        # One grid of rays in each relevant streaming tile, for native physics.
        for kind in ['legnicka','junction']:
            group=[p.tolist()+[expected(p,k)] for p,k in probes if k==kind]
            if group:native.append({'tile':tile,'kind':kind,'points':group[::max(1,len(group)//40)]})
    def diverse(items):
        selected=[]
        for p in items:
            if all(math.dist(p,q)>30 for q in selected):selected.append(p)
            if len(selected)>=5:break
        return selected
    report={'passed':not errors,'city':str(city),'mapped_legnicka_ways':len(profiles['legnicka']),'junction_polygons':junctions,'collision_samples':dict(counts),'maximum_height_error_m':max_delta,'maximum_height_above_ground_datum_m':max_datum,'note':'Six junction-edge samples on mapped river bridges use the intentional 15 mm deck offset; Legnicka wheel tracks must stay at the ground datum.','curb_height_m':.12,'lowered_height_m':.02,'errors':errors}
    (ROOT/'data/road-surface-validation.json').write_text(json.dumps(report,indent=2))
    (ROOT/'data/processed/street-probes.json').write_text(json.dumps({'surfaces':native,'curbs':diverse(curbs),'lowered':diverse(lowered),'drives':drives},indent=2))
    print(json.dumps(report,indent=2));return not errors
if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--city',type=Path,default=ROOT/'assets/city-clean');args=parser.parse_args();raise SystemExit(0 if run(args.city) else 1)
