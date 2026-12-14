"""Upper stories and roof profiles along the Oder. See docs/landmarks.md."""
from math import sin, cos, pi
from west_landmarks import Model, LIMESTONE, RIM, BRASS, RENDER, GLASS
BRICK, TILE, COPPER, CLOCK, DORMER = 1, 4, 5, 7, 9
ARCHED, PILASTER, SLATE = 30, 31, 32


def hip(m, center, width, depth, rise, mat, ridge=0.01):
    x,y,z = center
    a,b = width/2, depth/2
    for side in (-1,1):
        m.panel([(x-a,y,z+side*b),(x-ridge/2,y+rise,z),
                 (x+ridge/2,y+rise,z),(x+a,y,z+side*b)],mat)
        top = (x+side*ridge/2,y+rise,z)
        m.panel([(x+side*a,y,z-b),top,top,(x+side*a,y,z+b)],mat)


def university():
    # OSM parts 480227283 and 480227280, 480227282.
    m = Model(105.62,-423.81,-.448)
    m.box((0,27.23,0),(15.77,9.43,14.95),PILASTER)
    for y in (23.0,31.25,32.14):
        m.box((0,y,0),(16.76,.46,15.95),LIMESTONE)
    for side in (-1,1):
        for i in range(-7,8):
            m.box((i,31.86,7.56*side),(.24,1.04,.26),LIMESTONE)
        for end in (-1,1):
            m.box((end*7.54,32.79,7.47*side),(.65,1.26,.65),RIM)
            m.cylinder((end*7.54,33.85,7.47*side),1,1.49,.265,LIMESTONE,6)
            m.cylinder((end*7.54,34.77,7.47*side),1,.38,.225,LIMESTONE,6)
    m.box((0,35,0),(5.4,5.9,5.3),GLASS)
    for x in (-2.85,2.85):
        for z in (-2.85,2.85):
            m.cylinder((x,35.18,z),1,5.74,.35,COPPER,8)
    m.box((0,38.12,0),(6.96,.68,6.96),RIM)
    hip(m,(0,38.45,0),7.16,7.16,4.27,SLATE)
    m.cylinder((0,43.58,0),1,2.25,.126,BRASS,8)
    m.cylinder((0,44.08,0),1,.46,.39,BRASS,8)
    for x in (-42,-30,-18,18,30,42,54,66,78,90,102):
        for side in (-1,1):
            m.box((x,24.38,4.92*side),(2.55,3.98,2.69),DORMER)
            hip(m,(x,26.36,4.92*side),2.93,2.94,1.52,SLATE)
    return m.faces


def market():
    m = Model(586.25,-267.86,.296)
    hip(m,(0,15.98,0),86,24,4.72,SLATE,83)
    m.box((0,18.97,0),(83.5,2.65,11.86),PILASTER)
    for x,z,top in [(-39.04,-18.48,26.35),(15.72,-18.76,18.29)]:
        m.box((x,(top+15.78)/2,z),(8.2,top-15.78,8.05),BRICK)
        m.box((x,top-.24,z),(8.9,.52,8.76),LIMESTONE)
        if top>22:
            for side in (-1,1):
                m.panel([(x+side*4.12,19.5,z-2.85),(x+side*4.12,24,z-2.85),
                         (x+side*4.12,24,z+2.85),(x+side*4.12,19.5,z+2.85)],CLOCK)
                m.panel([(x-2.85,19.5,z+side*4.05),(x-2.85,24,z+side*4.05),
                         (x+2.85,24,z+side*4.05),(x+2.85,19.5,z+side*4.05)],CLOCK)
        hip(m,(x,top,z),9.16,9.04,34-top if top>22 else 3.2,COPPER)
    west = Model(546.0,-283.6,1.856)
    west.panel([(-10.5,0,.24),(-10.5,15.95,.24),(10.5,15.95,.24),(10.5,0,.24)],ARCHED)
    for x in (-10.75,-3.28,3.28,10.75):
        west.box((x,4.14,.36),(.59,8.31,1.04),BRICK)
    west.box((0,6.27,.63),(7.81,.61,1.61),LIMESTONE)
    hip(west,(0,6.56,.68),7.91,1.72,2.24,RIM)
    return m.faces+west.faces


def museum():
    m = Model(1096.55,-82.8,.46)
    for z in (-21.45,21.45):
        hip(m,(0,15.88,z),85,15.85,6.86,TILE,75)
    for x in (-34.68,34.68):
        hip(m,(x,15.89,0),16,57,6.8,TILE,1)
    # Stepped Flemish gables on the river and street elevations.
    for side in (-1,1):
        for x in (-34,0,34):
            z = (31.46 if x==0 else 28.83)*side
            for y,width in [(17.22,12.15),(19.69,9.45),(22.16,6.5),(24.63,3.93)]:
                m.box((x,y,z),(width,2.56,1.49),PILASTER)
                m.box((x,y+1.23,z),(width+.72,.26,1.83),LIMESTONE)
                for end in (-1,1):
                    m.box((x+end*width*.49,y+1.91,z),(.39,1.46,.39),RIM)
                    hip(m,(x+end*width*.49,y+2.64,z),.51,.51,1.15,COPPER)
            hip(m,(x,25.85,z),4.4,1.86,2.06,BRICK)
            m.cylinder((x,28.22,z),1,1.42,.155,COPPER,6)
    return m.faces


def panorama():
    m = Model(867.7,-4.1)
    # Vertical reinforced concrete fins flare above the circular drum.
    for i in range(24):
        a,b = i*pi/12,(i+1)*pi/12
        def p(angle,r,y):
            return r*cos(angle),y,r*sin(angle)
        m.panel([p(a,22.09,17.73),p(a,22.09,18.58),p(b,22.09,18.58),p(b,22.09,17.73)],RIM)
        m.panel([p(a,22.09,18.58),p(a,8.32,19.49),p(b,8.32,19.49),p(b,22.09,18.58)],SLATE)
        for s in (-.011,.011):
            m.panel([p(a+s,21.33,.16),p(a+s,21.33,18.45),
                     p(a+s,23.36,24.04),p(a+s,22.04,.16)],LIMESTONE)
        m.panel([p(a-.011,22.04,.16),p(a-.011,23.36,24.04),
                 p(a+.011,23.36,24.04),p(a+.011,22.04,.16)],RENDER)
    m.cylinder((0,19.16,0),1,1.14,8.34,RIM,24)
    return m.faces
