"""Validate every structural mesh and compare streaming boundaries and material data."""
import json,struct,hashlib
from pathlib import Path
import numpy as np
import shapely as sh
from shapely.geometry import box,shape
ROOT=Path(__file__).resolve().parents[1];CITY=ROOT/'assets/city-clean'

def run():
    manifest=json.load(open(CITY/'manifest.json'));errors=[];triangles=0;total=0;floor_vertices=0;files=0;steep_roads=[];min_road_normal=1.0;curb_vertices=0;curb_min=100.;curb_max=0.
    for t in manifest['tiles']:
        folder=CITY/t['id'];data=(folder/'high.wmesh').read_bytes();magic,n,ni=struct.unpack_from('<4sII',data)
        if magic!=b'WMS1' or len(data)!=12+n*32+ni*4:errors.append([t['id'],'layout']);continue
        v=np.frombuffer(data,'<f4',n*3,12).reshape(-1,3);normal=np.frombuffer(data,'<f4',n*3,12+n*12).reshape(-1,3);uv=np.frombuffer(data,'<f4',n*2,12+n*24).reshape(-1,2);ids=np.frombuffer(data,'<i4',ni,12+n*32)
        if not np.isfinite(v).all() or not np.isfinite(normal).all() or not np.isfinite(uv).all() or ids.min()<0 or ids.max()>=n:errors.append([t['id'],'invalid attributes'])
        if (uv<0).any() or (uv>1).any():errors.append([t['id'],'UV range'])
        horizontal=np.abs(normal[:,1])>.99
        if ((normal[:,1]<-.99) & (np.floor(uv[:,0]*8).astype(int)!=7)).any():errors.append([t['id'],'downward floor/roof'])
        kinds=np.floor(uv[:,0]*8).astype(int);floor=np.isin(kinds,[0,1,2,3]) & horizontal
        if (v[floor,1]<4.239).any():errors.append([t['id'],'surface below datum'])
        floor_vertices+=int(floor.sum())
        curb_mask=(kinds==7)&(np.floor(uv[:,1]*16).astype(int)==4)
        if curb_mask.any():
            ys=v[curb_mask,1];curb_vertices+=int(curb_mask.sum());curb_min=min(curb_min,float(ys.min()));curb_max=max(curb_max,float(ys.max()))
            if ys.min()<4.239 or ys.max()>4.361:errors.append([t['id'],'curb outside 0–12 cm range'])
        road_mask=kinds==2
        if road_mask.any():min_road_normal=min(min_road_normal,float(normal[road_mask,1].min()))
        steep=road_mask & (normal[:,1]<.995)
        if steep.any():steep_roads.append({"tile":t["id"],"vertices":int(steep.sum()),"minimum_up_normal":float(normal[steep,1].min())})
        col=(folder/'collision.wcol').read_bytes()
        if col[:4]!=b'WCL1' or (len(col)-4)%36 or not np.isfinite(np.frombuffer(col,'<f4',offset=4)).all():errors.append([t['id'],'collision'])
        if (folder/'low.wmesh').read_bytes()!=data:errors.append([t['id'],'working LOD drift'])
        if (folder/'high.wtex').read_bytes()!=(CITY/'palette.wtex').read_bytes():errors.append([t['id'],'material palette'])
        if t['geometry_kind']!='clean':errors.append([t['id'],'noncanonical source'])
        meta=json.loads((folder/'meta.json').read_text())
        if t.get('clean_version')!=14 or meta.get('clean_version')!=14:errors.append([t['id'],'stale structure version'])
        if ni//3!=t['triangles'] or (len(col)-4)//36!=t['collision_triangles']:errors.append([t['id'],'manifest geometry count mismatch'])
        total+=len(data)*2+len(col)+(folder/'high.wtex').stat().st_size;files+=4;triangles+=ni//3
    if steep_roads:errors.append(['roads','unexpected steep road surfaces',len(steep_roads)])
    city=json.load(open(ROOT/'data/processed/clean-city.json'))
    boundary=shape(city['boundary'])
    covered=sh.coverage_union_all([box(t['center'][0]-128,t['center'][2]-128,t['center'][0]+128,t['center'][2]+128) for t in manifest['tiles']])
    missing=boundary.difference(covered).area
    if missing>.01:errors.append(['coverage','administrative area missing',missing])
    report={'passed':not errors,'missing_city_area_m2':missing,'maximum_road_grade_percent':float(np.sqrt(max(0,1/min_road_normal**2-1))*100),'steep_road_surfaces':steep_roads,'tile_count':len(manifest['tiles']),'triangles':triangles,'files_checked':files,'logical_bytes':total,'flat_or_ramped_surface_vertices':floor_vertices,'curb_vertices':curb_vertices,'curb_y_range':[curb_min,curb_max],'errors':errors,'note':'Every file checked; native route tests separately check joins, walking and driving. Working datum is not surveyed elevation.'}
    (ROOT/'data/clean-validation.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2));return 0 if not errors else 1
if __name__=='__main__':raise SystemExit(run())
