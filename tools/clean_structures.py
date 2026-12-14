"""Permanent road structures in metre coordinates, clipped only at streaming time.

OSM supplies alignment and bridge/barrier classification, not engineering drawings.
Embankment slopes, deck thickness, pier spacing and rail designs are approximations.
"""
import json,math,collections
import numpy as np
import shapely as s
from shapely.geometry import LineString,Polygon,Point,box
from shapely.strtree import STRtree
from shapely.ops import substring

GROUND=4.24
EMPTY=Polygon()
class Spatial:
    def __init__(self):self.geoms=[];self.items=[]
    def add(self,g,**d):
        if not g.is_empty:self.geoms.append(g);self.items.append(d)
    def finish(self):self.index=STRtree(self.geoms);return self
    def query(self,g):
        for i in self.index.query(g,predicate='intersects'):yield self.geoms[i],self.items[i]

def lines(g):
    if g.geom_type in ['LineString','LinearRing']:
        if g.length>.02:yield LineString(g)
    elif hasattr(g,'geoms'):
        for part in g.geoms:yield from lines(part)

def polygons(g):
    if g.geom_type=='Polygon':
        if g.area>.001:yield g
    elif hasattr(g,'geoms'):
        for p in g.geoms:yield from polygons(p)

def merged(gs):
    gs=[g for g in gs if not g.is_empty]
    return s.union_all(gs,grid_size=.001) if gs else EMPTY

def number(t,k,d):
    import re
    try:return float(re.search(r'[-+]?\d+(?:[.,]\d+)?',str(t[k])).group().replace(',','.'))
    except (KeyError,ValueError,AttributeError):return d

def elevation(d,xy):
    """Centreline height interpolated along each original segment, in world metres."""
    xy=np.asarray(xy);best=np.full(len(xy),np.inf);height=np.zeros(len(xy))
    for a,b,h0,h1 in zip(d['points'],d['points'][1:],d['heights'],d['heights'][1:]):
        a=np.array(a);v=np.array(b)-a;l2=v@v
        if l2<1e-8:continue
        t=np.clip((xy-a)@v/l2,0,1);dist=np.linalg.norm(xy-(a+t[:,None]*v),axis=1)
        take=dist<best;best[take]=dist[take];height[take]=(h0+t*(h1-h0))[take]
    return GROUND+height+.015

def bank_height(records,xy):
    result=np.full(len(xy),GROUND)
    for d in records:
        for a,b,h0,h1 in zip(d['points'],d['points'][1:],d['heights'],d['heights'][1:]):
            a=np.array(a);v=np.array(b)-a;l2=v@v
            if l2<1e-8:continue
            t=np.clip((xy-a)@v/l2,0,1);dist=np.linalg.norm(xy-(a+t[:,None]*v),axis=1)
            h=h0+t*(h1-h0)+.015-np.maximum(0,dist-d['outer_width']/2)/1.8
            result=np.maximum(result,GROUND+h)
    return result

