"""Authored playable interiors anchored to OSM access points, not surveyed plans.

All permanent geometry goes through the city's normal tile/mesh/collision budgets.
Only signs and a bounded set of nearby lights are instantiated at runtime.
"""
import json, math
import numpy as np
import sky_parking as sky
import shapely as s
from shapely.geometry import Point, LineString, Polygon, box, shape, mapping
from shapely.ops import substring, split
from clean_structures import Spatial, merged, polygons, lines
GROUND=4.24
STEP=4.4
CLEAR=4.05
SLAB=.35
RAMP_SLAB=.32
EMPTY=Polygon()

# Entrances retain real street sides; internal dimensions and level arrangements
# are deliberately authored for gameplay. The ground vestibule is not retail.
SITES=[
 dict(id='grunwaldzki',name='Pasaż Grunwaldzki',building=440603987,levels=[0,1,2],
      entrances=[('curie',[[1833.268,-226.488],[1860,-277]],0),('grunwaldzka',[[1931.749,-381.122],[1900,-330]],0)],ramp=[[1870,-320],[1930,-320]],
      source='https://pasazgrunwaldzki.pl/udogodnienia/wygodny-i-przestronny-parking/'),
 dict(id='dominikanska',name='Galeria Dominikańska',building=1100641724,levels=[0,1,2],
      entrances=[('wjazd',[[481.887,186.897],[545,167]],0),('wyjazd',[[607.217,119.474],[574.909,142.006],[563,163]],0)],ramp=[[563,183],[623,183]],
      source='https://galeria-dominikanska.pl/parking/'),
 dict(id='renoma',name='Renoma',building=368932800,levels=[0,1,2],
      entrances=[('czysta',[[66,746],[49.578,738.824],[20,725]],0)],ramp=[[-65,707],[-5,707]],
      source='https://renoma-wroclaw.pl/parking/'),
 dict(id='wroclavia',name='Wroclavia',building=526922862,levels=[-2,-1,0,1,2],
      entrances=[('borowska',[[38.439,1580.797],[53.792,1567.247],[100,1530]],-1),('joannitow',[[325.735,1509.787],[301.487,1507.823],[245,1503]],-1)],ramp=[[132,1465],[202,1465]],
      source='https://www.westfield.com/pl/poland/wroclavia/parking/'),
 dict(id='nowy-targ',name='Parking Nowy Targ',bounds=[390,-168,481,-82],levels=[-3,-2,-1],
      entrances=[('wschod',[[495,-113],[435,-123]],-1),('poludnie',[[450,-88],[398,-98]],-1)],ramp=[[410,-148],[461,-148]],
      pedestrian=[('plac',[[386,-153],[406,-153]],-1)],
      source='https://www.park-indigo.pl/reference/nowy-targ-parking-podziemny/'),
 dict(id=sky.SITE,name='Sky Tower',building=sky.PODIUM,levels=[-2,-1,3],
      entrances=sky.ENTRANCES,ramp=sky.LINK,
      source='https://skytower.pl/wp-content/uploads/2026/09/Regulamin-parkingu-Sky-Tower.pdf'),
 # The two vehicle portals and connecting aisle follow OSM way 407188903.
 # Widen and ease the bend at Peronowa to keep the turning circle drivable.
 dict(id='wroclaw-glowny',name='Wrocław Główny',bounds=[211,1152,414,1243],levels=[-1],
      entrances=[('peronowa',[[212.212,1200.029],[228.54,1187.826],[238.818,1184.501],[271,1191.3]],-1),
                 ('pilsudskiego',[[412.441,1238.707],[411,1230.45],[406,1223.5],[399.5,1218.95],[358,1210.0]],-1)],
      pedestrian=[('plac-dworcowy',[[285.095,1158.75],[281,1179]],-1)],
      aisle=[[271,1191.3],[311.563,1199.794],[358,1210.0]],capacity=217,
      source='https://www.pkp.pl/pl/dworce/wroclaw-glowny-informacje-dla-podroznych'),
 dict(id='aleja-bielany',name='Aleja Bielany',building=385702348,levels=[-1],
      entrances=[('polnoc',[[-5087.164,6639.283],[-5087.669,6666.189],[-5088.103,6705]],-1),('poludnie',[[-5173.989,6871.557],[-5173.489,6849.056],[-5171.911,6795],[-5170,6765]],-1)],
      source='https://www.alejabielany.pl/pl/udogodnienia/parking'),
]
TUNNELS=[
 dict(id='dominikanski-polnoc',name='Tunel Dominikański — północny',width=7.6,clear=4.5,
      points=[[358,242],[397.582,238.821],[424.255,238.157],[442.976,239.815],[464.16,243.251],[512.131,252.767],[549.411,259.406],[625.176,273.644]],
      depth=5.5,approach=70,kind='road'),
 dict(id='dominikanski-poludnie',name='Tunel Dominikański — południowy',width=7.6,clear=4.5,
      points=[[350,263],[384.723,258.668],[419.785,258.069],[455.57,262.809],[468.592,265.349],[498.112,271.898],[589.831,288.893],[621.173,294.887]],
      depth=5.5,approach=70,kind='road'),
 dict(id='winogronowe',name='Przejście Winogronowe',width=4.2,clear=2.9,
      points=[[435.92,208.392],[446.385,210.431],[462.784,213.449],[474.192,215.69],[487.041,218.094],[503.174,210.895],[513,207]],
      depth=3.5,approach=12,kind='pedestrian'),
 dict(id='slodowe',name='Przejście Słodowe',width=4.2,clear=2.9,
      points=[[429,284.6],[442.233,286.444],[478.044,291.329],[493,293.4]],depth=3.5,approach=13,kind='pedestrian'),
 dict(id='olawskie',name='Przejście Oławskie / Brama Oławska',width=4.5,clear=2.9,
      points=[[594.455,335.047],[592.426,309.109],[602.284,285.161],[611.836,258.962],[620.043,239.188]],depth=5.4,approach=27,kind='pedestrian'),
]
# Oławskie crosses both vehicle approaches. Its lower fictional landing keeps
# the two independent traffic systems physically separate (not surveyed depth).

