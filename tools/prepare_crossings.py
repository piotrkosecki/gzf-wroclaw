"""Mapped crossing nodes for lowered curbs; uses the existing OSM snapshot."""
import json,osmium
from prepare_street_features import ROOT,inside,local
class Crossings(osmium.SimpleHandler):
    def __init__(self):super().__init__();self.nodes=[]
    def node(self,n):
        if n.tags.get('highway')!='crossing' and n.tags.get('kerb') not in ['lowered','flush']:return
        if inside(n.lon,n.lat):self.nodes.append({'id':n.id,'point':local(n.lon,n.lat),'tags':dict(n.tags)})
if __name__=='__main__':
    h=Crossings();h.apply_file(str(ROOT/'data/source/dolnoslaskie-latest.osm.pbf'))
    (ROOT/'data/source/crossings.json').write_text(json.dumps({'source':'OpenStreetMap contributors / Geofabrik','data_timestamp':'2026-10-17T20:20:51Z','nodes':h.nodes},separators=(',',':')))
    print('Crossing / lowered curb nodes:',len(h.nodes))
