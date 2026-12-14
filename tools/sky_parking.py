"""Sky Tower vehicle accesses. Street locations from OSM in local metres.
The indoor layout, rise and horizontal alignment are gameplay approximations.
"""
import numpy as np
from shapely.geometry import LineString, Polygon

SITE = 'sky-tower'
PODIUM = 167670413
# The public driveway crosses Wielka's access lane. The western ramp in
# the median must pass below the transverse carriageway of Gwiaździsta.
# The two adjacent northern portal nodes are represented by one two-way gate.
ENTRANCES = [
    ('wielka', [[-951.0,1796.8],[-927.6,1741.6]], -1),
    ('gwiazdzista', [[-1045.,1714.45],[-913.,1697.88]], -2),
    ('apartamenty', [[-940.7,1645.1],[-842.3,1714.9]], 3),
]
LINK = [[-909.,1734.],[-859.,1748.]]
# (first slope, end of slope, gate, start of covered section, width)
PROFILE = {
    'wielka': (14.,55.,10.4,11.,9.2),
    'gwiazdzista': (4.,81.,2.4,42.,7.6),
    'apartamenty': (13.,111.,8.1,8.7,9.2),
    'link': (4.,48.,None,None,8.6),
}
GATES = {
    'wielka': ('−1','GALERIA','WIELKA', [.35,.82,1.]),
    'gwiazdzista': ('−2','BIURA','RONDO HAVLA', [1.,.73,.27]),
    'apartamenty': ('+3','APARTAMENTY','GWIAŹDZISTA', [.36,1.,.69]),
}


def profile(key, line, y0, y1):
    """Parabolic transitions avoid a hard break in slope at either end."""
    start, finish, gate, roof, width = PROFILE[key]
    ease = 6.
    length = finish-start
    stations = {0., line.length, *np.linspace(start,start+ease,5),
                *np.linspace(finish-ease,finish,5)}
    if gate is not None:
        stations.update([roof,gate])
    def rise(d):
        t = min(length, max(0., d-start))
        if t < ease:
            return t*t/(2*ease)
        if t > length-ease:
            return length-ease-(length-t)**2/(2*ease)
        return t-ease/2
    pts = [list(line.interpolate(d).coords[0]) for d in sorted(stations)]
    heights = [y0+(y1-y0)*rise(d)/(length-ease) for d in sorted(stations)]
    return pts, heights, width


def axis(p):
    a,b = np.array(p['points'])[[0,-1]]
    forward = (b-a)/np.linalg.norm(b-a)
    return a,forward,np.array([-forward[1],forward[0]])


def band(p, begin, end, left, right):
    a,d,n = axis(p)
    return Polygon([a+d*x+n*y for x,y in
                    [(begin,left),(begin,right),(end,right),(end,left)]])


def prepare_path(p, key, cuts, portals, labels):
    p['sky'] = key
    start,_,gate,roof,width = PROFILE[key]
    if gate is None:
        return
    # Keep the road level through the turn. Cut the surface only up to the
    # tunnel mouth, never the driving surface of the crossing street above.
    a,d,n = axis(p)
    p['open'] = p['geom'].intersection(band(p,-8,roof,-8,8))
    # For the two facade gates the grade begins inside the building.
    cuts.append(p['geom'].intersection(band(p,-8,max(roof,start+2),-8,8)))
    if key!='gwiazdzista':
        portals.append(p['geom'].buffer(.28))
    level, destination, exit_street, color = GATES[key]
    def label(distance, offset, y, text, facing, scale, tint):
        x,z = a+d*distance+n*offset
        labels.append(dict(site=SITE,point=[x,y,z],text=text,size=80,
                           scale=scale,normal=(facing*d).tolist(),color=tint))
    label(gate-.43,0,8.99,'P  '+level+'    •    '+destination,-1,.0087,color)
    # At the hall end, the sign faces cars returning to the street.
    label(p['line'].length-2.67,0,p['ys'][-1]+3.64,'↑   WYJAZD    •    '+exit_street,1,.0068,[.92,.98,1.])
    label(p['line'].length-3.39,0,p['ys'][-1]+3.64,'P  '+level+'    •    '+destination,-1,.0066,color)
    if key!='gwiazdzista':
        label(gate-.43,0,10.22,'S K Y   T O W E R',-1,.0066,[.94,.97,1.])
    # Small roadside blades are visible when driving parallel to the facade.
    for sign in (-1,1):
        x,z = a+d*(gate-.85)+n*(width/2+.39+sign*.146)
        labels.append(dict(site=SITE,point=[x,7.42,z],text='P\n'+level,size=80,
                           scale=.0069,normal=(sign*n).tolist(),color=color))


def curve(points, count=18):
    a,b,c,d = np.asarray(points,dtype=float)
    return [((1-t)**3*a+3*(1-t)**2*t*b+3*(1-t)*t*t*c+t**3*d).tolist()
            for t in np.linspace(0,1,count)]


