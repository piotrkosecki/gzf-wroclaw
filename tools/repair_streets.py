"""Rebuild confirmed vehicle footprints with nearby surveyed paving and original UVs.

No photographic atlas is painted or guessed. Donor triangles retain their original
UV charts; cloned pavement is placed on a robustly fitted local ground plane.
Original meshes/collisions/metadata remain byte-identical in street-original.
"""
from __future__ import annotations
import argparse,concurrent.futures,json,os,struct,hashlib
from pathlib import Path
from functools import lru_cache
from shapely.strtree import STRtree
import fast_simplification
import numpy as np
import trimesh
from PIL import Image
from shapely.geometry import Polygon,box
from shapely.ops import unary_union,triangulate
from prepare_city import ROOT,CITY,atomic_bytes,manifest,visual_lod,write_mesh,texture

BACKUP=ROOT/'data/source/street-original'
VERSION=3

def mesh_arrays(path):
    with path.open('rb') as f:
        magic,nv,ni=struct.unpack('<4sII',f.read(12));assert magic==b'WMS1'
        v=np.frombuffer(f.read(nv*12),'<f4').reshape(-1,3).copy()
        n=np.frombuffer(f.read(nv*12),'<f4').reshape(-1,3).copy()
        uv=np.frombuffer(f.read(nv*8),'<f4').reshape(-1,2).copy()
        faces=np.frombuffer(f.read(ni*4),'<i4').reshape(-1,3)[:,::-1].copy()
    return v,n,uv,faces

def original(tile):
    folder=BACKUP/tile['id']
    return folder if (folder/'meta.json').exists() else CITY/tile['id']

def backup(tile):
    src=CITY/tile['id'];dst=BACKUP/tile['id'];dst.mkdir(parents=True,exist_ok=True)
    for name in ['high.wmesh','low.wmesh','collision.wcol','high.wtex','low.wtex','meta.json']:
        if not (dst/name).exists():os.link(src/name,dst/name)

def inside(points,bounds,margin=0):
    return (points[:,0]>=bounds[0]-margin)&(points[:,0]<=bounds[2]+margin)&(points[:,2]>=bounds[1]-margin)&(points[:,2]<=bounds[3]+margin)

def fit_ground(vertices,normals,bounds,all_boxes):
    centre=np.array([(bounds[0]+bounds[2])/2,(bounds[1]+bounds[3])/2])
    samples=inside(vertices,bounds,6)&~inside(vertices,bounds,.5)&(normals[:,1]>.8)
    cloud=vertices[samples]
    keep=np.ones(len(cloud),dtype=bool)
    for b in all_boxes:keep&=~inside(cloud,b,.5)
    cloud=cloud[keep]
    if len(cloud)<50:raise ValueError('Insufficient clean surrounding pavement')
    y=np.percentile(cloud[:,1],25)
    selected=np.abs(cloud[:,1]-y)<.28
    if selected.sum()<30:raise ValueError('Uncertain ground height')
    design=np.column_stack([cloud[:,0]-centre[0],cloud[:,2]-centre[1],np.ones(len(cloud))])
    plane=np.array([0.,0.,y])
    for _ in range(4):
        plane=np.linalg.lstsq(design[selected],cloud[selected,1],rcond=None)[0]
        selected=np.abs(design@plane-cloud[:,1])<.16
    if np.linalg.norm(plane[:2])>.2:raise ValueError('Ground too steep for a vehicle repair')
    return centre,plane

def clip_half(poly,axis,value,greater):
    """Clip attributes (position, normal, UV) together, preserving UV chart seams."""
    if not len(poly):return []
    result=[]
    for a,b in zip(poly,[*poly[1:],poly[0]]):
        ina=a[axis]>=value if greater else a[axis]<=value
        inb=b[axis]>=value if greater else b[axis]<=value
        if ina:result.append(a)
        if ina!=inb:
            t=(value-a[axis])/(b[axis]-a[axis])
            result.append(a+(b-a)*t)
    return result

