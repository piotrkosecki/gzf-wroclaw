"""Extract OSM buildings and street objects around reviewed vehicle footprints."""
import json
from pathlib import Path
from shapely.geometry import Polygon,Point,box
ROOT=Path(__file__).resolve().parents[1]
def main():
    vehicles=json.loads((ROOT/'data/processed/vehicle-removals.json').read_text())['vehicles']
    area=box(min(v['bounds_world'][0] for v in vehicles)-40,min(v['bounds_world'][1] for v in vehicles)-40,max(v['bounds_world'][2] for v in vehicles)+40,max(v['bounds_world'][3] for v in vehicles)+40)
    source=json.loads((ROOT/'data/source/street-features.json').read_text());records=[]
    for building in source['buildings']:
        poly=Polygon(building['points'])
        if poly.is_valid and poly.intersects(area):records.append({'kind':'building','id':building['id'],'points':building['points']})
    for item in source['protected']:
        if 'points' in item:poly=Polygon(item['points'])
        else:poly=Point(item['point']).buffer(.3 if item['tags'].get('highway')=='street_lamp' else .5)
        if poly.is_valid and poly.intersects(area):records.append({'kind':'protected','id':item['id'],'points':list(poly.exterior.coords)})
    (ROOT/'data/source/repair-protected.json').write_text(json.dumps({'source':'OSM 2026-10-17; building footprints, tree trunks, lamps, fountains and monuments','features':records},separators=(',',':')))
    print(len(records),'protected footprints')
if __name__=='__main__':main()
