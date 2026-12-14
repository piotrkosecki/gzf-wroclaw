"""Centennial Hall and the Iglica. The base is a building:part, so it has no
parent solid in the clean-city mesh. Use the same perimeter for rendering
and ground-level collisions. Additional roof details are visual only.
"""
import json
from math import cos, sin, pi, dist
from pathlib import Path

CONCRETE, GLAZING, ROOF, DOOR, STEEL, WINDOW, BALCONY = range(11, 18)
GROUND = 4.24


def hall(style, pillars):
    data = json.loads((Path(__file__).resolve().parents[1] /
                       'data/authoring/centennial-hall.json').read_text())
    faces, solid = [], []
    center = (3168.15, 388.05)

    def point(p, y):
        return p[0], y + GROUND, p[1]

    def panel(a, b, c, d, material, collision=False):
        if collision:
            solid.append(len(faces))
        faces.append([material, *[round(v, 3) for p in (a, b, c, d) for v in p]])

    def ring(xz, r, n, start=0, angle=2*pi):
        return [(xz[0]+r*cos(start+i*angle/n), xz[1]+r*sin(start+i*angle/n))
                for i in range(n+1)]

    def band(outline, lo, hi, material, upper=None, collision=False):
        top = upper if upper is not None else outline
        for i, (a, b) in enumerate(zip(outline, outline[1:])):
            panel(point(a, lo), point(top[i], hi), point(top[i+1], hi),
                  point(b, lo), material, collision)

    def roof(outline, y, apex, rise=0, material=ROOF):
        band(outline, y, y+rise, material, [apex]*len(outline))

    def drum(xz, radius, lo, hi, n):
        # Three steel-framed windows to each structural bay, set behind a lip.
        wall = ring(xz, radius, n)
        edge = ring(xz, radius+.52, n)
        band(wall, lo, hi-.3, GLAZING)
        band(wall, hi-.35, hi-.3, CONCRETE, edge)
        band(edge, hi-.3, hi, CONCRETE)
        roof(edge, hi, xz, .12)

    base = data['perimeter']
    for a, b in zip(base, base[1:]):
        segments = max(1, round(dist(a, b)/3.1))
        pts = [(a[0]+(b[0]-a[0])*i/segments, a[1]+(b[1]-a[1])*i/segments)
               for i in range(segments+1)]
        band(pts, -.06, data['base_height'], WINDOW if dist(a,b)>2 else CONCRETE,
             collision=True)
    roof(base, data['base_height'], center, .13)
    for xz in data['apses']:
        drum(xz, 21.9, 5.45, 15.4, 24)
        drum(xz, 15.65, 15.35, 19.5, 20)
    band(ring(center, 35.93, 32), 5.4, 22.15, CONCRETE)
    lo = 22.15
    for _, radius, hi in data['drums']:
        drum(center, radius, lo-.02, hi, 32 if radius>16 else 16)
        lo = hi
    roof(ring(center, 7.6, 24), 40.1, center, 1.9)
    band(ring(center, .11, 6), 41.9, 46, STEEL)

    # West portico and its six freestanding columns, OSM 101137958.
    foyer = (3110.55, 354.15)
    portico = ring(foyer, 7.93, 20, .5+pi/2)
    band(portico, 0, 3.24, DOOR, collision=True)
    band(portico, 3.24, 7.4, BALCONY)
    band(portico, 7.4, 11.6, CONCRETE)
    roof(portico, 11.6, foyer, 1.0)
    canopy = ring(foyer, 11.85, 32)
    roof(canopy, 7.4, foyer, material=CONCRETE)
    band(canopy, 7.4, 9.6, CONCRETE)
    roof(canopy, 9.6, foyer, .08)
    for p in data['columns']:
        band(ring(p, .37, 8), 0, 7.4, CONCRETE, collision=True)
        band(ring(p, .52, 8), 7.05, 7.4, CONCRETE)

    # The taper and three feet share the hall mesh. The occupied footprint
    # follows the feet, leaving the plaza around the monument unobstructed.
    needle = (3021.2, 311.43)
    profile = [(1.15, 8.5), (2.1, 5.75), (3.4, 3.7), (5, 2.45),
               (9, 2.2), (36, 1.53), (70, .83), (90.3, .15)]
    for (lo, r), (hi, s) in zip(profile, profile[1:]):
        band(ring(needle, r, 3, .5), lo, hi, STEEL, ring(needle, s, 3, .5), lo<5)
    feet = ring(needle, 8.5, 3, .5)
    roof(feet, 1.15, needle, material=STEEL)
    for foot in feet[:-1]:
        band(ring(foot, .53, 6), 0, 1.42, STEEL, collision=True)
    # The source contains the square capitals but omits their ivy-clad supports.
    for p in pillars:
        band(ring(p, .49, 6), 0, 13.51, 29, collision=True)
    return dict(id=str(data['id']), zone='pergola', style=style, color='#e5ceb0',
                center=center, radius=175, base=GROUND, eaves=9.74, walls=[],
                skyline=faces, solid=solid)
