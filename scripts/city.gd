extends Node3D
## Spatially indexed, budgeted residency. Geometry, texture mips and collisions
## have independent lifetimes. The worker holds at most one bounded CPU payload.
signal tile_loaded(entry: Dictionary)
signal tile_used(id: String)
const IO=preload("res://scripts/tile_io.gd")
const MIB:=1024*1024
const CELL:=128.0
const BASE_TEXTURE:=256

var tiles: Array=[]
var tile_ids: Dictionary={}
var grid: Dictionary={}
var active: Dictionary={}
var desired: Dictionary={}
var high_radius:=190.0
var collision_radius:=150.0
const STREET_RADIUS:=760.0
const LOW_RADIUS:=520.0
var far_radius:=850.0
var planned_focus:=Vector3.INF
var dispatch_needed:=true
var focus:=Vector3(-107.5,5,0)
var observer_position:=Vector3(-107.5,6.7,0)
var observer_forward:=Vector3.FORWARD
var travel_velocity:=Vector3.ZERO
var texture_budget_bytes:=512*MIB
var mesh_budget_bytes:=512*MIB
var collision_budget_bytes:=96*MIB
var staging_budget_bytes:=128*MIB
var upload_rate_bytes:=192*MIB
var max_texture_size:=8192
var texture_bytes:=0
var mesh_bytes:=0
var collision_bytes:=0
var pending: Dictionary={}
var completed: Array=[]
var jobs: Array=[]
var in_flight: Dictionary={}
var worker:=Thread.new()
var mutex:=Mutex.new()
var semaphore:=Semaphore.new()
var stopping:=false
var tick:=0.0
var last_focus:=focus
var total_triangles:=0
var error_message:=""
var data_root:="res://assets/city-clean"
var clean_mode:=false
var reference_materials:=true
var shared_material_maps: Dictionary={}
var shared_material_bytes:=0
var upload_credit:=8.0*MIB
var sequence:=0
var retry_after: Dictionary={}
var counters:={"base_loads":0,"mesh_loads":0,"texture_loads":0,"collision_loads":0,
	"stale_results":0,"evicted_tiles":0,"texture_bytes_read":0,"io_bytes":0,
	"peak_texture_bytes":0,"peak_mesh_bytes":0,"peak_collision_bytes":0,
	"peak_staging_bytes":0,"peak_pending":0,"max_upload_ms":0.0}
var last_upload_ms:=0.0
var last_plan_ms:=0.0
var max_upload_by_kind: Dictionary={}
var planned_texture_bytes:=0
var planned_mesh_bytes:=0
var planned_collision_bytes:=0

func _ready() -> void:
	var exe_dir:=OS.get_executable_path().get_base_dir()
	for candidate in [data_root,exe_dir.path_join("city"),exe_dir.path_join("../city"),exe_dir.path_join("../../../city"),exe_dir.path_join("../../../../city")]:
		if FileAccess.file_exists(candidate.path_join("manifest.json")):
			data_root=candidate
			break
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--city-dir="): data_root=arg.trim_prefix("--city-dir=")
		elif arg=="--plain-materials": reference_materials=false
		elif arg.begins_with("--texture-budget-mib="):
			texture_budget_bytes=clampi(int(arg.get_slice("=",1)),32,8192)*MIB
		elif arg.begins_with("--mesh-budget-mib="):
			mesh_budget_bytes=clampi(int(arg.get_slice("=",1)),64,8192)*MIB
	var path:=data_root.path_join("manifest.json")
	if FileAccess.file_exists(path):
		var data=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary or not data.has("tiles"):
			error_message="Nieprawidłowy manifest miasta."
			return
		clean_mode=data.get("geometry_kind","")=="clean"
		if clean_mode: far_radius=STREET_RADIUS
		for t in data.tiles: register_tile(t,data_root.path_join(t.id))
	worker.start(_worker_loop)
	_update_stream()

