extends "res://scripts/verify_structures.gd"
## The production player/car traverse the exported ramps; no test floor or portal.
func drive_route(route: Array, pedestrian: bool) -> Dictionary:
	var actor: CharacterBody3D = game.player if pedestrian else game.car
	var first:=v(route[0]);var last:=v(route[-1])
	await travel(first)
	game.player.enabled=false
	game.player.collision_layer=0
	game.car.enabled=false
	actor.global_position=first+Vector3.UP*.07
	actor.velocity=Vector3.ZERO
	actor.last_safe=actor.global_position
	if pedestrian:
		game.car.occupied=false
		game.player.collision_layer=2
		game.player.avatar.visible=true
	else:
		game.car.occupied=true
		game.player.avatar.visible=false
		game.car.speed=0
		game.car.measured_speed=0
	actor.enabled=true
	game.state="play"
	game.view.current=not pedestrian
	game.player.camera.current=pedestrian
	game.cockpit=false
	# Simulate the stale camera position after switching storeys / entering car.
	game.view.global_position=actor.global_position+Vector3(0,12,8)
	await frames(8)
	var i:=1
	var stuck:=0
	var ticks:=0
	var distance:=0.0
	var camera_failures:=0
	var camera_samples:=0
	for j in range(1,route.size()):distance+=v(route[j]).distance_to(v(route[j-1]))
	var limit:=int(distance/2.5*60)+600
	var previous: Vector3=actor.global_position
	while i<route.size() and ticks<limit:
		var target:=v(route[i]);var direction:=target-actor.global_position;direction.y=0
		if direction.length()<.75:
			i+=1
			continue
		var yaw:=atan2(-direction.x,-direction.z)
		if pedestrian:
			game.player.yaw=yaw
			game.player.pitch=-.28+sin(ticks*.012)*.5
			game.player.look(Vector2.ZERO)
			Input.action_press("forward")
		else:
			game.car.rotation.y=yaw
			game.car.speed=4.5
			game.chase_pitch=-.28+sin(ticks*.012)*.5
		await frames(3)
		var camera: Camera3D=game.player.camera if pedestrian else game.view
		var anchor:=actor.global_position+Vector3.UP*(1.42 if pedestrian else 1.15)
		var q:=PhysicsShapeQueryParameters3D.new()
		var sphere:=SphereShape3D.new();sphere.radius=.22
		q.shape=sphere;q.transform=Transform3D(Basis.IDENTITY,camera.global_position);q.collision_mask=1
		var blockers:=game.get_world_3d().direct_space_state.intersect_shape(q,1)
		camera_samples+=1
		if not ray(anchor,camera.global_position).is_empty() or not blockers.is_empty():camera_failures+=1
		ticks+=3
		if actor.global_position.distance_to(previous)<.012:stuck+=3
		else:stuck=0
		previous=actor.global_position
		if stuck>150:break
	Input.action_release("forward")
	if not pedestrian:
		game.car.speed=0
		game.car.measured_speed=0
	actor.velocity=Vector3.ZERO
	await frames(12)
	var result:={"reached":i>=route.size(),"position":actor.global_position,"expected":last,"height_error":absf(actor.global_position.y-last.y),"ticks":ticks,"camera_samples":camera_samples,"camera_failures":camera_failures}
	result["contacts"]=[]
	for k in actor.get_slide_collision_count():
		var hit:=actor.get_slide_collision(k)
		result.contacts.append({"point":hit.get_position(),"normal":hit.get_normal()})
	return result

