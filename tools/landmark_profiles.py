"""Non-colliding roof profiles in local OSM metres. Y is height above the plaza.
Footprints and ridges follow local clean-features building:part records.
Eaves, ornaments, lanterns and missing height values are artistic estimates.
"""
from math import cos, sin, pi

# Material codes used by landmark.gdshader, stored as negative UV2.x.
BRICK, WINDOW, BELLS, TILE, COPPER, STONE, CLOCK, METAL, DORMER, PORTAL = range(1,11)


def skyline(osm, footprint, height):
    faces=[]
    def quad(a,b,c,d,material):
        faces.append([material,*[round(v,3) for p in (a,b,c,d) for v in p]])

    def frame(x,z,angle):
        u,v=cos(angle),sin(angle)
        return lambda i,j,h:(x+i*u-j*v,h+4.24,z+i*v+j*u)

    def tier(at,w,d,lo,hi,material,scale=1.0,cap=False):
        ring=[(-w/2,-d/2),(w/2,-d/2),(w/2,d/2),(-w/2,d/2)]
        base=[at(i,j,lo) for i,j in ring]
        top=[at(i*scale,j*scale,hi) for i,j in ring]
        for k in range(4):
            quad(base[k-1],top[k-1],top[k],base[k],material)
        if cap:quad(*top,material)

    def spire(at,r,profile,sides=8):
        for (lo,r0),(hi,r1) in zip(profile,profile[1:]):
            def point(k,rad,h):
                a=(k+.5)*2*pi/sides
                return at(cos(a)*r*rad,sin(a)*r*rad,h)
            for k in range(sides):
                quad(point(k-1,r0,lo),point(k-1,r1,hi),point(k,r1,hi),point(k,r0,lo),COPPER)

    def tower(x,z,angle,size,base,top,peak,clock=False,bulb=False):
        at=frame(x,z,angle)
        middle=top-size*1.35
        tier(at,size,size,base,middle,WINDOW)
        tier(at,size+.42,size+.42,middle-.6,middle,STONE)
        tier(at,size,size,middle,top,CLOCK if clock else BELLS)
        tier(at,size+.8,size+.8,top,top+.75,STONE,cap=True)
        if peak<=top+1:return
        if bulb:
            profile=[(0,1.1),(.12,.72),(.32,.68),(.42,.94),(.53,.98),(.64,.55),(.8,.3),(1,.015)]
        else:
            profile=[(0,1.1),(.13,.78),(.18,.84),(.23,.71),(.8,.16),(1,.01)]
            for a in [-1,1]:
                for b in [-1,1]:
                    at_corner=frame(*[at(a*size*.43,b*size*.43,0)[i] for i in [0,2]],angle)
                    tier(at_corner,size*.2,size*.2,top+.75,top+size*.83,COPPER,.02)
        spire(at,size*.5,[(top+.75+(peak-top-.75)*fraction,radius) for fraction,radius in profile])

    def nave(x,z,angle,length,width,base,eaves,ridge,roof=TILE):
        at=frame(x,z,angle)
        a,b=length/2,width/2
        if base<eaves:
            for side in (-1,1):
                for i in range(round(length/6)):
                    l=side*(i*length/round(length/6)-a)
                    r=side*((i+1)*length/round(length/6)-a)
                    quad(at(l,-side*b,base),at(l,-side*b,eaves),at(r,-side*b,eaves),at(r,-side*b,base),WINDOW)
        for side in [-1,1]:
            quad(at(-side*a,side*b,eaves),at(-side*a,0,ridge),at(side*a,0,ridge),at(side*a,side*b,eaves),roof)
            quad(at(side*a,-side*b,base),at(side*a,-side*b,eaves),at(side*a,side*b,eaves),at(side*a,side*b,base),WINDOW)
            quad(at(side*a,-side*b,eaves),at(side*a,0,ridge),at(side*a,0,ridge),at(side*a,side*b,eaves),BRICK)

    def entrance(x,z,angle,width):
        at=frame(x,z,angle)
        a=width*.5
        quad(at(-a,0,0),at(-a,0,width*1.65),at(a,0,width*1.65),at(a,0,0),PORTAL)
        for side in (-1,1):
            col_x,_,col_z=at(side*a,0,0)
            jamb=frame(col_x,col_z,angle)
            tier(jamb,.48,.6,0,width*1.55,STONE)
            tier(jamb,.72,.83,width*1.55,width*1.63,STONE)
            tier(jamb,.68,.78,width*1.63,width*1.95,COPPER,.04)
        tier(at,width+.6,.75,width*1.64,width*1.95,BRICK,.01)

    if osm==483710219:  # Cathedral. Parts 387895577, 483710218, 388037477.
        entrance(986.1,-442.8,-1.80,5.1)
        nave(1023,-451,-.225,67,13,15.9,24.2,35.2)
        tower(990,-452,-.23,9.7,15.9,66,98)
        tower(993,-435,-.23,9.7,15.9,66,98)
        for x,z in [(1060,-450),(1057,-467)]:
            tower(x,z,-.23,6,15.9,33,42.7,bulb=True)
    elif osm==101217199:  # Holy Cross, intersecting ridges and asymmetric towers
        entrance(854.5,-520.12,-3.04,3.8)
        nave(855,-538,.077,58,12,15.8,24.4,40.61)
        nave(857,-541,1.66,33,11.3,15.8,24.4,40.61)
        tower(847.3,-526.9,.10,6.6,15.8,47,79)
        tower(850,-552,.10,6.6,15.8,45,51)
    elif osm==368635824:
        nave(-111.8,-179.7,.174,67,13,15.8,25,40)
        tower(-142.8,-167.2,.2,13.8,15.8,64.2,91,clock=True,bulb=True)
    elif osm==369149647:
        entrance(181.48,50.55,-1.335,6.1)
        nave(212,59,.264,63,12,15.8,24,36)
        for x,z in [(188,42),(183,60)]:
            tower(x,z,.264,11,15.8,51,51)
        tier(frame(185.5,51,.264),2.2,10,44,45.6,STONE,cap=True)
    elif osm==101205863:
        nave(655,-507,.493,65,24,45.4,46,55)
        tower(618,-516,.493,10,44,61,65)
    elif osm==368641380:
        nave(-78,390,.277,67,19,1.9,22,36)
    elif osm==859819576:
        nave(5.7,43.4,.411,48,15,15.8,18,28.5)
        tower(-10.8,32.4,.32,7.6,15.8,39,62,clock=True,bulb=True)
    elif osm==101131393:
        # Gabled dormers over the market-facing facade.
        for along in [-29,-17,0,17,29]:
            at=frame(-41,-26,-1.171)
            x,_,z=at(along,-6.8,0)
            tier(frame(x,z,.40),4.6,4.0,10,14.4,DORMER)
            tier(frame(x,z,.40),4.8,4.4,14.4,17.4,TILE,.02)
            for offset in [-1.97,1.97]:
                ax,_,az=at(along+offset,-8.6,0)
                tier(frame(ax,az,.40),.35,.35,10,15.2,STONE)
                tier(frame(ax,az,.40),.42,.42,15.2,16.3,COPPER,.04)
    elif osm in (101207356,101192301):
        # The two dorms have hexagonal plans and prominent sloping white caps.
        x,z=footprint.centroid.coords[0]
        at=frame(x,z,.70)
        # Use the actual asymmetric plan to avoid a floating cap or a square ledge.
        border=list(footprint.exterior.coords)
        def cap(pt):
            dx,dz=pt[0]-x,pt[1]-z
            return (x+dx*.38,height+9.2,z+dz*.38)
        for a,b in zip(border,border[1:]):
            quad((a[0],height+1.1,a[1]),cap(a),cap(b),(b[0],height+1.1,b[1]),METAL)
            quad(cap(a),(x,height+9.2,z),(x,height+9.2,z),cap(b),METAL)
        for i in [-2,1.5,3]:
            tx,_,tz=at(i,1,0)
            tier(frame(tx,tz,.70),.18,.18,height+4.9,height+10+i,METAL)
    elif osm==478906825:
        at=frame(3090.9,527.1,.51)
        for i in [-8,-5.5,-2,2,5.5,8]:
            for j in [-2.9,2.9]:
                tx,_,tz=at(i,j,0)
                column=frame(tx,tz,.51)
                tier(column,.82,.82,1.96,6.9,STONE,.9)
                tier(column,1,1,6.5,6.9,STONE)
        tier(at,19.5,8.5,6.7,7.7,STONE,cap=True)
        tier(at,20,8.9,7.7,7.95,COPPER,cap=True)
    return {'skyline':faces} if faces else {}
