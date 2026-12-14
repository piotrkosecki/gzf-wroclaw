"""Extract city-wide OSM street/building/heritage geometry for reversible repairs."""
import json
from pathlib import Path
import osmium
from pyproj import Transformer

ROOT=Path(__file__).resolve().parents[1]
TR=Transformer.from_crs(4326,2177,always_xy=True)
BOUNDS=(16.80,50.98,17.25,51.235)

def local(lon,lat):
    x,y=TR.transform(lon,lat)
    return [round(x-6432215.345944106,3),round(5664332.702474518-y,3)]

def inside(lon,lat):
    return BOUNDS[0]<lon<BOUNDS[2] and BOUNDS[1]<lat<BOUNDS[3]

class Features(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.buildings=[];self.roads=[];self.areas=[];self.protected=[];self.rails=[]

    def node(self,n):
        if not n.tags or not inside(n.location.lon,n.location.lat):return
        t=dict(n.tags)
        if t.get('natural')=='tree' or t.get('highway')=='street_lamp' or t.get('historic') in ['monument','memorial'] or t.get('amenity')=='fountain':
            self.protected.append({'id':n.id,'point':local(n.location.lon,n.location.lat),'tags':t})

    def way(self,w):
        t=dict(w.tags)
        if not any(k in t for k in ['building','highway','area:highway','railway']) and t.get('amenity') not in ['parking','fountain']:return
        if not w.nodes or not w.nodes[0].location.valid():return
        if not any(inside(n.lon,n.lat) for n in w.nodes if n.location.valid()):return
        if any(not n.location.valid() for n in w.nodes):return
        pts=[local(n.lon,n.lat) for n in w.nodes]
        entry={'id':w.id,'points':pts,'tags':t}
        if 'building' in t and len(pts)>=4 and pts[0]==pts[-1]:self.buildings.append(entry)
        elif 'railway' in t:self.rails.append(entry)
        elif t.get('amenity')=='fountain':self.protected.append(entry)
        elif t.get('amenity')=='parking' or 'area:highway' in t or (t.get('area')=='yes' and 'highway' in t):self.areas.append(entry)
        elif 'highway' in t:self.roads.append(entry)


if __name__=='__main__':
    h=Features()
    h.apply_file(str(ROOT/'data/source/dolnoslaskie-latest.osm.pbf'),locations=True,idx='flex_mem')
    result={'source':'OpenStreetMap contributors / Geofabrik, ODbL 1.0',
            'data_timestamp':'2026-10-17T20:20:51Z','bounds_wgs84':BOUNDS,
            'buildings':h.buildings,'roads':h.roads,'areas':h.areas,
            'protected':h.protected,'rails':h.rails}
    out=ROOT/'data/source/street-features.json'
    out.write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')))
    roads=[{'name':r['tags']['name'],'kind':r['tags']['highway'],'points':r['points']}
           for r in h.roads if r['tags'].get('name')]
    (ROOT/'data/source/world-roads.json').write_text(json.dumps(roads,ensure_ascii=False,separators=(',',':')))
    print({k:len(v) for k,v in result.items() if isinstance(v,list)},flush=True)
    print('Features:',out.stat().st_size,'bytes',flush=True)