func _process(delta: float) -> void:
	upload_credit=minf(staging_budget_bytes,upload_credit+delta*upload_rate_bytes)
	tick+=delta
	if tick>.25:
		var movement: Vector3=focus-last_focus
		travel_velocity=movement/tick if movement.length()<150 else Vector3.ZERO
		travel_velocity=travel_velocity.limit_length(80)
		last_focus=focus
		# The clean mesh and its 4x4 atlas have no view-dependent mip tiers.
		# Forced ticks still apply quality/budget changes and teleports.
		if not clean_mode or tick>=1.0 or focus.distance_squared_to(planned_focus)>16.0:
			_update_stream()
		tick=0
	mutex.lock()
	var ready: bool=not completed.is_empty()
	var result: Dictionary=completed[0] if ready else {}
	mutex.unlock()
	if ready:
		var valid:=_result_wanted(result)
		if not valid or upload_credit>=result.bytes:
			mutex.lock()
			completed.clear()
			mutex.unlock()
			pending.clear()
			in_flight={}
			if valid:
				var begin:=Time.get_ticks_usec()
				_install(result)
				last_upload_ms=(Time.get_ticks_usec()-begin)/1000.0
				counters.max_upload_ms=maxf(counters.max_upload_ms,last_upload_ms)
				max_upload_by_kind[result.kind]=maxf(max_upload_by_kind.get(result.kind,0.0),last_upload_ms)
				upload_credit-=result.bytes
			else: counters.stale_results+=1
			counters.io_bytes+=result.bytes
			if result.has("texture"): counters.texture_bytes_read+=result.texture.bytes
			result={}
	if in_flight.is_empty() and (dispatch_needed or not clean_mode): _dispatch_next()

func _cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.z/CELL))

func nearby(point: Vector3,radius: float) -> Array:
	var result: Array=[]
	var cell:=_cell(point)
	var steps:=ceili((radius+256)/CELL)
	for x in range(cell.x-steps,cell.x+steps+1):
		for z in range(cell.y-steps,cell.y+steps+1):
			for tile in grid.get(Vector2i(x,z),[]):
				if _ground_distance(tile,point)<=radius: result.append(tile)
	return result

func _ground_distance(t: Dictionary,point: Vector3) -> float:
	return Vector2(maxf(t.minimum[0]-point.x,maxf(0,point.x-t.maximum[0])),
		maxf(t.minimum[2]-point.z,maxf(0,point.z-t.maximum[2]))).length()

func _view_distance(t: Dictionary) -> float:
	var closest:=Vector3(clampf(observer_position.x,t.minimum[0],t.maximum[0]),
		clampf(observer_position.y,t.minimum[1],t.maximum[1]),clampf(observer_position.z,t.minimum[2],t.maximum[2]))
	return observer_position.distance_to(closest)

func _priority(t: Dictionary) -> float:
	var distance:=_ground_distance(t,focus)
	var direction: Vector3=t.center_v-observer_position
	var behind:=direction.normalized().dot(observer_forward)<-.15
	return distance+(160 if behind and distance>65 else 0)

func _texture_limit(t: Dictionary) -> int:
	var distance:=_view_distance(t)
	var limit:=256
	for pair in [[65.0,8192],[160.0,4096],[320.0,2048],[530.0,1024],[750.0,512]]:
		# Keep a resolution slightly beyond its entry distance to prevent thrashing.
		var threshold: float=pair[0]
		if active.has(t.id) and active[t.id].texture_size==IO.texture_slice(t.texture,pair[1]).limit: threshold*=1.15
		if distance<threshold:
			limit=pair[1]
			break
	if distance>65 and (t.center_v-observer_position).normalized().dot(observer_forward)<-.15:
		limit=mini(limit,1024)
	return mini(limit,max_texture_size)