def extension():
    # Connected southern district including the shopping complex and the street
    # network through Karkonoska/Czekoladowa; overlaps the administrative grid.
    return box(-5800,5600,-3500,7350)

def height(path,xy):
    xy=np.asarray(xy);best=np.full(len(xy),np.inf);ys=np.zeros(len(xy))
    for a,b,h0,h1 in zip(path['points'],path['points'][1:],path['ys'],path['ys'][1:]):
        a=np.asarray(a);v=np.asarray(b)-a;length=v@v
        if length<1e-8:continue
        t=np.clip((xy-a)@v/length,0,1);dist=np.linalg.norm(xy-(a+t[:,None]*v),axis=1)
        use=dist<best;best[use]=dist[use];ys[use]=(h0+t*(h1-h0))[use]
    return ys

def route(points,ys,width,**kw):
    line=LineString(points)
    g=line.buffer(width/2,cap_style='round',join_style='round',quad_segs=4)
    panels=[g]
    for i in range(1,len(points)-1):
        a=np.array(points[i])-points[i-1];b=np.array(points[i+1])-points[i]
        v=a/max(1e-8,np.linalg.norm(a))+b/max(1e-8,np.linalg.norm(b));n=np.array([-v[1],v[0]])*10000
        q=np.array(points[i]);divider=LineString([q-n,q+n]);pieces=[]
        for poly in panels:pieces.extend(polygons(split(poly,divider)))
        panels=pieces
    return dict(points=points,ys=ys,width=width,line=line,geom=g,panels=panels,**kw)

def sample_route(path,spacing=2):
    line=path['line'];ds=np.linspace(0,line.length,max(2,math.ceil(line.length/spacing)+1))
    xy=np.array([line.interpolate(d).coords[0] for d in ds]);ys=height(path,xy)
    return [[float(x),float(y),float(z)] for (x,z),y in zip(xy,ys)]

def level_y(level):return GROUND+level*STEP-(.8 if level<0 else 0)

def aisle_markings(path, y, props):
    """Continue the yellow ramp stripe through the two-way underground aisle."""
    stripe=path.buffer(.075,cap_style='flat')
    props.append(dict(geom=stripe,y=y+.014,variant=9,kind='paint'))
    for offset in (-3.82,3.82):
        edge=path.offset_curve(offset).buffer(.067,cap_style='flat')
        props.append(dict(geom=edge,y=y+.014,variant=9,kind='paint'))
    for distance in np.arange(6,path.length-3,13):
        p=np.array(path.interpolate(distance).coords[0])
        forward=np.array(path.interpolate(distance+1).coords[0])-p
        right=np.array([-forward[1],forward[0]])
        for direction in (-1,1):
            arrow=[(2.15,0),(.27,.92),(.5,.27),(-1.75,.27),(-1.75,-.27),(.5,-.27),(.27,-.92)]
            g=Polygon([p+direction*(x*forward+(z+1.98)*right) for x,z in arrow])
            props.append(dict(geom=g,y=y+.014,variant=3,kind='paint'))


