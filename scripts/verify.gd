extends Node
## In-engine integration test: real physics, input actions, collisions, streaming.
var game: Node3D
var results: Array = []
var output_root := "user://verification"

func check(label: String, passed: bool, detail: Variant="") -> void:
	results.append({"test":label,"passed":passed,"detail":str(detail)})
	print("CHECK ",label,": ","PASS" if passed else "FAIL"," ",detail)

func frames(count: int) -> void:
	for i in count: await get_tree().physics_frame

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test-output="): output_root=arg.trim_prefix("--test-output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_root))
	if "--verify-neighborhoods-only" in OS.get_cmdline_user_args():
		await frames(30)
		var suite:=preload("res://scripts/verify_neighborhoods.gd").new()
		suite.game=game
		add_child(suite)
		results.append_array(await suite.run(output_root))
		suite.queue_free()
		await frames(2)
		await _finish()
		return
	if "--verify-fountain-only" in OS.get_cmdline_user_args():
		await frames(30)
		var suite:=preload("res://scripts/verify_fountain.gd").new()
		suite.game=game
		add_child(suite)
		results.append_array(await suite.run(output_root))
		suite.queue_free()
		await frames(2)
		await _finish()
		return
	if "--verify-interiors-only" in OS.get_cmdline_user_args():
		await frames(30)
		await _interiors()
		await _finish()
		return
	if "--verify-roads-only" in OS.get_cmdline_user_args():
		await frames(30)
		await _roads()
		await _finish()
		return
	await frames(20)
	game.start_game()
	game.toast_timer=0
	await frames(80)
	var p: CharacterBody3D=game.player
	var c: CharacterBody3D=game.car
	var vehicles:=0
	for child in game.get_children():
		if child.get_script()==preload("res://scripts/car.gd"): vehicles+=1
	check("exactly one drivable vehicle",vehicles==1,vehicles)
	var south_roads: Array=game.roads_in(Rect2(400,1170,60,50))
	var south_names: Array=[]
	for road in south_roads: south_names.append(road.name)
	check("expanded map includes Pilsudskiego","Marszałka Józefa Piłsudskiego" in south_names,south_roads.size())
	var west_roads: Array=game.roads_in(Rect2(-10540,-4070,50,50))
	var west_names: Array=[]
	for road in west_roads: west_names.append(road.name)
	check("full-city street index includes western Wroclaw","Kosmonautów" in west_names and west_roads.size()<game.roads.size()/10,west_roads.size())
	check("spawn on ground",p.is_on_floor(),p.global_position)
	var wheel_gap:=_wheel_ground_gap(c)
	check("car on ground",c.grounded and wheel_gap<.15,{"position":c.global_position,"maximum_tyre_gap_metres":wheel_gap})
	check("car model and four animated wheel pivots",c.wheels.size()==4,c.wheels.size())
	var grille: MeshInstance3D=c.model.find_child("kidneyBars",true,false)
	var taillight: MeshInstance3D=c.model.find_child("taillight",true,false)
	check("visual front matches driving direction",grille!=null and taillight!=null and grille.mesh.get_aabb().get_center().z<taillight.mesh.get_aabb().get_center().z)
	check("near and far city loaded",game.city.active.size()>=9,game.city.active.size())
	var height_samples: Array=[]
	for z in range(-40,121,20):
		var row: Array=[]
		for x in range(-140,21,20):
			var hit: Dictionary=game.city.ground_at(Vector3(x,5,z))
			row.append([x,z,snappedf(hit.position.y,.1) if not hit.is_empty() else -999])
		height_samples.append(row)
	var sample_file:=FileAccess.open(output_root.path_join("height-probe.json"),FileAccess.WRITE)
	sample_file.store_string(JSON.stringify(height_samples))
	var cleared: Dictionary=game.city.ground_at(Vector3(-59.4,5,-43.45))
	check("scanned car at fountain replaced with ground",not cleared.is_empty() and cleared.position.y>4.2 and cleared.position.y<4.6,cleared)
	p.global_position=Vector3(-59.4,4.7,-47.5)
	p.velocity=Vector3.ZERO
	p.yaw=PI
	p.look(Vector2.ZERO)
	await frames(30)
	Input.action_press("forward")
	await frames(115)
	Input.action_release("forward")
	await frames(15)
	check("walks across rebuilt fountain pavement",p.is_on_floor() and p.global_position.z>-42 and p.global_position.y<4.7,p.global_position)
	p.global_position=game.spawn
	p.velocity=Vector3.ZERO
	p.yaw=-1.25
	p.look(Vector2.ZERO)
	await frames(20)
	var initial:=p.global_position
	Input.action_press("forward")
	await frames(100)
	Input.action_release("forward")
	await frames(20)
	check("walks with WASD",p.global_position.distance_to(initial)>3,p.global_position.distance_to(initial))
	var y0:=p.global_position.y
	Input.action_press("jump")
	await frames(1)
	Input.action_release("jump")
	await frames(12)
	check("jumps",p.global_position.y>y0+.4,p.global_position.y-y0)
	await frames(80)
	check("lands on city ground",p.is_on_floor(),p.global_position)
	# Return to the known clear entry point; E uses exactly the gameplay handler.
	p.global_position=game.spawn
	p.velocity=Vector3.ZERO
	await frames(20)
	check("enters nearby car",game.interact() and c.occupied)
	check("pedestrian hidden inside car",not p.avatar.visible)
	var car_start:=c.global_position
	Input.action_press("forward")
	await frames(130)
	Input.action_release("forward")
	check("car accelerates and moves",c.global_position.distance_to(car_start)>5,[c.global_position.distance_to(car_start),c.speed])
	check("cannot exit moving car",not game.interact() and c.occupied)
	Input.action_press("left")
	Input.action_press("forward")
	var yaw0:=c.rotation.y
	await frames(45)
	Input.action_release("left")
	Input.action_release("forward")
	check("car steering",absf(c.rotation.y-yaw0)>.05,c.rotation.y-yaw0)
	Input.action_press("jump")
	await frames(140)
	Input.action_release("jump")
	check("handbrake stops car",absf(c.speed)<.2,c.speed)
	c.toggle_lights()
	check("headlights",c.headlights and c.lamps[0].visible)
	check("safe exit",game.interact() and not c.occupied)
	await frames(30)
	check("walking after exit",p.enabled and p.camera.current and p.is_on_floor() and p.avatar.visible,p.global_position)
	game.toggle_map()
	check("map pauses simulation",game.state=="map" and not p.enabled and not c.enabled)
	game.toggle_map()
	game.toggle_photo()
	check("photo camera",game.state=="photo" and game.view.current)
	game.toggle_photo()
	check("return from photo",game.state=="play" and p.camera.current)
	check("building collision ray",_wall_test())
	game.reset_position()
	await frames(90)
	check("reset to Rynek",p.global_position.distance_to(game.spawn)<2)
	if game.city.clean_mode:
		var clean_suite:=preload("res://scripts/verify_clean.gd").new()
		clean_suite.game=game
		add_child(clean_suite)
		results.append_array(await clean_suite.run("--verify-city-coverage" in OS.get_cmdline_user_args(),"--verify-residency" in OS.get_cmdline_user_args()))
		clean_suite.queue_free()
		if "--verify-structures" in OS.get_cmdline_user_args():
			var structures:=preload("res://scripts/verify_structures.gd").new()
			structures.game=game
			add_child(structures)
			results.append_array(await structures.run(output_root))
			structures.queue_free()
	if game.city.clean_mode and "--verify-roads" in OS.get_cmdline_user_args():
		await _roads()
	if not game.city.clean_mode and "--verify-streaming" in OS.get_cmdline_user_args():
		await _test_streaming()
	if not game.city.clean_mode and "--verify-city-coverage" in OS.get_cmdline_user_args():
		# Locations are 5–11 km from the start, well beyond the offline district.
		await _test_streaming(Vector2(-11000,-4000),"west")
		await _test_streaming(Vector2(6500,-4500),"northeast")
		await _test_streaming(Vector2(-2000,5500),"south")
	if not game.city.clean_mode and "--verify-residency" in OS.get_cmdline_user_args():
		var suite:=preload("res://scripts/verify_residency.gd").new()
		suite.game=game
		add_child(suite)
		var residency: Dictionary=await suite.run(output_root)
		results.append_array(residency.tests)
		suite.queue_free()
	game.state="photo"
	game.view.position=game.car_spawn+Vector3(5,2.2,6)
	game.car.reset_car(game.car_spawn)
	var settle_deadline:=Time.get_ticks_msec()+30000
	while not game.city.collision_ready_at(game.car_spawn) and Time.get_ticks_msec()<settle_deadline:
		await get_tree().create_timer(.2).timeout
	await frames(120)
	if game.car.headlights: game.car.toggle_lights()
	game.view.position=game.car.global_position+Vector3(5,2.2,6)
	game.view.look_at(game.car.global_position+Vector3.UP*.8)
	game.view.current=true
	game.view.fov=55
	game.car.enabled=false
	await frames(40)
	if DisplayServer.get_name()!="headless": await game.save_screenshot(output_root.path_join("verification-car.png"))
	await _finish()

