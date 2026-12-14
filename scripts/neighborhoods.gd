extends Node3D
## Local facade skins. Only standalone solids add perimeter colliders. Texture sets load asynchronously.
const MIB=1048576
const MAX_BUILDINGS=280
const MESH_BUDGET=8*MIB
const TEXTURE_BUDGET=48*MIB
const STYLE_KIND={0:"plaster",1:"plaster",2:"plaster",4:"concrete",5:"concrete",6:"brick",18:"plaster"}
# One unfinished mesh at a time. Avoid expanding large roofs and sculptures
# into thousands of vertices on the frame that a new area becomes visible.
const FACES_PER_FRAME:=144
class FacadeBuffer:
	var id: String
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var uv2:=PackedVector2Array()
	var colors:=PackedColorArray()

var staging: FacadeBuffer
const ATLAS={0:"rynek",7:"ostrow",8:"ostrow",14:"ostrow",18:"rynek"}
const CELL:=256.0
var blocks: Dictionary={}
var build_queue: Array=[]
var last_focus:=Vector3.INF
var dirty:=true
var last_profile:=-1
var last_plan_ms:=0.0
var game: Node3D
var catalog: Dictionary
var buildings: Array=[]
var zones: Array=[]
var active: Dictionary={}
var desired: Dictionary={}
var materials: Array[ShaderMaterial]=[]
var cache: Dictionary={}
var jobs: Dictionary={}
var wanted: Dictionary={}
var paths: Dictionary={}
var failed: Dictionary={}
var timer:=1.0
var mesh_bytes:=0
var texture_bytes:=0
var peak_texture_bytes:=0
var peak_mesh_bytes:=0
var loads:=0
var evictions:=0
var error_message:=""
var enabled:=true
var ground_zones:=PackedVector4Array()
var ground_version:=1

func texture_residency(tex: Texture2D, channel: String) -> int:
	return game.city.IO.compressed_bytes(tex,16 if channel=="normal" else 8)

func _ready() -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/quest-neighborhoods.json"))
	buildings=catalog.buildings;zones=catalog.zones
	enabled=game.city.clean_mode and not "--no-neighborhoods" in OS.get_cmdline_user_args()
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/neighborhood-materials.json")):
		paths[row.kind+"/"+row.tier+"/"+row.channel]="res://"+row.path
	for row in buildings:
		row.style=int(row.style)
		var cell:=Vector2i(floori(row.center[0]/CELL),floori(row.center[1]/CELL))
		if not blocks.has(cell):blocks[cell]=[]
		row.tile_id="Clean-%d_%d"%[cell.x,cell.y]
		row.landmark=row.has("skyline") or row.style in [3,8,9,10,11,12,13]
		row.bytes=(row.walls.size()+row.get("skyline",[]).size())*6*56
		blocks[cell].append(row)
	for i in range(catalog.styles.size()):
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://assets/landmark.gdshader") if i==0 or i>=7 else preload("res://assets/neighborhood_facade.gdshader")
		mat.set_shader_parameter("architecture",i);materials.append(mat)
	for zone in zones:
		if zone.has("surface"):ground_zones.append(Vector4(zone.center[0],zone.center[1],zone.radius,zone.surface))
	game.city.tile_loaded.connect(_on_tile)
	set_process(enabled)

func _on_tile(entry: Dictionary) -> void:
	if not enabled:return
	_apply_ground(entry)
	var center: Vector3=entry.tile.center_v
	if blocks.has(Vector2i(floori(center.x/CELL),floori(center.z/CELL))):dirty=true