def prepare(road_records,water,buildings,coverage,root):
    decks=Spatial();banks=Spatial();road_space=Spatial();guards=Spatial();supports=Spatial();fences=Spatial();bollards=Spatial()
    for d in road_records:
        line=d['line'];outer=d['width']+(0 if d['foot'] else 2.8)
        d['outer_width']=outer
        road_space.add(line.buffer(outer/2+.6,quad_segs=2),record=d)
        if d['bridge']:
            g=line.buffer(outer/2,cap_style='flat',join_style='round',quad_segs=3)
            decks.add(g,record=d)
        elif max(d['heights'])>.03:
            # Variable-width footprint follows slope height; 1:1.8 grassy sides.
            pieces=[]
            for a,b,h0,h1 in zip(d['points'],d['points'][1:],d['heights'],d['heights'][1:]):
                if max(h0,h1)<.03:continue
                a=np.array(a);b=np.array(b);v=b-a;length=np.linalg.norm(v)
                if length<.001:continue
                n=np.array([-v[1],v[0]])/length
                r0=outer/2+(h0+.015)*1.8;r1=outer/2+(h1+.015)*1.8
                pieces.append(Polygon([a+n*r0,b+n*r1,b-n*r1,a-n*r0]))
                for p,h in [(a,h0),(b,h1)]:pieces.append(Point(p).buffer(outer/2+(h+.015)*1.8,quad_segs=4))
            banks.add(merged(pieces),record=d)
    road_space.finish();decks.finish();banks.finish()
    for g,item in decks.query(coverage):
        d=item['record'];line=d['line'];half=d['outer_width']/2
        # Side rails only: never across road ends. Remove joins with connected
        # paths/roads at the SAME elevation, retaining protection over underpasses.
        joined=[]
        for other,j in road_space.query(g.buffer(.5)):
            od=j['record']
            if od['id']==d['id']:continue
            cross=g.intersection(other) if od['bridge'] else line.intersection(od['line'])
            if cross.is_empty:continue
            p=cross.representative_point();xy=np.array(p.coords)
            if abs(elevation(d,xy)[0]-elevation(od,xy)[0])<.4:joined.append(other)
        openings=merged(joined)
        for sign in [-1,1]:
            side=line.offset_curve(sign*(half-.12),quad_segs=3,join_style='round')
            for l in lines(side.difference(openings)):
                guards.add(l,record=d,height=1.18,kind='bridge')
        # Solid abutments at both banks/ends; supports selected to avoid roads,
        # paths, buildings and the navigable centre of a waterway.
        positions=[0.5,max(.5,line.length-.5)]
        if not d['over_water']:positions+=list(np.arange(18,line.length-8,24))
        elif line.length>35:positions += [line.length*.18,line.length*.82]
        for distance in positions:
            p=line.interpolate(distance);xy=np.array(p.coords);top=elevation(d,xy)[0]-.65
            wet=any(w.intersects(p.buffer(1)) for w,_ in water.query(p.buffer(1)))
            base=-1 if wet else GROUND
            if top-base<.5:continue
            a=np.array(line.interpolate(max(0,distance-.5)).coords[0]);b=np.array(line.interpolate(min(line.length,distance+.5)).coords[0]);v=b-a;v/=max(.001,np.linalg.norm(v));n=np.array([-v[1],v[0]])
            radius=min(half-.4,2.4)
            pxy=xy[0]
            pier=Polygon([pxy-n*radius-v*.55,pxy+n*radius-v*.55,pxy+n*radius+v*.55,pxy-n*radius+v*.55])
            blocked=False
            for r,j in road_space.query(pier):
                od=j['record']
                if od['id']!=d['id'] and elevation(od,xy)[0]<top-2:blocked=True;break
            if any(b.intersects(pier) for b,_ in buildings.query(pier)):blocked=True
            if not blocked:supports.add(pier,base=base,top=top,bridge_id=d['id'])
    # Guardrails along high ramp sides; there is solid sloped ground below them.
    for g,item in banks.query(coverage):
        d=item['record'];line=d['line'];half=d['outer_width']/2
        if d['foot'] or max(d['heights'])<2:continue
        neighbours=[]
        for r,j in road_space.query(line.buffer(half+1)):
            od=j['record']
            if od['id']==d['id']:continue
            cross=line.buffer(half+.3).intersection(r)
            if not cross.is_empty:
                xy=np.array(cross.representative_point().coords)
                if abs(elevation(d,xy)[0]-elevation(od,xy)[0])<.4:neighbours.append(r)
        cuts=merged(neighbours)
        for sign in [-1,1]:
            side=line.offset_curve(sign*(half-.12),quad_segs=3,join_style='round')
            for l in lines(side.difference(cuts)):
                # Trim low ends so the verge remains freely walkable at grade.
                l=s.segmentize(l,2);coords=np.array(l.coords);ys=elevation(d,coords)-GROUND
                run=[]
                for a,b,h0,h1 in zip(coords,coords[1:],ys,ys[1:]):
                    if min(h0,h1)>2.0:
                        if not run:run.append(a)
                        run.append(b)
                    elif run:
                        guards.add(LineString(run),record=d,height=1.05,kind='ramp');run=[]
                if run:guards.add(LineString(run),record=d,height=1.05,kind='ramp')
    raw=json.load(open(root/'data/source/barriers.json'))
    openings=Spatial()
    for n in raw['nodes']:
        if n['tags']['barrier'] in ['gate','lift_gate','swing_gate','kissing_gate','entrance','cycle_barrier','stile','wicket_gate','sliding_gate']:
            openings.add(Point(n['point']).buffer(max(1.2,number(n['tags'],'width',3.6)/2+.3)))
    openings.finish()
    counts=collections.Counter()
    for e in raw['ways']:
        tags=e['tags'];kind=tags['barrier']
        if kind not in ['fence','wall','retaining_wall','guard_rail','handrail','hedge','city_wall','jersey_barrier']:continue
        if tags.get('temporary')=='yes' or tags.get('construction') or number(tags,'layer',0)<0:continue
        line=LineString(e['points'])
        if not line.intersects(coverage):continue
        # Gate nodes and every traversable crossing keep a clear opening.
        cut=[o for o,_ in openings.query(line.buffer(3))]
        for r,j in road_space.query(line):
            if line.crosses(j['record']['line']) or line.intersects(j['record']['line']):cut.append(r)
        for piece in lines(line.difference(merged(cut))):
            if piece.length<.4:continue
            h=max(.5,min(4,number(tags,'height',.85 if kind=='jersey_barrier' else 1.1 if kind in ['guard_rail','handrail'] else 1.7)))
            fences.add(piece,height=h,kind=kind,id=e['id'],layer=number(tags,'layer',0));counts[kind]+=1
    for node in raw['nodes']:
        if node['tags']['barrier']!='bollard' or node['tags'].get('temporary')=='yes' or number(node['tags'],'layer',0)<0:continue
        p=Point(node['point'])
        if coverage.covers(p):bollards.add(p,height=max(.5,min(1.2,number(node['tags'],'height',.85))),layer=number(node['tags'],'layer',0))
    for f in [guards,supports,fences,bollards]:f.finish()
    summary={'bridge_ways':len(decks.items),'embankment_ways':len(banks.items),'support_count':len(supports.items),'guard_sections':len(guards.items),'mapped_barrier_sections':dict(counts),'bollards':len(bollards.items),'gate_openings':len(openings.items),'note':'Mapped alignment. Generic structural dimensions; no surveyed terrain or exact bridge architecture.'}
    (root/'data/processed/structures.json').write_text(json.dumps(summary,indent=2))
    probes={}
    for category,index in [('bridge',decks),('ramp',banks),('fence',fences)]:
        candidates=[]
        for geom,item in zip(index.geoms,index.items):
            if category=='fence':
                if item['kind']!='fence' or geom.length<12:continue
                line=geom;record=None
            else:
                record=item['record'];line=record['line']
                if record['foot'] or line.length<25 or max(record['heights'])<3:continue
                if category=='bridge' and record['over_water']:continue
            p=line.interpolate(line.length*.5);a=line.interpolate(max(0,line.length*.5-.5));b=line.interpolate(min(line.length,line.length*.5+.5))
            tangent=np.array(b.coords[0])-a.coords[0];tangent/=max(.001,np.linalg.norm(tangent));normal=np.array([-tangent[1],tangent[0]])
            y=elevation(record,np.array(p.coords))[0] if record else GROUND
            if category=='ramp' and y<GROUND+2:continue
            candidates.append((p.distance(Point(0,0)),{'id':record['id'] if record else item['id'],'point':[p.x,y,p.y],'tangent':tangent.tolist(),'normal':normal.tolist(),'half_width':record['outer_width']/2 if record else 0,'name':record['tags'].get('name','') if record else ''}))
        probes[category]=[p for _,p in sorted(candidates,key=lambda v:v[0])[:8]]
    probes['supports']=[{'point':[g.centroid.x,(d['base']+d['top'])/2,g.centroid.y],'base':d['base'],'top':d['top']} for g,d in sorted(zip(supports.geoms,supports.items),key=lambda v:v[0].distance(Point(0,0)))[:12]]
    (root/'data/processed/structure-probes.json').write_text(json.dumps(probes,indent=2))
    print('Structures',summary,flush=True)
    return dict(decks=decks,banks=banks,road_space=road_space,guards=guards,supports=supports,fences=fences,bollards=bollards)

