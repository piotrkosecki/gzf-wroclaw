extends Node3D
## Authored landmark over OSM water outline 277426784. Photos are references only.
## OSM basin was rendered at river datum; this shallow solid insert closes it.
const CENTER := Vector3(-64.8505,4.24,-46.6415)
const ANGLE := -.40912
var model: Node3D
var pane_count := 0
var game: Node3D

func update_focus(where: Vector3) -> void:
	var distance:=Vector2(where.x-CENTER.x,where.z-CENTER.z).length()
	if model==null and distance<420 and game.city.clean_mode: _build()
	elif model!=null and distance>520:
		model.queue_free()
		model=null
		pane_count=0

func block(label: String,at: Vector3,size: Vector3,mat: Material,solid: bool=true) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new();mesh.name=label
	var box:=BoxMesh.new();box.size=size
	mesh.mesh=box;mesh.material_override=mat
	model.add_child(mesh);mesh.position=at
	if solid:
		var body:=StaticBody3D.new();body.collision_layer=1;body.collision_mask=0
		var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size
		col.shape=shape;body.add_child(col);mesh.add_child(body)
	return mesh

func _build() -> void:
	model=Node3D.new();model.name="Zdroj";add_child(model)
	model.position=CENTER;model.rotation.y=ANGLE
	var granite:=ShaderMaterial.new();granite.shader=load("res://assets/zdroj_granite.gdshader")
	# 23.2 x 5.6 m pad overlaps the complete OSM water cut; no exposed deep slit.
	block("BasinBottom",Vector3(0,-.36,0),Vector3(5.6,.48,23.2),granite)
	for side in [-1,1]:
		block("OuterPaving",Vector3(side*1.98,-.06,0),Vector3(1.64,.12,23.2),granite)
		block("GraniteRim",Vector3(side*1.3,.08,0),Vector3(.3,.16,22.9),granite)
		block("BasinEnd",Vector3(0,.08,side*11.35),Vector3(2.9,.16,.3),granite)
	var water:=ShaderMaterial.new();water.shader=load("res://assets/zdroj_water.gdshader")
	block("ShallowWater",Vector3(0,-.015,0),Vector3(2.3,.012,22.4),water,false)
	var glass:=ShaderMaterial.new();glass.shader=load("res://assets/zdroj_glass.gdshader")
	# Main and staggered secondary rows: 29 thick, irregular glass sheets.
	for i in range(19):
		var z: float=-10.65+i*1.18
		pane(Vector3(-.28,.16,z),1.16,1.5+1.45*sin((i/18.0)*PI)+.25*sin(i*1.7),i,glass)
	for i in range(10):
		var z: float=-9.7+i*2.06
		pane(Vector3(.4,.16,z),1.65,1.3+.65*sin(i*.9)+.2*sin(i*2.3),i+19,glass)
	var rock_mesh:=SphereMesh.new();rock_mesh.radial_segments=7;rock_mesh.rings=4
	rock_mesh.radius=1;rock_mesh.height=2
	for i in range(34):
		var rock:=MeshInstance3D.new();rock.mesh=rock_mesh;rock.material_override=granite
		model.add_child(rock)
		rock.position=Vector3((.74 if i%2==0 else -.78),.03,-10.7+(i/2)*1.3)
		rock.scale=Vector3(.28+.12*sin(i*2.1),.18+.08*cos(i*1.3),.45)
		rock.rotation.y=i*1.7
	var spray:=ShaderMaterial.new();spray.shader=load("res://assets/zdroj_spray.gdshader")
	var jet_mesh:=CylinderMesh.new();jet_mesh.top_radius=.016;jet_mesh.bottom_radius=.032
	jet_mesh.height=1;jet_mesh.radial_segments=6;jet_mesh.rings=1
	var jets:=MultiMesh.new();jets.transform_format=MultiMesh.TRANSFORM_3D;jets.use_colors=true
	jets.mesh=jet_mesh;jets.instance_count=72
	for i in range(72):
		var h: float=.45+1.4*abs(sin(i*1.83))
		jets.set_instance_transform(i,Transform3D(Basis().scaled(Vector3(1,h,1)),Vector3((.91 if i%2==0 else -.91),h*.5,-10.7+(i/2)*.61)))
		jets.set_instance_color(i,Color(float(i)/72.0,1,1))
	var streams:=MultiMeshInstance3D.new();streams.name="WaterJets";streams.multimesh=jets
	streams.material_override=spray;model.add_child(streams)

func pane(at: Vector3,width: float,height: float,seed_value: int,mat: Material) -> void:
	var vertices:=PackedVector3Array();var indices:=PackedInt32Array();var uv:=PackedVector2Array()
	# Front/back polygon vertices follow the scalloped silhouette, not a box.
	var outline:=PackedVector2Array([Vector2(-width*.5,0),Vector2(width*.5,0)])
	for j in range(9):
		var z: float=width*.5-width*j/8.0
		outline.append(Vector2(z,height+.085*sin(j*1.8+seed_value)+.06*cos(j*.8+seed_value*1.3)))
	var faces:=Geometry2D.triangulate_polygon(outline)
	for side in [-1,1]:
		for p in outline:
			vertices.append(Vector3(side*.018,p.y,p.x));uv.append(Vector2(p.x,p.y))
	var n:=outline.size()
	for i in range(0,faces.size(),3):
		indices.append_array([faces[i],faces[i+1],faces[i+2],faces[i+2]+n,faces[i+1]+n,faces[i]+n])
	for i in range(n):
		var j: int=(i+1)%n
		indices.append_array([i,j,j+n,i,j+n,i+n])
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		st.set_uv(uv[index]);st.add_vertex(vertices[index])
	st.generate_normals()
	var instance:=MeshInstance3D.new();instance.name="GlassPane%d"%seed_value
	instance.mesh=st.commit();instance.material_override=mat
	model.add_child(instance);instance.position=at;instance.rotation.y=.10*sin(seed_value*1.5)
	var body:=StaticBody3D.new();body.collision_layer=1;body.collision_mask=0
	var shape:=CollisionShape3D.new();var hull:=ConvexPolygonShape3D.new();hull.points=vertices
	shape.shape=hull;body.add_child(shape);instance.add_child(body)
	pane_count+=1
