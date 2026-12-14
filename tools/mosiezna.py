"""Local estate correction, using mapped footprints and reference-photo detail.

No photo pixels or vehicles are baked into geometry. Addresses identify buildings,
not residents. Facade rhythm/balcony positions remain an authored approximation.
"""
import json
from pathlib import Path
import numpy as np
import shapely as s
from shapely.geometry import Point, Polygon, LineString, box
from interiors import ceiling, slab, solid_wall
from clean_structures import railing

CONFIG=json.loads((Path(__file__).resolve().parents[1]/'data/authoring/mosiezna.json').read_text())
BUILDINGS={b['id']:b for b in CONFIG['buildings']}
PASSAGE=CONFIG['passage']
GROUND=4.24
PASSAGE_LINE=LineString(PASSAGE['points'])
# Extend past both facades: the opening must not leave a thin collision cap.
_a,_b=np.array(PASSAGE['points']);_v=(_b-_a)/np.linalg.norm(_b-_a)
PORTAL=LineString([_a-_v*.7,_b+_v*.7]).buffer(PASSAGE['width']/2,cap_style='flat')
APPROACH=LineString(PASSAGE['approach']).buffer(PASSAGE['width']/2,quad_segs=3)
FENCES=[LineString(points) for points in CONFIG['perimeter_closures']]
BOUNDS=box(-2390,815,-2270,1055)

def portal_for(building_id):
    return PORTAL if building_id==PASSAGE['building_id'] else Polygon()

def build(mesh,rect,buildings):
    if not rect.intersects(BOUNDS):return
    for g,d in buildings:
        if d['id']!=PASSAGE['building_id']:continue
        inside=PORTAL.intersection(g)
        slab(mesh,inside,rect,GROUND+PASSAGE['clearance']+.35,.35,11)
        # Solid jambs face inward; end walls are absent at both facade openings.
        sides=PORTAL.buffer(.3,join_style='mitre').difference(PORTAL).intersection(g)
        solid_wall(mesh,sides,rect,GROUND,GROUND+PASSAGE['clearance'],11)
    mesh.detail={}
    for line in FENCES:
        railing(mesh,line,rect,lambda xy:np.full(len(xy),GROUND),1.8,'handrail')
    for (variant,collision),triangles in mesh.detail.items():mesh.triangles(triangles,7,variant,collision)
    del mesh.detail

def corrected(entry,tags):
    if entry not in BUILDINGS:return tags
    spec=BUILDINGS[entry]
    return tags|{'height':str(spec['height']),'roof:shape':'gabled','roof:height':str(spec['roof_height']),'wroclaw:estate':'mosiezna'}

def write_catalog(root,buildings):
    roads=json.loads((root/'data/source/street-features.json').read_text())['roads']
    route=[]
    for way in [22664202,1058294703]:
        points=next(r['points'] for r in roads if r['id']==way)
        route.extend([[x,4.24,z] for x,z in (points if not route else points[1:])])
    probes=[]
    for g,d in zip(buildings.geoms,buildings.items):
        if d['id'] not in BUILDINGS:continue
        spec=BUILDINGS[d['id']];point=g.representative_point()
        probes.append(dict(id=d['id'],address=spec['address'],point=[point.x,4.24,point.y],min_y=4.24+spec['height']-spec['roof_height'],max_y=4.24+spec['height']))
    mapped=next(r for r in roads if r['id']==PASSAGE['way_id'])
    assert mapped['tags'].get('tunnel')=='building_passage' and mapped['points']==PASSAGE['points']
    entrance=[[x,GROUND,z] for x,z in PASSAGE['approach']]
    north=next(r['points'] for r in roads if r['id']==322187231)
    entrance.extend([[x,GROUND,z] for x,z in reversed(north[:-3])])
    perimeter=[]
    for line in FENCES:
        center=np.array(line.interpolate(.5,normalized=True).coords[0]);v=np.array(line.coords[-1])-line.coords[0]
        n=np.array([-v[1],v[0]])/np.linalg.norm(v)
        a=center-n*2;b=center+n*2
        perimeter.append(dict(a=[a[0],GROUND,a[1]],b=[b[0],GROUND,b[1]]))
    passage=PASSAGE|dict(route=entrance,ceiling_y=GROUND+PASSAGE['clearance'])
    (root/'data/processed/mosiezna.json').write_text(json.dumps(dict(route=route,buildings=probes,passage=passage,perimeter_probes=perimeter),ensure_ascii=False,separators=(',',':')))

def detail(mesh,g,d,rect,neighbours):
    if d['id'] not in BUILDINGS:return
    spec=BUILDINGS[d['id']];base=4.24
    footprint=s.union_all([ng for ng,nd in neighbours if nd['id']!=d['id']])
    def quad(a,b,lo,hi,variant):
        v=np.array([[a[0],lo,a[1]],[a[0],hi,a[1]],[b[0],hi,b[1]],[b[0],lo,b[1]]])
        mesh.triangles(v[[[0,1,2],[0,2,3]]],7,variant,False)
    for poly in [g] if g.geom_type=='Polygon' else g.geoms:
        ring=np.array(s.geometry.polygon.orient(poly,sign=1).exterior.coords)
        for a,b in zip(ring,ring[1:]):
            length=np.linalg.norm(b-a)
            if length<5:continue
            tangent=(b-a)/length;normal=np.array([tangent[1],-tangent[0]])
            count=max(1,int(length/3.7));step=length/count
            for i in range(count):
                center=a+tangent*(i+.5)*step
                if not rect.covers(Point(center)) or footprint.buffer(.12).covers(Point(center+normal*.3)):continue
                for floor in range(spec['wall_levels']):
                    y=base+.85+floor*3.25
                    opening=portal_for(d['id'])
                    across_opening=LineString([center-tangent*1.3,center+tangent*1.3]).intersects(opening)
                    if across_opening and y-.09<GROUND+PASSAGE['clearance']:continue
                    # White reveal surrounds an inset dark glazing rectangle.
                    front=center+normal*.035
                    quad(front-tangent*.77,front+tangent*.77,y-.09,y+1.6,11)
                    front=center+normal*.045
                    quad(front-tangent*.65,front+tangent*.65,y,y+1.5,10)
                    if floor==0 or i%3!=1 or length<10:continue
                    # Repeated orange/cream balconies are the estate's visible
                    # motif. Skip shared walls and keep courtyards/roads clear.
                    p=Polygon([center-tangent*1.3+normal*.03,center+tangent*1.3+normal*.03,center+tangent*1.3+normal*1.25,center-tangent*1.3+normal*1.25])
                    if p.intersects(footprint.buffer(.05)):continue
                    deck=base+floor*3.25+.1
                    if across_opening and deck-.18<GROUND+PASSAGE['clearance']+.35:continue
                    mesh.flat(p,deck,7,11)
                    ceiling(mesh,p,deck-.18,11)
                    mesh.walls(p,rect,deck-.18,deck,7,11)
                    # Closed guard panel and metal top rail, with true thickness.
                    outer=p.buffer(-.065).boundary.buffer(.035).intersection(p)
                    mesh.walls(outer,rect,deck+.05,deck+.94,7,12)
                    mesh.flat(outer,deck+.94,7,11)
                    mesh.walls(outer,rect,deck+.94,deck+1.03,7,11)
