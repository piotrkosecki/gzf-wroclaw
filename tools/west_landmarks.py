"""Small public sculptures and distinctive rooflines west of the market.
OSM node positions in local metres. Details and cross-sections are estimates.
"""
from math import cos, sin, pi
import numpy as np

LIMESTONE, IRON, OXIDE, RIM, RED, GLASS, BLACK, BRASS, RENDER, AWNING, ARCH, IVY = range(18,30)


class Model:
    def __init__(self, x, z, yaw=0, tilt=0):
        self.x, self.z = x, z
        self.faces, self.solid = [], []
        # X runs along the model, Y is up, Z points out of its front.
        c, s, u, v = cos(yaw), sin(yaw), cos(tilt), sin(tilt)
        self.axes = np.array([[c*u, v, s*u], [-c*v, u, -s*v], [-s, 0, c]])
        self.origin = np.array([x, 4.24, z])

    def panel(self, pts, mat, solid=False):
        if solid:
            self.solid.append(len(self.faces))
        xyz = np.asarray(pts) @ self.axes + self.origin
        self.faces.append([mat, *np.round(xyz, 3).flatten().tolist()])

    def box(self, center, size, mat, angle=0, solid=False):
        c, s = cos(angle), sin(angle)
        axes = np.array([[c,s,0],[-s,c,0],[0,0,1]]) * np.array(size)[:,None] / 2
        for i in range(3):
            a, b, d = np.roll(axes, i, axis=0)
            for sign in (-1, 1):
                p = center + a*sign
                self.panel([p-b-d,p+b-d,p+b+d,p-b+d], mat, solid)

    def cylinder(self, center, axis, length, radius, mat, n=12, cap=True):
        a,b,d = np.roll(np.eye(3), -axis, axis=0)
        left, right = center-a*length/2, center+a*length/2
        for i in range(n):
            u,v = (radius*(cos(t*2*pi/n)*b+sin(t*2*pi/n)*d) for t in (i, i+1))
            self.panel([left+u, right+u, right+v, left+v], mat)
            if cap:
                self.panel([left+v, left, left, left+u], mat)
                self.panel([right+u, right, right, right+v], mat)

    def record(self, osm, zone, radius, style):
        return dict(id=str(osm), zone=zone, style=style, color='#e8dfce',
                    center=[self.x,self.z], radius=radius, base=4.24, eaves=4.24,
                    walls=[], skyline=self.faces, solid=self.solid)


def chair(style):
    m = Model(-215.917, -294.418, -.35)
    for z in (-1.27, 1.27):
        m.box((.77,3.98,z),(9.42,.27,.25),LIMESTONE,1.005,True)
        m.box((-.36,1.99,z),(4.78,.27,.25),LIMESTONE,2.18,True)
        m.box((-.16,3.86,z),(3.36,.25,.26),LIMESTONE,solid=True)
        m.cylinder((-.43,1.98,z),2,.33,.083,RIM)
    for i in range(5):
        m.box((-1.61+.705*i,4.055,0),(.66,.14,3.25),LIMESTONE,solid=True)
    for i in range(3):
        m.box((2.54+.225*i,6.83+.356*i,0),(.18,.346,3.27),LIMESTONE,-.566)
    return m.record(2911712528, 'rynek', 5, style)


