extends SceneTree
var buf:=PackedFloat32Array()

func _initialize():
    call_deferred("_emit")

func surface(mesh: Mesh, t: Transform3D, rgb: Vector3):
    var arr:=mesh.surface_get_arrays(0)
    var verts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
    var ids = arr[Mesh.ARRAY_INDEX]
    if ids==null or ids.size()==0:ids=range(verts.size())
    for i in range(0,ids.size(),3):
        var a: Vector3=t*verts[ids[i]]
        var b: Vector3=t*verts[ids[i+2]]
        var c: Vector3=t*verts[ids[i+1]]
        var norm: Vector3=(b-a).cross(c-a).normalized()
        if norm.length()<.1:continue
        for v in [a,b,c]:
            buf.append_array(PackedFloat32Array([v.x,v.y,v.z,norm.x,norm.y,norm.z,rgb.x,rgb.y,rgb.z]))


func _emit():
    for spec in [["WROCŁAW GŁÓWNY",0.0138,Vector3(310.84,18.7,1207),Vector3(.208,0,-.978),.65,"ee4e18","station"],["R E N O M A",.021,Vector3(-97.39,28.69,691.4),Vector3(-.96,0,-.28),.28,"282928","renoma"]]:
        buf.clear()
        var mesh:=TextMesh.new()
        mesh.text=spec[0]
        mesh.font=preload("res://assets/fonts/DejaVuSans-Bold.ttf")
        mesh.font_size=96
        mesh.pixel_size=spec[1]
        mesh.depth=.038
        var n:Vector3=spec[3]
        var t:=Transform3D(Basis(Vector3.UP,atan2(n.x,n.z)),spec[2]+n*spec[4])
        var color:=Color(spec[5]).srgb_to_linear()
        surface(mesh,t,Vector3(color.r,color.g,color.b))
        var file:=FileAccess.open("res://.tools/integra/"+spec[6]+".bin",FileAccess.WRITE)
        file.store_buffer(buf.to_byte_array())
        file.close()
        print(spec[0]," ",buf.size()/27)
    quit()
