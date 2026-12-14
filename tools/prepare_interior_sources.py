"""Public mapped parking access points and POIs from the same licensed city extract."""
import json,osmium
from prepare_street_features import ROOT,inside,local
class Nodes(osmium.SimpleHandler):
    def __init__(self):super().__init__();self.nodes=[]
    def node(self,n):
        t=dict(n.tags)
        names=['renoma','sky tower','wroclavia','aleja bielany','pasaż grunwaldzki','galeria dominikańska']
        if t.get('amenity') not in ['parking_entrance','parking'] and not any(k in t.get('name','').lower() for k in names):return
        if inside(n.lon,n.lat):self.nodes.append(dict(id=n.id,point=local(n.lon,n.lat),tags=t))
if __name__=='__main__':
    h=Nodes();h.apply_file(str(ROOT/'data/source/dolnoslaskie-latest.osm.pbf'))
    (ROOT/'data/source/interior-nodes.json').write_text(json.dumps({'source':'OpenStreetMap / Geofabrik 2026-10-17','nodes':h.nodes},ensure_ascii=False,separators=(',',':')))
    print('Parking nodes:',len(h.nodes))
