"""Align nonphysical facade materials to the existing clean OSM wall profiles.

Run after preparing clean-city features. An optional cache avoids rebuilding
the unchanged feature index; it is never shipped with the game.
"""
import argparse, json, math, pickle
from pathlib import Path
import numpy as np
import shapely as s
from shapely.geometry import Point, LineString
from shapely.ops import split
import build_clean_city as b
import interiors
from landmark_profiles import skyline
from centennial_hall import hall
import west_landmarks as west
import odra_landmarks as odra
import grunwald_landmarks as grunwald
import pilsudskiego
import avenue_landmarks

ROOT=Path(__file__).resolve().parents[1]
STYLES=['historic','modern','dorm','glass','concrete','department','brick','gothic','townhall','mall','slab','pencil','aquarium','gateway','pavilion','centennial','terminal','venue','university','market','museum','rotunda','artwork','manhattan','interchange','glowny','renoma','capitol','retro','service']
PALETTE=['#d9c8a6','#e7d6b8','#b8c4ac','#d9ac95','#c3b6a0','#e1d9c6','#c9c7b0']

def prepare(features,config):
    buildings=features[2];portals=interiors.portal_cut(features[-1],features[0])
    result=[];zones=config['zones'];cuts=0
    roads=json.loads((ROOT/'data/processed/roads.json').read_text())
    strip=pilsudskiego.frontage(roads)
    avenue=next(z for z in zones if z['id']=='pilsudskiego')
    # Also include the detached rear wing of no. 74 identified by its address node.
    street_ids={d['id'] for g,d in buildings.query(strip.buffer(100))
                if d['tags'].get('building')!='roof' and (g.intersects(strip) or
                d['tags'].get('addr:street')==pilsudskiego.NAME or d['id']==101134550)}
    for g,d in zip(buildings.geoms,buildings.items):
        t=d['tags'];center=g.centroid
        distances=[center.distance(Point(z['center']))/z['radius'] for z in zones]
        zi=int(np.argmin(distances))
        church=t.get('building') in ('church','chapel','cathedral','basilica')
        on_street=d['id'] in street_ids
        special=on_street or str(d['id']) in config['overrides']
        if not special and (distances[zi]>1 or g.area<35 or d['height']<4 and not church or t.get('building') in ['roof','garage','garages','shed','hut']):continue
        zone=avenue if on_street and distances[zi]>1 else zones[zi]
        style=zone['style']
        if on_street:
            style='historic'
            if t.get('building') in ('office','government','parking','commercial'):style='modern'
            if t.get('building') in ('garage','garages','service') or d['height']<3.6:style='service'
        if t.get('building:material')=='brick':style='brick'
        if church:style='gothic'
        override=config['overrides'].get(str(d['id']),{})
        style=override.get('style',style)
        color=override.get('color',t.get('building:colour',PALETTE[d['id']%len(PALETTE)] if style=='historic' else '#e0dcd0'))
        if not color.startswith('#') or len(color)!=7:color='#d6cebc'
        h=d['height'];base=b.GROUND+d['base'];top=b.GROUND+h
        roof=t.get('roof:shape','');pitched=roof in ['gabled','hipped','mansard','gambrel','saltbox','quadruple_saltbox','double_saltbox','hipped-and-gabled'] or (not roof and g.area<600 and center.distance(Point(0,0))<1800)
        ridge=None;roof_h=0
        if pitched:
            corners=np.array(g.minimum_rotated_rectangle.exterior.coords)[:4];edges=np.roll(corners,-1,axis=0)-corners
            axis=edges[np.argmax(np.linalg.norm(edges,axis=1))];axis/=np.linalg.norm(axis)
            across=np.array([-axis[1],axis[0]]);projection=corners@across;middle=(projection.min()+projection.max())/2;half=max(.1,np.ptp(projection)/2)
            roof_h=min(h*.4,b.number(t,'roof:height',b.number(t,'roof:levels',1)*3.1))
            c=np.array(center.coords[0]);c+=(middle-c@across)*across;ridge=LineString([c-axis*10000,c+axis*10000])
            fn=lambda xy:top-roof_h*np.minimum(1,np.abs(xy@across-middle)/half)
        else:fn=lambda xy:np.full(len(xy),top)
        neighbours=s.union_all([ng for ng,nd in buildings.query(g.buffer(.4)) if nd['id']!=d['id'] and nd['base']<=d['base'] and nd['height']>=h])
        walls=[];perimeter_u=0
        levels=max(1,round(b.number(t,'building:levels',(h-roof_h)/3.5)))
        # Sparse OSM level tags must not stretch a single window over 15 m.
        # This changes the material rhythm, never the existing building height.
        storey=min(4.5,max(2.4,(h-roof_h-d['base'])/levels))
        if style=='dorm':storey=3.1
        if style=='university':storey=(h-roof_h)/3
        if style=='manhattan':storey=(h-d['base'])/15
        if style in ('market','terminal','museum'):storey=h/3
        if style=='townhall':storey=(h-roof_h)/3
        if style in ('historic','pencil','slab'):storey=(h-roof_h-d['base'])/max(1,round((h-roof_h-d['base'])/storey))
        if style=='gothic':storey=h-d['base']
        for poly in b.polygons(g):
            for ring in [s.geometry.polygon.orient(poly,sign=1).exterior,*s.geometry.polygon.orient(poly,sign=1).interiors]:
                points=np.array(ring.coords)
                for a,bb in zip(points,points[1:]):
                    edge=LineString([a,bb]);length=edge.length
                    if length<.06:continue
                    tangent=(bb-a)/length;normal=np.array([tangent[1],-tangent[0]])
                    if not neighbours.is_empty and neighbours.covers(Point((a+bb)*.5+normal*.12)):continue
                    pitch=max(2.2,length/max(1,round(length/(3.1 if style=='modern' else 3.6))))
                    if style in ['historic','gothic','pavilion','townhall','dorm','slab','pencil']:
                        bay={'historic':3.35,'gothic':6,'pavilion':4.5,'townhall':4.25,'dorm':3.1,'slab':3.1,'pencil':2.65}[style]
                        pitch=length/max(1,round(length/bay)) if length>1.85 else 0
                    if style in ('glass','renoma','retro'):pitch=1.5
                    if style=='glowny':pitch=length/max(1,round(length/3.7)) if length>2 else 0
                    if style=='manhattan':pitch=length/3 if length>20 else length/2
                    if style=='university':pitch=length/max(1,round(length/3.9))
                    if style=='market':pitch=length/max(1,round(length/5.1))
                    parts=list(split(edge,ridge).geoms) if ridge is not None else [edge]
                    for part in parts:
                        for clipped,lo in [(part.difference(portals),base),(part.intersection(portals),max(base,b.GROUND+interiors.CLEAR))]:
                            if clipped.is_empty:continue
                            for line in [clipped] if clipped.geom_type=='LineString' else getattr(clipped,'geoms',[]):
                                if line.geom_type!='LineString' or line.length<.05:continue
                                aa,cc=np.array(line.coords)[[0,-1]]
                                if (cc-aa)@tangent<0:aa,cc=cc,aa
                                heights=fn(np.array([aa,cc]))
                                if min(heights)<=lo+.1:continue
                                u0=float((aa-a)@tangent)+(perimeter_u if style in ('glass','renoma','retro') else 0)
                                u1=u0+np.linalg.norm(cc-aa)
                                walls.append([*aa,*cc,lo,*heights,u0,u1,pitch,storey])
                                if lo>base:cuts+=1
                    perimeter_u+=length
        if not walls:continue
        detail=skyline(d['id'],g,h)
        extra=avenue_landmarks.detail(d['id'],g,h-roof_h)
        if extra:detail['skyline']=extra
        profiles={'terminal':west.station,'venue':west.venue,'university':odra.university,
                  'market':odra.market,'museum':odra.museum,'rotunda':odra.panorama}
        if style in profiles:detail['skyline']=profiles[style]()
        if style=='manhattan':detail['skyline']=grunwald.manhattan(g)
        if style=='interchange':detail['skyline']=grunwald.interchange(g,d['id'])
        # Visual skins have no collision and remain 25 mm outside the base walls.
        result.append(dict(id=str(d['id']),zone=zone['id'],avenue=on_street,style=STYLES.index(style),color=color,center=[center.x,center.y],radius=math.hypot(g.bounds[2]-g.bounds[0],g.bounds[3]-g.bounds[1])/2,base=base,eaves=top-roof_h,walls=np.round(walls,4).tolist(),**detail))
    pillars=[g.centroid.coords[0] for g,d in zip(buildings.geoms,buildings.items)
             if d['base']==13.5 and 2900<g.centroid.x<3015 and 223<g.centroid.y<325 and g.area<2]
    result.append(hall(STYLES.index('centennial'),pillars))
    result.extend((west.chair(STYLES.index('artwork')),west.locomotive(STYLES.index('artwork'))))
    missing=street_ids-{int(row['id']) for row in result}
    if missing:raise ValueError(f'No facades for Piłsudskiego: {sorted(missing)}')
    print('Piłsudskiego:',len(street_ids),'buildings')
    out={'pilsudskiego':sorted(map(str,street_ids)),'version':3,'source_clean_version':b.CLEAN_VERSION,'zones':zones,'styles':STYLES,'buildings':result,'portal_segments':cuts,'collision':'clean city plus hall, spire and public sculpture shells'}
    (ROOT/'data/processed/quest-neighborhoods.json').write_text(json.dumps(out,ensure_ascii=False,separators=(',',':')))
    print('Facade catalog:',len(result),'buildings,',sum(len(x['walls']) for x in result),'wall panels;',cuts,'portal headers')
    for z in zones:print(z['id'],sum(x['zone']==z['id'] for x in result),'buildings')

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--feature-cache',type=Path);args=p.parse_args()
    features=pickle.load(args.feature_cache.open('rb')) if args.feature_cache else b.prepare()
    prepare(features,json.loads((ROOT/'data/authoring/quest-neighborhoods.json').read_text()))
