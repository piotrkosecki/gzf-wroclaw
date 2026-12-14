"""Build a compact spatial index for native full-city map and street-name queries."""
import json,math
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
CELL=256

def main():
    roads=json.loads((ROOT/'data/source/world-roads.json').read_text());cells={}
    for i,r in enumerate(roads):
        xs=[p[0] for p in r['points']];zs=[p[1] for p in r['points']]
        r['bounds']=[min(xs),min(zs),max(xs),max(zs)]
        used=set()
        for a,b in zip(r['points'],r['points'][1:]):
            for x in range(math.floor(min(a[0],b[0])/CELL),math.floor(max(a[0],b[0])/CELL)+1):
                for z in range(math.floor(min(a[1],b[1])/CELL),math.floor(max(a[1],b[1])/CELL)+1):used.add((x,z))
        for x,z in used:cells.setdefault(f'{x}:{z}',[]).append(i)
    target=ROOT/'data/processed'
    (target/'roads.json').write_text(json.dumps(roads,ensure_ascii=False,separators=(',',':')))
    (target/'road-index.json').write_text(json.dumps({'cell_size':CELL,'cells':cells,'source':'OpenStreetMap contributors / Geofabrik, ODbL 1.0','data_timestamp':'2026-10-17T20:20:51Z'},separators=(',',':')))
    print(len(roads),'named ways',len(cells),'occupied cells')
if __name__=='__main__':main()