func _process(delta: float) -> void:
	timer+=delta
	var profile:=int(game.low_quality)+2*int(game.city.reference_materials)
	if timer>.20:
		timer=0
		if dirty or last_profile!=profile or game.city.focus.distance_squared_to(last_focus)>9:
			var start:=Time.get_ticks_usec()
			last_focus=game.city.focus
			last_profile=profile
			dirty=false
			_plan()
			last_plan_ms=(Time.get_ticks_usec()-start)*.001
	_install_textures()
	# The queue is rebuilt when the focus moves. No scan of resident buildings
	# in steady state, and at most one mesh allocation per rendered frame.
	if staging!=null and not desired.has(staging.id):staging=null
	if staging==null and not build_queue.is_empty():
		staging=FacadeBuffer.new()
		staging.id=build_queue.pop_back().id
	if staging!=null:
		var row: Dictionary=desired[staging.id]
		if game.city.active.has(row.tile_id):
			_build(row)
		else:
			dirty=true
			staging=null
	peak_mesh_bytes=maxi(peak_mesh_bytes,mesh_bytes)
	peak_texture_bytes=maxi(peak_texture_bytes,texture_bytes)

func _plan() -> void:
	var near: Array=[]
	var here:=Vector2(last_focus.x,last_focus.z)
	var center:=Vector2i(floori(here.x/CELL),floori(here.y/CELL))
	for x in range(center.x-4,center.x+5):
		for z in range(center.y-4,center.y+5):
			var key:=Vector2i(x,z)
			if not blocks.has(key):continue
			var block: Array=blocks[key]
			if not game.city.active.has(block[0].tile_id):continue
			for row in block:
				var distance:=maxf(0,Vector2(row.center[0],row.center[1]).distance_to(here)-row.radius)
				var radius:=900.0 if row.landmark else (165.0 if game.low_quality else 255.0)
				if not row.landmark and row.get("avenue",false):radius=245.0 if game.low_quality else 395.0
				var kept:=active.has(row.id)
				if distance>radius+(32.0 if kept else 0.0):continue
				row.distance=distance
				row.priority=distance-(14.0 if kept else 0.0)-(900.0 if row.landmark else 0.0)
				near.append(row)
	near.sort_custom(func(a,b):return a.priority<b.priority)
	desired.clear();wanted.clear();build_queue.clear()
	var planned:=0
	for row in near:
		if desired.size()>=MAX_BUILDINGS or planned+row.bytes>MESH_BUDGET:break
		planned+=row.bytes;desired[row.id]=row
		if not active.has(row.id) and (staging==null or row.id!=staging.id):build_queue.append(row)
		var style:=int(row.style)
		if ATLAS.has(style):wanted[ATLAS[style]]="atlas"
		var kind: String=STYLE_KIND.get(style,"")
		if kind.is_empty():continue
		var cutoff:=140.0 if cache.get(kind,{}).get("tier","")=="2k" else 100.0
		var tier:="2k" if row.distance<cutoff and not game.low_quality else "1k"
		if not wanted.has(kind) or tier=="2k":wanted[kind]=tier
	build_queue.reverse()
	for zone in zones:
		if zone.has("surface") and Vector2(zone.center[0]-game.city.focus.x,zone.center[1]-game.city.focus.z).length()<zone.radius+120:
			wanted["granite"]="1k" if game.low_quality else "2k"
			wanted["gravel"]="1k";break
	if not game.city.reference_materials:wanted.clear()
	for id in active.keys():
		if desired.has(id):continue
		mesh_bytes-=active[id].bytes;active[id].node.queue_free();active.erase(id);evictions+=1
	for kind in cache.keys():
		if wanted.has(kind):continue
		_clear_kind(kind)
	_queue_texture()

func _queue_texture() -> void:
	for kind in wanted:
		if failed.get(kind,"")==wanted[kind]:continue
		if cache.get(kind,{}).get("tier","")==wanted[kind] or jobs.has(kind):continue
		if not jobs.is_empty():break
		var job:={"tier":wanted[kind],"paths":[],"loaded":{},"bytes":0}
		var atlas: bool=job.tier=="atlas"
		var channels:=["atlas"] if atlas else (["color"] if kind=="gravel" else ["color","normal","rough"])
		for channel in channels:
			var path: String=("res://assets/materials/"+kind+".png") if atlas else paths[kind+"/"+wanted[kind]+"/"+channel]
			job.paths.append([channel,path])
		jobs[kind]=job
		return