func _update_stream() -> void:
	if not worker.is_started(): return
	var begin:=Time.get_ticks_usec()
	planned_focus=focus
	dispatch_needed=true
	var radius:=far_radius
	# Widen the horizon for an elevated photo camera. Keep a small exit
	# margin so a walk along a tile boundary doesn't churn GPU buffers.
	if clean_mode: radius+=clampf((focus.y-35.0)*3.0,0.0,950.0)
	var candidates:=nearby(focus,radius+(45.0 if clean_mode else 0.0))
	for tile in candidates:
		tile.priority=_priority(tile)
	candidates.sort_custom(func(a,b):return a.priority<b.priority)
	var next: Dictionary={}
	var tb:=shared_material_bytes if shared_material_bytes>0 else (16*MIB if clean_mode and reference_materials else 0)
	var mb:=0
	var cb:=0
	for t in candidates:
		if t.texture.is_empty() or t.low_bytes==0: continue
		var distance:=_ground_distance(t,focus)
		if clean_mode and distance>radius and not active.has(t.id):continue
		var detail:="high" if distance<high_radius else "low"
		if active.has(t.id) and active[t.id].detail=="high" and distance<high_radius+30: detail="high"
		if clean_mode: detail="low" # Structural meshes already share one exact, compact LOD.
		var size: int=t.high_bytes if detail=="high" else t.low_bytes
		if mb+size>mesh_budget_bytes:
			detail="low"
			size=t.low_bytes
		var base:=IO.texture_slice(t.texture,BASE_TEXTURE)
		if mb+size>mesh_budget_bytes or tb+base.bytes>texture_budget_bytes: continue
		var col: bool=t.collision_bytes>0 and distance<collision_radius and cb+t.collision_bytes<=collision_budget_bytes
		if col: cb+=t.collision_bytes
		mb+=size
		tb+=base.bytes
		next[t.id]={"tile":t,"detail":detail,"collision":col,"texture":base,"priority":t.priority}
	# Spend remaining texture budget on the nearest/visible surfaces first.
	for id in ([] if clean_mode else next.keys()):
		var want: Dictionary=next[id]
		var limit:=_texture_limit(want.tile)
		while limit>BASE_TEXTURE:
			var part:=IO.texture_slice(want.tile.texture,limit)
			if part.limit<=BASE_TEXTURE: break
			if tb+part.bytes<=texture_budget_bytes:
				want.texture=part
				tb+=part.bytes
				break
			limit=limit/2
	desired=next
	planned_texture_bytes=tb
	planned_mesh_bytes=mb
	planned_collision_bytes=cb
	for id in active.keys():
		if not desired.has(id):
			_evict(id)
			continue
		var entry: Dictionary=active[id]
		if entry.collision and not desired[id].collision: _remove_collision(entry)
		# Instant fallback is already resident: no black tiles while reducing memory.
		if entry.texture_size>desired[id].texture.limit: _use_base_texture(entry)
	# Budget reductions release far resources immediately, before admitting new work.
	var old: Array=active.keys() if texture_bytes>texture_budget_bytes or mesh_bytes>mesh_budget_bytes else []
	old.sort_custom(func(a,b):return active[a].tile.priority>active[b].tile.priority)
	for id in old:
		if texture_bytes<=texture_budget_bytes and mesh_bytes<=mesh_budget_bytes: break
		if texture_bytes>texture_budget_bytes: _use_base_texture(active[id])
		if mesh_bytes>mesh_budget_bytes: _evict(id)
	last_plan_ms=(Time.get_ticks_usec()-begin)/1000.0

func _new_job(id: String,kind: String,bytes: int,priority: float) -> Dictionary:
	return {"id":id,"kind":kind,"bytes":bytes,"priority":priority,"folder":desired[id].tile.folder}

