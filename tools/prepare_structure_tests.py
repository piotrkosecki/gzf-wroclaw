"""Select independent mapped underpasses for native headroom regression checks."""
import json
from pathlib import Path
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
ROOT=Path(__file__).resolve().parents[1]
def main():
    path=ROOT/'data/processed/structure-probes.json';probes=json.loads(path.read_text())
    source=json.load(open(ROOT/'data/source/street-features.json'))['roads'];by_id={r['id']:r for r in source}
    ways=[r for r in source if len(r['points'])>=2 and r['tags'].get('bridge','no')=='no' and r['tags'].get('highway') in ['primary','secondary','tertiary','residential','service'] and r['tags'].get('layer','0')=='0']
    shapes=[LineString(r['points']) for r in ways];index=STRtree(shapes);found=[]
    for sample in probes['bridge']:
        bridge=by_id[sample['id']];line=LineString(bridge['points']);shared=set(map(tuple,bridge['points']))
        for i in index.query(line,predicate='crosses'):
            road=ways[i];lower=shapes[i]
            if shared.intersection(map(tuple,road['points'])):continue
            cross=line.intersection(lower)
            if cross.geom_type!='Point':continue
            along=lower.project(cross)
            if min(along,lower.length-along)<7:continue
            a=lower.interpolate(along-6);b=lower.interpolate(along+6)
            found.append({'bridge_id':bridge['id'],'road_id':road['id'],'name':road['tags'].get('name',''),'point':[cross.x,4.24,cross.y],'start':[a.x,5.7,a.y],'end':[b.x,5.7,b.y]})
            break
        if len(found)==3:break
    if len(found)<3:raise RuntimeError('Need three independent underpass fixtures')
    probes['underpasses']=found;path.write_text(json.dumps(probes,indent=2));print('Underpasses',found)
if __name__=='__main__':main()