func _install_textures() -> void:
	# Serialise requests as well as uploads. Three simultaneous completions
	# used to compete with physics and tile streaming on the same frame.
	if jobs.is_empty():return
	var kind: String=jobs.keys()[0]
	var job: Dictionary=jobs[kind]
	var item: Array=job.paths[job.loaded.size()]
	var path: String=item[1]
	var tex: Texture2D
	if not job.has("requested"):
		if wanted.get(kind,"")!=job.tier:
			jobs.erase(kind);_queue_texture();return
		var err:=ResourceLoader.load_threaded_request(path,"Texture2D",false,ResourceLoader.CACHE_MODE_IGNORE)
		if err==OK:
			job.requested=true
			return
	else:
		var status:=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
		if status==ResourceLoader.THREAD_LOAD_LOADED:tex=ResourceLoader.load_threaded_get(path)
		job.erase("requested")
	if tex==null:
		failed[kind]=job.tier
		error_message="Błąd materiału: "+path
	elif wanted.get(kind,"")==job.tier:
		job.loaded[item[0]]=tex
		job.bytes+=texture_residency(tex,item[0])
		if job.loaded.size()<job.paths.size():return
		if texture_bytes-cache.get(kind,{}).get("bytes",0)+job.bytes<=TEXTURE_BUDGET:
			_clear_kind(kind)
			cache[kind]={"tier":job.tier,"maps":job.loaded,"bytes":job.bytes}
			texture_bytes+=job.bytes;loads+=1;_apply_kind(kind)
		else:
			failed[kind]=job.tier
			error_message="Przekroczony budżet materiałów otoczenia"
	jobs.erase(kind)
	_queue_texture()

func _bind_atlas(kind: String, texture: Texture2D) -> void:
	for style in ATLAS:
		if ATLAS[style]==kind:
			materials[style].set_shader_parameter("facade_atlas",texture)
			materials[style].set_shader_parameter("has_atlas",texture!=null)

func _clear_kind(kind: String) -> void:
	_bind_atlas(kind,null)
	if cache.has(kind):texture_bytes-=cache[kind].bytes;cache.erase(kind)
	for i in range(materials.size()):
		if STYLE_KIND.get(i,"")!=kind:continue
		materials[i].set_shader_parameter("textured",false)
		for channel in ["color","normal","rough"]:materials[i].set_shader_parameter("wall_"+channel,null)
	if kind in ["granite","gravel"]:
		ground_version+=1;_ground_materials()

func _apply_kind(kind: String) -> void:
	if cache[kind].tier=="atlas":_bind_atlas(kind,cache[kind].maps.atlas)
	for i in range(materials.size()):
		if STYLE_KIND.get(i,"")!=kind:continue
		materials[i].set_shader_parameter("textured",true)
		for channel in cache[kind].maps:materials[i].set_shader_parameter("wall_"+channel,cache[kind].maps[channel])
	if kind in ["granite","gravel"]:
		ground_version+=1;_ground_materials()

func _ground_materials() -> void:
	for entry in game.city.active.values():
		_apply_ground(entry)

func _apply_ground(entry: Dictionary) -> void:
	if entry.get("neighborhood_material_version",0)==ground_version:return
	entry["neighborhood_material_version"]=ground_version
	var mat: ShaderMaterial=entry.material
	mat.set_shader_parameter("neighborhood_ground",cache.has("granite"))
	mat.set_shader_parameter("neighborhood_zones",ground_zones)
	mat.set_shader_parameter("neighborhood_zone_count",ground_zones.size())
	for channel in ["color","normal","rough"]:
		mat.set_shader_parameter("neighborhood_"+channel,cache.get("granite",{}).get("maps",{}).get(channel,null))
		if channel=="color":mat.set_shader_parameter("gravel_"+channel,cache.get("gravel",{}).get("maps",{}).get(channel,null))
	mat.set_shader_parameter("neighborhood_gravel",cache.has("gravel"))