def prepare(buildings,root):
    all_paths=[];halls=[];props=[];lights=[];labels=[];sites=[];cuts=[];portals=[]
    lookup={d['id']:g for g,d in zip(buildings.geoms,buildings.items)}
    for spec in SITES:
        spec=spec.copy();sid=spec['id'];hall=lookup[spec['building']].buffer(-.45) if 'building'in spec else box(*spec['bounds'])
        # Replace only playable ground floor walls, leaving original building mass.
        routes=[];entrances=[];inner=[];hall_ramps=[]
        for kind,key in [('car','entrances'),('pedestrian','pedestrian')]:
            for eid,points,level in spec.get(key,[]):
                line=LineString(points);end=level_y(level)
                if not hall.buffer(-3).covers(Point(points[-1])):raise ValueError(f'{sid}/{eid}: entry does not connect to parking hall')
                if sid==sky.SITE:
                    xy,ys,width=sky.profile(eid,line,GROUND,end)
                    p=route(xy,ys,width,id=sid+'/'+eid,kind=kind,clear=CLEAR,site=sid,access=True,internal=False,target=level)
                    sky.prepare_path(p,eid,cuts,portals,labels)
                    routes.append(p)
                    entrances.append(dict(id=eid,kind=kind,point=[xy[0][0],GROUND,xy[0][1]],target_level=level,route=sample_route(p)))
                    continue
                # Gentle end transitions: first/last 3 m remain flat.
                distances=sorted(set([0.,3.,max(3.,line.length-3),line.length,*[line.project(Point(p)) for p in points[1:-1]]]))
                xy=[list(line.interpolate(d).coords[0]) for d in distances]
                ys=[GROUND+(end-GROUND)*np.clip((d-3)/max(1,line.length-6),0,1) for d in distances]
                p=route(xy,ys,8.6 if kind=='car' else 3.6,id=sid+'/'+eid,kind=kind,clear=CLEAR if kind=='car' else 2.9,site=sid,access=True,internal=False)
                cut_start=len(cuts)
                routes.append(p);entrances.append(dict(id=eid,kind=kind,point=[*xy[0][:1],GROUND,xy[0][1]],target_level=level,route=sample_route(p)))
                portals.append(p['geom'].buffer(.3))
                cuts.append(Point(xy[0]).buffer(p['width']/2,quad_segs=4))
                if end==GROUND:cuts.append(Point(xy[-1]).buffer(p['width']/2,quad_segs=4))
                # Only ramps that do not yet have sufficient cover cut terrain.
                for a,b,y0,y1 in zip(xy,xy[1:],ys,ys[1:]):
                    seg=LineString([a,b]);h=p['clear']+.35
                    if min(y0,y1)>=GROUND-h:cuts.append(seg.buffer(p['width']/2+.5,cap_style='round',quad_segs=4).intersection(p['geom']))
                    elif max(y0,y1)>GROUND-h:
                        t=(GROUND-h-y0)/(y1-y0)
                        part=substring(seg,0,t,normalized=True) if y0>y1 else substring(seg,t,1,normalized=True)
                        cuts.append(part.buffer(p['width']/2+.5,cap_style='round',quad_segs=4).intersection(p['geom']))
                p['open']=merged(cuts[cut_start:])
                # Corridor may extend beyond the basement perimeter; open the wall.
                inner.append(p['geom'])
        if sid==sky.SITE:
            xy,ys,width=sky.profile('link',LineString(spec['ramp']),level_y(-1),level_y(-2))
            link=route(xy,ys,width,id=sid+'/ramp-1-2',kind='car',clear=CLEAR,site=sid,
                       access=False,internal=True,levels=[-1,-2],sky='link')
            routes.append(link);hall_ramps.append(link)
        elif 'ramp'in spec:
            a,b=np.array(spec['ramp']);direction=b-a;normal=np.array([-direction[1],direction[0]])/np.linalg.norm(direction)
            for i,(lo,hi) in enumerate(zip(spec['levels'],spec['levels'][1:])):
                offset=normal*(12 if i%2 else 0);aa=a+offset;bb=b+offset
                if i%2:aa,bb=bb,aa
                # Every flight has a 7 m wide clear deck, independent landing.
                p=route([aa.tolist(),bb.tolist()],[level_y(lo),level_y(hi)],7.8,id=sid+'/ramp-'+str(lo),kind='car',clear=CLEAR,site=sid,access=False,internal=True,levels=[lo,hi])
                if not hall.buffer(.1).covers(p['geom']):raise ValueError(f'{sid}: ramp outside footprint')
                routes.append(p);hall_ramps.append(p)
        boundary_open=merged(inner).buffer(.1)
        route_space=merged([p['geom'].buffer(3) for p in routes])
        if sid==sky.SITE:
            near,far=sky.connectors()
            for curve,level in [(near,-1),(far,-2)]:
                assert hall.covers(curve.buffer(4.4))
                route_space=route_space.union(curve.buffer(6.7))
                aisle_markings(curve,level_y(level),props)
        if 'aisle' in spec:
            aisle=route(spec['aisle'],[level_y(-1)]*len(spec['aisle']),8,kind='car')
            route_space=route_space.union(aisle['geom'].buffer(2))
            aisle_markings(aisle['line'],level_y(-1),props)
        parking_bays=0;anchors=[]
        for level in spec['levels']:
            y=level_y(level)
            next_levels=[n for n in spec['levels'] if level<n<=level+1]
            column_top=level_y(min(next_levels))-SLAB if next_levels else y+CLEAR
            # Floors and ceilings are punctured for the connecting flights.
            flights=[p for p in hall_ramps if level in p['levels']]
            access=[p for p in routes if p['access'] and min(p['ys'])-.01<=y<=max(p['ys'])+.01]
            if sid==sky.SITE:
                # The west ramp passes underneath the -1 floor. Only the ramp
                # landing on this storey may cut its slab and perimeter wall.
                access=[p for p in access if p['target']==level]
                boundary_open=merged([p['geom'] for p in access]).buffer(.1)
            holes=merged([p['geom'] for p in flights+access if abs(p['ys'][0]-p['ys'][-1])>.01])
            floor=hall.difference(holes)
            halls.append(dict(site=sid,level=level,y=y,geom=hall,floor=floor,holes=holes,open=boundary_open))
            if sid==sky.SITE:
                # The upper deck has an unbroken ceiling. The intermediate
                # ramp starts below -1, so it only cuts the floor, not the lid.
                halls[-1]['lid']=hall.difference(merged([p['geom'] for p in access])) if level<0 else hall
            # Keep structural columns out of the complete access/turning network.
            x0,z0,x1,z1=hall.bounds
            columns=[]
            for x in np.arange(x0+10,x1-7,16):
                for z in np.arange(z0+(14.2 if 'aisle' in spec else 10),z1-7,16):
                    if 'aisle' in spec and x<x0+17 and z<z0+19:continue
                    col=box(x-.32,z-.32,x+.32,z+.32)
                    if hall.buffer(-3).covers(col) and not col.intersects(route_space):
                        columns.append(col)
                        props.append(dict(geom=col,y=y,top=column_top,variant=7,kind='column'))
            reserved=merged([route_space,*columns]) if sid==sky.SITE else route_space
            if 'aisle' in spec:
                # Reserve the utility room, its doorway and every support.
                reserved=merged([route_space,box(x0+7,z0+7,x0+17,z0+19),*columns])
            for z in np.arange(z0+8,z1-7,16):
                for x in np.arange(x0+8,x1-7,2.8):
                    bay=box(x,z,x+2.65,z+5.2)
                    if parking_bays>=spec.get('capacity',math.inf):break
                    if not hall.buffer(-2).covers(bay) or bay.intersects(reserved):continue
                    paint=LineString([(x,z),(x,z+5.2),(x+2.65,z+5.2),(x+2.65,z)]).buffer(.055,cap_style='flat',join_style='mitre')
                    props.append(dict(geom=paint,y=y+.012,variant=3,kind='paint'));parking_bays+=1
            for x in np.arange(x0+12,x1-8,22):
                for z in np.arange(z0+12,z1-8,22):
                    spot=Point(x,z)
                    if floor.buffer(-2).covers(spot) and not route_space.covers(spot):
                        lights.append(dict(site=sid,point=[float(x),y+3.65,float(z)],color=[.72,.85,1.0],range=19,energy=1.5))
                        props.append(dict(geom=box(x-1.3,z-.13,x+1.3,z+.13),y=y+3.8,variant=8,kind='lamp'))
            center=(floor.difference(reserved).representative_point() if sid==sky.SITE else floor.representative_point());anchor=[center.x,y,center.y]
            anchors.append(dict(id=sid+'/level/'+str(level),kind='parking',level=level,point=anchor))
            labels.append(dict(site=sid,point=[center.x,y+2.7,center.y],text=f'{spec["name"]}\nP {level:+d}  •  SEKTOR A',size=32,color=[.45,.8,1.0]))
            # Dedicated maintenance room: clear door, no fictional locked entrance.
            for x,z in [(x0+8,z0+8),(x1-16,z1-16)]:
                room=box(x,z,x+8,z+7)
                if floor.buffer(-1).covers(room) and not route_space.intersects(room):
                    door=box(x+2.5,z+5,x+5.5,z+9)
                    props.append(dict(geom=room,y=y,top=y+2.8,variant=6,kind='room',door=door))
                    anchors.append(dict(id=sid+'/service/'+str(level),kind='service_room',level=level,point=[x+4,y,z+3]))
                    break
        for p in routes:
            all_paths.append(p)
            pts=sample_route(p,14)
            for q in pts[1:-1]:
                lights.append(dict(site=sid,point=[q[0],q[1]+p['clear']-.35,q[2]],color=[.8,.88,1.],range=17,energy=1.4))
            if p['access'] and sid!=sky.SITE:
                q=p['points'][0];d=np.array(p['points'][1])-q;d/=np.linalg.norm(d);n=np.array([-d[1],d[0]])
                q=np.array(q)+n*(p['width']/2+.7)
                if sid=='wroclaw-glowny' and p['kind']=='car':
                    road='PERONOWA' if p['id'].endswith('/peronowa') else 'PIŁSUDSKIEGO'
                    q+=d*5
                    labels.append(dict(site=sid,point=[q[0],GROUND+2.25,q[1]],text='P  −1  •  10 km/h\n'+road,size=18,color=[.35,.75,1.]))
                else:
                    labels.append(dict(site=sid,point=[q[0],GROUND+2.8,q[1]],text=f'P  {spec["name"]}\nWJAZD / WYJAZD  •  10 km/h' if p['kind']=='car' else 'PRZEJŚCIE / PARKING',size=30,color=[.35,.75,1.]))
        center=hall.centroid
        sites.append(dict(id=sid,name=spec['name'],kind='parking',position=[center.x,GROUND,center.y],levels=spec['levels'],entrances=entrances,level_routes=[dict(id=p['id'],kind='car',route=sample_route(p)) for p in hall_ramps],anchors=anchors,parking_bays=parking_bays,source=spec['source'],bounds=list(hall.bounds),approximation='Authored circulation, room positions, levels and dimensions; mapped building and entrance street sides. No parked cars.'))
        if sid==sky.SITE:
            def at_level(curve,level):
                return [[x,level_y(level),z] for x,z in curve.segmentize(1.95).coords][1:]
            trace=entrances[0]['route']+at_level(near,-1)+sample_route(link)[1:]+at_level(far,-2)
            sites[-1]['connections']=[dict(id='wielka-gwiazdzista',kind='car',
                route=trace+list(reversed(entrances[1]['route']))[1:])]
            sites[-1]['approximation']='Wielka -1, Rondo Havla -2 and northern Gwiazdzista +3. Authored routes, open to the player.'
        if 'aisle' in spec:
            assert parking_bays==spec['capacity'], (sid,parking_bays)
            sites[-1]['connections']=[dict(id='peronowa-pilsudskiego',kind='car',
                route=entrances[0]['route']+sample_route(aisle)[1:]+list(reversed(entrances[1]['route']))[1:])]
            for pos,text in [([272,2.1,1194.6],'← PERONOWA'),([359,2.1,1206.5],'PIŁSUDSKIEGO →'),
                             ([282,1.9,1177],'↑ PLAC DWORCOWY')]:
                labels.append(dict(site=sid,point=pos,text=text,size=24,color=[.91,.84,.42]))
    # Follow the mapped approach curves all the way to the surface junctions.
    # The former straight extensions missed the western W-Z carriageways.
    road_lookup={e['id']:e for e in json.load(open(root/'data/source/street-features.json'))['roads']}
    chains={'dominikanski-polnoc':[(327513287,True),(16237819,True),(16237822,True),(327513070,True)],
            'dominikanski-poludnie':[(327512886,False),(327512887,False),(16237818,False),(16237803,False)]}
    # Public passages have independent heights, so pedestrian tunnels cannot
    # cut through the two road tubes. At-grade openings alone puncture the city.
    for spec in TUNNELS:
        spec=spec.copy()
        if spec['id'] in chains:
            points=[]
            for way,reverse in chains[spec['id']]:
                section=road_lookup[way]['points'][::(-1 if reverse else 1)]
                if points and np.linalg.norm(np.array(points[-1])-section[0])>.01:raise ValueError('Disconnected tunnel approach')
                points.extend(section if not points else section[1:])
            spec['points']=points
            # Independent approach lengths keep the actual tunnel portal level
            # even when the western curve is much longer than the eastern ramp.
            original=LineString(points)
            spec['approaches']=[original.project(Point(424.255,238.157) if spec['id'].endswith('polnoc') else Point(419.785,258.069)),
                                original.length-original.project(Point(512.131,252.767) if spec['id'].endswith('polnoc') else Point(498.112,271.898))]
        line=LineString(spec['points']);r=spec['approach'];L=line.length
        left,right=spec.get('approaches',[r,r])
        distances=sorted(set([0.,2.,left,L-right,L-2,L,*[line.project(Point(p)) for p in spec['points'][1:-1]]]))
        xy=[list(line.interpolate(d).coords[0]) for d in distances]
        ys=[GROUND-spec['depth']*min(1,max(0,(d-2)/(left-2)),max(0,(L-d-2)/(right-2))) for d in distances]
        p=route(xy,ys,spec['width'],id=spec['id'],site=spec['id'],kind=spec['kind'],clear=spec['clear'],access=True,internal=False)
        cut_start=len(cuts)
        all_paths.append(p);portals.append(p['geom'].buffer(.2))
        cuts.extend(Point(q).buffer(p['width']/2,quad_segs=4) for q in [xy[0],xy[-1]])
        for a,b,y0,y1 in zip(xy,xy[1:],ys,ys[1:]):
            seg=LineString([a,b]);h=spec['clear']+.35
            if min(y0,y1)>=GROUND-h:cuts.append(seg.buffer(p['width']/2+.5,cap_style='round',quad_segs=4).intersection(p['geom']))
            elif max(y0,y1)>GROUND-h:
                t=(GROUND-h-y0)/(y1-y0)
                cuts.append((substring(seg,0,t,normalized=True) if y0>y1 else substring(seg,t,1,normalized=True)).buffer(p['width']/2+.5,cap_style='round',quad_segs=4).intersection(p['geom']))
        p['open']=merged(cuts[cut_start:])
        for q in sample_route(p,12)[1:-1]:
            lights.append(dict(site=spec['id'],point=[q[0],q[1]+spec['clear']-.3,q[2]],color=[1.,.85,.65],range=14,energy=1.7))
        for q in [xy[0],xy[-1]]:labels.append(dict(site=spec['id'],point=[q[0],GROUND+3,q[1]],text=spec['name'],size=26,color=[.7,1.,.8]))
        connections=[]
        if spec['id'] in chains:
            before,after=(16237805,16237794) if spec['id'].endswith('polnoc') else (952995213,327636497)
            first=road_lookup[before]['points'][::-1] if spec['id'].endswith('polnoc') else road_lookup[before]['points']
            last=road_lookup[after]['points'][::-1] if spec['id'].endswith('polnoc') else road_lookup[after]['points']
            connections=[dict(id='street-to-street',kind='road',route=sample_route(route(first,[GROUND]*len(first),p['width']))[:-1]+sample_route(p)+sample_route(route(last,[GROUND]*len(last),p['width']))[1:])]
        sites.append(dict(id=spec['id'],name=spec['name'],kind=spec['kind'],position=sample_route(p)[len(sample_route(p))//2],levels=[-1],entrances=[dict(id='through',kind=spec['kind'],route=sample_route(p),point=[xy[0][0],GROUND,xy[0][1]])],connections=connections,anchors=[dict(id=spec['id']+'/center',kind='tunnel',point=[*sample_route(p)[len(sample_route(p))//2]])],source='https://bip.zdium.wroc.pl/artykul/utrzymanie-i-konserwacja-wyposazenia-przejsc-podziemnych-i-tuneli-pieszo-rowerowych-na-terenie-miasta-wroclawia-z-podzialem-na-czesci',approximation='OSM alignment, authored depth/approaches; Olawskie lowered to separate vehicle and pedestrian routes.'))
    # Public passages can enter a parking's ground vestibule (Winogronowe).
    # Puncture that room's inner wall/floor as well as the building facade.
    for h in halls:
        for p in all_paths:
            if not p['access'] or p['site']==h['site'] or not h['geom'].intersects(p['geom']):continue
            shared=h['geom'].intersection(p['geom'])
            q=shared.representative_point();yp=float(height(p,[[q.x,q.y]])[0])
            if yp<=h['y']+CLEAR and yp+p['clear']>=h['y']:
                h['open']=merged([h['open'],p['geom'].buffer(.1)])
                if min(p['ys'])<h['y']<=max(p['ys'])+.01:
                    h['floor']=h['floor'].difference(p['geom'])
    path_index=Spatial();hall_index=Spatial();prop_index=Spatial();cut_index=Spatial();portal_index=Spatial()
    for p in all_paths:path_index.add(p['geom'],path=p)
    for h in halls:hall_index.add(h['geom'],hall=h)
    for d in props:prop_index.add(d['geom'],prop=d)
    for g in cuts:cut_index.add(g)
    for g in portals:portal_index.add(g)
    for idx in [path_index,hall_index,prop_index,cut_index,portal_index]:idx.finish()
    serial=dict(version=1,datum=GROUND,sites=sites,lights=lights,labels=labels,counts=dict(parking_sites=len(SITES),tunnels=len(TUNNELS),levels=len(halls),entrances=sum(len(s['entrances']) for s in sites),parking_bays=sum(s.get('parking_bays',0) for s in sites),lights=len(lights)),source_snapshot='OpenStreetMap / Geofabrik 2026-10-17',checked='2026-10-19')
    (root/'data/processed/interiors.json').write_text(json.dumps(serial,ensure_ascii=False,separators=(',',':')))
    print('Interiors:',serial['counts'],flush=True)
    return dict(paths=path_index,halls=hall_index,props=prop_index,cuts=cut_index,portals=portal_index)

def surface_cut(data,rect):return merged([g for g,_ in data['cuts'].query(rect)])
def portal_cut(data,rect):return merged([g for g,_ in data['portals'].query(rect)])

def ceiling(mesh,g,y,variant=6,fn=None,collision=True):
    # Reuse Mesh's triangulation and invert the ceiling's normal explicitly.
    if g.is_empty:return
    from build_clean_city import Mesh
    temp=Mesh(mesh.c);temp.flat(g,y,7,variant,False,fn)
    if temp.v:
        vertices=np.concatenate(temp.v).reshape(-1,3,3)+mesh.c
        mesh.triangles(vertices[:,::-1],7,variant,collision)

def slab(mesh,g,rect,top,thickness=SLAB,variant=5):
    """Closed concrete volume; keep real opening rims but never tile seam walls."""
    bottom=(lambda xy:top(xy)-thickness) if callable(top) else top-thickness
    clip=g.intersection(rect)
    mesh.flat(clip,0 if callable(top) else top,7,variant,fn=top if callable(top) else None)
    ceiling(mesh,clip,0 if callable(bottom) else bottom,fn=bottom if callable(bottom) else None)
    mesh.walls(g,rect,bottom,top,7,6)

def solid_wall(mesh,g,rect,bottom,top,variant=6):
    clip=g.intersection(rect)
    mesh.walls(g,rect,bottom,top,7,variant)
    mesh.flat(clip,0 if callable(top) else top,7,variant,fn=top if callable(top) else None)
    ceiling(mesh,clip,0 if callable(bottom) else bottom,variant,fn=bottom if callable(bottom) else None)

def build(mesh,rect,data):
    for _,d in data['halls'].query(rect):
        h=d['hall'];y=h['y'];g=h['geom']
        slab(mesh,h['floor'],rect,y)
        levels=next(spec['levels'] for spec in SITES if spec['id']==h['site'])
        above=[level for level in levels if h['level']<level<=h['level']+1]
        ceiling_y=level_y(min(above))-SLAB if above else y+CLEAR
        if not above:slab(mesh,h.get('lid',h['floor']),rect,ceiling_y+SLAB,variant=6)
        ring=g.buffer(.25,join_style='mitre').difference(g).difference(h['open'])
        solid_wall(mesh,ring,rect,y-SLAB,ceiling_y)
    for _,d in data['paths'].query(rect):
        p=d['path'];g=p['geom'];fn=lambda xy,p=p:height(p,xy)
        # Original centreline vertices and short segments retain exact grades.
        for panel in p['panels']:
            # Match the adjoining asphalt across the level part of each turn.
            street=p['kind']=='road'
            if p.get('sky') in sky.GATES:
                street=p['line'].project(panel.representative_point())<sky.PROFILE[p['sky']][2]
            mesh.flat(s.segmentize(panel.intersection(rect),1.5),0,7,14 if street else 5,fn=fn)
            ceiling(mesh,s.segmentize(panel.intersection(rect),1.5),0,fn=lambda xy:fn(xy)-RAMP_SLAB)
        mesh.walls(s.segmentize(g,1.5),rect,lambda xy:fn(xy)-RAMP_SLAB,fn,7,6)
        # Include the OUTSIDE of thick guards: a centreline-only test misses a
        # residual semicircular end cap which can barricade the street join.
        ends=merged([Point(p['points'][0]).buffer(p['width']/2+.65),Point(p['points'][-1]).buffer(p['width']/2+.65)])
        if 'sky' in p:
            sky.detailing(mesh,rect,p,fn,GROUND,solid_wall,slab,ceiling)
        if p['internal']:
            # Solid parapets at an internal floor opening, no wall across landings.
            ring=g.buffer(.20,join_style='mitre').difference(g).difference(ends)
            solid_wall(mesh,s.segmentize(ring,1.5),rect,lambda xy:fn(xy)-RAMP_SLAB,lambda xy:fn(xy)+1.05,7)
        elif p['site']!=sky.SITE:
            # Entry ramp joins the room without an intervening corridor wall.
            hall_space=merged([hg for hg,hd in data['halls'].query(g) if hd['hall']['site']==p['site']])
            open_cut=p['open']
            top=lambda xy:np.maximum(fn(xy),GROUND)+1.05
            ring=g.buffer(.28,join_style='mitre').difference(g).difference(ends)
            if p['site']!='wroclaw-glowny':
                ring=ring.difference(hall_space)
            # At the station the parking deck lies below the entire forecourt.
            # Continue both retaining walls to the flat underground landing.
            # Height follows this corridor's own open section, not other cuts.
            walltop=lambda xy:np.where(s.covers(open_cut.buffer(.3),s.points(xy)),top(xy),fn(xy)+p['clear']+SLAB)
            solid_wall(mesh,s.segmentize(ring,1.5),rect,lambda xy:fn(xy)-RAMP_SLAB,walltop)
            # Close only the covered part. Open approach has retaining walls.
            # The opening is rounded to a millimetre by merged(). On a sloping
            # portal a tiny leftover strip would create a full-height floating
            # slab edge. Absorb that tolerance along the outside of the cut.
            opening=p['open'].buffer(.003) if p['site']=='wroclaw-glowny' else p['open']
            cover=g.difference(opening)
            covered=cover.intersection(rect)
            for panel in p['panels']:
                roof=panel.intersection(cover)
                slab(mesh,s.segmentize(roof,1.5),rect,lambda xy:fn(xy)+p['clear']+SLAB,variant=6)
            for q in sample_route(p,14)[1:-1]:
                lamp=box(q[0]-.8,q[2]-.12,q[0]+.8,q[2]+.12)
                if covered.covers(lamp):ceiling(mesh,lamp,q[1]+p['clear']-.04,8,collision=False)
        # Flush edge/centre markings, no physical speed bumps.
        if p['kind'] in ['car','road']:
            segments=[p['line']] if p['kind']=='car' else [substring(p['line'],d,min(d+3,p['line'].length)) for d in np.arange(0,p['line'].length,9)]
            for segment in segments:
                stripe=segment.buffer(.06,cap_style='flat').intersection(rect)
                mesh.flat(s.segmentize(stripe,1.5),0,7,9 if p['kind']=='car' else 3,False,fn=lambda xy:fn(xy)+.012)
        else:
            for distance in np.arange(1,p['line'].length,.65):
                a=np.array(p['line'].interpolate(distance).coords[0]);b=np.array(p['line'].interpolate(min(p['line'].length,distance+.1)).coords[0]);v=b-a
                if np.linalg.norm(v)<1e-5:continue
                n=np.array([-v[1],v[0]])/np.linalg.norm(v)*(p['width']/2-.2)
                if abs(height(p,[a])[0]-GROUND)>.1 and abs(height(p,[a])[0]-(GROUND-next((t['depth'] for t in TUNNELS if t['id']==p['id']),5.2)))>.1:
                    stripe=LineString([a-n,a+n]).buffer(.035,cap_style='flat').intersection(rect)
                    mesh.flat(stripe,0,7,3,False,fn=lambda xy:fn(xy)+.012)
    for g,d in data['props'].query(rect):
        p=d['prop'];kind=p['kind'];clip=g.intersection(rect)
        if kind=='paint':mesh.flat(clip,p['y'],7,p['variant'],False)
        elif kind=='lamp':ceiling(mesh,clip,p['y'],8,collision=False)
        elif kind=='room':
            ring=g.buffer(.16,join_style='mitre').difference(g)
            solid_wall(mesh,ring.difference(p['door']),rect,p['y'],p['top'],p['variant'])
            solid_wall(mesh,ring.intersection(p['door']),rect,p['y']+2.25,p['top'],p['variant'])
            slab(mesh,g.buffer(.16,join_style='mitre'),rect,p['top']+.2,.2,6)
        else:
            mesh.walls(g,rect,p['y'],p['top'],7,p['variant'])
            mesh.flat(clip,p['top'],7,p['variant'])