func run(output_root: String) -> Array:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/interiors.json"))
	var selected:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--interior-site="): selected=arg.trim_prefix("--interior-site=")
	check("eight parking sites and five connected public tunnels",catalog.counts.parking_sites==8 and catalog.counts.tunnels==5,catalog.counts)
	for site in catalog.sites:
		if not selected.is_empty() and selected!=site.id:continue
		if site.id=="sky-tower":await sky_access_checks(site)
		var routes: Array=site.entrances.duplicate()
		routes.append_array(site.get("level_routes",[]))
		routes.append_array(site.get("connections",[]))
		for entrance in routes:
			var pedestrian: bool=entrance.kind=="pedestrian"
			var result:=await drive_route(entrance.route,pedestrian)
			check(site.id+" / "+entrance.id+" traverses access",result.reached and result.height_error<.35,result)
			check(site.id+" / "+entrance.id+" moving camera clears walls and slabs",result.camera_samples>0 and result.camera_failures==0,result.camera_failures)
			if not result.reached:continue
			if site.kind=="parking" and not pedestrian:
				game.state="play"
				var floor_before: float=game.car.position.y
				var exited: bool=game.interact()
				await frames(12)
				var tpp: bool=game.player.avatar.visible and game.player.camera.current and game.player.arm.get_hit_length()>.2
				var same_floor: bool=absf(game.player.position.y-floor_before)<.3
				var entered: bool=game.interact() if exited else false
				check(site.id+" / "+entrance.id+" exit and re-enter on same level",exited and same_floor and entered,[exited,same_floor,entered])
				if entrance==site.entrances[0]:
					await frames(30)
					var clear_view:=ray(game.car.global_position+Vector3.UP*1.15,game.view.global_position).is_empty()
					check(site.id+" TPP and car camera stay inside accessible space",tpp and clear_view,[tpp,clear_view])
				game.state="photo"
				game.view.global_position=game.car.global_position+Vector3(7,2.6,8)
				game.view.look_at(game.car.global_position+Vector3.UP)
				await frames(30)
				if entrance==site.entrances[0]:
					check(site.id+" has active interior lights",game.interiors.active_light_count>0,game.interiors.active_light_count)
				if DisplayServer.get_name()!="headless" and entrance==site.entrances[0]:
					game.hud.visible=false
					await game.save_screenshot(output_root.path_join(site.id+".png"))
					game.hud.visible=true
			var reverse: Array=entrance.route.duplicate()
			reverse.reverse()
			result=await drive_route(reverse,pedestrian)
			check(site.id+" / "+entrance.id+" returns to start",result.reached and result.height_error<.35,result)
			check(site.id+" / "+entrance.id+" returning camera clears walls and slabs",result.camera_samples>0 and result.camera_failures==0,result.camera_failures)
	for site in catalog.sites:
		if site.kind!="parking":continue
		await travel(v(site.position))
		var bad: Array=[]
		for anchor in site.anchors:
			var point:=v(anchor.point)
			var hit:=ray(point+Vector3.UP*.5,point-Vector3.UP)
			var query:=PhysicsShapeQueryParameters3D.new()
			var capsule:=CapsuleShape3D.new()
			capsule.radius=.32;capsule.height=1.75
			query.shape=capsule
			query.transform=Transform3D(Basis(),point+Vector3.UP*.98)
			query.collision_mask=1
			var blockers:=game.get_world_3d().direct_space_state.intersect_shape(query,1)
			if hit.is_empty() or absf(hit.position.y-point.y)>.1 or not blockers.is_empty():bad.append(anchor.id)
		check(site.id+" narrative anchors have floor and standing room",bad.is_empty(),bad)
	if selected.is_empty() or selected=="mosiezna":
		var estate: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/mosiezna.json"))
		await travel(Vector3(-2315,4.24,990))
		var bad: Array=[]
		for building in estate.buildings:
			var point:=v(building.point)
			var hit:=ray(point+Vector3.UP*40,point+Vector3.UP*2)
			if hit.is_empty() or hit.position.y<building.min_y-.05 or hit.position.y>building.max_y+.05:bad.append(building.address)
		check("Mosiezna odd-numbered estate has corrected roof heights",estate.buildings.size()==18 and bad.is_empty(),bad)
		var passage: Dictionary=estate.passage
		var ends: Array=passage.points
		var a:=Vector3(ends[0][0],4.24,ends[0][1]);var b:=Vector3(ends[1][0],4.24,ends[1][1])
		var side:=(b-a).normalized().cross(Vector3.UP)
		bad=[]
		for step in range(1,10):
			for offset in [-2.4,0.0,2.4]:
				var point: Vector3=a.lerp(b,step/10.0)+side*float(offset)
				var floor_hit:=ray(point+Vector3.UP*.5,point-Vector3.UP*.3)
				var roof_hit:=ray(point+Vector3.UP,point+Vector3.UP*6)
				var slab_hit:=ray(point+Vector3.UP*4.8,point+Vector3.UP*4.05)
				if floor_hit.is_empty() or absf(floor_hit.position.y-4.24)>.025 or roof_hit.is_empty() or absf(roof_hit.position.y-passage.ceiling_y)>.025 or slab_hit.is_empty() or absf(slab_hit.position.y-passage.ceiling_y-.35)>.025:bad.append(point)
		check("Mosiezna passage has level floor and 35 cm ceiling across its width",bad.is_empty(),bad)
		var middle:=a.lerp(b,.5)+Vector3.UP*1.2
		check("Mosiezna passage has collidable side walls",not ray(middle,middle+side*4).is_empty() and not ray(middle,middle-side*4).is_empty())
		var above: Vector3=Vector3.UP*(float(passage.clearance)+.6)
		check("Mosiezna building continues above the entrance",not ray(b+(b-a).normalized()*2+above,a+above).is_empty())
		bad=[]
		for probe in estate.perimeter_probes:
			if ray(v(probe.a)+Vector3.UP*.9,v(probe.b)+Vector3.UP*.9).is_empty():bad.append(probe)
		check("Mosiezna metal perimeter closures block side entrances",bad.is_empty(),bad)
		for pedestrian in [false,true]:
			if pedestrian:
				# Park the same car in the courtyard after the driving checks.
				# Leaving it on the route endpoint correctly blocks the pedestrian.
				game.car.global_position=Vector3(-2328,4.24,1005)
			for reversed in [false,true]:
				var route: Array=estate.route.duplicate()
				if reversed:route.reverse()
				var result:=await drive_route(route,pedestrian)
				check("Mosiezna street traversal pedestrian=%s reverse=%s"%[pedestrian,reversed],result.reached and result.height_error<.25 and result.camera_failures==0,result)
			for reversed in [false,true]:
				var route: Array=passage.route.duplicate()
				if reversed:route.reverse()
				var result:=await drive_route(route,pedestrian)
				check("Mosiezna building passage traversal pedestrian=%s reverse=%s"%[pedestrian,reversed],result.reached and result.height_error<.25,result)
				check("Mosiezna building passage camera pedestrian=%s reverse=%s"%[pedestrian,reversed],result.camera_samples>0 and result.camera_failures==0,result.camera_failures)
	var vehicles:=0
	for child in game.get_children():
		if child.get_script()==preload("res://scripts/car.gd"):vehicles+=1
	check("interiors retain exactly one vehicle",vehicles==1,vehicles)
	check("interior lighting stays within fixed pool",game.interiors.lights.size()==16 and game.interiors.active_light_count<=16,game.interiors.active_light_count)
	check("interior geometry respects streaming budgets",game.city.mesh_bytes<=game.city.mesh_budget_bytes and game.city.collision_bytes<=game.city.collision_budget_bytes,game.city.snapshot())
	return results