func _build(row: Dictionary) -> void:
	var vertices:=staging.vertices
	var normals:=staging.normals
	var uv:=staging.uv
	var uv2:=staging.uv2
	var colors:=staging.colors
	var start:=vertices.size()/6
	var end:=start+FACES_PER_FRAME
	var color:=Color(row.color).srgb_to_linear();color.a=float(int(row.id)%997)/997.0
	if row.style in [0,8,18]:
		# Keep the eaves line constant across the two halves of a gable.
		color.a=round((row.eaves-row.base)/row.walls[0][10])/255.0
	var origin:=Vector3(row.center[0],0,row.center[1])
	for index in range(start,mini(row.walls.size(),end)):
		var w: Array=row.walls[index]
		var tangent:=Vector3(w[2]-w[0],0,w[3]-w[1]).normalized()
		var normal:=Vector3(tangent.z,0,-tangent.x)
		var points:=[Vector3(w[0],w[4],w[1]),Vector3(w[0],w[5],w[1]),Vector3(w[2],w[6],w[3]),Vector3(w[2],w[4],w[3])]
		var coords:=[Vector2(w[7],w[4]-row.base),Vector2(w[7],w[5]-row.base),Vector2(w[8],w[6]-row.base),Vector2(w[8],w[4]-row.base)]
		for j in [0,2,1,0,3,2]:
			vertices.append(points[j]+normal*.025-origin);normals.append(normal);uv.append(coords[j]);uv2.append(Vector2(w[9],w[10]));colors.append(color)
	# Roofs and towers share the parent's one surface, lifetime and mesh budget.
	var extra: Array=row.get("skyline",[])
	for index in range(maxi(0,start-row.walls.size()),mini(extra.size(),end-row.walls.size())):
		var face: Array=extra[index]
		var points:=PackedVector3Array()
		for k in [1,4,7,10]:
			points.append(Vector3(face[k],face[k+1],face[k+2])-origin)
		var normal: Vector3=(points[1]-points[0]).cross(points[3]-points[0]).normalized()
		var coords:=[Vector2.ZERO,Vector2.DOWN,Vector2.ONE,Vector2.RIGHT]
		for j in [0,2,1,0,3,2]:
			vertices.append(points[j]);normals.append(normal);uv.append(coords[j]);uv2.append(Vector2(-face[0],1));colors.append(color)
	if end<row.walls.size()+extra.size():return
	staging=null
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_TEX_UV2]=uv2;arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new();node.name="Facade"+row.id;node.mesh=mesh;node.material_override=materials[row.style]
	# The original solid wall already casts its silhouette. A second caster only
	# 25 mm away causes shadow-map acne and doubles the shadow rendering cost.
	if row.has("solid"):
		# These objects are absent from the base tiles. Keep their physics shells
		# bound to this single streamed building even in plain material mode.
		var faces:=PackedVector3Array()
		for index in row.solid:
			var first: int=(row.walls.size()+int(index))*6
			for i in 6:faces.append(vertices[first+i])
		var body:=StaticBody3D.new()
		body.collision_layer=1
		body.collision_mask=0
		var shape:=ConcavePolygonShape3D.new()
		shape.backface_collision=true
		shape.set_faces(faces)
		var collider:=CollisionShape3D.new()
		collider.shape=shape
		body.add_child(collider)
		node.add_child(body)
	else:
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node);node.position=origin
	if not row.landmark:
		node.visibility_range_end=225.0+row.radius
		node.visibility_range_end_margin=12.0
	_add_sign(row,node,origin)
	var bytes:=vertices.size()*56;mesh_bytes+=bytes
	active[row.id]={"node":node,"bytes":bytes,"zone":row.zone}

