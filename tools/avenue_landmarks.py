"""Street-facing details along Piłsudskiego and the old Renoma department store.
Coordinates and massing from OSM. Profiles, ornament and glazing are estimates.
"""
from math import cos, sin, tau
import shapely as s
from shapely.geometry import Polygon
from west_landmarks import Model, IRON, RIM, LIMESTONE, BRASS, RED, BLACK, AWNING
OCHRE, TRIM, DOOR, LANCET, RIBBON, STONE, PANE, COPPER, HOTEL, SLATE, LAMP = range(36,47)


def panel(m, x, z, width, lo, hi, mat):
    a, b = x-width/2, x+width/2
    m.panel([(a,lo,z),(a,hi,z),(b,hi,z),(b,lo,z)],mat)


def station():
    m = Model(310.84,1207,.21)
    # Front projection with three entrance portals and lancets on the piano nobile.
    m.box((0,6.8,3.16),(13.1,13.6,6.95),OCHRE)
    for x in (-4.2,0,4.2):
        panel(m,x,-.36,3.84,.01,5.63,DOOR)
        panel(m,x,-.36,3.66,6.05,11.86,LANCET)
    for x in (-6.35,-2.1,2.1,6.35):
        m.box((x,5.88,-.43),(.52,11.76,.62),TRIM)
        for y in (.39,5.83,11.7):
            m.box((x,y,-.43),(.79,.42,.81),TRIM)
    for y,thickness in ((5.83,.32),(11.74,.34),(13.43,.34)):
        m.box((0,y,3.02),(13.65,thickness,7.53),TRIM)
    for x in range(-10,11):
        m.box((x*.619,12.77,-.49),(.31,1.08,.32),TRIM)
    # Raised hall behind the sign, narrow flanking towers and crenellations.
    m.box((0,11.75,11.96),(16.12,11.9,12.25),OCHRE)
    m.box((0,8.48,20.1),(25.3,6.9,16.3),OCHRE)
    for y in (14.32,16.95,17.65):
        m.box((0,y,11.96),(16.7,.3,12.75),TRIM)
    for x in range(-8,9):
        m.box((x,18,5.96),(.59,.78,.62),OCHRE)
        m.box((x,16.27,5.77),(.28,1.12,.34),TRIM)
    for sign in (-1,1):
        for x,z,h,r in [(14.1,11.74,21.2,1.73),(90.3,27,15.2,3.03)]:
            x *= sign
            for y,depth,radius,mat in [(h/2,h,r,OCHRE),(h-.94,.42,r+.23,TRIM),
                                      (h,.36,r+.4,TRIM),(h-3.63,.32,r+.15,TRIM),(6,.35,r+.07,TRIM)]:
                m.cylinder((x,y,z),1,depth,radius,mat,8,cap=y==h)
            for i in range(8):
                a = tau*i/8
                dx,dz = r*cos(a),r*sin(a)
                m.box((x+dx,h+.35,z+dz),(.65,.94,.65),OCHRE)
                m.box((x+dx,h-2.14,z+dz),(.34,2.5,.34),TRIM)
        # Recessed arcades along the apron and the two side entrances.
        for center,width,front,h,depth,count in [(39,49,29.3,10.96,15,12),(74.3,21.1,14.4,11.1,30,6),
                                                 (74.3,9.12,8.78,13.15,6,2),(84.3,9.26,27.8,14.9,18,3)]:
            x = sign*center
            m.box((x,(h+5.6)/2,front+depth/2),(width,h-5.6,depth),OCHRE)
            for y in (5.84,h-.88,h):
                m.box((x,y,front+depth/2),(width+.4,.24,depth+.65),TRIM)
            for i in range(count):
                xx = x+width*((i+.5)/count-.5)
                panel(m,xx,front-.05,width/count*.84,6.13,h-1.11,LANCET)
                if center==39 or front<10:
                    panel(m,xx,front-.12,width/count*.98,0,5.66,DOOR)
        m.box((sign*39,5.22,28.24),(47,.22,3.5),IRON)
        for i in range(10):
            m.box((sign*(18+4.8*i),2.58,26.75),(.16,5.16,.16),IRON)
        for x in (8.4,10.9):
            panel(m,sign*x,11.88,2.44,6.38,11.5,LANCET)
        # Low, flat discs on the forecourt lamp posts.
        for x,z in [(17,-7),(30,-10),(45,-8),(57,-6)]:
            m.cylinder((x*sign,3.8,z),1,7.6,.088,IRON,7,False)
            m.cylinder((x*sign,7.62,z),1,.21,.76,LAMP,10)
            m.cylinder((x*sign,7.78,z),1,.13,.8,RIM,10)
    m.box((0,9.29,47.78),(180.6,7.42,14.96),OCHRE)
    m.box((0,13,47.78),(181.3,.35,15.76),IRON)
    return m.faces


