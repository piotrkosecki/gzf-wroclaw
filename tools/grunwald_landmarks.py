"""Grunwaldzki balcony ribbons and the three existing interchange roofs."""
from math import atan2
from west_landmarks import Model, IVY, GLASS, BLACK, RIM, LIMESTONE, BRASS
BALCONY, STATION, CROWN = 33, 34, 35


def manhattan(footprint):
    rect=list(footprint.minimum_rotated_rectangle.exterior.coords)
    edges=[(b[0]-a[0], b[1]-a[1]) for a,b in zip(rect,rect[1:])]
    dx,dz=max(edges,key=lambda v:v[0]*v[0]+v[1]*v[1])
    length=(dx**2+dz**2)**.5
    width=footprint.minimum_rotated_rectangle.area/length
    m=Model(*footprint.centroid.coords[0],atan2(dz,dx))
    m.box((0,48.48,0),(11.3,3.2,9.3),CROWN)
    m.box((0,50.19,0),(11.6,.25,9.6),RIM)
    for sign in (-1,1):
        for i in range(4):
            x=(i/3-.5)*length
            m.box((x,25.58,sign*(width/2+.18)),(.29,43.32,.56),BALCONY)
        # Alternating pairs of loggias. Each ribbon wraps behind its neighbour.
        for floor in range(15):
            h=4+floor*43/15
            for i in range(3 if floor%2==0 else 2):
                x=(i-1+.5*(floor%2))*length/3
                def point(k,y):
                    return (x+[-3.13,-2.86,-2.36,2.36,2.86,3.13][k], y,
                            sign*(width/2+[0,.61,.8,.8,.61,0][k]))
                for k in range(5):
                    m.panel([point(k,h),point(k,h+.94),point(k+1,h+.94),point(k+1,h)],BALCONY)
    return m.faces


def interchange(footprint,osm):
    # Base city tiles contain the thin roof slabs at 4.07–4.30 m.
    m=Model(*footprint.centroid.coords[0],-.405)
    ring=list(footprint.exterior.coords)
    for a,b in zip(ring,ring[1:]):
        def p(q,y):
            return q[0],4.24+y,q[1]
        for y in (4.018,4.35):
            pts=[p(a,y),p(m.origin[[0,2]],y),p(m.origin[[0,2]],y),p(b,y)]
            m.faces.append([STATION,*[round(float(v),3) for pt in pts for v in pt]])
        m.faces.append([RIM,*[round(float(v),3) for pt in
                              (p(a,4.018),p(a,4.35),p(b,4.35),p(b,4.018)) for v in pt]])
    count=7 if osm==310691966 else 5
    for i in range(count):
        x=(i-count//2)*9.4
        m.box((x,2.025,0),(.49,4.05,.49),IVY if i%2 else RIM)
        m.box((x,3.85,0),(.45,.28,7.53),RIM)
        if i%2:
            m.box((x+1.84,.58,0),(3.25,.25,.68),LIMESTONE)
            m.box((x+1.84,1.66,-.48),(3.62,3.21,.13),GLASS)
            m.box((x+1.84,3.23,0),(3.8,.57,.45),BLACK)
    if osm==310691966:
        for x in (-17.5,17.5):
            m.box((x,1.38,0),(.83,2.76,.81),BRASS)
    return m.faces