def prism(mesh,g,clip,base,top,variant=1):
    part=g.intersection(clip)
    if part.is_empty:return
    mesh.flat(part,top,7,variant)
    mesh.walls(g,clip,base,top,7,variant)

def beam(mesh,a,b,width,height,variant=0,collision=True):
    a=np.array(a);b=np.array(b);v=b-a;n=np.cross(v,[0,1,0]);n/=max(np.linalg.norm(n),1e-8);n*=width/2
    up=np.array([0,height/2,0]);verts=[a-n-up,a+n-up,a+n+up,a-n+up,b-n-up,b+n-up,b+n+up,b-n+up]
    # CCW outward faces; includes closed underside and both caps.
    faces=[[0,3,2,1],[4,5,6,7],[0,4,7,3],[1,2,6,5],[3,7,6,2],[0,1,5,4]]
    tris=[[verts[q[0]],verts[q[i]],verts[q[i+1]]] for q in faces for i in [1,2]]
    mesh.detail.setdefault((variant,collision),[]).extend(np.asarray(tris)[:,::-1].tolist())

def column(mesh,x,y,z,width,height,variant=0):
    # A closed vertical square post; batched with rails, no triangulator call.
    beam(mesh,[x-width/2,y+height/2,z],[x+width/2,y+height/2,z],width,height,variant,False)

