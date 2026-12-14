"""Continuous curbs on the outside of unioned streets, with mapped access ramps.

All clipping uses a halo: cell borders never become road edges. Heights are in
metres, surface paint never contributes collision. No synthetic traffic objects.
"""
import json,math
import numpy as np
import shapely as s
from shapely.geometry import LineString,Point,Polygon
from clean_structures import Spatial,merged,lines,number,polygons

GROUND=4.24
CURB=.12
WIDTH=.18

def prepare(source,records,root,coverage):
    lower=Spatial();paint=Spatial();motor=Spatial()
    for d in records:
        if not d['foot'] and max(d['heights'])<.001:
            motor.add(d['line'],width=d['width'])
    motor.finish()
    crossing_ways=0
    for e in source:
        tags=e['tags']
        if len(e['points'])<2 or number(tags,'layer',0)!=0 or tags.get('bridge') not in [None,'no']:continue
        line=LineString(e['points'])
        if not line.intersects(coverage):continue
        crossing=tags.get('footway')=='crossing' or tags.get('cycleway')=='crossing' or tags.get('path')=='crossing'
        driveway=tags.get('service') in ['driveway','parking_aisle']
        if not crossing and not driveway:continue
        width=max(1.2,min(5,number(tags,'width',3 if crossing else 4)))
        lower.add(line.buffer(width/2+.2,cap_style='square'),id=e['id'])
        if crossing:
            crossing_ways+=1
            if tags.get('crossing') not in ['unmarked','no'] and tags.get('crossing:markings')!='no' and tags.get('highway')!='cycleway':
                paint.add(line,width=width,id=e['id'])
    raw=json.load(open(root/'data/source/crossings.json'))
    for node in raw['nodes']:
        p=Point(node['point'])
        if not coverage.covers(p):continue
        near=[d['width'] for g,d in motor.query(p.buffer(2)) if g.distance(p)<2]
        # A tagged crossing node sits on the street centreline, not at its curb.
        radius=max(near)/2+1.0 if near else 1.5
        lower.add(p.buffer(radius,quad_segs=4),id=node['id'])
    lower.finish();paint.finish()
    print('Street edges:',crossing_ways,'crossing ways,',len(lower.items),'lowered accesses',flush=True)
    return dict(lower=lower,paint=paint)

def height_fn(road,lower):
    def height(xy):
        points=s.points(xy)
        distance=s.distance(points,road)
        near=np.clip((4-distance)/1.0,0,1)
        access=np.ones(len(xy)) if lower.is_empty else np.clip(s.distance(points,lower)/1.5,0,1)
        return GROUND+near*(.02+(CURB-.02)*access)
    return height

def area(g):
    # Polygon-only millimetre grid. Overlay may emit collapsed line fragments;
    # those are not pavement and must not re-enter subsequent area operations.
    return merged(list(polygons(s.make_valid(g))))

def intersection(a,b):return area(s.intersection(a,b,grid_size=.001))
def difference(a,b):return area(s.difference(a,b,grid_size=.001))

def partitions(geom,road,lower):
    # Add triangulation boundaries where the height function changes slope.
    # This avoids a huge diagonal face connecting a raised edge to flat plazas.
    close=area(road.buffer(3,quad_segs=3));outer=area(road.buffer(4,quad_segs=3))
    bands=[intersection(geom,close),difference(intersection(geom,outer),close),difference(geom,outer)]
    for band in bands:
        if band.is_empty:continue
        if lower.is_empty:yield band;continue
        blend=area(lower.buffer(1.5,quad_segs=3))
        for part in [intersection(band,lower),difference(intersection(band,blend),lower),difference(band,blend)]:
            if not part.is_empty:yield part

def build(mesh,rect,road,paving_full,paving,asphalt,edges):
    lower=merged([g for g,_ in edges['lower'].query(rect.buffer(20))])
    road=area(road);paving_full=area(paving_full);paving=area(paving);asphalt=area(asphalt)
    fn=height_fn(road,lower)
    # The strip is outside asphalt and inside an actual sidewalk or traffic island.
    curb_full=intersection(difference(area(road.buffer(WIDTH,quad_segs=3)),road),paving_full)
    curb=intersection(curb_full,paving)
    sidewalk=difference(paving,curb)
    for part in partitions(sidewalk,road,lower):
        # Only the transition zone needs extra vertices; distant squares stay flat.
        near=intersection(part,area(road.buffer(4.01,quad_segs=3)))
        far=difference(part,near)
        mesh.flat(far,GROUND,3)
        mesh.flat(s.segmentize(near,2),0,3,fn=fn)
    for part in partitions(curb,road,lower):mesh.flat(s.segmentize(part,1.5),0,7,4,fn=fn)
    # Actual pre-clipping boundary: no vertical seam at a 256 m tile border.
    mesh.walls(s.segmentize(curb_full,1.5),rect,GROUND,fn,7,4)
    # Close the back of raised sidewalks where they meet grass or open ground.
    outer=merged([p.boundary for p in polygons(paving_full)]).difference(road.buffer(WIDTH+.02)).intersection(rect).intersection(road.buffer(4.01))
    for edge in lines(outer):
        coords=np.array(s.segmentize(edge,2).coords);ys=fn(coords)
        for a,b,h0,h1 in zip(coords,coords[1:],ys,ys[1:]):
            if max(h0,h1)<GROUND+.001:continue
            v=[[a[0],GROUND,a[1]],[a[0],h0,a[1]],[b[0],h1,b[1]],[b[0],GROUND,b[1]]]
            triangles=np.array([[v[0],v[1],v[2]],[v[0],v[2],v[3]]])
            mesh.triangles(triangles,7,4);mesh.triangles(triangles[:,::-1],7,4,False)
    # Zebra stripes follow mapped pedestrian crossings and are clipped to asphalt.
    paintable=merged(list(polygons(asphalt)))
    for line,d in edges['paint'].query(rect):
        for distance in np.arange(.4,line.length,.9):
            p=np.array(line.interpolate(distance).coords[0]);a=np.array(line.interpolate(max(0,distance-.1)).coords[0]);b=np.array(line.interpolate(min(line.length,distance+.1)).coords[0]);v=b-a
            length=np.linalg.norm(v)
            if length<.001:continue
            v/=length;n=np.array([-v[1],v[0]])*d['width']/2;v*=.22
            stripe=s.intersection(Polygon([p-n-v,p+n-v,p+n+v,p-n+v]),paintable,grid_size=.001)
            mesh.flat(stripe,GROUND+.009,7,3,collision=False)
