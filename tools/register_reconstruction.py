"""Measure image registration; stores UV homography without editing image pixels."""
import argparse,json
from pathlib import Path
import cv2
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('vehicle_id');args=p.parse_args()
    path=ROOT/'data/processed/vehicle-removals.json';data=json.loads(path.read_text())
    vehicle=next(v for v in data['vehicles'] if v['id']==args.vehicle_id);record=vehicle['reconstructed_texture']
    source=cv2.imread(str(ROOT/record['source_image']),0);target=cv2.imread(str(ROOT/record['path']),0)
    if source is None or target is None:raise SystemExit('Missing source or restored image')
    sift=cv2.SIFT_create(nfeatures=5000)
    k1,d1=sift.detectAndCompute(source,None);k2,d2=sift.detectAndCompute(target,None)
    pairs=[m for m,n in cv2.BFMatcher().knnMatch(d1,d2,k=2) if m.distance<.7*n.distance]
    a=np.float32([k1[m.queryIdx].pt for m in pairs])/[source.shape[1],source.shape[0]]
    b=np.float32([k2[m.trainIdx].pt for m in pairs])/[target.shape[1],target.shape[0]]
    H,mask=cv2.findHomography(a,b,cv2.RANSAC,.003)
    if H is None or mask.sum()<50:raise SystemExit('Restoration does not match survey; do not apply')
    record['homography']=H.tolist();record['registration_inliers']=int(mask.sum())
    path.write_text(json.dumps(data,ensure_ascii=False,indent=2));print(int(mask.sum()),'registration inliers')
if __name__=='__main__':main()
