#!/usr/bin/env python3
"""Build a continuous, vehicle-free working city from OSM geometry.

The 256 m grid is a streaming partition, never a physical terrain boundary.
Flat working datum 119.24 m a.s.l.; OSM heights or explicit estimates for buildings.
Source survey is untouched and never copied into these geometry/texture files.
"""
from __future__ import annotations
import argparse, collections, heapq, json, math, os, re, struct, time
from concurrent.futures import ProcessPoolExecutor
from multiprocessing import get_context
from pathlib import Path
import numpy as np
import shapely as s
from shapely.geometry import Polygon, LineString, box, shape, mapping
from shapely.ops import unary_union, split
from shapely.strtree import STRtree
from prepare_city import write_mesh, atomic_bytes
import clean_structures
import road_levels
import street_edges
import interiors
import mosiezna
import pilsudskiego

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/city-clean'
SIZE=256.; GROUND=4.24; CLEAN_VERSION=14
EMPTY=Polygon()
# IDs remain stable: UV encodes material category and building colour variation.
MAT={'terrain':0,'green':1,'asphalt':2,'paving':3,'wall':4,'roof':5,'water':6,'rail':7}

def polygons(g):
    if g.geom_type=='Polygon':
        if g.area>.001:yield g
    elif hasattr(g,'geoms'):
        for p in g.geoms:yield from polygons(p)

def number(t,key,default):
    try:return float(re.search(r'[-+]?\d+(?:[.,]\d+)?',str(t[key])).group().replace(',','.'))
    except (KeyError,ValueError,AttributeError):return default

def union(gs):
    ps=[p for g in gs for p in polygons(g)]
    return s.union_all(ps,grid_size=.001) if ps else EMPTY

def valid(g):
    return s.set_precision(s.make_valid(g),.001)

def height(t,p):
    levels=number(t,'building:levels',0)
    typ=t.get('building',t.get('building:part','yes'))
    near=p.centroid.distance(s.Point(0,0))<1800
    fallback=3 if typ in ['garage','garages','shed','hut','roof'] else 8 if typ in ['house','detached','semidetached_house','industrial','warehouse'] else 16 if near else 11
    h=number(t,'height',levels*3.1+number(t,'roof:levels',0)*3.1 if levels else fallback)
    base=number(t,'min_height',number(t,'building:min_level',0)*3.1)
    return max(2,min(230,h)),max(0,base),'height' if 'height' in t else 'levels' if levels else 'estimated'

