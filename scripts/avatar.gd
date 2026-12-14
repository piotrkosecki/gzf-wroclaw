extends Node3D
## Articulated metre-scale pedestrian. Animation is driven by actual travel.
var legs: Array[Node3D]=[]
var knees: Array[Node3D]=[]
var arms: Array[Node3D]=[]
var elbows: Array[Node3D]=[]
var torso: Node3D
var phase:=0.0
var blend:=0.0

func material(color: Color,roughness: float=.85) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=roughness
	return m

func part(parent: Node3D,mesh: Mesh,pos: Vector3,mat: Material,scale_value: Vector3=Vector3.ONE) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	node.position=pos
	node.scale=scale_value
	parent.add_child(node)
	return node

func capsule(radius: float,height: float) -> CapsuleMesh:
	var mesh:=CapsuleMesh.new()
	mesh.radius=radius
	mesh.height=height
	mesh.radial_segments=12
	mesh.rings=4
	return mesh

func box(size: Vector3) -> BoxMesh:
	var mesh:=BoxMesh.new()
	mesh.size=size
	return mesh

func joint(parent: Node3D,pos: Vector3) -> Node3D:
	var node:=Node3D.new()
	node.position=pos
	parent.add_child(node)
	return node

func _ready() -> void:
	var jacket:=material(Color(.12,.25,.29))
	var trim:=material(Color(.18,.34,.37))
	var trousers:=material(Color(.075,.09,.12))
	var skin:=material(Color(.63,.40,.28))
	var hair:=material(Color(.055,.035,.025))
	var sole:=material(Color(.68,.69,.65))
	var shoe:=material(Color(.13,.14,.15))
	torso=joint(self,Vector3(0,.91,0))
	part(torso,capsule(.19,.58),Vector3(0,.26,0),jacket,Vector3(1.18,1,.68))
	part(torso,capsule(.17,.22),Vector3.ZERO,trousers,Vector3(1.14,1,.76))
	part(torso,capsule(.13,.22),Vector3(0,.46,.09),trim,Vector3(1.18,.55,.7))
	part(torso,capsule(.064,.16),Vector3(0,.56,0),skin)
	part(torso,capsule(.113,.26),Vector3(0,.72,-.012),skin,Vector3(.9,1,.87))
	part(torso,capsule(.116,.19),Vector3(0,.78,.012),hair,Vector3(.92,.8,.92))
	part(torso,capsule(.024,.05),Vector3(0,.71,-.108),skin,Vector3(.7,1,.8))
	for side in [-1.0,1.0]:
		part(torso,capsule(.022,.06),Vector3(side*.107,.72,0),skin,Vector3(.6,1,.8))
		part(torso,box(Vector3(.025,.012,.008)),Vector3(side*.045,.74,-.108),hair)
		var arm:=joint(torso,Vector3(side*.235,.43,0))
		arms.append(arm)
		part(arm,capsule(.073,.32),Vector3(side*.012,-.12,0),jacket)
		var elbow:=joint(arm,Vector3(side*.025,-.265,0))
		elbows.append(elbow)
		part(elbow,capsule(.058,.28),Vector3(0,-.10,0),jacket)
		part(elbow,capsule(.046,.12),Vector3(0,-.265,0),skin,Vector3(.8,1,.7))
		var leg:=joint(self,Vector3(side*.11,.86,0))
		legs.append(leg)
		part(leg,capsule(.093,.43),Vector3(0,-.17,0),trousers,Vector3(1,1,.92))
		var knee:=joint(leg,Vector3(0,-.37,0))
		knees.append(knee)
		part(knee,capsule(.067,.40),Vector3(0,-.17,0),trousers)
		part(knee,box(Vector3(.14,.055,.28)),Vector3(0,-.44,-.065),sole)
		part(knee,capsule(.075,.24),Vector3(0,-.38,-.06),shoe,Vector3(.9,.48,1.8))
		part(knee,box(Vector3(.065,.02,.075)),Vector3(0,-.342,-.10),sole)
	# Jacket seams and a small shoulder panel give the back a readable silhouette.
	part(torso,box(Vector3(.29,.022,.012)),Vector3(0,.34,.133),trim)
	part(torso,box(Vector3(.012,.36,.012)),Vector3(0,.23,-.134),trim)

func animate(distance: float,speed: float,on_ground: bool,vertical_speed: float,delta: float) -> void:
	blend=lerpf(blend,clampf(speed/3.0,0,1),1-exp(-delta*12))
	phase+=distance*(4.2 if speed>4 else 5.3)
	var stride:=sin(phase)*blend*(.78 if speed>4 else .5)
	for i in 2:
		var sign_value:=1.0 if i==0 else -1.0
		legs[i].rotation.x=stride*sign_value if on_ground else -.25*sign_value
		knees[i].rotation.x=-maxf(0,stride*sign_value)*1.15 if on_ground else -.6
		arms[i].rotation.x=-stride*sign_value*.85-.05
		arms[i].rotation.z=sign_value*.07
		elbows[i].rotation.x=.18+blend*(.6 if speed>4 else .15)
	torso.position.y=.91+absf(sin(phase))*blend*.025
	torso.rotation.x=-minf(speed*.012,.08) if on_ground else clampf(vertical_speed*.015,-.08,.08)