def connectors():
    """Swept turns between the three straight runs below ground."""
    near = curve([ENTRANCES[0][1][-1],[-923.8,1732.6],[-919,1731.2],LINK[0]])
    far = curve([LINK[1],[-837,1754.16],[-822,1686.46],ENTRANCES[1][1][-1]],46)
    return LineString(near),LineString(far)


def detailing(mesh, rect, p, fn, ground, solid_wall, slab, ceiling):
    key = p['sky']
    _,_,gate,roof,width = PROFILE[key]
    half = width/2
    a,d,n = axis(p)
    length = p['line'].length
    def block(lo,hi,u,v,bottom,top,material):
        solid_wall(mesh,band(p,lo,hi,u,v),rect,bottom,top,material)
    def paint(g,material):
        mesh.flat(g.intersection(rect),0,7,material,False,fn=lambda xy:fn(xy)+.019)
    if gate is not None:
        # Framed entry with a dark lintel, illuminated trim and a projecting P.
        block(gate-.38,gate+.38,-half-.48,half+.48,ground+4.08,ground+5.43,10)
        if key!='gwiazdzista':
            # Wrap the canopy back into the opening, including its side faces.
            block(gate-.38,gate+3.1,-half-.48,half+.48,ground+5.43,ground+6.59,14)
            block(gate-.4,gate-.38,-half-.48,half+.48,ground+5.40,ground+5.46,9)
            for side in (-1,1):
                u,v=sorted([side*half,side*(half+.38)])
                block(gate+.39,gate+3.1,u,v,ground,ground+5.43,10)
        landing=p['ys'][-1]
        block(length-3.34,length-2.72,-half,half,landing+3.28,landing+4.04,10)
        block(length-3.36,length-2.70,-half,half,landing+3.28,landing+3.33,8)
        block(gate-.405,gate+.405,-half-.48,half+.48,ground+4.08,ground+4.15,8)
        block(gate-1.42,gate-.28,half+.26,half+.52,ground+2.35,ground+4.03,10)
        # Outer walls stop at the flat landing, separate from the facade.
        for side in (-1,1):
            u,v = sorted([side*half,side*(half+.38)])
            block(gate-.37,gate+.39,u,v,ground-.04,ground+4.11,10)
            block(gate-.41,gate+.41,u-.03,v+.03,ground,ground+1.23,7)
            if roof>gate+1:
                guard=band(p,gate+.4,roof,u,v)
                solid_wall(mesh,guard.segmentize(1.5),rect,lambda xy:fn(xy)-.32,ground+.91,6)
            # Shallow light strips in the ramp, recessed above bumper height.
            wall = band(p,roof,length-3,u,v).segmentize(1.5)
            solid_wall(mesh,wall,rect,lambda xy:fn(xy)-.32,lambda xy:fn(xy)+4.40,6)
            edge = side*(half-.035)
            stripe=band(p,roof+.1,length-3,edge-.025,edge+.025).segmentize(1.5)
            solid_wall_visual(mesh,stripe,rect,fn,9 if key=='gwiazdzista' else 10)
        cover = band(p,roof,length-3,-half,half).segmentize(1.5)
        slab(mesh,cover,rect,lambda xy:fn(xy)+4.40,variant=6)
        for t in np.arange(roof+2,length-3,8):
            light=band(p,t-.13,t+.13,-2.83,2.83).intersection(rect)
            ceiling(mesh,light,0,8,fn=lambda xy:fn(xy)+4.01,collision=False)
    # Centre rule, edge paint and right-hand arrows. Paint never adds collision.
    for side in (-1,1):
        offset = side*(half-.35)
        paint(band(p,2,length-2,offset-.072,offset+.072).segmentize(1.0),3)
        for t in np.arange(6,length-2.5,15):
            arrow = [(2,0),(.25,.87),(.45,.24),(-1.72,.24),(-1.72,-.24),(.45,-.24),(.25,-.87)]
            paint(Polygon([a+d*t+side*(d*x+n*(half*.48+y)) for x,y in arrow]),3)


def solid_wall_visual(mesh,g,rect,fn,variant):
    # The band shares the tile draw call. It does not narrow the clear lane.
    boundary = g.boundary.intersection(rect)
    for line in getattr(boundary,'geoms',[boundary]):
        if line.is_empty or line.geom_type!='LineString':
            continue
        coords=np.array(line.coords)
        for a,b in zip(coords,coords[1:]):
            y,z=fn(np.array([a,b]))+1.27
            v0=[a[0],y,a[1]];v1=[a[0],y+.23,a[1]]
            v2=[b[0],z+.23,b[1]];v3=[b[0],z,b[1]]
            mesh.triangles([[v0,v1,v2],[v0,v2,v3]],7,variant,False)