def renoma(outline):
    m = Model(0,0)
    # The upper two levels step back behind the curved ceramic parapet.
    old = outline.intersection(Polygon([(-130,640),(-7,640),(-16,685),(-42,700),(-55,770),(-130,770)]))
    for inset,lo,hi in [(2.8,21.64,25.3),(5.6,25.28,28.3)]:
        roof = old.buffer(-inset-2).buffer(2,quad_segs=4).simplify(.12)
        for a,b in zip(roof.exterior.coords,list(roof.exterior.coords)[1:]):
            m.panel([(a[0],lo,a[1]),(a[0],hi,a[1]),(b[0],hi,b[1]),(b[0],lo,b[1])],RIBBON)
        for tri in s.constrained_delaunay_triangles(roof).geoms:
            a,b,c,_ = tri.exterior.coords
            m.panel([(x,hi,z) for x,z in (a,b,c,c)],IRON)
    for x,z in [(-83+8*i,669) for i in range(8)]+[(-89-2.2*i,674+7.5*i) for i in range(7)]:
        m.box((x,26.84,z),(.096,5.5,.096),RIM)
        m.panel([(x,26.36,z),(x,29.5,z),(x+1.36,29.3,z-.28),(x+1.36,26.16,z-.28)],AWNING)
    # Western entrance canopy, sandstone pier line and metal edge.
    canopy=Model(-100.4,700,-1.288)
    canopy.box((0,4.51,1.6),(21,.28,3.9),IRON)
    canopy.box((0,4.6,3.56),(21,.23,.17),BRASS)
    return m.faces+canopy.faces


def capitol():
    m = Model(-130.21,1007.07,.32)
    m.box((0,8.05,.20),(38.6,16.1,1.35),STONE)
    # Stepped sandstone portal with recessed blue glass curtain and marquee.
    m.box((2.3,9.14,-.38),(19.8,18.28,.97),STONE)
    panel(m,2,-.91,7.3,4.84,15.7,PANE)
    panel(m,2,-.93,11.7,5.08,11.72,PANE)
    panel(m,2,-.92,12,.01,4.24,PANE)
    m.box((2,4.37,-1.03),(12.32,.93,.49),IRON)
    m.box((2,3.71,-1.64),(12.36,.24,1.74),COPPER)
    for x,w in [(-11.54,10.37),(15.49,6.05)]:
        panel(m,x,-.53,w,1.1,13.34,PANE)
        for y in (4.39,10.73):
            m.box((x,y,-.57),(w+.2,.43,.24),STONE)
    m.box((8.3,18.69,23),(17.65,6.42,25),STONE)
    return m.faces


def hotel(x,z,yaw,width,h,grand=False):
    m = Model(x,z,yaw)
    for y in (3.4,h-.55,h):
        m.box((0,y,.27),(width,.24,.63),LIMESTONE)
    m.box((0,3.58,.22),(width*.36,1.03,.86),IRON)
    m.box((0,2.95,1.03),(width*.36,.16,2.45),COPPER)
    for side in (-1,1):
        xx = side*width*.268
        if grand:
            m.box((xx,(h+4)/2,.23),(4.38,h-4,1.63),LIMESTONE)
            for i in range(3):
                panel(m,xx,1.07,3.76,4.27+i*3.65,7.43+i*3.65,HOTEL)
            m.box((xx,h+1,.18),(4.55,2,2.02),SLATE)
        else:
            for i in range(3):
                xx=side*(2.2+i*3.52)
                m.box((xx,6.6,.6),(2.6,.23,1.21),LIMESTONE)
                m.box((xx,7.4,1.15),(2.6,.094,.1),IRON)
                for j in range(8):
                    m.box((xx-1.2+j*.345,7.02,1.13),(.044,.76,.045),IRON)
        for i in range(4):
            xx = side*(2+i*(width-5)/8)
            m.box((xx,h+.72,-2.14),(1.72,1.65,3.04),SLATE)
            m.box((xx,h+1.56,-2.14),(1.94,.18,3.21),IRON)
            panel(m,xx,-.58,1.26,h+.25,h+1.48,HOTEL)
    return m.faces


def detail(osm, outline, eaves):
    if osm==619189200:return station()
    if osm==368932800:return renoma(outline)
    if osm==965881347:return capitol()
    if osm==13386778:return hotel(-105.16,987.2,.322,53.35,eaves)
    if osm==14086260:return hotel(288.32,1123.78,.336,41.36,eaves,True)
    return None
