"""Run in Blender: blender -b --python tools/prepare_car.py.
Mike Pan / Morgan McGuire BMW demo, CC0. PBR conversion and wheel pivots.
"""
import bpy
from mathutils import Matrix, Vector
from pathlib import Path
root = Path(__file__).resolve().parents[1]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.wm.obj_import(filepath=str(root/'data/source/bmw-mcguire/bmw.obj'))
objects = list(bpy.context.selected_objects)
# The archive contains an overlapping inner body shell. Keeping it in a real-
# time renderer causes z-fighting on the doors, roof and fenders.
for o in list(objects):
    if o.name == 'carShell001':
        objects.remove(o)
        bpy.data.objects.remove(o,do_unlink=True)
all_points=[o.matrix_world@v.co for o in objects for v in o.data.vertices]
low=Vector(tuple(min(v[i] for v in all_points) for i in range(3)))
high=Vector(tuple(max(v[i] for v in all_points) for i in range(3)))
print('BOUNDS',low,high)
scale=4.4/(high.x-low.x)
cx=(high.x+low.x)/2; cy=(high.y+low.y)/2
# The archive's grille is at negative world X. Blender +Y points forwards;
# glTF export maps it to Godot -Z, matching the vehicle controller.
matrix=Matrix(((0,scale,0,-cy*scale), (-scale,0,0,cx*scale),
               (0,0,scale,-low.z*scale), (0,0,0,1)))
for o in objects:
    o.data.transform(matrix @ o.matrix_world)
    o.matrix_world=Matrix.Identity(4)
    o.data.update()
    for poly in o.data.polygons: poly.use_smooth=True
for m in bpy.data.materials:
    m.use_nodes=True
    m.node_tree.nodes.clear()
    p=m.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
    out=m.node_tree.nodes.new('ShaderNodeOutputMaterial')
    m.node_tree.links.new(p.outputs['BSDF'],out.inputs['Surface'])
    p.inputs['Base Color'].default_value=m.diffuse_color
    p.inputs['Roughness'].default_value=.4
    name=m.name.lower()
    if 'carshell' in name:
        p.inputs['Base Color'].default_value=(.018,.085,.073,1)
        p.inputs['Metallic'].default_value=.72
        p.inputs['Roughness'].default_value=.23
        p.inputs['Coat Weight'].default_value=.8
        p.inputs['Coat Roughness'].default_value=.14
    elif 'chrome' in name or 'silver' in name or name=='mirror':
        p.inputs['Base Color'].default_value=(.5,.55,.57,1)
        p.inputs['Metallic'].default_value=.95
        p.inputs['Roughness'].default_value=.19
    elif 'glass' in name:
        m.use_backface_culling=True
        p.inputs['Base Color'].default_value=(.025,.045,.055,1)
        p.inputs['Metallic'].default_value=.35
        p.inputs['Roughness'].default_value=.08
        if 'head' in name:
            p.inputs['Base Color'].default_value=(.48,.58,.63,1)
            p.inputs['Alpha'].default_value=.22
            m.surface_render_method='DITHERED'
    elif name=='tirerubber':
        p.inputs['Base Color'].default_value=(.013,.015,.016,1)
        p.inputs['Roughness'].default_value=.88
    elif 'angel' in name:
        p.inputs['Emission Color'].default_value=(1,.85,.65,1)
        p.inputs['Emission Strength'].default_value=2
    elif name=='tailight':
        p.inputs['Base Color'].default_value=(.45,.008,.005,1)
        p.inputs['Emission Color'].default_value=(.3,.003,.001,1)
        p.inputs['Emission Strength'].default_value=.5

# Group each wheel assembly around its physical centre for steering/rotation.
wheel_parts=[o for o in objects if o.name.startswith('Tire')]
wheel_groups={}
for o in wheel_parts:
    center=sum((v.co for v in o.data.vertices),Vector())/len(o.data.vertices)
    key=('front' if center.y>0 else 'rear')+('_left' if center.x<0 else '_right')
    wheel_groups.setdefault(key,[]).append(o)
for name,parts in wheel_groups.items():
    rubber=next(o for o in parts if 'Rubber' in o.name)
    vertices=[v.co for v in rubber.data.vertices]
    center=Vector(tuple((min(v[i] for v in vertices)+max(v[i] for v in vertices))/2 for i in range(3)))
    pivot=bpy.data.objects.new('wheel_'+name,None)
    bpy.context.collection.objects.link(pivot)
    pivot.location=center
    for o in parts:
        o.data.transform(Matrix.Translation(-center))
        o.parent=pivot
    print('WHEEL',name,list(center))
bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/car.glb'), export_format='GLB',
                         export_apply=True, export_yup=True, export_animations=False)
