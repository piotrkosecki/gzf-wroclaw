"""Assemble OSM multipolygons, preserving water, courtyards and building parts."""
import json
from pathlib import Path
import osmium
from shapely.geometry import Polygon, mapping
from shapely import make_valid
from prepare_street_features import local, inside, ROOT

class Areas(osmium.SimpleHandler):
    def __init__(self):
        super().__init__(); self.features=[]; self.boundary=[]
    def area(self,a):
        t=dict(a.tags)
        boundary=t.get('boundary')=='administrative' and t.get('name')=='Wrocław' and t.get('admin_level')=='8'
        kind=('water' if t.get('natural')=='water' or t.get('waterway')=='riverbank' else
              'building' if ('building' in t or 'building:part' in t) and t.get('building')!='no' else
              'green' if t.get('landuse') in ['forest','grass','meadow','recreation_ground','village_green','orchard','allotments'] or t.get('leisure') in ['park','garden','golf_course'] or t.get('natural') in ['wood','grassland','scrub'] else
              'plaza' if t.get('highway')=='pedestrian' or 'area:highway' in t or t.get('amenity')=='parking' else '')
        if not kind and not boundary:return
        polys=[]
        for outer in a.outer_rings():
            if not boundary and not any(inside(n.lon,n.lat) for n in outer):continue
            p=make_valid(Polygon([local(n.lon,n.lat) for n in outer],[[local(n.lon,n.lat) for n in r] for r in a.inner_rings(outer)]))
            if p.is_empty:continue
            polys.append(mapping(p))
        if polys:
            entry={'id':a.orig_id(),'from_way':a.from_way(),'kind':kind,'tags':t,'polygons':polys}
            (self.boundary if boundary else self.features).append(entry)

if __name__=='__main__':
    a=Areas(); a.apply_file(str(ROOT/'data/source/dolnoslaskie-latest.osm.pbf'),locations=True,idx='flex_mem')
    out=ROOT/'data/source/clean-features.json'
    out.write_text(json.dumps({'source':'OpenStreetMap contributors / Geofabrik, ODbL 1.0','timestamp':'2026-10-17T20:20:51Z','features':a.features,'boundary':a.boundary},ensure_ascii=False,separators=(',',':')))
    from collections import Counter
    print(dict(Counter(f['kind'] for f in a.features)), 'boundaries',len(a.boundary),flush=True)