class Mesh:
    def __init__(self,c):self.c=np.array(c);self.v=[];self.f=[];self.n=[];self.uv=[];self.col=[];self.vertex_count=0
    def triangles(self,verts,mat,variant=0,collision=True):
        v=np.asarray(verts,dtype=np.float64).reshape((-1,3,3))
        if not len(v):return
        normal=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);length=np.linalg.norm(normal,axis=1)
        good=length>1e-7;v=v[good];normal=normal[good]/length[good,None]
        if not len(v):return
        start=self.vertex_count;self.vertex_count+=len(v)*3
        self.v.append((v-self.c).reshape((-1,3)).astype('f4'))
        self.n.append(np.repeat(normal,3,axis=0).astype('f4'))
        self.uv.append(np.tile([(mat+.5)/8,(variant+.5)/16],(len(v)*3,1)).astype('f4'))
        self.f.append(np.arange(start,start+len(v)*3,dtype='i4').reshape((-1,3)))
        if collision:self.col.append((v-self.c).astype('f4'))
    def flat(self,g,y,mat,variant=0,collision=True,fn=None):
        for p in polygons(g):
            tris=s.constrained_delaunay_triangles(p)
            coords=s.get_coordinates(tris).reshape((-1,4,2))[:,:3,:]
            a=coords[:,1]-coords[:,0];b=coords[:,2]-coords[:,0]
            coords=coords[np.abs(a[:,0]*b[:,1]-a[:,1]*b[:,0])>1e-6]
            if not len(coords):continue
            v=np.empty((*coords.shape[:2],3));v[:,:,0]=coords[:,:,0];v[:,:,2]=coords[:,:,1]
            v[:,:,1]=y if fn is None else fn(coords.reshape((-1,2))).reshape((-1,3))
            # Normalize winding independently of the triangulator implementation.
            down=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])[:,1]<0
            v[down]=v[down,::-1,:]
            self.triangles(v,mat,variant,collision)
    def walls(self,p,clip,base,top,mat,variant,ridge=None,flip=False):
        for poly in polygons(p):
            poly=s.geometry.polygon.orient(poly,sign=1)
            for ring in [poly.exterior,*poly.interiors]:
                coords=list(ring.coords)
                for a,b in zip(coords,coords[1:]):
                    edge=LineString([a,b])
                    sections=list(split(edge,ridge).geoms) if ridge is not None else [edge]
                    direction=np.array(b)-a
                    for section in sections:
                        line=section.intersection(clip)
                        lines=[line] if line.geom_type=='LineString' else getattr(line,'geoms',[])
                        for l in lines:
                            if l.geom_type!='LineString' or l.length<.001:continue
                            aa,bb=np.array(l.coords)[[0,-1]]
                            if (bb-aa)@direction<0:aa,bb=bb,aa
                            x,z=aa;xx,zz=bb
                            tops=top(np.array([aa,bb])) if callable(top) else [top,top]
                            bases=base(np.array([aa,bb])) if callable(base) else [base,base]
                            v=[[x,bases[0],z],[x,tops[0],z],[xx,tops[1],zz],[xx,bases[1],zz]]
                            faces=np.array([[v[0],v[1],v[2]],[v[0],v[2],v[3]]])
                            self.triangles(faces[:,::-1,:] if flip else faces,mat,variant)
    def save(self,folder,meta):
        folder.mkdir(parents=True,exist_ok=True)
        vertices=np.concatenate(self.v);faces=np.concatenate(self.f);normals=np.concatenate(self.n);uv=np.concatenate(self.uv)
        write_mesh(folder/'high.wmesh',vertices,faces,normals,uv)
        # Already a compact structural LOD: keep exact silhouettes and UVs at distance.
        dest=folder/'low.wmesh'
        if dest.exists():dest.unlink()
        os.link(folder/'high.wmesh',dest)
        collision=np.concatenate(self.col)[:,::-1,:] if self.col else np.empty((0,3,3))
        atomic_bytes(folder/'collision.wcol',b'WCL1'+collision.astype('<f4').tobytes())
        dest=folder/'high.wtex'
        if dest.exists():dest.unlink()
        os.link(OUT/'palette.wtex',dest)
        world=vertices+self.c
        meta.update(center=self.c.tolist(),minimum=world.min(0).tolist(),maximum=world.max(0).tolist(),triangles=len(faces),low_triangles=len(faces),collision_triangles=len(collision),geometry_kind='clean',lod_version=3)
        atomic_bytes(folder/'meta.json',json.dumps(meta,separators=(',',':')).encode())
        return meta

class Features:
    def __init__(self):self.items=[];self.geoms=[];self.index=None
    def add(self,g,**data):
        if g.is_empty:return
        self.items.append(data);self.geoms.append(g)
    def finish(self):self.index=STRtree(self.geoms)
    def query(self,rect):
        for i in self.index.query(rect,predicate='intersects'):yield self.geoms[i],self.items[i]


def adjust_parking_height(osm,h,base):
    for site in interiors.SITES:
        if site.get('building')==osm:h=max(h,max(site['levels'])*interiors.STEP+interiors.CLEAR+.5)
    # The tower skins start above the playable podium, not across the +3 deck.
    if osm in (165880544,165880546):base=3*interiors.STEP+interiors.CLEAR+.5
    return h,base


