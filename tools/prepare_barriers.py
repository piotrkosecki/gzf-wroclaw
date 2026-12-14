"""Extract mapped permanent barriers and openings from the existing OSM snapshot."""
import collections,json
import osmium
from prepare_street_features import ROOT,inside,local
class Barriers(osmium.SimpleHandler):
    def __init__(self):
        super().__init__();self.ways=[];self.nodes=[]
    def node(self,n):
        if 'barrier' not in n.tags or not inside(n.lon,n.lat):return
        self.nodes.append({'id':n.id,'point':local(n.lon,n.lat),'tags':dict(n.tags)})
    def way(self,w):
        if 'barrier' not in w.tags or len(w.nodes)<2:return
        if any(not n.location.valid() for n in w.nodes):return
        if not any(inside(n.lon,n.lat) for n in w.nodes):return
        self.ways.append({'id':w.id,'points':[local(n.lon,n.lat) for n in w.nodes],'tags':dict(w.tags)})
if __name__=='__main__':
    h=Barriers();h.apply_file(str(ROOT/'data/source/dolnoslaskie-latest.osm.pbf'),locations=True,idx='flex_mem')
    data={'source':'OpenStreetMap contributors / Geofabrik, ODbL 1.0','data_timestamp':'2026-10-17T20:20:51Z','ways':h.ways,'nodes':h.nodes}
    (ROOT/'data/source/barriers.json').write_text(json.dumps(data,separators=(',',':')))
    print('ways',len(h.ways),collections.Counter(w['tags']['barrier'] for w in h.ways));print('nodes',len(h.nodes),collections.Counter(w['tags']['barrier'] for w in h.nodes))
