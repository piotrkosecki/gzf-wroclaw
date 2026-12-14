extends Node
## Stress the real streamer with real city files and GPU resources.
const IO=preload("res://scripts/tile_io.gd")
var game: Node3D
var results: Array=[]
var samples: Array=[]
var frame_ms: Array[float]=[]
var monitoring:=false
var violations:=0
var max_pending:=0
var peak_rss:=0

func _process(delta: float) -> void:
	if not monitoring: return
	frame_ms.append(delta*1000)
	var s: Dictionary=game.city.snapshot()
	max_pending=maxi(max_pending,s.pending_jobs)
	if s.texture_bytes>s.texture_budget_bytes or s.mesh_bytes>s.mesh_budget_bytes or s.collision_bytes>s.collision_budget_bytes or s.staging_bytes>s.staging_budget_bytes or s.pending_jobs>1:
		violations+=1

func check(label: String,passed: bool,detail: Variant="") -> void:
	results.append({"test":label,"passed":passed,"detail":str(detail)})
	print("STREAM_CHECK ",label,": ","PASS" if passed else "FAIL"," ",detail)

func wait_frames(count: int) -> void:
	for i in count: await get_tree().process_frame

func settle(timeout: float=35) -> bool:
	var deadline:=Time.get_ticks_msec()+int(timeout*1000)
	var stable:=0
	while Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(.1).timeout
		if game.city.pending.is_empty(): stable+=1
		else: stable=0
		if stable>=5: return true
	return false

func move_to(point: Vector3) -> void:
	game.view.position=point
	game.view.look_at(point+Vector3(80,-5,-20))
	game.city.focus=point
	game.city.observer_position=point
	game.city.observer_forward=-game.view.global_basis.z
	game.city.tick=1

func sample(label: String) -> Dictionary:
	var s: Dictionary=game.city.snapshot()
	s.label=label
	s.rss_bytes=_rss()
	peak_rss=maxi(peak_rss,s.rss_bytes)
	samples.append(s)
	return s

func _rss() -> int:
	if OS.get_name()!="Linux": return 0
	# procfs reports a file length of zero; FileAccess.get_as_text cannot read it.
	var output: Array=[]
	if OS.execute("ps",PackedStringArray(["-o","rss=","-p",str(OS.get_process_id())]),output)==0 and not output.is_empty():
		return int(str(output[0]).strip_edges())*1024
	return 0