def prepare():
    raw=json.load(open(ROOT/'data/source/clean-features.json'))
    boundary=union([shape(p) for e in raw['boundary'] for p in e['polygons']])
    if boundary.is_empty:raise RuntimeError('Wroclaw administrative boundary missing')
    coverage=union([boundary.buffer(256),interiors.extension()])
    water=Features();green=Features();buildings=Features();plazas=Features();road_areas=Features();islands=Features()
    for e in raw['features']:
        t=mosiezna.corrected(e['id'],e['tags']) if e['kind']=='building' else e['tags'];kind=e['kind']
        for p in e['polygons']:
            g=valid(shape(p))
            if not g.intersects(coverage):continue
            if kind=='water':water.add(g)
            elif kind=='green':green.add(g)
            elif kind=='plaza':
                area=t.get('area:highway','')
                if number(t,'layer',0)!=0 or t.get('bridge') not in [None,'no']:continue
                if area in ['traffic_island','island']:islands.add(g)
                elif area and area not in ['footway','pedestrian','path','cycleway','steps','platform','corridor'] or t.get('amenity')=='parking':road_areas.add(g)
                else:plazas.add(g)
            elif kind=='building':
                if t.get('building:part') not in [None,'no']:continue
                if t.get('building') in ['construction','ruins'] and not t.get('building:levels') and not t.get('height'):continue
                h,b,source=height(t,g)
                h,b=adjust_parking_height(e['id'],h,b)
                buildings.add(g,id=e['id'],height=h,base=b,source=source,tags=t)
    for f in [water,green,buildings,plazas,road_areas,islands]:f.finish()
    mosiezna.write_catalog(ROOT,buildings)
    interior_data=interiors.prepare(buildings,ROOT)
    print('Feature counts',*[len(f.items) for f in [buildings,water,green,plazas]],flush=True)
    raw=json.load(open(ROOT/'data/source/street-features.json'))
    roads=Features();walk=Features();raised=Features();rail=Features();roadlist=[]
    crossings=Features()
    for entry in raw['roads']+raw['rails']:
        t=entry['tags']
        if len(entry['points'])<2 or t.get('area')=='yes':continue
        line=LineString(entry['points'])
        if not line.intersects(coverage):continue
        if 'railway' in t and t['railway'] not in ['tram','rail','light_rail']:continue
        if 'highway' in t and t['highway'] not in ['motorway','trunk','primary','secondary','tertiary','residential','service','unclassified','cycleway','footway','path']:continue
        crossings.add(line,id=entry['id'],points=set(map(tuple,entry['points'])),layer=number(t,'layer',0),bridge=t.get('bridge') not in [None,'no'])
    crossings.finish()
    widths={'motorway':7.2,'trunk':7.,'primary':7.,'secondary':6.8,'tertiary':6.4,'residential':5.5,'living_street':4.,'service':3.5,'unclassified':5.2,'track':2.8,'pedestrian':6.,'footway':2.,'path':1.7,'cycleway':2.5,'steps':2.}
    for e in raw['roads']:
        t=e['tags'];kind=t.get('highway','')
        if kind=='construction':kind=t.get('construction','residential')
        if kind.endswith('_link'):kind=kind[:-5]
        if kind not in widths or len(e['points'])<2 or t.get('area')=='yes':continue
        line=LineString(e['points'])
        if not line.intersects(coverage) or line.length<.01:continue
        if t.get('tunnel') in ['yes','building_passage'] and number(t,'layer',0)<0:continue
        width=number(t,'width',number(t,'lanes',0)*3.1 or widths[kind]);width=max(1,min(22,width))
        foot=kind in ['footway','path','pedestrian','cycleway','steps','track']
        pts=[tuple(p) for p in e['points']]
        # Keep river bridges at the level of their banks. Elevate only actual
        # overpasses, and propagate ramps through shared OSM junction nodes.
        bridge=t.get('bridge') not in [None,'no']
        over_water=bridge and any(g.intersects(line) for g,_ in water.query(line.buffer(4)))
        # A bridge over a moat/stream does not need an artificial 6 m hill.
        # Lift only where an independently mapped lower road or rail crosses.
        crossing_below=False
        if bridge:
            shared=set(pts);layer=number(t,'layer',1)
            for other,data in crossings.query(line):
                if data['id']==e['id'] or shared.intersection(data['points']):continue
                if data['layer']>=layer:continue
                if line.crosses(other):crossing_below=True;break
        lift=6*max(1,number(t,'layer',1)) if bridge and not over_water and (crossing_below or t.get('bridge')=='viaduct') else 0
        # Spiral approach bridges have an incline, not a constant-height deck.
        if foot and t.get('incline','no') not in ['no','0','0%']:lift=0
        roadlist.append(dict(id=e['id'],line=line,points=pts,width=width,foot=foot,tags=t,bridge=bridge,over_water=over_water,lift=lift))
    profile_report=road_levels.solve(roadlist)
    print('Independent elevation profiles',profile_report,flush=True)
    road_records=roadlist
    for record in road_records:
        line=record['line'];pts=record['points'];width=record['width'];foot=record['foot'];t=record['tags'];bridge=record['bridge'];ys=record['heights']
        outer=width+(0 if foot else 2.8)
        elevated=max(ys)>.001 or bridge
        if not elevated:
            (walk if foot else roads).add(valid(line.buffer(width/2,quad_segs=3)))
            if not foot:
                # Mapped separate sidewalks are already represented by paths/areas.
                sidewalk=t.get('sidewalk','both')
                left=t.get('sidewalk:left',sidewalk);right=t.get('sidewalk:right',sidewalk)
                for side,tag in [(1,left),(-1,right)]:
                    if tag not in ['no','none','separate']:
                        walk.add(valid(line.buffer(side*(width/2+1.6),single_sided=True,quad_segs=3)))
            continue
        # Pavement and shoulders use exactly the same piecewise planar grade.
        # Rounded outside corners are level at their shared centreline vertex.
        for full_width,is_walk in ([(width,True)] if foot else [(width,False),(outer,True)]):
            g=valid(line.buffer(full_width/2,quad_segs=3))
            inner=valid(line.buffer(width/2,quad_segs=3)) if is_walk and not foot else EMPTY
            if max(ys)-min(ys)<.001:
                raised.add(g.difference(inner),flat_height=max(ys),foot=is_walk)
            else:
                strips=[]
                for a,b,h0,h1 in zip(pts,pts[1:],ys,ys[1:]):
                    direction=np.array(b)-a;length=float(np.linalg.norm(direction))
                    if length<.001:continue
                    strip=valid(LineString([a,b]).buffer(full_width/2,cap_style='flat',join_style='mitre'))
                    strips.append(strip)
                    raised.add(strip.difference(inner),start=np.array(a),direction=direction/(length*length),h0=h0,h1=h1,foot=is_walk)
                joins=g.difference(union(strips));points=np.array(pts)
                for patch in polygons(joins):
                    nearest=int(np.argmin(np.linalg.norm(points-np.array(patch.centroid.coords[0]),axis=1)))
                    raised.add(patch.difference(inner),flat_height=ys[nearest],foot=is_walk)
    infrastructure=clean_structures.prepare(road_records,water,buildings,coverage,ROOT)
    edges=street_edges.prepare(raw['roads'],road_records,ROOT,coverage)
    edges.update(road_areas=road_areas,islands=islands,pilsudskiego=pilsudskiego.prepare(raw))
    (ROOT/'data/processed/road-profiles.json').write_text(json.dumps(profile_report|{'legnicka':[{'id':d['id'],'points':d['points'],'heights':d['heights'],'width':d['width']} for d in road_records if d['tags'].get('name')=='Legnicka']},separators=(',',':')))

    for e in raw['rails']:
        if e['tags'].get('railway') not in ['tram','rail','light_rail'] or len(e['points'])<2:continue
        if e['tags'].get('tunnel')=='yes' or number(e['tags'],'layer',0)!=0:continue
        line=LineString(e['points'])
        if line.intersects(coverage):rail.add(valid(line.buffer(.09,quad_segs=1)))
    for f in [roads,walk,raised,rail]:f.finish()
    print('Roads',len(roads.items),'footways',len(walk.items),'ramp sections',len(raised.items),flush=True)
    return coverage,boundary,buildings,water,green,plazas,roads,walk,raised,rail,infrastructure,edges,interior_data


