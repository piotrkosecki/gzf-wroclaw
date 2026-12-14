extends SceneTree
## Use a fixed rendering rate different from the 60 Hz simulation, e.g.
## --headless --fixed-fps 43 --script tools/verify_car_camera.gd.
var vehicle: CharacterBody3D
var driving:=false

func _initialize() -> void:
	physics_frame.connect(_throttle)
	call_deferred("_run")

func _throttle() -> void:
	# Exactly the same initial speed on every tick. The controller applies drag.
	if driving:vehicle.speed=13.93

func _run() -> void:
	var game: Node3D=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.world_ready:await process_frame
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/street-probes.json"))
	var route: Dictionary=data.drives[0]
	if "--pilsudskiego" in OS.get_cmdline_user_args():
		route={"start":[-434.702,865.38],"end":[-363.325,898.978]}
	var start:=Vector3(route.start[0],4.24,route.start[1])
	var direction:=(Vector3(route.end[0],4.24,route.end[1])-start).normalized()
	game.state="photo"
	game.view.position=start+Vector3.UP*6
	game.city.tick=1
	game.player.enabled=false
	game.player.collision_layer=0
	vehicle=game.car
	vehicle.enabled=false
	while not game.city.collision_ready_at(start) or not game.city.collision_ready_at(start+direction*62):await process_frame
	var ok:=true
	for cockpit in [false,true]:
		vehicle.global_position=start
		vehicle.rotation=Vector3(0,atan2(-direction.x,-direction.z),0)
		vehicle.reset_physics_interpolation()
		vehicle.velocity=Vector3.ZERO
		vehicle.speed=0
		vehicle.measured_speed=0
		vehicle.enabled=true
		vehicle.occupied=true
		game.cockpit=cockpit
		game.state="play"
		for i in 12:await process_frame
		driving=true
		var samples:=0
		var peak:=0.0
		var stalls:=0
		var error2:=0.0
		var last: Vector3=game.view.global_position
		var distance:=0.0
		for i in 1600:
			# process_frame fires before the game advances its camera.
			var delta: float=game.get_process_delta_time()
			await process_frame
			distance=(vehicle.global_position-start).dot(direction)
			var step: float=(game.view.global_position-last).dot(direction)
			last=game.view.global_position
			if distance>31:
				var residual:=absf(step-delta*absf(vehicle.measured_speed))
				peak=maxf(peak,residual)
				error2+=residual*residual
				if step<.0001:stalls+=1
				samples+=1
			if distance>61:break
		driving=false
		print("CAMERA ", "cockpit" if cockpit else "chase"," samples=",samples," peak_mm=%.2f rms_mm=%.2f repeated_frames=%d distance_m=%.1f"%[peak*1000,sqrt(error2/maxi(1,samples))*1000,stalls,distance])
		ok=ok and samples>20 and distance>60 and stalls==0 and peak<.009
	vehicle.enabled=false
	vehicle.occupied=false
	vehicle.engine.stop()
	game.ambient.stop()
	await create_timer(.35).timeout
	game.queue_free()
	await process_frame
	await process_frame
	quit(0 if ok else 1)