# Non-interactive building lettering aligned with the actual wall plane.
const SIGNS={
	"619189200":["WROCŁAW GŁÓWNY",0,14.46,.0138,"ee4e18"],
	"368932800":["R E N O M A",0,24.51,.021,"282928"],
	"965881347":["C A P I T O L",8,4.41,.0087,"ffe7bf"],
	"13386778":["HOTEL   POLONIA",0,3.55,.010,"ffe4aa"],
	"14086260":["GRAND HOTEL",0,3.57,.010,"ffe7c0"],
	"1023293285":["Scandic",6,14.2,.024,"b41021"],
	"101126766":["HOTEL EUROPEJSKI",0,11.86,.0105,"911c17"],
	"101142047":["HOTEL  PIAST",0,14.83,.014,"84221c"],
	"100934347":["HOTEL  SOFIA",0,16.9,.012,"71221a"],
	"101133265":["A2",0,5.48,.036,"fcca58"],
	"310691966":["RONDO REAGANA",0,3.37,.006,"fdf6cf"],
	"440603987":["PASAŻ GRUNWALDZKI",62,10.1,.021,"b42c25"],
	"309743962":["A F R Y K A R I U M",2,6.6,.035,"f0d7b4"],
	"478906825":["Z O O",2,7.16,.011,"244b38"],
	"101215404":["DWUDZIESTOLATKA",15,22,.010,"644739"],
	"101130491":["T-16",1,5.84,.010,"244559"],
	"101141734":["T-15",5,5.84,.010,"244559"],
	"101139941":["T-19",1,5.84,.010,"244559"],
	"101144158":["T-17",1,5.84,.010,"244559"],
	"622428537":["T-22",1,5.84,.010,"244559"]
}

func _add_sign(row: Dictionary,node: Node3D,origin: Vector3) -> void:
	if not SIGNS.has(row.id):return
	var spec: Array=SIGNS[row.id]
	var wall: Array=row.walls[spec[1]]
	var normal:=Vector3(wall[3]-wall[1],0,wall[0]-wall[2]).normalized()
	var sign:=Label3D.new()
	sign.text=spec[0];sign.font=preload("res://assets/fonts/DejaVuSans-Bold.ttf")
	sign.font_size=96;sign.pixel_size=spec[3];sign.outline_size=4
	sign.modulate=Color(spec[4]);sign.outline_modulate=Color("f7f0dc")
	sign.position=Vector3((wall[0]+wall[2])*.5,row.base+spec[2],(wall[1]+wall[3])*.5)-origin+normal*(1.15 if row.id=="478906825" else .15)
	if row.id=="619189200":
		normal=Vector3(.208,0,-.978)
		sign.position=Vector3(310.84,18.7,1207)-origin+normal*.65
	elif row.id=="368932800":
		normal=Vector3(-.96,0,-.28)
		sign.position=Vector3(-97.39,28.69,691.4)-origin+normal*.28
	elif row.id=="965881347":
		sign.position+=normal*1.52
		sign.outline_modulate=Color("302a27")
	elif row.id=="13386778" or row.id=="14086260":
		sign.position=(Vector3(-105.16,7.82,987.2) if row.id=="13386778" else Vector3(288.32,7.82,1123.78))-origin+normal*.77
		sign.outline_modulate=Color("302a27")
	elif row.id=="101126766":
		normal=Vector3(-.324,0,.946)
		sign.position=Vector3(145.7,16.1,1073.45)-origin+normal*.38
	elif row.id=="101133265":
		normal=Vector3(-.37,0,.929)
		sign.position=Vector3(-2122.45,9.72,143.37)-origin+normal*.42
	elif row.id=="310691966":
		normal=Vector3(-.394,0,-.919)
		sign.position=Vector3(-7.56,7.47,3.24)+normal*.31
	sign.rotation.y=atan2(normal.x,normal.z)
	sign.visibility_range_end=175
	node.add_child(sign)

func snapshot() -> Dictionary:
	var tiers: Dictionary={}
	for kind in cache:tiers[kind]=cache[kind].tier
	var pending_bytes:=0
	for job in jobs.values():pending_bytes+=int(job.bytes)
	return {"plan_ms":last_plan_ms,"buildings":active.size(),"known_buildings":buildings.size(),"mesh_bytes":mesh_bytes,"mesh_budget_bytes":MESH_BUDGET,"texture_bytes":texture_bytes,"texture_budget_bytes":TEXTURE_BUDGET,"staging_bytes":pending_bytes,"peak_mesh_bytes":peak_mesh_bytes,"peak_texture_bytes":peak_texture_bytes,"pending_sets":jobs.size(),"loads":loads,"evictions":evictions,"tiers":tiers,"error":error_message}
