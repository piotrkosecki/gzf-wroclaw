extends "res://scripts/verify_structures.gd"
## Actual Jolt collision checks on mapped streets, plus production-controller driving.
func run(output_root: String) -> Array:
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/street-probes.json"))
	var counts:={"legnicka":0,"junction":0}
	var failures:={"legnicka":0,"junction":0}
	var maximum:=0.0
	for group in data.surfaces:
		var sample: Array=group.points[group.points.size()/2]
		await travel(Vector3(sample[0],4.24,sample[1]))
		for xy in group.points:
			var point:=Vector3(xy[0],xy[2],xy[1])
			if not game.city.collision_ready_at(point):
				await travel(point)
			var hit:=ray(point+Vector3.UP*1.5,point-Vector3.UP*.5)
			counts[group.kind]+=1
			var delta: float=999 if hit.is_empty() else absf(hit.position.y-point.y)
			maximum=maxf(maximum,delta)
			if delta>.012:failures[group.kind]+=1
	check("Legnicka wheel tracks stay flat below footbridges",counts.legnicka>200 and failures.legnicka==0,[counts.legnicka,failures.legnicka,maximum])
	check("mapped junction interiors have continuous flat collision",counts.junction>100 and failures.junction==0,[counts.junction,failures.junction])
	for category in ["curbs","lowered"]:
		var found:=0
		for xyz in data[category]:
			var point:=v(xyz)
			await travel(point)
			var hit:=ray(point+Vector3.UP*.5,point-Vector3.UP*.4)
			if not hit.is_empty() and absf(hit.position.y-point.y)<.006:found+=1
		check("12 cm curb tops" if category=="curbs" else "2 cm lowered crossing accesses",found>=3 and found==data[category].size(),[found,data[category].size()])
	var walked:=0
	var p: CharacterBody3D=game.player
	for xyz in data.lowered.slice(0,3):
		var center:=v(xyz)
		await travel(center)
		for angle_index in 16:
			var angle:=TAU*angle_index/16.0
			var across:=Vector3(cos(angle),0,sin(angle))
			var a:=center-across*1.0
			var b:=center+across*1.0
			var from_hit:=ray(a+Vector3.UP*.5,a-Vector3.UP*.4)
			var to_hit:=ray(b+Vector3.UP*.5,b-Vector3.UP*.4)
			if from_hit.is_empty() or to_hit.is_empty():continue
			if absf(from_hit.position.y-4.24)>.004 or to_hit.position.y<4.255 or to_hit.position.y>4.37:continue
			p.global_position=from_hit.position+Vector3.UP*.04
			p.velocity=Vector3.ZERO
			p.yaw=atan2(-across.x,-across.z)
			p.look(Vector2.ZERO)
			p.enabled=true
			p.camera.current=true
			game.state="play"
			await frames(10)
			Input.action_press("forward")
			await frames(50)
			Input.action_release("forward")
			await frames(5)
			if (p.global_position-a).dot(across)>1.8 and p.is_on_floor():walked+=1
			break
	check("pedestrian crosses three lowered curbs without jumping",walked==3,walked)
	p.enabled=false
	var c: CharacterBody3D=game.car
	var old_transform:=c.global_transform
	var routes:=0
	var details: Array=[]
	for route in data.drives.slice(0,3):
		var a:=Vector3(route.start[0],4.26,route.start[1])
		var b:=Vector3(route.end[0],4.26,route.end[1])
		var direction: Vector3=(b-a).normalized()
		await travel(a)
		c.global_position=a
		c.rotation=Vector3(0,atan2(-direction.x,-direction.z),0)
		c.speed=0
		c.measured_speed=0
		c.steering=0
		c.velocity=Vector3.ZERO
		c.occupied=true
		c.enabled=true
		await frames(10)
		c.speed=50.0/3.6
		var distance:=minf(a.distance_to(b)-5,65)
		var low:=c.global_position.y
		var high:=low
		var tilt:=0.0
		var min_speed:=100.0
		var last_distance:=0.0
		# Hold approximately 50 km/h using the real throttle and controller.
		for frame in 420:
			if c.speed<50.0/3.6:Input.action_press("forward")
			else:Input.action_release("forward")
			await frames(1)
			low=minf(low,c.global_position.y)
			high=maxf(high,c.global_position.y)
			tilt=maxf(tilt,maxf(absf(c.suspension_pitch),absf(c.suspension_roll)))
			if frame>3:min_speed=minf(min_speed,absf(c.measured_speed))
			last_distance=(c.global_position-a).dot(direction)
			if last_distance>=distance:break
		Input.action_release("forward")
		var passed:=last_distance>=distance and high-low<.025 and tilt<.01 and min_speed>3
		if passed:routes+=1
		details.append({"road":route.road,"distance_m":last_distance,"vertical_range_m":high-low,"maximum_suspension_angle_rad":tilt,"minimum_speed_m_s":min_speed})
		c.enabled=false
		c.occupied=false
	check("production car crosses three Legnicka sections without hopping",routes==3,details)
	c.global_transform=old_transform
	c.speed=0
	c.measured_speed=0
	c.velocity=Vector3.ZERO
	c.last_safe=old_transform.origin
	# Keep this native capture reproducible from the test report.
	var point:=Vector3(-1785,5,-382)
	await travel(point)
	game.view.position=point+Vector3(25,25,35)
	game.view.look_at(point)
	game.view.fov=65
	await frames(10)
	if DisplayServer.get_name()!="headless":await game.save_screenshot(output_root.path_join("legnicka-junction.png"))
	await travel(game.spawn)
	game.player.global_position=game.spawn
	game.player.velocity=Vector3.ZERO
	game.player.enabled=true
	game.player.camera.current=true
	game.car.enabled=true
	game.state="play"
	return results
