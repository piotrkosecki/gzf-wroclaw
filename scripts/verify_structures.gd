extends Node
## Regression checks on actual native physics, camera occlusion and map structures.
var game: Node3D
var results: Array=[]
func check(label: String,passed: bool,detail: Variant="") -> void:
	results.append({"test":label,"passed":passed,"detail":str(detail)})
	print("STRUCTURE_CHECK ",label,": ","PASS" if passed else "FAIL"," ",detail)
func frames(count: int) -> void:
	for i in count:await get_tree().physics_frame
func ray(a: Vector3,b: Vector3) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))
func v(a: Array) -> Vector3:return Vector3(a[0],a[1],a[2])
func travel(point: Vector3) -> void:
	game.state="photo"
	game.player.enabled=false
	game.car.enabled=false
	game.view.current=true
	game.view.position=point+Vector3(20,15,20)
	game.view.look_at(point)
	game.city.tick=1
	var deadline:=Time.get_ticks_msec()+30000
	var stable:=0
	while Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(.1).timeout
		stable=stable+1 if game.city.pending.is_empty() and game.city.collision_ready_at(point) else 0
		if stable>=5:break
	await frames(3)
func fixture(size: Vector3,point: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	var box:=BoxShape3D.new()
	box.size=size
	var col:=CollisionShape3D.new()
	col.shape=box
	body.add_child(col)
	game.add_child(body)
	body.global_position=point
	return body
class Track extends Node3D:
	func covers(_p: Vector3) -> bool:return true
	func collision_ready_at(_p: Vector3) -> bool:return true
func run(output_root: String) -> Array:
	var p: CharacterBody3D=game.player
	var c: CharacterBody3D=game.car
	await travel(game.spawn)
	p.global_position=game.spawn
	p.yaw=-1.25
	p.pitch=-.18
	p.look(Vector2.ZERO)
	p.avatar.visible=true
	p.enabled=true
	p.camera.current=true
	game.state="play"
	await frames(20)
	check("walking uses visible third-person character",p.avatar.visible and p.camera.global_position.distance_to(p.global_position)>3)
	var obstruction:=fixture(Vector3(5,4,.15),p.global_position+p.global_basis*Vector3(.35,1.5,2.0))
	obstruction.rotation.y=p.rotation.y
	await frames(10)
	check("third-person camera retracts before wall",p.arm.get_hit_length()<2.1 and p.arm.get_hit_length()>.5,p.arm.get_hit_length())
	obstruction.queue_free()
	await frames(10)
	check("third-person camera extends after obstruction clears",p.arm.get_hit_length()>3.5,p.arm.get_hit_length())
	if DisplayServer.get_name()!="headless":await game.save_screenshot(output_root.path_join("walking-tpp.png"))
	# The same production car on a measured native test track, away from the map.
	# No replacement controller or second car is created.
	var old_car:=c.global_transform
	var old_city: Node3D=c.city
	var track:=Track.new()
	game.add_child(track)
	var floor_body:=fixture(Vector3(100,2,2000),Vector3(0,9999,0))
	c.city=track
	c.global_transform=Transform3D(Basis(),Vector3(0,10000,400))
	c.speed=0
	c.measured_speed=0
	c.velocity=Vector3.ZERO
	c.occupied=true
	c.enabled=true
	p.enabled=false
	game.state="photo"
	await frames(10)
	Input.action_press("forward")
	await frames(660)
	var start:=c.global_position
	await frames(60)
	var metres:=start.distance_to(c.global_position)
	var measured: float=absf(c.measured_speed)
	check("car reaches 180 km/h on metre-scale track",absf(measured*3.6-180)<1,measured*3.6)
	check("speedometer matches actual distance per second",absf(metres-measured)<.5,[metres,measured])
	var stop_wall:=fixture(Vector3(20,5,1),c.global_position+Vector3(0,1.5,-25))
	await frames(180)
	check("blocked car reports zero road speed",absf(c.measured_speed)<.1,c.measured_speed)
	Input.action_release("forward")
	c.occupied=false
	c.enabled=false
	c.speed=0
	c.measured_speed=0
	c.velocity=Vector3.ZERO
	c.city=old_city
	c.global_transform=old_car
	c.last_safe=old_car.origin
	floor_body.queue_free()
	stop_wall.queue_free()
	track.queue_free()
	var probes: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/structure-probes.json"))
	await travel(Vector3(364,4.24,646))
	var moat:=ray(Vector3(364,18,646),Vector3(364,0,646))
	check("moat bridge does not create an artificial viaduct",not moat.is_empty() and moat.position.y<4.4,moat.get("position",Vector3.ZERO))
	var ramp_checks:=0
	var ramp_details: Array=[]
	for sample in probes.ramp.slice(0,3):
		var point:=v(sample.point)
		var normal:=Vector3(sample.normal[0],0,sample.normal[1])
		await travel(point)
		var outside: Vector3=point+normal*(float(sample.half_width)+2)
		var hit:=ray(outside+Vector3.UP*5,outside-Vector3.UP*15)
		if not hit.is_empty() and hit.position.y>4.6:ramp_checks+=1
		ramp_details.append([sample.id,outside,hit.get("position",Vector3.ZERO)])
	check("ramps have raised ground outside the paved edge",ramp_checks==3,ramp_details)
	var rail_checks:=0
	var soffit_checks:=0
	var bridge_details: Array=[]
	for sample in probes.bridge.slice(0,3):
		var point:=v(sample.point)
		var normal:=Vector3(sample.normal[0],0,sample.normal[1])
		await travel(point)
		var near: Vector3=point+normal*(float(sample.half_width)-.7)+Vector3.UP*.7
		if not ray(near,near+normal*5.0).is_empty():rail_checks+=1
		var hit:=ray(point-Vector3.UP*1.5,point+Vector3.UP*.1)
		if not hit.is_empty() and hit.position.y<point.y-.5:soffit_checks+=1
		bridge_details.append([sample.id,hit.get("position",Vector3.ZERO)])
	check("elevated bridge railings have collision",rail_checks==3,rail_checks)
	check("bridge decks have solid underside",soffit_checks==3,bridge_details)
	var sample: Dictionary=probes.bridge[0]
	var point:=v(sample.point)
	await travel(point)
	var side:=Vector3(sample.normal[0],0,sample.normal[1])
	p.global_position=point+side*(float(sample.half_width)-.9)+Vector3.UP*.08
	p.velocity=Vector3.ZERO
	p.yaw=atan2(-side.x,-side.z)
	p.look(Vector2.ZERO)
	p.enabled=true
	p.camera.current=true
	game.state="play"
	await frames(20)
	Input.action_press("forward")
	await frames(90)
	Input.action_release("forward")
	check("railing stops pedestrian falling from bridge",(p.global_position-point).dot(side)<float(sample.half_width)+.1 and p.global_position.y>point.y-.15,p.global_position)
	await travel(point)
	game.view.position=point+Vector3(sample.normal[0]*26,8,sample.normal[1]*26)
	game.view.look_at(point-Vector3.UP*2)
	await frames(12)
	if DisplayServer.get_name()!="headless":await game.save_screenshot(output_root.path_join("bridge-structure.png"))
	var support_checks:=0
	for support in probes.supports.slice(0,3):
		var center:=v(support.point)
		await travel(center)
		if not ray(center+Vector3(5,0,0),center-Vector3(5,0,0)).is_empty():support_checks+=1
	check("bridge support columns have collision",support_checks==3,support_checks)
	var clear_underpasses:=0
	var underpass_details: Array=[]
	for crossing in probes.get("underpasses",[]):
		var center:=v(crossing.point)
		await travel(center)
		var floor_hit:=ray(center+Vector3.UP*3,center-Vector3.UP*2)
		var clear:=not floor_hit.is_empty()
		if clear:
			var floor_point: Vector3=floor_hit.position
			clear=ray(floor_point+Vector3.UP*.1,floor_point+Vector3.UP*2.4).is_empty()
			var a:=v(crossing.start)
			var b:=v(crossing.end)
			a.y=floor_point.y+1.2
			b.y=a.y
			clear=clear and ray(a,b).is_empty()
		if clear:clear_underpasses+=1
		underpass_details.append([crossing.road_id,clear,floor_hit.get("position",Vector3.ZERO)])
	check("supports leave underpassing roads and headroom clear",clear_underpasses==3,underpass_details)
	var fence_sample: Dictionary=probes.fence[0]
	point=v(fence_sample.point)+Vector3.UP*.8
	await travel(point)
	var fence_normal:=Vector3(fence_sample.normal[0],0,fence_sample.normal[1])
	check("mapped fence blocks walking through it",not ray(point-fence_normal,point+fence_normal).is_empty())
	await travel(game.spawn)
	p.global_position=game.spawn
	p.velocity=Vector3.ZERO
	p.enabled=true
	c.enabled=true
	p.avatar.visible=true
	p.camera.current=true
	game.state="play"
	return results