def build_tile(ix,iz,features):
    coverage,boundary,buildings,water,green,plazas,roads,walk,raised,rail,infrastructure,edges,interior_data=features
    rect=box(ix*SIZE,iz*SIZE,(ix+1)*SIZE,(iz+1)*SIZE)
    mesh=Mesh([(ix+.5)*SIZE,0,(iz+.5)*SIZE])
    waters=union([g.intersection(rect) for g,_ in water.query(rect)])
    cuts=interiors.surface_cut(interior_data,rect.buffer(20))
    portals=interiors.portal_cut(interior_data,rect.buffer(20))
    land=rect.difference(waters).difference(cuts)
    bs=list(buildings.query(rect))
    # A base and its mapped building parts share one volume. Parts replace the
    # corresponding footprint of their base, avoiding overlapping roof surfaces.
    parts=union([g for g,d in bs if d['tags'].get('building:part') not in [None,'no']])
    effective=[]
    for g,d in bs:
        if d['tags'].get('building:part') in [None,'no']:
            g=union([p for p in polygons(g.difference(parts)) if p.area>1 and not p.buffer(-.12).is_empty])
        if not g.is_empty:effective.append((g,d))
    footprints=union([g.difference(mosiezna.portal_for(d['id'])).intersection(rect) for g,d in effective if d['base']==0])
    # Join full road outlines BEFORE clipping into streaming cells. The actual
    # mapped junction polygons are asphalt, not decorative pavement plazas.
    halo=rect.buffer(20)
    road_full=union([g.intersection(halo) for f in [roads,edges['road_areas']] for g,_ in f.query(halo)])
    if halo.intersects(mosiezna.APPROACH):road_full=road_full.union(mosiezna.APPROACH.intersection(halo))
    island_full=union([g.intersection(halo) for g,_ in edges['islands'].query(halo)])
    road_full=valid(road_full.difference(island_full))
    paving_full=union([g.intersection(halo) for f in [walk,plazas,edges['islands']] for g,_ in f.query(halo)]).difference(road_full)
    r=road_full.intersection(land).difference(footprints)
    p=paving_full.intersection(land).difference(footprints)
    grass=union([g.intersection(rect) for g,_ in green.query(rect)]).intersection(land).difference(footprints).difference(r).difference(p)
    terrain=land.difference(footprints).difference(r).difference(p).difference(grass)
    for g,mat in [(terrain,'terrain'),(grass,'green'),(r,'asphalt')]:mesh.flat(g,GROUND,MAT[mat])
    street_edges.build(mesh,rect.difference(cuts),road_full,paving_full,p,r,edges)
    mesh.flat(waters,0,MAT['water'],collision=False)
    # Riverbanks are real boundaries; streaming tile edges are not walls.
    for g,_ in water.query(rect):mesh.walls(g,rect,0,GROUND,MAT['terrain'],0,flip=True)
    raised_geoms=[]
    for g,d in raised.query(rect):
        surface=g.intersection(rect).difference(footprints).difference(cuts)
        fn=(lambda xy,d=d:np.full(len(xy),GROUND+d['flat_height']+.015)) if 'flat_height' in d else (lambda xy,d=d:GROUND+d['h0']+np.clip((xy-d['start'])@d['direction'],0,1)*(d['h1']-d['h0'])+.015)
        if d['foot'] and not surface.is_empty:
            # At-grade crossings belong to the street. A graded footpath's
            # rounded end must not project a lip into the vehicle corridor.
            if 'flat_height' in d:
                if d['flat_height']<2.5:surface=surface.difference(road_full)
            elif max(d['h0'],d['h1'])<2.5:surface=surface.difference(road_full)
            elif min(d['h0'],d['h1'])<2.5:
                t=(2.5-d['h0'])/(d['h1']-d['h0'])
                direction=d['direction'];point=d['start']+direction/(direction@direction)*t
                across=np.array([-direction[1],direction[0]]);across/=np.linalg.norm(across)
                divider=LineString([point-across*10000,point+across*10000])
                pieces=[]
                for poly in polygons(surface):
                    for part in polygons(split(poly,divider)):
                        pieces.append(part.difference(road_full) if fn(np.array(part.representative_point().coords))[0]<GROUND+2.515 else part)
                surface=union(pieces)
        mesh.flat(surface,0,MAT['paving'] if d['foot'] else MAT['asphalt'],variant=1 if d['foot'] else 0,fn=fn)
        raised_geoms.append(g)
    # Flat river bridge decks span the water cut-out, including adjacent paths.
    for f,mat in [(roads,'asphalt'),(walk,'paving')]:
        bridge=union([g.intersection(waters) for g,_ in f.query(rect)]).difference(union(raised_geoms))
        if mat=='paving':bridge=bridge.difference(union([g.intersection(waters) for g,_ in roads.query(rect)]))
        mesh.flat(bridge,GROUND,MAT[mat])
    clean_structures.build(mesh,rect.difference(cuts),infrastructure,waters,footprints,road_full)
    # Visual rails are flush details; they do not alter the physical street.
    rails=union([g.intersection(rect) for g,_ in rail.query(rect)])
    if not rails.is_empty:
        rails=union([rails.intersection(land)])
        if not rails.is_empty:rails=s.difference(rails,footprints.union(cuts),grid_size=.001)
    if rect.intersects(edges['pilsudskiego'][0]):
        rails=pilsudskiego.build(mesh,rect,r,land.difference(footprints),rails,edges['pilsudskiego'],GROUND)
    mesh.flat(rails,GROUND+.012,MAT['rail'],collision=False)
    height_sources=collections.Counter()
    for g,d in effective:
        clipped=g.intersection(rect)
        if clipped.is_empty:continue
        top=GROUND+d['height'];base=GROUND+d['base'];variant=d['id']%16
        estate_portal=mosiezna.portal_for(d['id'])
        facade_clip=rect.difference(portals).difference(estate_portal)
        roof_shape=d['tags'].get('roof:shape','')
        pitched=roof_shape in ['gabled','hipped','mansard','gambrel','saltbox','quadruple_saltbox','double_saltbox','hipped-and-gabled']
        if not roof_shape and g.area<600 and g.centroid.distance(s.Point(0,0))<1800:pitched=True
        if pitched:
            corners=np.array(g.minimum_rotated_rectangle.exterior.coords)[:4]
            edges=np.roll(corners,-1,axis=0)-corners
            edge=edges[np.argmax(np.linalg.norm(edges,axis=1))];axis=edge/np.linalg.norm(edge)
            across=np.array([-axis[1],axis[0]])
            projection=corners@across;middle=(projection.min()+projection.max())/2;half=max(.1,(projection.max()-projection.min())/2)
            roof_h=min(d['height']*.4,number(d['tags'],'roof:height',number(d['tags'],'roof:levels',1)*3.1))
            fn=lambda xy,top=top,roof_h=roof_h,middle=middle,across=across,half=half:top-roof_h*np.minimum(1,np.abs(xy@across-middle)/half)
            center=np.array(g.centroid.coords[0]);center+=(middle-center@across)*across
            ridge=LineString([center-axis*10000,center+axis*10000])
            for poly in polygons(g):
                for section in polygons(split(poly,ridge)):
                    mesh.flat(section.intersection(rect),0,7 if d['id'] in mosiezna.BUILDINGS else MAT['roof'],13 if d['id'] in mosiezna.BUILDINGS else variant,fn=fn)
            mesh.walls(g,facade_clip,base,fn,MAT['wall'],variant,ridge=ridge)
            if not estate_portal.is_empty:
                mesh.walls(g,rect.intersection(estate_portal),GROUND+mosiezna.PASSAGE['clearance'],fn,MAT['wall'],variant,ridge=ridge)
        else:
            mesh.flat(clipped,top,MAT['roof'],variant)
            mesh.walls(g,facade_clip,base,top,MAT['wall'],variant)
            if top>GROUND+interiors.CLEAR:
                mesh.walls(g,rect.intersection(portals),max(base,GROUND+interiors.CLEAR),top,MAT['wall'],variant)
        height_sources[d['source']]+=1
        mosiezna.detail(mesh,g,d,rect,bs)
    mosiezna.build(mesh,rect,effective)
    interiors.build(mesh,rect,interior_data)
    meta={'id':f'Clean-{ix}_{iz}','source':'OpenStreetMap / Geofabrik 2026-10-17','height_sources':dict(height_sources),'ground_datum':GROUND,'building_fragments':len(bs),'clean_version':CLEAN_VERSION}
    return mesh.save(OUT/meta['id'],meta)