func _interiors() -> void:
	var suite:=preload("res://scripts/verify_interiors.gd").new()
	suite.game=game
	add_child(suite)
	results.append_array(await suite.run(output_root))
	suite.queue_free()
	await frames(2)

func _roads() -> void:
	var suite:=preload("res://scripts/verify_roads.gd").new()
	suite.game=game
	add_child(suite)
	results.append_array(await suite.run(output_root))
	suite.queue_free()

func _finish() -> void:
	if results.is_empty():check("verification suite produced checks",false,"Empty suite cannot certify a build")
	var report:={"game_version":ProjectSettings.get_setting("application/config/version"),"godot":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),
		"fps":Engine.get_frames_per_second(),"loaded_tiles":game.city.active.size(),"tests":results,"streaming":game.city.snapshot(),"neighborhood_streaming":game.neighborhoods.snapshot()}
	var f:=FileAccess.open(output_root.path_join("verification.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	var failures:=results.filter(func(r):return not r.passed).size()
	print("VERIFICATION_COMPLETE failures=",failures," fps=",report.fps)
	f.close()
	game.player.enabled=false
	game.car.enabled=false
	game.player.footstep.stop()
	game.car.engine.stop()
	game.ambient.stop()
	await frames(3)
	# Let the audio mixer retire looping WAV playback before accelerated tests quit.
	OS.delay_msec(50)
	get_tree().quit(0 if failures==0 else 1)

func _wall_test() -> bool:
	# Cast towards the eastern Rynek facade at standing height.
	var q:=PhysicsRayQueryParameters3D.create(Vector3(-80,8,-20),Vector3(-160,8,-20),1)
	return not get_viewport().get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _wheel_ground_gap(car: Node3D) -> float:
	var gap:=0.0
	for wheel in car.wheels:
		var hit: Dictionary=game.city.ground_at(wheel.global_position)
		if hit.is_empty(): return INF
		var lowest:=INF
		for part in wheel.get_children():
			if not "Rubber" in str(part.name): continue
			var bounds: AABB=part.mesh.get_aabb()
			for i in 8: lowest=minf(lowest,(part.global_transform*bounds.get_endpoint(i)).y)
		gap=maxf(gap,absf(lowest-hit.position.y))
	return gap

func _test_streaming(location: Vector2=Vector2(1400,0),label: String="nearby") -> void:
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/city-catalog.json"))
	var target: Dictionary={}
	var best:=INF
	for t in catalog.tiles:
		if game.city.tile_ids.has(t.id): continue
		var distance:=Vector2(t.center[0]-location.x,t.center[2]-location.y).length_squared()
		if distance<best:
			best=distance
			target=t
	check("full Wroclaw catalog",catalog.tiles.size()==30586,catalog.tiles.size())
	if target.is_empty():
		check("new district selected",false)
		return
	var receipt: Dictionary={}
	var receive:=func(meta,folder):
		if meta.id==target.id:
			receipt.meta=meta
			receipt.folder=folder
	game.districts.district_ready.connect(receive)
	game.districts.enabled=true
	game.state="photo"
	game.player.enabled=false
	game.car.enabled=false
	game.view.position=Vector3(target.center[0],75,target.center[2])
	game.view.current=true
	var deadline:=Time.get_ticks_msec()+180000
	while receipt.is_empty() and Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(.2).timeout
	game.districts.district_ready.disconnect(receive)
	game.districts.enabled=false
	check("native HTTPS download and conversion "+label,not receipt.is_empty(),target.id)
	if not receipt.is_empty():
		check("downloaded geometry and textures "+label,receipt.meta.triangles>100 and FileAccess.file_exists(receipt.folder.path_join("high.wtex")),receipt.meta.triangles)
		deadline=Time.get_ticks_msec()+20000
		while not game.city.collision_ready_at(Vector3(receipt.meta.center[0],5,receipt.meta.center[2])) and Time.get_ticks_msec()<deadline:
			await get_tree().create_timer(.2).timeout
		check("streamed district instantiated "+label,game.city.active.has(receipt.meta.id),receipt.meta.id)
		await frames(5)
		var point:=Vector3(receipt.meta.center[0],5,receipt.meta.center[2])
		check("streamed collision geometry "+label,not game.city.ground_at(point).is_empty())
	game.state="play"
	game.player.camera.current=true
	game.player.enabled=true
	game.car.enabled=true
	game.city.focus=game.spawn
	await frames(90)
