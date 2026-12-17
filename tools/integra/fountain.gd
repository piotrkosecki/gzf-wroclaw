extends SceneTree
var buf:=PackedFloat32Array()

func _initialize():
    call_deferred("_emit")

func surface(mesh: Mesh, t: Transform3D, tag:float, phase:float=1.):
    var arr:=mesh.surface_get_arrays(0)
    var verts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
    var ids = arr[Mesh.ARRAY_INDEX]
    var uv=arr[Mesh.ARRAY_TEX_UV]
    if ids==null or ids.size()==0:ids=range(verts.size())
    for i in range(0,ids.size(),3):
        var a: Vector3=t*verts[ids[i]]
        var b: Vector3=t*verts[ids[i+2]]
        var c: Vector3=t*verts[ids[i+1]]
        var norm: Vector3=(b-a).cross(c-a).normalized()
        if norm.length()<.1:continue
        for j in [ids[i],ids[i+2],ids[i+1]]:
            var v:Vector3=t*verts[j]
            var tex: Vector2=uv[j] if uv!=null else Vector2.ZERO
            buf.append_array(PackedFloat32Array([v.x,v.y,v.z,norm.x,norm.y,norm.z,tag,tex.x,tex.y,phase,verts[j].x,verts[j].z]))

func _emit():
    var f=load("res://scripts/fountain_zdroj.gd").new()
    root.add_child(f)
    f._build()
    for part in f.model.get_children():
        if part is MeshInstance3D:
            var tag:=51
            if part.name.begins_with("Glass"):tag=50
            if part.name.begins_with("Shallow"):tag=53
            surface(part.mesh,part.global_transform,tag)
        if part is MultiMeshInstance3D:
            for i in part.multimesh.instance_count:
                surface(part.multimesh.mesh,part.global_transform*part.multimesh.get_instance_transform(i),52,float(i)/72.)
    var file:=FileAccess.open("res://.tools/integra/fountain.bin",FileAccess.WRITE)
    file.store_buffer(buf.to_byte_array())
    file.close()
    print("ZDRÓJ ",buf.size()/36)
    f.free()
    quit()