def railing(mesh,line,rect,fn,height,kind):
    # Anchors are calculated on the original whole line, so tile edges cannot
    # restart post spacing or put an artificial fence across the road.
    is_guard=kind in ['bridge','ramp','guard_rail'];spacing=2.5 if is_guard else 2.2
    for part in lines(line.intersection(rect)):
        coords=np.array(s.segmentize(part,4).coords) if kind in ["bridge","ramp"] else np.array(part.coords);ys=fn(coords)
        for i in range(len(coords)-1):
            a,b=coords[i],coords[i+1];ya,yb=ys[i],ys[i+1]
            for offset in ([.52,height] if not is_guard else [.6,height]):
                beam(mesh,[a[0],ya+offset,a[1]],[b[0],yb+offset,b[1]],.09,.1 if not is_guard else .16,collision=False)
            # Invisible continuous physical infill; visual steel remains open.
            v=[[a[0],ya,a[1]],[a[0],ya+height,a[1]],[b[0],yb+height,b[1]],[b[0],yb,b[1]]]
            tris=np.array([[v[0],v[1],v[2]],[v[0],v[2],v[3]]])
            mesh.col.append((np.concatenate([tris,tris[:,::-1]])-mesh.c).astype('f4'))
    # Evaluate all post heights together, rather than one centreline scan per post.
    steps=max(1,math.ceil(line.length/spacing))
    for pitch,width,offset in [(line.length/steps,.11,0)]+([(.6,.036,.12)] if kind in ['bridge','handrail'] else []):
        samples=np.arange(0,line.length+.001,pitch)
        points=s.line_interpolate_point(line,samples)
        xy=s.get_coordinates(points)
        mask=(xy[:,0]>=rect.bounds[0])&(xy[:,0]<rect.bounds[2])&(xy[:,1]>=rect.bounds[1])&(xy[:,1]<rect.bounds[3])
        mask &= s.covers(rect,s.points(xy))
        xy=xy[mask]
        if not len(xy):continue
        ys=fn(xy)
        for (x,z),y in zip(xy,ys):column(mesh,x,y+offset,z,width,height-offset+.04)

def mapped_base(xy,records,decks,layer):
    y=bank_height(records,xy)
    if layer>0:
        for geom,entry in decks:
            d=entry['record']
            if number(d['tags'],'layer',1)!=layer:continue
            mask=s.intersects_xy(geom.buffer(1.0),xy[:,0],xy[:,1])
            if mask.any():y[mask]=np.maximum(y[mask],elevation(d,xy[mask]))
    return y