def split_rect(poly,rect):
    outside=[];inside=list(poly)
    for axis,value,greater in [(0,rect[0],True),(0,rect[2],False),(2,rect[1],True),(2,rect[3],False)]:
        cut=clip_half(inside,axis,value,not greater)
        if len(cut)>=3:outside.append(cut)
        inside=clip_half(inside,axis,value,greater)
        if len(inside)<3:break
    return inside,outside

def polygon_triangles(polygons):
    triangles=[np.array([p[0],p[i],p[i+1]]) for p in polygons for i in range(1,len(p)-1)]
    return [t for t in triangles if np.linalg.norm(np.cross(t[1,:3]-t[0,:3],t[2,:3]-t[0,:3]))>1e-9]

def ranked_offsets(vehicle,rect,all_boxes):
    if 'donor_offset' in vehicle:return [(np.array(vehicle['donor_offset']),0.)]
    all_boxes=[b for b in all_boxes if b[0]<rect[2]+30 and b[2]>rect[0]-30 and b[1]<rect[3]+30 and b[3]>rect[1]-30]
    photo=ROOT/vehicle['source_image'];geo=json.loads(Path(str(photo)+'.json').read_text())
    picture=np.asarray(Image.open(photo).convert('RGB'),dtype=np.float32)/255
    h,w=picture.shape[:2];origin=np.array(geo['center'])-geo['side_metres']/2
    edge=np.linspace(0,1,24)
    points=np.vstack([np.column_stack([rect[0]+edge*(rect[2]-rect[0]),np.full(24,z)]) for z in [rect[1]-.18,rect[3]+.18]]+                     [np.column_stack([np.full(24,x),rect[1]+edge*(rect[3]-rect[1])]) for x in [rect[0]-.18,rect[2]+.18]])
    pix=(points-origin)/geo['side_metres']*[w,h]
    target=picture[np.clip(pix[:,1].astype(int),0,h-1),np.clip(pix[:,0].astype(int),0,w-1)]
    records=[]
    for dx in np.arange(-25,25.01,.5):
        for dz in np.arange(-25,25.01,.5):
            offset=np.array([dx,dz]);length=np.linalg.norm(offset)
            if length<4 or length>28:continue
            if vehicle.get('donor_direction')=='south' and dz<8:continue
            if 'donor_axis' in vehicle and abs(dx*vehicle['donor_axis'][1]-dz*vehicle['donor_axis'][0])>.6:continue
            shifted=rect+np.tile(offset,2)
            if any(shifted[0]<b[2]+1 and shifted[2]>b[0]-1 and shifted[1]<b[3]+1 and shifted[3]>b[1]-1 for b in all_boxes):continue
            samples=pix+offset/geo['side_metres']*[w,h]
            if samples.min()<0 or samples[:,0].max()>=w or samples[:,1].max()>=h:continue
            donor=picture[samples[:,1].astype(int),samples[:,0].astype(int)]
            score=float(np.abs(target-donor).mean())+length*.00015
            records.append((offset,score))
    return sorted(records,key=lambda r:r[1])[:100]

@lru_cache(maxsize=1)
def protected_geometry():
    path=ROOT/'data/source/repair-protected.json'
    if not path.exists():raise ValueError('Prepare OSM protected footprints before street repair')
    shapes=[Polygon(r['points']) for r in json.loads(path.read_text())['features']]
    return shapes,STRtree(shapes)

def restore_original(tile):
    source=BACKUP/tile['id'];target=CITY/tile['id']
    if not (source/'meta.json').exists():return
    for name in ['high.wmesh','low.wmesh','high.wtex','low.wtex','collision.wcol','meta.json']:
        atomic_bytes(target/name,(source/name).read_bytes())
    (target/'street-repair.json').unlink(missing_ok=True)