def locomotive(style):
    # The rail bed rises about 80 degrees. Wheel centres follow its axis.
    m = Model(-1866.172, -321.485, -.37, 1.39)
    m.box((.35,0,0),(1.2,3.8,3.75),IRON,solid=True)
    for z in (-.77,.77):
        m.box((10.7,-1.69,z),(21.35,.17,.16),RIM,solid=True)
        m.box((10.7,-1.8,z),(21.35,.08,.28),OXIDE)
    for i in range(25):
        m.box((.48+.85*i,-1.92,0),(.21,.17,2.52),OXIDE,solid=i<4)
    m.box((8.5,.04,0),(14.6,.47,2.48),IRON)
    m.box((3.0,1.19,0),(3.9,2.47,2.87),OXIDE,solid=True)
    m.box((3,2.54,0),(4.18,.22,3.14),IRON)
    for z in (-1.45,1.45):
        m.box((3.85,1.62,z),(1.14,1.13,.06),BLACK)
        m.box((2.55,1.62,z),(.88,1.13,.06),GLASS)
        m.box((3.84,1.62,z*1.03),(.067,1.17,.063),RIM)
        m.box((10.38,.36,z),(10.78,.14,.42),IRON)
    m.cylinder((10.15,1.42,0),0,10.8,1.055,OXIDE,18)
    for x in (5.0,6.8,8.5,10.3,12.8,15.46):
        m.cylinder((x,1.42,0),0,.085,1.09,IRON,18,False)
    for x in (7.4,9.43,11.55):
        m.cylinder((x,2.54,0),1,.55,.42,OXIDE)
    m.cylinder((14.56,2.58,0),1,.85,.39,IRON)
    m.cylinder((14.56,3,0),1,.15,.55,RIM)
    m.cylinder((15.59,1.42,0),0,.19,.91,IRON,16)
    m.cylinder((15.77,1.42,0),0,.28,.14,BRASS)
    m.box((15.8,.15,0),(.32,.43,3.07),RED)
    for sign in (-1,1):
        m.cylinder((16.15,.18,sign*1.18),0,.48,.21,IRON)
        m.cylinder((16.43,.18,sign*1.18),0,.11,.375,BLACK)
        m.cylinder((15.86,.68,sign*.91),0,.16,.18,LIMESTONE)
        m.cylinder((10.35,.87,sign*1.05),0,10.85,.068,RIM,8)
        m.box((13.26,1.78,sign*1.25),(4.12,1.68,.105),IRON)
    for i,x in enumerate((4.04,5.91,7.78,9.65,11.52,14.01)):
        r=.87 if i<5 else .58
        y=-1.60+r
        m.cylinder((x,y,0),2,2.04,.193,IRON,8)
        for sign in (-1,1):
            z=sign*1.055
            for radius,material in ((r,RIM),(r-.106,IRON)):
                m.cylinder((x,y,z),2,.16,radius,material,16,False)
            for a in range(8):
                m.box((x,y,z),(2*r-.135,.056,.097),OXIDE,pi*a/8)
            m.cylinder((x,y,z),2,.31,.217,RIM,8)
            m.cylinder((x,y-.235,z*1.23),2,.14,.13,RED,8)
    for sign in (-1,1):
        m.box((7.78,-.966,sign*1.28),(7.81,.107,.095),RIM)
        m.box((12.31,-.71,sign*1.28),(3.7,.155,.14),RED,.15)
    return m.record(1779460255, 'pociag', 8, style)


def venue():
    m = Model(-2136.50,137.75,.379)
    # North light roof with a row of saw-tooth trusses.
    for i in range(7):
        z=-i*13.8
        m.panel([(-30.2,8,z),(-30.2,10.86,z-9.6),(30.2,10.86,z-9.6),(30.2,8,z)],RENDER)
        m.panel([(-30.2,10.86,z-9.6),(-30.2,8,z-13.8),(30.2,8,z-13.8),(30.2,10.86,z-9.6)],GLASS)
        m.box((0,10.85,z-9.6),(60.7,.19,.21),OXIDE)
        for x in (-30.2,30.2):
            apex=(x,10.86,z-9.6)
            m.panel([(x,8,z),apex,apex,(x,8,z-13.8)],RENDER)
            m.box((x,8.94,z-8.05),(.08,1.1,3.98),GLASS)
    m.box((15.16,4.05,.17),(6.1,8.15,.26),BLACK)
    m.box((15.16,1.61,.325),(3.44,3.18,.1),GLASS)
    m.box((15.16,1.61,.407),(.085,3.18,.1),RIM)
    m.box((3.4,3.39,1.44),(16.82,.38,2.9),AWNING)
    for x in (-4.78,3.4,11.56):
        m.box((x,1.7,2.75),(.125,3.4,.125),IRON)
    return m.faces


def station():
    # Projecting eastern pavilion facing plac Orląt Lwowskich.
    m = Model(-819.23,207.81,-1.704)
    m.panel([(-6.31,0,.24),(-6.31,15.25,.24),(6.31,15.25,.24),(6.31,0,.24)],ARCH)
    for x in (-6.22,-4.88,4.88,6.22):
        m.box((x,7.12,.64),(.68,14.24,.88),LIMESTONE)
        for y in (.63,6.21,13.69):
            m.box((x,y,.61),(.99,.52,1.19),LIMESTONE)
    for y in (14.02,14.62,16.47):
        m.box((0,y,.07),(14.71,.41,2.81),LIMESTONE)
    m.box((0,15.58,.04),(13.5,1.61,1.22),RENDER)
    for x in range(-6,7):
        m.box((x,15.63,.67),(.26,1.72,.35),LIMESTONE)
    for side in (-1,1):
        m.box((side*2.7,17.26,0),(3.74,.61,1.1),RIM,-side*.56)
        m.cylinder((side*2.08,18.42,0),1,.92,.44,RIM,8)
        m.cylinder((side*2.08,19.01,0),1,.35,.27,RIM,8)
    m.cylinder((0,18.28,0),2,1.41,2.05,IRON,24)
    m.panel([(-2.39,16.5,.735),(-2.39,20.06,.735),(2.39,20.06,.735),(2.39,16.5,.735)],7)
    for i in range(7):
        a=pi*(i+1)/8
        m.box((4.55*cos(a),8.04+4.55*sin(a),.34),(.68,.35,.23),LIMESTONE,a)
    return m.faces