# The centre trace alone misses obstructions on the inside of a turn, and can
# pass even when a ramp has cut through the street above it. Use both lanes.
func sky_access_checks(site: Dictionary) -> void:
	var approaches:={
		"wielka":[[-926.0,1805.65],[-941.25,1799.3]],
		"gwiazdzista":[[-1055.55,1727.57],[-1049.5,1723.55]],
		"apartamenty":[[-955.5,1660.45],[-946.0,1651.8]]
	}
	var levels: Array=[]
	for entrance in site.entrances:
		var path: Array=entrance.route
		var origin:=v(path[0])
		var forward: Vector3=(v(path[1])-origin).normalized()
		var right:=Vector3(-forward.z,0,forward.x)
		var offset:=1.8 if entrance.id=="gwiazdzista" else 2.1
		var points: Array=approaches[entrance.id]
		var first:=Vector3(points[0][0],4.24,points[0][1])
		var start:=Vector3(points[1][0],4.24,points[1][1])
		var incoming: Array=[]
		for i in 9:incoming.append(vec_array(first.lerp(start,i/9.0)))
		var turn:=origin+right*offset
		var end:=v(path[3])+right*offset
		for i in 9:
			var t:=i/9.0
			incoming.append(vec_array(start.lerp(turn,t).lerp(turn.lerp(end,t),t)))
		for q in path.slice(3):incoming.append(vec_array(v(q)+right*offset))
		var outgoing: Array=[]
		for k in range(path.size()-1,-1,-1):outgoing.append(vec_array(v(path[k])-right*offset))
		for lane in [incoming,outgoing]:
			var result:=await drive_route(lane,false)
			var direction: String="approach" if lane==incoming else "exit"
			check("Sky Tower "+entrance.id+" right lane "+direction,result.reached and result.height_error<.2 and result.camera_failures==0,result)
		levels.append(int(entrance.target_level))
	levels.sort()
	check("Sky Tower separate office, retail and residential levels",levels==[-2,-1,3],levels)
	var crossing: Array=[]
	for i in 23:
		crossing.append(vec_array(Vector3(-1015.6,4.24,1740.37).lerp(Vector3(-991.17,4.24,1708.9),i/22.0)))
	var result:=await drive_route(crossing,false)
	check("Gwiazdzista remains open over the office ramp",result.reached and result.height_error<.12 and result.camera_failures==0,result)

func vec_array(point: Vector3) -> Array:
	return [point.x,point.y,point.z]
