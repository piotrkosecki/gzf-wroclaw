"""Independent road and footbridge profiles. Pedestrian bridges cannot lift streets."""
import collections,heapq,math
import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.linalg import spsolve

def spread(graph,seeds,grade=.045):
    heights=dict(seeds);queue=[(-h,p) for p,h in seeds.items()];heapq.heapify(queue)
    while queue:
        neg,p=heapq.heappop(queue);h=-neg
        if h<heights.get(p,0)-1e-8:continue
        for q,d in graph[p]:
            new=h-d*grade
            if new>heights.get(q,0)+1e-8:
                heights[q]=new;heapq.heappush(queue,(-new,q))
    return heights

def solve(records):
    vehicle=collections.defaultdict(list);ped=collections.defaultdict(list)
    road_seeds={};ped_seeds={}
    for d in records:
        graph=ped if d['foot'] else vehicle
        for a,b in zip(d['points'],d['points'][1:]):
            distance=math.dist(a,b)
            if distance<.001:continue
            graph[a].append((b,distance));graph[b].append((a,distance))
        if d['lift']:
            seeds=ped_seeds if d['foot'] else road_seeds
            for p in d['points']:seeds[p]=max(seeds.get(p,0),d['lift'])
    road_heights=spread(vehicle,road_seeds)
    # Shared road crossings are hard anchors. Solve only local footbridge
    # approaches; inverse edge length gives linear grade along each path.
    anchors={p:road_heights.get(p,0) for p in ped if p in vehicle}
    ped_seeds={p:h for p,h in ped_seeds.items() if p not in anchors}
    influence=spread(ped,ped_seeds|{p:h for p,h in anchors.items() if h>0},.025)
    fixed={p:0.0 for p in ped if p not in influence}
    fixed.update(ped_seeds);fixed.update(anchors)
    unknown=[p for p in influence if p not in fixed];index={p:i for i,p in enumerate(unknown)}
    row=[];col=[];value=[];rhs=np.zeros(len(unknown))
    for p,i in index.items():
        total=0
        for q,distance in ped[p]:
            weight=1/max(.001,distance);total+=weight
            if q in index:row.append(i);col.append(index[q]);value.append(-weight)
            else:rhs[i]+=weight*fixed.get(q,0)
        row.append(i);col.append(i);value.append(total)
    result=spsolve(csr_matrix((value,(row,col)),shape=(len(unknown),len(unknown))),rhs) if unknown else []
    foot_heights=fixed|{p:float(max(0,result[i])) for p,i in index.items()}
    for d in records:
        heights=foot_heights if d['foot'] else road_heights
        d['heights']=[heights.get(p,0) for p in d['points']]
    return {'vehicle_bridge_seed_nodes':len(road_seeds),'pedestrian_bridge_seed_nodes':len(ped_seeds),'grounded_pedestrian_road_junctions':len(anchors),'pedestrian_profile_nodes':len(unknown)}