func _dispatch_next() -> void:
	if not worker.is_started() or not in_flight.is_empty(): return
	var options: Array=[]
	for id in desired:
		var want: Dictionary=desired[id]
		var t: Dictionary=want.tile
		if not active.has(id):
			var base:=IO.texture_slice(t.texture,BASE_TEXTURE)
			if mesh_bytes+t.low_bytes>mesh_budget_bytes or texture_bytes+base.bytes>texture_budget_bytes: continue
			var job:=_new_job(id,"base",t.low_bytes+base.bytes,want.priority)
			job.texture=base
			options.append(job)
			continue
		var entry: Dictionary=active[id]
		if want.collision and not entry.collision and collision_bytes+t.collision_bytes<=collision_budget_bytes:
			options.append(_new_job(id,"collision",t.collision_bytes,want.priority-2000))
		if entry.detail!=want.detail:
			var bytes: int=t.high_bytes if want.detail=="high" else t.low_bytes
			if mesh_bytes-entry.mesh_bytes+bytes<=mesh_budget_bytes:
				var job:=_new_job(id,"mesh",bytes,want.priority+(30 if want.detail=="high" else -1000))
				job.detail=want.detail
				options.append(job)
		if entry.texture_size!=want.texture.limit:
			var limit:=mini(want.texture.limit,maxi(1024,entry.texture_size*2))
			var part:=IO.texture_slice(t.texture,limit)
			if texture_bytes-entry.extra_texture_bytes+part.bytes<=texture_budget_bytes:
				var job:=_new_job(id,"texture",part.bytes,want.priority+45)
				job.texture=part
				options.append(job)
	dispatch_needed=not options.is_empty()
	options.sort_custom(func(a,b):return a.priority<b.priority)
	for job in options:
		if job.bytes>staging_budget_bytes: continue
		if retry_after.get(job.id+job.kind,0)>Time.get_ticks_msec(): continue
		sequence+=1
		job.key=str(sequence)
		in_flight=job
		pending[job.key]=job.id
		mutex.lock()
		jobs.append(job)
		mutex.unlock()
		counters.peak_pending=maxi(counters.peak_pending,pending.size())
		counters.peak_staging_bytes=maxi(counters.peak_staging_bytes,job.bytes)
		semaphore.post()
		break

func _worker_loop() -> void:
	while true:
		semaphore.wait()
		mutex.lock()
		if stopping:
			mutex.unlock()
			return
		var job: Dictionary=jobs.pop_front() if not jobs.is_empty() else {}
		mutex.unlock()
		if job.is_empty(): continue
		var result: Dictionary=IO.read_job(job)
		mutex.lock()
		completed.append(result)
		mutex.unlock()
		result={}
		job={}

func _result_wanted(result: Dictionary) -> bool:
	if not desired.has(result.id): return false
	var want: Dictionary=desired[result.id]
	if result.kind=="base":
		return not active.has(result.id) and mesh_bytes+want.tile.low_bytes<=mesh_budget_bytes and texture_bytes+result.texture.bytes<=texture_budget_bytes
	if not active.has(result.id): return false
	var entry: Dictionary=active[result.id]
	match result.kind:
		"mesh": return result.detail==want.detail and mesh_bytes-entry.mesh_bytes+result.bytes<=mesh_budget_bytes
		"collision": return want.collision and not entry.collision and collision_bytes+result.bytes<=collision_budget_bytes
		"texture": return result.texture.limit<=want.texture.limit and result.texture.limit>entry.texture_size and texture_bytes-entry.extra_texture_bytes+result.bytes<=texture_budget_bytes
	return false

func _array_mesh(arrays: Array) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _image_texture(result: Dictionary) -> ImageTexture:
	var part: Dictionary=result.texture
	var img:=Image.create_from_data(part.width,part.height,true,part.format,result.pixels)
	return ImageTexture.create_from_image(img)

func set_reference_materials(enabled: bool) -> void:
	if not clean_mode or enabled==reference_materials: return
	reference_materials=enabled
	if not enabled:
		for entry in active.values():
			entry.material.set_shader_parameter("reference_materials",false)
			for key in shared_material_maps: entry.material.set_shader_parameter(key,null)
		texture_bytes-=shared_material_bytes
		shared_material_bytes=0
		shared_material_maps.clear()
	else:
		for entry in active.values(): _clean_materials(entry.material)
	tick=1