def build(mesh,rect,infra,water,footprints,street_clearance):
    mesh.detail={}
    nearby_banks=list(infra['banks'].query(rect.buffer(40)))
    if nearby_banks:
        bank=merged([g.intersection(rect) for g,d in nearby_banks]).difference(water).difference(footprints)
        tops=merged([d['record']['line'].buffer(d['record']['outer_width']/2,quad_segs=3) for g,d in nearby_banks])
        # Ends touching a true bridge use its abutment; never fill underneath it.
        bridge_cut=merged([g for g,_ in infra['decks'].query(rect)])
        bank=bank.difference(tops).difference(bridge_cut)
        # Approach slopes must never spill into an independently mapped street.
        cut=street_clearance.buffer(.22)
        wall_edge=bank.intersection(cut.boundary)
        bank=bank.difference(cut)
        records=[d['record'] for g,d in nearby_banks]
        mesh.flat(s.segmentize(bank,4),0,1,fn=lambda xy:bank_height(records,xy))
        for edge in lines(wall_edge):
            coords=np.array(s.segmentize(edge,2).coords);ys=bank_height(records,coords)
            for a,b,h0,h1 in zip(coords,coords[1:],ys,ys[1:]):
                if max(h0,h1)<GROUND+.03:continue
                v=[[a[0],GROUND,a[1]],[a[0],h0,a[1]],[b[0],h1,b[1]],[b[0],GROUND,b[1]]]
                faces=np.array([[v[0],v[1],v[2]],[v[0],v[2],v[3]]])
                mesh.triangles(faces,7,1);mesh.triangles(faces[:,::-1],7,1,False)
    for g,d in infra['decks'].query(rect):
        record=d['record'];top=lambda xy:elevation(record,xy)-.001;bottom=lambda xy:elevation(record,xy)-.65
        # Actual deck edge and underside: no thin levitating road sheet.
        for p in polygons(g):
            for ring in [p.exterior,*p.interiors]:
                for l in lines(LineString(ring).intersection(rect)):
                    pts=np.array(s.segmentize(l,4).coords);ys=top(pts);bs=bottom(pts)
                    for i in range(len(pts)-1):
                        a,b=pts[i],pts[i+1];v=[[a[0],bs[i],a[1]],[a[0],ys[i],a[1]],[b[0],ys[i+1],b[1]],[b[0],bs[i+1],b[1]]]
                        tris=np.array([[v[0],v[1],v[2]],[v[0],v[2],v[3]]]);mesh.triangles(tris,7,1);mesh.triangles(tris[:,::-1],7,1,False)
            # Build the soffit with downward normals and collidable underside.
            temp_start=len(mesh.v);col_start=len(mesh.col)
            mesh.flat(p.intersection(rect),0,7,1,fn=bottom)
            for i in range(temp_start,len(mesh.v)):
                mesh.n[i]*=-1;mesh.f[i]=mesh.f[i][:,::-1]
            for i in range(col_start,len(mesh.col)):mesh.col[i]=mesh.col[i][:,::-1]
    for g,d in infra['supports'].query(rect):prism(mesh,g,rect,d['base'],d['top'],1)
    for g,d in infra['guards'].query(rect):railing(mesh,g,rect,lambda xy,d=d:elevation(d['record'],xy),d['height'],d['kind'])
    nearby_decks=list(infra['decks'].query(rect.buffer(2)))
    records=[v['record'] for _,v in nearby_banks]
    for g,d in infra['fences'].query(rect):
        fn=lambda xy,d=d:mapped_base(xy,records,nearby_decks,d['layer'])
        if d['kind'] in ['wall','retaining_wall','city_wall','hedge','jersey_barrier']:
            poly=g.buffer(.28 if d['kind']=='jersey_barrier' else .14 if d['kind']!='hedge' else .35,cap_style='flat',quad_segs=2)
            # Generic walls have a constant local foundation; heights follow ground.
            base=fn;top=lambda xy:fn(xy)+d['height']
            mesh.flat(poly.intersection(rect),0,1 if d['kind']=='hedge' else 7,1,fn=top)
            mesh.walls(poly,rect,base,top,1 if d['kind']=='hedge' else 7,1)
        else:railing(mesh,g,rect,fn,d['height'],d['kind'])
    for point,d in infra['bollards'].query(rect):
        x,z=point.coords[0]
        if not rect.covers(point):continue
        y=mapped_base(np.array([[x,z]]),records,nearby_decks,d['layer'])[0]
        prism(mesh,point.buffer(.075,quad_segs=2),rect,y,y+d['height'],0)
        column(mesh,x,y+d['height']*.75,z,.155,.10,2)
    for (variant,collision),triangles in mesh.detail.items():mesh.triangles(triangles,7,variant,collision)
    del mesh.detail
