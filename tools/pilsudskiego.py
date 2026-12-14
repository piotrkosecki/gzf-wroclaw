"""Piłsudskiego from pl. Orląt Lwowskich to the station. Local EPSG:2177 metres."""
import numpy as np
import shapely as s
from shapely.geometry import LineString, Point, box
from shapely.ops import substring

NAME = 'Marszałka Józefa Piłsudskiego'


def segments(roads):
    for road in roads:
        tags = road.get('tags', road)
        if tags.get('name') != NAME or len(road['points']) < 2:
            continue
        x, z = road['points'][0]
        if abs(x) < 1300 and 150 < z < 1550:
            yield LineString(road['points']), tags


def frontage(roads):
    # Both carriageways count. An outline touching the strip gets every wall,
    # including sides and courtyards, even if its centre lies beyond the strip.
    return s.union_all([line for line, _ in segments(roads)]).buffer(43)


def prepare(raw):
    lines = list(segments(raw['roads']))
    corridor = s.union_all([line for line, _ in lines]).buffer(17)
    corridor = corridor.union(box(-147,615,-66,762)).union(box(206,1140,416,1240))
    rails, marks, beds, items = [], [], [], []
    for row in raw['protected']:
        if 'point' not in row:
            continue
        x,z = row['point']
        if not (-780 < x < 495 and 180 < z < 1250 and corridor.covers(Point(x,z))):
            continue
        tags = row['tags']
        if tags.get('natural') == 'tree' or tags.get('highway') == 'street_lamp':
            items.append((x,z,tags.get('natural')=='tree',row['id']))
    for track in raw['rails']:
        tags = track['tags']
        if tags.get('railway') != 'tram' or tags.get('layer', '0') != '0' or len(track['points']) < 2:
            continue
        line = LineString(track['points'])
        if line.intersects(corridor):
            beds.append(line.buffer(1.57,quad_segs=2))
            for side in (-1, 1):
                rails.append(line.offset_curve(side * .7175).buffer(.055, quad_segs=2))
    for line, tags in lines:
        lanes = int(tags.get('lanes', 1))
        if line.length < 14:
            continue
        for lane in range(1, lanes):
            divider = line.offset_curve((lane - lanes / 2) * 3.1)
            for start in range(5, int(divider.length) - 5, 9):
                dash = substring(divider, start, start + 3)
                marks.append(dash.buffer(.065, cap_style='flat'))
    return (corridor, s.union_all(rails).intersection(corridor), s.union_all(marks),
            s.union_all(beds).intersection(corridor), items)


def streetscape(mesh,rect,land,asphalt,items,ground):
    # Entire prop belongs to the tile containing its anchor. Flat-shaded
    # triangles share the tile material, with no additional runtime nodes.
    x0,z0,x1,z1=rect.bounds
    for x,z,tree,osm in items:
        if not (x0<=x<x1 and z0<=z<z1):
            continue
        base=Point(x,z)
        if not land.covers(base) or asphalt.distance(base)<.32:
            continue
        def ring(y,r,n=9,offset=0):
            a=np.arange(n)*np.pi*2/n+offset
            return np.column_stack([x+r*np.cos(a),np.full(n,y+ground),z+r*np.sin(a)])
        def join(a,b,mat,variant):
            triangles=[]
            for j in range(len(a)):
                triangles.extend([[a[j-1],b[j-1],b[j]],[a[j-1],b[j],a[j]]])
            mesh.triangles(triangles,mat,variant,collision=False)
        if tree:
            rng=np.random.default_rng(osm)
            h=rng.uniform(5.2,7.7)
            join(ring(0,.141),ring(h*.65,.082),0,15)
            last=ring(2.42,0)
            for i,(y,r) in enumerate([(2.63,.93),(h*.63,1.58),(h*.86,1.25),(h,.52),(h+.16,0)]):
                crown=ring(y,r*rng.uniform(.78,1.24,9),offset=i*.31)
                join(last,crown,1,11+osm%5)
                last=crown
        else:
            join(ring(0,.126),ring(7.5,.071),7,10)
            join(ring(7.42,.076),ring(7.62,.62),7,8)
            join(ring(7.62,.62),ring(7.8,0),7,10)


def build(mesh, rect, asphalt, land, rails, detail, ground):
    # Replace the single centreline only within the detailed tram corridor.
    # No extra physics surfaces to interrupt the car at track crossings.
    corridor, pair, markings, bed, items = detail
    streetscape(mesh,rect,land,asphalt,items,ground)
    trackbed = bed.intersection(land).difference(asphalt)
    mesh.flat(trackbed, ground + .005, 7, 15, collision=False)
    pair = pair.intersection(land)
    paint = markings.intersection(asphalt).difference(pair.buffer(.06, quad_segs=1))
    mesh.flat(paint, ground + .016, 7, 3, collision=False)
    return rails.difference(corridor).union(pair)