func _clean_materials(material: ShaderMaterial) -> void:
	if shared_material_maps.is_empty() and reference_materials:
		for pair in [["asphalt","asphalt_02"],["paving","cobblestone_floor_08"],["roof","roof_tiles_14"]]:
			for channel in [["color","Diffuse"],["normal","nor_gl"],["rough","Rough"]]:
				var key: String=pair[0]+"_"+channel[0]
				var tex: Texture2D=load("res://assets/materials/"+pair[1]+"_"+channel[1]+".jpg")
				shared_material_maps[key]=tex
				# These nine shared photo maps are all BC1, including normals.
				shared_material_bytes+=IO.compressed_bytes(tex,8)
		texture_bytes+=shared_material_bytes
	material.set_shader_parameter("reference_materials",reference_materials)
	for key in shared_material_maps: material.set_shader_parameter(key,shared_material_maps[key])

func _install(result: Dictionary) -> void:
	if (result.has("arrays") and result.arrays.is_empty()) or (result.has("pixels") and result.pixels.size()!=result.texture.bytes) or (result.has("faces") and result.faces.is_empty()):
		error_message="Nie udało się wczytać fragmentu "+result.id
		retry_after[result.id+result.kind]=Time.get_ticks_msec()+10000
		return
	var want: Dictionary=desired[result.id]
	if result.kind=="base":
		var node:=Node3D.new()
		node.name=result.id
		node.position=want.tile.center_v
		var instance:=MeshInstance3D.new()
		instance.mesh=_array_mesh(result.arrays)
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if clean_mode else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material:=ShaderMaterial.new()
		material.shader=preload("res://assets/clean-city.gdshader") if clean_mode else preload("res://assets/survey.gdshader")
		var texture:=_image_texture(result)
		if not clean_mode: material.set_shader_parameter("survey_texture",texture)
		if clean_mode: _clean_materials(material)
		instance.material_override=material
		node.add_child(instance)
		add_child(node)
		active[result.id]={"node":node,"instance":instance,"material":material,"tile":want.tile,
			"detail":"low","mesh_bytes":want.tile.low_bytes,"texture_size":result.texture.limit,
			"base_texture":texture,"base_bytes":result.texture.bytes,"extra_texture_bytes":0,
			"collision":false,"body":null,"collision_bytes":0}
		mesh_bytes+=want.tile.low_bytes
		texture_bytes+=result.texture.bytes
		counters.base_loads+=1
	else:
		var entry: Dictionary=active[result.id]
		match result.kind:
			"mesh":
				entry.instance.mesh=_array_mesh(result.arrays)
				mesh_bytes+=result.bytes-entry.mesh_bytes
				entry.mesh_bytes=result.bytes
				entry.detail=result.detail
				counters.mesh_loads+=1
			"texture":
				entry.material.set_shader_parameter("survey_texture",_image_texture(result))
				texture_bytes+=result.bytes-entry.extra_texture_bytes
				entry.extra_texture_bytes=result.bytes
				entry.texture_size=result.texture.limit
				counters.texture_loads+=1
			"collision":
				var body:=StaticBody3D.new()
				body.collision_layer=1
				body.collision_mask=0
				var shape:=ConcavePolygonShape3D.new()
				shape.backface_collision=true
				shape.set_faces(result.faces)
				var collider:=CollisionShape3D.new()
				collider.shape=shape
				body.add_child(collider)
				entry.node.add_child(body)
				entry.body=body
				entry.collision=true
				entry.collision_bytes=result.bytes
				collision_bytes+=result.bytes
				counters.collision_loads+=1
	counters.peak_texture_bytes=maxi(counters.peak_texture_bytes,texture_bytes)
	counters.peak_mesh_bytes=maxi(counters.peak_mesh_bytes,mesh_bytes)
	counters.peak_collision_bytes=maxi(counters.peak_collision_bytes,collision_bytes)
	if result.kind=="base": tile_loaded.emit(active[result.id])
	tile_used.emit(result.id)

func _use_base_texture(entry: Dictionary) -> void:
	if entry.extra_texture_bytes==0: return
	entry.material.set_shader_parameter("survey_texture",entry.base_texture)
	texture_bytes-=entry.extra_texture_bytes
	entry.extra_texture_bytes=0
	entry.texture_size=maxi(entry.base_texture.get_width(),entry.base_texture.get_height())