func run(output_root: String) -> Dictionary:
	game.districts.enabled=false
	game.state="photo"
	game.player.enabled=false
	game.car.enabled=false
	game.view.current=true
	_test_mips(output_root)
	move_to(game.spawn+Vector3.UP*2)
	check("initial streamer settles",await settle())
	var city: Node3D=game.city
	var initial:=sample("initial")
	check("only a fraction of available city resident",initial.resident_tiles<game.districts.catalog_count/20,[initial.resident_tiles,game.districts.catalog_count])
	check("near textures reach 8K",initial.texture_levels.get("8192",0)>0,initial.texture_levels)
	var original_mesh_loads: int=city.counters.mesh_loads
	var original_collision_loads: int=city.counters.collision_loads
	var original_roots: Dictionary={}
	for id in city.active: original_roots[id]=city.active[id].node.get_instance_id()
	city.max_texture_size=1024
	city.tick=1
	check("texture downshift settles",await settle())
	var down:=sample("textures_1k")
	check("texture mip changes preserve geometry and collisions",city.counters.mesh_loads==original_mesh_loads and city.counters.collision_loads==original_collision_loads)
	var same_nodes:=true
	for id in original_roots:
		if not city.active.has(id) or city.active[id].node.get_instance_id()!=original_roots[id]: same_nodes=false
	check("texture changes preserve scene instances",same_nodes)
	check("downshift actually frees texture memory",down.texture_bytes<initial.texture_bytes*.5,[initial.texture_bytes,down.texture_bytes])
	city.max_texture_size=8192
	city.tick=1
	check("high resolution returns",await settle())
	var restored:=sample("textures_restored")
	check("high resolution restored without geometry reload",restored.texture_levels.get("8192",0)>0 and city.counters.mesh_loads==original_mesh_loads and city.counters.collision_loads==original_collision_loads)
	# Lower budgets while resources are live, then test multiple rapid relocations.
	city.texture_budget_bytes=64*city.MIB
	city.mesh_budget_bytes=128*city.MIB
	city.tick=1
	await wait_frames(4)
	monitoring=true
	check("small budget settles",await settle())
	var small:=sample("budget_64_128")
	check("budget change retains walkable ground",city.collision_ready_at(game.spawn) and not city.ground_at(game.spawn).is_empty())
	check("resident bytes obey smaller budgets",small.texture_bytes<=64*city.MIB and small.mesh_bytes<=128*city.MIB)
	# A staged job from one location must never recreate it after a teleport.
	city.max_texture_size=256
	city.tick=1
	await settle()
	city.max_texture_size=8192
	city.tick=1
	var deadline:=Time.get_ticks_msec()+5000
	while city.in_flight.is_empty() and Time.get_ticks_msec()<deadline: await wait_frames(1)
	var stale_before: int=city.counters.stale_results
	move_to(Vector3(-14000,40,7000))
	city._update_stream()
	await get_tree().create_timer(1).timeout
	check("obsolete in-flight upload discarded",city.counters.stale_results>stale_before)
	check("leaving prepared area releases all city resources",city.active.is_empty() and city.texture_bytes==0 and city.mesh_bytes==0 and city.collision_bytes==0,city.snapshot())
	var route: Array[Vector3]=[Vector3(-550,8,450),Vector3(650,8,350),Vector3(600,8,-400),Vector3(-450,8,-400),game.spawn+Vector3.UP*2]
	var round_rss: Array=[]
	for cycle in 2:
		for point in route:
			move_to(point)
			await get_tree().create_timer(.9).timeout
			sample("route_%d"%cycle)
		check("route settles %d"%cycle,await settle())
		round_rss.append(_rss())
	check("no budget or queue violation during travel",violations==0,violations)
	check("at most one outstanding payload",max_pending<=1,max_pending)
	if OS.get_name()=="Linux":
		check("process RSS measurement is available",round_rss[0]>0 and round_rss[1]>0,round_rss)
		check("revisiting route does not accumulate unbounded RAM",round_rss[0]>0 and round_rss[1]>0 and round_rss[1]<=round_rss[0]+192*city.MIB,round_rss)
	check("return to Rynek restores collision",city.collision_ready_at(game.spawn))
	monitoring=false
	sample("route_complete")
	city.texture_budget_bytes=512*city.MIB
	city.mesh_budget_bytes=512*city.MIB
	city.tick=1
	await settle()
	sample("final_normal_quality")
	frame_ms.sort()
	var report:={"tests":results,"snapshots":samples,"peak_sampled_rss_bytes":peak_rss,
		"frame_ms_p50":_percentile(.5),"frame_ms_p95":_percentile(.95),"frame_ms_p99":_percentile(.99),
		"frame_samples":frame_ms.size(),"budget_violations":violations,
		"note":"Budgets count city resource payloads; RAM/GPU driver overhead and other game assets are separate."}
	var f:=FileAccess.open(output_root.path_join("residency.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	game.state="play"
	game.player.enabled=true
	game.player.camera.current=true
	game.car.enabled=true
	return report

func _percentile(p: float) -> float:
	return frame_ms[mini(frame_ms.size()-1,int(frame_ms.size()*p))] if not frame_ms.is_empty() else 0.0

func _test_mips(output_root: String) -> void:
	var description: Dictionary=game.city.tiles[0].texture
	var source:=IO.texture_slice(description,16384)
	var full:=IO.read_texture(source)
	var reference:=Image.create_from_data(source.width,source.height,true,source.format,full)
	var good:=true
	var reads: Array=[]
	for limit in [4096,2048,1024,512,256]:
		var part:=IO.texture_slice(description,limit)
		var bytes:=IO.read_texture(part)
		var level:=roundi(log(float(source.limit)/part.limit)/log(2.0))
		var expected:=full.slice(reference.get_mipmap_offset(level))
		var img:=Image.create_from_data(part.width,part.height,true,part.format,bytes)
		good=good and bytes==expected and img.get_width()==part.width and img.get_data_size()==part.bytes
		reads.append({"limit":limit,"read_bytes":bytes.size(),"full_bytes":full.size()})
	check("BC texture slices match independent Godot mip offsets",good,reads)
	var rgb:=Image.create_empty(1024,512,false,Image.FORMAT_RGB8)
	rgb.fill(Color(.2,.4,.7))
	rgb.generate_mipmaps()
	var path:=output_root.path_join("rgb-mips.wtex")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer("WTX2".to_ascii_buffer())
	f.store_32(1024)
	f.store_32(512)
	f.store_32(Image.FORMAT_RGB8)
	f.store_buffer(rgb.get_data())
	f.close()
	var rgb_part:=IO.texture_slice(IO.describe_texture(path),128)
	check("native RGB mip layout is supported",IO.read_texture(rgb_part)==rgb.get_data().slice(rgb.get_mipmap_offset(3)))
