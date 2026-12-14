"""Reviewable vehicle coordinates from orthographic survey renders; CPU-only ONNX.

Model: EdgeFirst/visdrone-yolo11-det, YOLO11m FP32 1280, AGPL-3.0 weights.
This preparation tool and model are not shipped with or required by the game.
No detections directly mutate the city.
"""
import argparse
import json
from pathlib import Path
import time
import numpy as np
import onnxruntime as ort
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
MODEL='EdgeFirst/visdrone-yolo11-det'
MODEL_FILE=ROOT/'.tools/vehicle-detector/1280/onnx/visdrone-yolo11m-det-fp32-1280.onnx'

def nms(boxes,scores,threshold=.4):
    order=scores.argsort()[::-1];keep=[]
    area=np.maximum(0,boxes[:,2]-boxes[:,0])*np.maximum(0,boxes[:,3]-boxes[:,1])
    while len(order):
        i=order[0];keep.append(i);rest=order[1:]
        if not len(rest):break
        lo=np.maximum(boxes[i,:2],boxes[rest,:2]);hi=np.minimum(boxes[i,2:],boxes[rest,2:])
        inter=np.prod(np.maximum(0,hi-lo),axis=1)
        overlap=inter/np.maximum(1e-6,area[i]+area[rest]-inter)
        order=rest[overlap<threshold]
    return keep

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('images',nargs='+')
    p.add_argument('--threshold',type=float,default=.25)
    p.add_argument('--threads',type=int,default=8)
    p.add_argument('--skip-existing',action='store_true')
    args=p.parse_args()
    options=ort.SessionOptions();options.intra_op_num_threads=args.threads;options.inter_op_num_threads=1
    session=ort.InferenceSession(str(MODEL_FILE),sess_options=options,providers=['CPUExecutionProvider'])
    labels=json.loads(session.get_modelmeta().custom_metadata_map['labels'])
    files=[]
    for name in args.images:
        if '*' in name:files.extend(sorted(Path('.').glob(name)))
        else:files.append(Path(name))
    for path in files:
        out=Path(str(path)+'.vehicles.json')
        if args.skip_existing and out.exists():continue
        geo=json.loads(Path(str(path)+'.json').read_text())
        picture=Image.open(path).convert('RGB');w,h=picture.size
        started=time.monotonic()
        ratio=min(1280/w,1280/h);nw,nh=round(w*ratio),round(h*ratio)
        px,py=(1280-nw)//2,(1280-nh)//2
        canvas=np.full((1280,1280,3),114,dtype=np.uint8)
        canvas[py:py+nh,px:px+nw]=np.asarray(picture.resize((nw,nh),Image.Resampling.BILINEAR))
        tensor=np.ascontiguousarray(canvas.transpose(2,0,1)[None],dtype=np.float32)/255.0
        result=session.run(None,{'images':tensor})[0][0].T
        classes=result[:,4:].argmax(axis=1);scores=result[:,4:].max(axis=1)
        selected=(scores>=args.threshold)&np.isin(classes,[3,4,5,8])
        result=result[selected];classes=classes[selected];scores=scores[selected]
        boxes=np.column_stack([result[:,:2]-result[:,2:4]/2,result[:,:2]+result[:,2:4]/2])
        if len(boxes) and boxes.max()<2:boxes*=1280
        boxes[:,[0,2]]=(boxes[:,[0,2]]-px)/ratio;boxes[:,[1,3]]=(boxes[:,[1,3]]-py)/ratio
        records=[]
        for i in nms(boxes,scores):
            b=boxes[i].tolist()
            world=[geo['center'][0]-geo['side_metres']/2+b[0]/w*geo['side_metres'],
                   geo['center'][1]-geo['side_metres']/2+b[1]/h*geo['side_metres'],
                   geo['center'][0]-geo['side_metres']/2+b[2]/w*geo['side_metres'],
                   geo['center'][1]-geo['side_metres']/2+b[3]/h*geo['side_metres']]
            size=[world[2]-world[0],world[3]-world[1]]
            if min(size)<.7 or max(size)>18 or max(size)<1.8:continue
            records.append({'bounds_world':world,'bounds_pixels':b,'score':float(scores[i]),
                            'label':labels[classes[i]],'review':'pending','source_image':str(path)})
        out.write_text(json.dumps({'model':MODEL,'image':str(path),'vehicles':records},indent=2))
        print(path,len(records),'candidates',round(time.monotonic()-started,2),'seconds',flush=True)

if __name__=='__main__':main()