func _remove_collision(entry: Dictionary) -> void:
	collision_bytes-=entry.collision_bytes
	entry.body.free()
	entry.body=null
	entry.collision=false
	entry.collision_bytes=0

func _evict(id: String) -> void:
	var entry: Dictionary=active[id]
	tile_used.emit(id)
	mesh_bytes-=entry.mesh_bytes
	texture_bytes-=entry.base_bytes+entry.extra_texture_bytes
	collision_bytes-=entry.collision_bytes
	entry.node.free()
	active.erase(id)
	if active.is_empty():
		texture_bytes-=shared_material_bytes
		shared_material_maps.clear()
		shared_material_bytes=0
	counters.evicted_tiles+=1

func snapshot() -> Dictionary:
	var levels: Dictionary={}
	var collision_count:=0
	for entry in active.values():
		var key:=str(entry.texture_size)
		levels[key]=levels.get(key,0)+1
		if entry.collision: collision_count+=1
	var result:=counters.duplicate()
	result.merge({"known_tiles":tiles.size(),"resident_tiles":active.size(),"planned_tiles":desired.size(),
		"texture_bytes":texture_bytes,"texture_budget_bytes":texture_budget_bytes,
		"mesh_bytes":mesh_bytes,"mesh_budget_bytes":mesh_budget_bytes,
		"collision_bytes":collision_bytes,"collision_budget_bytes":collision_budget_bytes,
		"staging_bytes":in_flight.get("bytes",0),"staging_budget_bytes":staging_budget_bytes,
		"pending_jobs":pending.size(),"texture_levels":levels,"collision_tiles":collision_count,
		"max_upload_ms_by_kind":max_upload_by_kind.duplicate(),
		"plan_ms":last_plan_ms,"upload_ms":last_upload_ms,
		"planned_texture_bytes":planned_texture_bytes,"planned_mesh_bytes":planned_mesh_bytes,
		"planned_collision_bytes":planned_collision_bytes,
		"shared_material_bytes":shared_material_bytes,"geometry_kind":"clean" if clean_mode else "survey"})
	return result

func ground_at(point: Vector3) -> Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*80,point-Vector3.UP*100,1)
	q.hit_back_faces=true
	return get_world_3d().direct_space_state.intersect_ray(q)

func covers(point: Vector3,_margin: float=12) -> bool:
	return not nearby(point,0).is_empty()

func collision_ready_at(point: Vector3) -> bool:
	for tile in nearby(point,.05):
		if active.has(tile.id) and active[tile.id].collision: return true
	return false

func register_tile(meta: Dictionary,folder: String) -> void:
	if tile_ids.has(meta.id): return
	var t:=meta.duplicate()
	t.center_v=Vector3(t.center[0],t.center[1],t.center[2])
	t.folder=folder
	t.texture=IO.describe_texture(folder.path_join("high.wtex"))
	t.low_bytes=maxi(0,IO.file_size(folder.path_join("low.wmesh"))-12)
	t.high_bytes=maxi(0,IO.file_size(folder.path_join("high.wmesh"))-12)
	t.collision_bytes=maxi(0,IO.file_size(folder.path_join("collision.wcol"))-4)
	tiles.append(t)
	tile_ids[t.id]=true
	var cell:=_cell(t.center_v)
	if not grid.has(cell): grid[cell]=[]
	grid[cell].append(t)
	total_triangles+=int(t.triangles)
	error_message=""
	tick=1

func unregister_tile(id: String) -> void:
	for t in tiles:
		if t.id!=id: continue
		grid[_cell(t.center_v)].erase(t)
		total_triangles-=int(t.triangles)
		break
	tiles=tiles.filter(func(t):return t.id!=id)
	tile_ids.erase(id)
	desired.erase(id)

func is_in_use(id: String) -> bool:
	return active.has(id) or desired.has(id) or in_flight.get("id","")==id

func _exit_tree() -> void:
	if worker.is_started():
		mutex.lock()
		stopping=true
		mutex.unlock()
		semaphore.post()
		worker.wait_to_finish()
	jobs.clear()
	completed.clear()
	pending.clear()
	in_flight.clear()
	active.clear()