WORK_FEATURES=None
WORK_RESUME=False

def worker_cell(cell):
    x,z=cell
    existing=OUT/f'Clean-{x}_{z}'/'meta.json'
    if WORK_RESUME and existing.exists() and json.loads(existing.read_text()).get('clean_version')==CLEAN_VERSION:
        return json.loads(existing.read_text())
    try:return build_tile(x,z,WORK_FEATURES)
    except Exception:
        import traceback
        print('FAILED_CELL',x,z,flush=True);traceback.print_exc();raise

def main():
    global WORK_FEATURES,WORK_RESUME,OUT
    parser=argparse.ArgumentParser();parser.add_argument('--radius',type=float,default=0);parser.add_argument('--resume',action='store_true');parser.add_argument('--workers',type=int,default=2);parser.add_argument('--output',type=Path,default=OUT);args=parser.parse_args()
    OUT=args.output.resolve()
    OUT.mkdir(exist_ok=True,parents=True)
    # Tiny neutral data texture; surface appearance is defined in metres by the
    # clean-world material. Streaming interfaces remain ready for future photos.
    data=bytes([255,255,255])*16
    atomic_bytes(OUT/'palette.wtex',struct.pack('<4sIII',b'WTX2',4,4,4)+data+bytes([255,255,255])*5)
    start=time.time();features=prepare();coverage,boundary=features[:2]
    x0,z0,x1,z1=coverage.bounds
    cells=[(x,z) for x in range(math.floor(x0/SIZE),math.ceil(x1/SIZE)) for z in range(math.floor(z0/SIZE),math.ceil(z1/SIZE)) if box(x*SIZE,z*SIZE,(x+1)*SIZE,(z+1)*SIZE).intersects(coverage)]
    if args.radius:cells=[(x,z) for x,z in cells if math.hypot((x+.5)*SIZE,(z+.5)*SIZE)<args.radius]
    cells.sort(key=lambda p:math.hypot(*p));manifest=[]
    WORK_FEATURES=features;WORK_RESUME=args.resume
    with ProcessPoolExecutor(max_workers=max(1,args.workers),mp_context=get_context('fork')) as pool:
        for i,tile in enumerate(pool.map(worker_cell,cells,chunksize=8)):
            manifest.append(tile)
            if i%100==0:print(f'{i+1}/{len(cells)} {time.time()-start:.1f}s triangles {sum(t["triangles"] for t in manifest):,}',flush=True)
    result={'format_version':1,'geometry_kind':'clean','crs':'EPSG:2177','origin':[6432215.345944106,5664332.702474518,115.0],'source':'OpenStreetMap contributors / Geofabrik, ODbL 1.0','data_timestamp':'2026-10-17T20:20:51Z','ground_datum':GROUND,'terrain_note':'Flat working datum; not a measured digital terrain model. Building heights use OSM tags or explicit estimates.','city_boundary_area_km2':boundary.area/1e6,'streaming_coverage_km2':len(cells)*SIZE*SIZE/1e6,'tiles':manifest}
    atomic_bytes(OUT/'manifest.json',json.dumps(result,separators=(',',':')).encode())
    atomic_bytes(ROOT/'data/processed/clean-city.json' if OUT==ROOT/'assets/city-clean' else OUT/'summary.json',json.dumps({k:v for k,v in result.items() if k!='tiles'}|{'tile_count':len(cells),'triangles':sum(t['triangles'] for t in manifest),'boundary':mapping(boundary)},separators=(',',':')).encode())
    from prepare_structure_tests import main as prepare_native_probes
    prepare_native_probes()
    print('COMPLETE',len(cells),'tiles',sum(t['triangles'] for t in manifest),'triangles',time.time()-start,'seconds',flush=True)
if __name__=='__main__':main()