def repair(tile,vehicles,force=False):
    dst=CITY/tile['id'];current=json.loads((dst/'meta.json').read_text())
    if current.get('street_repair_version')==VERSION and not force:return {'id':tile['id'],'status':'already repaired'}
    v,n,uv,faces=mesh_arrays(original(tile)/'high.wmesh')
    world=v+tile['center'];centroids=world[faces].mean(axis=1)
    all_boxes=[r['bounds_world'] for r in vehicles if r['bounds_world'][0]<tile['maximum'][0]+30 and r['bounds_world'][2]>tile['minimum'][0]-30 and r['bounds_world'][1]<tile['maximum'][2]+30 and r['bounds_world'][3]>tile['minimum'][2]-30]
    remove=np.zeros(len(faces),dtype=bool)
    cuts={}
    previous_rects=[]
    tri_x=world[faces,0];tri_z=world[faces,2]
    min_x,max_x=tri_x.min(1),tri_x.max(1)
    min_z,max_z=tri_z.min(1),tri_z.max(1)
    clean_donor=n[faces,1].min(1)>.3
    for other in all_boxes:clean_donor&=~inside(centroids,other,.7)
    added_v=[];added_n=[];added_uv=[];added_f=[];receipt=[];failures=[];offset=len(v)
    for vehicle in vehicles:
        bounds=vehicle['bounds_world']
        if bounds[2]<tile['minimum'][0] or bounds[0]>tile['maximum'][0] or bounds[3]<tile['minimum'][2] or bounds[1]>tile['maximum'][2]:continue
        try:
            centre,plane=fit_ground(world,n,bounds,all_boxes)
            expected=(world[:,0]-centre[0])*plane[0]+(world[:,2]-centre[1])*plane[1]+plane[2]
            relative=world[:,1]-expected
            margin=vehicle.get('margin',.55)
            rect=np.array(bounds)+[-margin,-margin,margin,margin]
            # Keep coverage aligned to the survey tile, including its small overlap.
            rect[[0,1]]=np.maximum(rect[[0,1]],np.array(tile['minimum'])[[0,2]])
            rect[[2,3]]=np.minimum(rect[[2,3]],np.array(tile['maximum'])[[0,2]])
            protected,tree=protected_geometry()
            footprint=box(*rect)
            if any(footprint.intersection(protected[i]).area>.15 for i in tree.query(footprint)):
                raise ValueError('Repair overlaps a protected building, tree trunk, lamp or monument')
            tri=world[faces]
            selected=(tri[:,:,0].max(1)>rect[0])&(tri[:,:,0].min(1)<rect[2])&(tri[:,:,2].max(1)>rect[1])&(tri[:,:,2].min(1)<rect[3])
            selected&=(relative[faces].min(1)>-2.0)&(relative[faces].max(1)<4.3)
            if selected.sum()<10:raise ValueError('No vehicle geometry inside this tile')
            width=rect[2]-rect[0];height=rect[3]-rect[1]
            reconstruction=vehicle.get('reconstructed_texture')
            if reconstruction:
                best=(0.,np.zeros(2),np.zeros(len(faces),dtype=bool),1.,Polygon())
            else:
                offsets=ranked_offsets(vehicle,rect,all_boxes)
                best=None
                for shift,score in offsets:
                    donor=rect+np.array([shift[0],shift[1],shift[0],shift[1]])
                    try:
                        donor_centre,donor_plane=fit_ground(world,n,donor,all_boxes)
                    except ValueError:continue
                    if abs(donor_plane[2]-plane[2])>1.0:continue
                    possible=np.flatnonzero(clean_donor&(max_x>donor[0])&(min_x<donor[2])&(max_z>donor[1])&(min_z<donor[3]))
                    vertices=world[faces[possible]]
                    relative_height=vertices[:,:,1]-(vertices[:,:,0]-donor_centre[0])*donor_plane[0]-(vertices[:,:,2]-donor_centre[1])*donor_plane[1]-donor_plane[2]
                    possible=possible[np.abs(relative_height).max(1)<.4]
                    use=np.zeros(len(faces),dtype=bool);use[possible]=True
                    polygons=[Polygon(t[:,[0,2]]) for t in tri[use]]
                    if len(polygons)<5:continue
                    covered=unary_union(polygons).intersection(box(*donor))
                    missing=box(*donor).difference(covered)
                    coverage=covered.area/(width*height)
                    if coverage<.9995:continue
                    pieces=list(missing.geoms) if hasattr(missing,'geoms') else [missing]
                    if any(p.area>1.25 for p in pieces):continue
                    best=(score,shift,use,coverage,missing)
                    break
            if best is None:raise ValueError('No complete clean paving donor in the source tile')
            _,shift,donor_faces,coverage,missing=best
            # Ease surrounding ground into the same plane over 80 cm, maintaining
            # the photographed UVs. Both sides of the cut now meet exactly in 3D.
            distance=np.maximum.reduce([rect[0]-world[:,0],world[:,0]-rect[2],rect[1]-world[:,2],world[:,2]-rect[3],np.zeros(len(world))])
            blend=np.clip(1-distance/.8,0,1)*(np.abs(relative)<.4)*(n[:,1]>.4)
            adjusted=world.copy();adjusted[:,1]=world[:,1]*(1-blend)+expected*blend
            polygons=[]
            if reconstruction:
                # New ground uses registered, locally restored photography. It is
                # packed into the existing streamed atlas, without runtime overlays.
                patch=np.array([[rect[0],0,rect[1]],[rect[0],0,rect[3]],
                                [rect[2],0,rect[3]],[rect[2],0,rect[1]]],dtype=float)
                patch[:,1]=(patch[:,0]-centre[0])*plane[0]+(patch[:,2]-centre[1])*plane[1]+plane[2]
                coordinates=(patch[:,[0,2]]-np.array(reconstruction['center']))/reconstruction['side_metres']+.5
                if 'homography' in reconstruction:
                    homogeneous=np.column_stack([coordinates,np.ones(len(coordinates))])@np.array(reconstruction['homography']).T
                    coordinates=homogeneous[:,:2]/homogeneous[:,2:3]
                coordinates[:,0]=-1-coordinates[:,0] # marked until atlas packing
                normal=np.array([-plane[0],1,-plane[1]]);normal/=np.linalg.norm(normal)
                polygons.append(np.column_stack([patch,np.tile(normal,(4,1)),coordinates]))
            else:
                donor_attributes=np.column_stack([world,n,uv])
                donor_attributes[:,0]-=shift[0];donor_attributes[:,2]-=shift[1]
                donor_attributes[:,1]=(donor_attributes[:,0]-centre[0])*plane[0]+(donor_attributes[:,2]-centre[1])*plane[1]+plane[2]
                normal=np.array([-plane[0],1,-plane[1]]);normal/=np.linalg.norm(normal)
                donor_attributes[:,3:6]=normal
                for face in faces[donor_faces]:
                    inner,_=split_rect(donor_attributes[face],rect)
                    if len(inner)>=3:polygons.append(inner)
                # Small holes in a survey donor (typically a pedestrian footprint)
                # are closed with UVs from the nearest clean ground triangle. Large
                # absent surfaces are rejected above instead of fabricating a street.
                donor_ids=np.flatnonzero(donor_faces)
                donor_centres=centroids[donor_ids][:,[0,2]]
                pieces=list(missing.geoms) if hasattr(missing,'geoms') else [missing]
                for piece in pieces:
                    if piece.is_empty or piece.area<1e-8:continue
                    for hole in triangulate(piece):
                        if not piece.buffer(1e-7).covers(hole):continue
                        xy=np.array(hole.exterior.coords)[:3]
                        closest=np.argmin(np.sum((donor_centres-xy.mean(0))**2,axis=1))
                        filled=donor_attributes[faces[donor_ids[closest]]].copy()
                        # CCW projected X/Z is clockwise when seen from above in 3D.
                        xy=xy[::-1]-shift
                        filled[:,0]=xy[:,0];filled[:,2]=xy[:,1]
                        filled[:,1]=(xy[:,0]-centre[0])*plane[0]+(xy[:,1]-centre[1])*plane[1]+plane[2]
                        polygons.append(filled)
            # Give overlapping repairs disjoint ground surfaces. Original faces
            # are cut against ALL accepted footprints together after this loop.
            for earlier in previous_rects:
                remaining=[]
                for polygon in polygons:
                    _,outside=split_rect(polygon,earlier)
                    remaining.extend(outside)
                polygons=remaining
            ground_triangles=np.array(polygon_triangles(polygons))
            if not ground_triangles.size:raise ValueError('Footprint already covered by another repair')
            flip=np.cross(ground_triangles[:,1,:3]-ground_triangles[:,0,:3],ground_triangles[:,2,:3]-ground_triangles[:,0,:3])[:,1]<0
            ground_triangles[flip]=ground_triangles[flip][:,[0,2,1]]
            # Vertical skirts close subpixel cracks against the irregular survey
            # at grazing camera angles. They stay below the new walking surface.
            skirts=[]
            for triangle in ground_triangles:
                for a,b in zip(triangle,[triangle[1],triangle[2],triangle[0]]):
                    on_edge=any(abs(a[axis]-value)<1e-6 and abs(b[axis]-value)<1e-6 for axis,value in [(0,rect[0]),(0,rect[2]),(2,rect[1]),(2,rect[3])])
                    if not on_edge:continue
                    lower_a=a.copy();lower_b=b.copy();lower_a[1]-=.8;lower_b[1]-=.8
                    skirts.extend([np.array([a,b,lower_b]),np.array([a,lower_b,lower_a])])
            if skirts:ground_triangles=np.concatenate([ground_triangles,np.array(skirts)])
            created=ground_triangles.reshape(-1,8)
            if not len(created):raise ValueError('Footprint already covered by another repair')
            for face_id in np.flatnonzero(selected):cuts.setdefault(int(face_id),[]).append(rect)
            previous_rects.append(rect)
            added_v.append(created[:,:3]-tile['center']);added_n.append(created[:,3:6]);added_uv.append(created[:,6:])
            added_f.append(np.arange(len(created)).reshape(-1,3)+offset);offset+=len(created)
            world[:,1]=adjusted[:,1];v[:,1]=world[:,1]-tile['center'][1]
            remove|=selected
            receipt.append({'vehicle':vehicle,'removed_faces':int(selected.sum()),'donor_offset':shift.tolist(),
                            'donor_coverage':float(coverage),'photometric_error':float(best[0]),'repair_bounds':rect.tolist(),
                            'ground_plane':plane.tolist(),'ground_origin':centre.tolist()})
        except ValueError as error:failures.append({'vehicle':vehicle,'reason':str(error)})
    if not receipt:
        if force:restore_original(tile)
        return {'id':tile['id'],'status':'no accepted repairs','failures':failures}
    attributes=np.column_stack([world,n,uv])
    boundary=[]
    for face_id,rectangles in cuts.items():
        pieces=[attributes[faces[face_id]]]
        for rect in rectangles:
            remaining=[]
            for polygon in pieces:
                _,outside=split_rect(polygon,rect)
                remaining.extend(outside)
            pieces=remaining
        boundary.extend(polygon_triangles(pieces))
    if boundary:
        created=np.array(boundary).reshape(-1,8)
        added_v.append(created[:,:3]-tile['center']);added_n.append(created[:,3:6]);added_uv.append(created[:,6:])
        added_f.append(np.arange(len(created)).reshape(-1,3)+offset)
    backup(tile)
    info=json.loads((original(tile)/'meta.json').read_text())
    v=np.vstack([v]+added_v);n=np.vstack([n]+added_n);uv=np.vstack([uv]+added_uv)
    result_faces=np.vstack([faces[~remove]]+added_f)
    used,indices=np.unique(result_faces,return_inverse=True)
    v,n,uv=v[used],n[used],uv[used];result_faces=indices.reshape(-1,3)
    reconstructions=[r['vehicle']['reconstructed_texture'] for r in receipt if r['vehicle'].get('reconstructed_texture')]
    if reconstructions:
        if len(reconstructions)!=1:raise ValueError('One restored photographic page per tile is currently supported')
        pack_reconstruction(original(tile),dst,uv,reconstructions[0])
    else:
        for level in ['high','low']:
            atomic_bytes(dst/(level+'.wtex'),(original(tile)/(level+'.wtex')).read_bytes())
    write_mesh(dst/'high.wmesh',v,result_faces,n,uv)
    low=visual_lod(dst,v,result_faces,n,uv)
    solid=trimesh.Trimesh(v,result_faces,process=True)
    cv,cf=fast_simplification.simplify(np.asarray(solid.vertices),np.asarray(solid.faces),target_count=min(24000,len(solid.faces)),agg=4)
    collision=seal_collision(cv[cf],receipt,tile['center'])
    atomic_bytes(dst/'collision.wcol',b'WCL1'+np.asarray(collision[:,::-1].reshape(-1,3),dtype='<f4').tobytes())
    info['source_triangles']=info.get('source_triangles',info['triangles'])
    info.update(triangles=len(result_faces),low_triangles=low,collision_triangles=len(collision),street_repair_version=VERSION,
                removed_street_triangles=int(remove.sum()),repaired_vehicle_regions=len(receipt))
    atomic_bytes(dst/'meta.json',json.dumps(info,ensure_ascii=False,indent=2).encode())
    report={'id':tile['id'],'version':VERSION,'source_sha256':info['sha256'],'repairs':receipt,'failures':failures,
            'source_mesh_backup':str((BACKUP/tile['id']).relative_to(ROOT)),
            'removed_source_faces':np.flatnonzero(remove).tolist(),'visual_review':'pending'}
    atomic_bytes(dst/'street-repair.json',json.dumps(report,separators=(',',':')).encode())
    return {'id':tile['id'],'status':'repaired','vehicles':len(receipt),'removed_faces':int(remove.sum()),'failures':failures}

