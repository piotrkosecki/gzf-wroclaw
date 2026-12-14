"""Fetch the complete 2025 Wroclaw mesh index, without bulk downloading meshes."""
from pathlib import Path
import json
import time
import xml.etree.ElementTree as ET
import requests
from pyproj import Transformer

ROOT=Path(__file__).resolve().parents[1]
BASE='https://mapy.geoportal.gov.pl/wss/service/PZGIK/NMT/WFS/ModeleSiatkowe3D'
FILTER='<Filter xmlns="http://www.opengis.net/ogc"><PropertyIsEqualTo><PropertyName>Numer_zgloszenia_pracy</PropertyName><Literal>DFT.7201.010.2025</Literal></PropertyIsEqualTo></Filter>'
NS={'g':'https://www.gugik.gov.pl','m':'http://www.opengis.net/gml/3.2'}
transform=Transformer.from_crs(2180,2177,always_xy=True)
origin=[6432215.345944106,5664332.702474518]
records=[]
for start in range(0,100000,1000):
    path=ROOT/f'data/source/catalog-{start}.gml'
    if path.exists(): content=path.read_bytes()
    else:
        r=requests.get(BASE,params=dict(SERVICE='WFS',REQUEST='GetFeature',VERSION='2.0.0',
            TYPENAMES='gugik:SkorowidzModeleSiatkowe3D',FILTER=FILTER,STARTINDEX=start,COUNT=1000),timeout=90)
        r.raise_for_status();content=r.content;path.write_bytes(content)
    doc=ET.fromstring(content)
    for node in doc.findall('.//g:SkorowidzModeleSiatkowe3D',NS):
        d={x.tag.split('}')[-1]:x.text for x in node if x.tag.startswith('{https://www.gugik.gov.pl}') and x.text and x.text.strip()}
        if d.get('uklad_xy')!='PL-2000:S6':continue
        xy=list(map(float,node.find('.//m:posList',NS).text.split()))
        points=[]
        for i in range(0,len(xy)-2,2):
            e,n=transform.transform(xy[i+1],xy[i]);points.append([e-origin[0],origin[1]-n])
        xs,zs=zip(*points)
        records.append(dict(id=d['modul'],center=[round(sum(xs)/len(xs),3),0,round(sum(zs)/len(zs),3)],
            minimum=[round(min(xs),3),-30,round(min(zs),3)],maximum=[round(max(xs),3),250,round(max(zs),3)],
            source=d['URL_do_pobrania'],survey=d['Aktualnosc'],triangles=0))
    total=doc.attrib.get('numberMatched','unknown')
    print(f'Catalog {len(records)}/{total}',flush=True)
    if int(doc.attrib.get('numberReturned',0))<1000:break
records=list({r['id']:r for r in records}.values())
result={'survey':'2025-03','count':len(records),'tiles':records,'origin':origin,'source':BASE,
        'retrieved_utc':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())}
path=ROOT/'data/processed/city-catalog.json'
path.write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')))
print(path,path.stat().st_size)