def clip_ground_height(poly,plane,origin,height,above):
    result=[]
    def signed(v):return v[1]-(v[0]-origin[0])*plane[0]-(v[2]-origin[1])*plane[1]-plane[2]-height
    for a,b in zip(poly,[*poly[1:],poly[0]]):
        da,db=signed(a),signed(b)
        ina=da>=0 if above else da<=0;inb=db>=0 if above else db<=0
        if ina:result.append(a)
        if ina!=inb:result.append(a+(b-a)*da/(da-db))
    return result

def seal_collision(triangles,repairs,center):
    """Protect the rebuilt floor from QEM boundary drift and stray low faces."""
    world=triangles+center
    for repair in repairs:
        rect=repair['repair_bounds'];plane=repair['ground_plane'];origin=repair['ground_origin']
        possible=(world[:,:,0].max(1)>rect[0])&(world[:,:,0].min(1)<rect[2])&(world[:,:,2].max(1)>rect[1])&(world[:,:,2].min(1)<rect[3])
        outside=[]
        for triangle in world[possible]:
            inner,remain=split_rect(triangle,rect)
            outside.extend(polygon_triangles(remain))
            if len(inner)>=3:
                # Existing overhead branches/architecture above player clearance
                # retain collision. The replacement handles the surface below.
                above=clip_ground_height(inner,plane,origin,2.1,True)
                outside.extend(polygon_triangles([above]) if len(above)>=3 else [])
        world=np.concatenate([world[~possible],np.array(outside).reshape(-1,3,3)])
    previous=[];ground=[]
    for repair in repairs:
        rect=repair['repair_bounds'];plane=repair['ground_plane'];origin=repair['ground_origin']
        polygon=np.array([[rect[0],0,rect[1]],[rect[0],0,rect[3]],[rect[2],0,rect[3]],[rect[2],0,rect[1]]],dtype=float)
        polygon[:,1]=(polygon[:,0]-origin[0])*plane[0]+(polygon[:,2]-origin[1])*plane[1]+plane[2]
        pieces=[polygon]
        for earlier in previous:
            remaining=[]
            for piece in pieces:
                _,outside=split_rect(piece,earlier);remaining.extend(outside)
            pieces=remaining
        ground.extend(polygon_triangles(pieces));previous.append(rect)
    return np.concatenate([world,np.array(ground).reshape(-1,3,3)])-center

def pack_reconstruction(source,destination,uv,reconstruction):
    """Append one restored page; existing BC1 blocks retain their exact bytes."""
    raw=(source/'high.wtex').read_bytes()
    _,w,h=struct.unpack('<4sII',raw[:12])
    if h+2048>8192:raise ValueError('No atlas space available without reducing source resolution')
    base=Image.frombytes('RGBA',(w,h),raw[12:12+((w+3)//4)*((h+3)//4)*8],'bcn',(1,'DXT1')).convert('RGB')
    page=Image.open(ROOT/reconstruction['path']).convert('RGB').resize((1024,1024),Image.Resampling.LANCZOS)
    atlas=Image.new('RGB',(w,h+2048))
    atlas.paste(base,(0,0));atlas.paste(page,(0,h+16))
    texture(atlas,destination/'high.wtex',8192)
    # Asset packing, not image inpainting: preserve every original aligned mip
    # block so adding a restored page cannot blur the surrounding buildings.
    packed=bytearray((destination/'high.wtex').read_bytes())
    old_offset=new_offset=12;ow,nw=w,w;oh,nh=h,h+2048
    while True:
        old_size=max(1,(ow+3)//4)*max(1,(oh+3)//4)*8
        new_size=max(1,(nw+3)//4)*max(1,(nh+3)//4)*8
        if ow==nw and oh%4==0:packed[new_offset:new_offset+old_size]=raw[old_offset:old_offset+old_size]
        old_offset+=old_size;new_offset+=new_size
        if nw==1 and nh==1:break
        ow=max(1,ow//2);oh=max(1,oh//2);nw=max(1,nw//2);nh=max(1,nh//2)
    atomic_bytes(destination/'high.wtex',bytes(packed))
    texture(atlas,destination/'low.wtex',1024)
    restored=uv[:,0]<-.5
    uv[~restored,1]*=h/(h+2048)
    uv[restored,0]=(-uv[restored,0]-1)*1024/w
    uv[restored,1]=(h+16+uv[restored,1]*1024)/(h+2048)

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--workers',type=int,default=2);p.add_argument('--force',action='store_true');p.add_argument('--tile');args=p.parse_args()
    all_tiles=json.loads((CITY/'manifest.json').read_text())['tiles']
    vehicles=json.loads((ROOT/'data/processed/vehicle-removals.json').read_text())['vehicles']
    vehicles=[v for v in vehicles if v.get('review') in ['confirmed','accepted_detection']]
    tiles=[t for t in all_tiles if any(b['bounds_world'][2]>=t['minimum'][0] and b['bounds_world'][0]<=t['maximum'][0] and b['bounds_world'][3]>=t['minimum'][2] and b['bounds_world'][1]<=t['maximum'][2] for b in vehicles)]
    if args.force:
        ids={t['id'] for t in tiles}
        tiles.extend(t for t in all_tiles if t['id'] not in ids and t.get('street_repair_version'))
    if args.tile:tiles=[t for t in tiles if t['id']==args.tile]
    results=[]
    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as pool:
        jobs=[pool.submit(repair,t,vehicles,args.force) for t in tiles]
        for f in concurrent.futures.as_completed(jobs):
            r=f.result();results.append(r);print(r['id'],r['status'],r.get('vehicles',0),'deferred',len(r.get('failures',[])),flush=True)
    manifest()
    atomic_bytes(BACKUP/'manifest.json',json.dumps({'tiles':[json.loads(p.read_text()) for p in BACKUP.glob('*/meta.json')]}).encode())
    atomic_bytes(ROOT/'data/processed/street-repair-report.json',json.dumps({'results':results},ensure_ascii=False,indent=2).encode())

if __name__=='__main__':main()
