extends Node
## Native checks specific to the vehicle-free structural city.
var game: Node3D
var results: Array=[]
func check(label: String,ok: bool,detail: Variant="") -> void:
	results.append({"test":label,"passed":ok,"detail":str(detail)})
	print("CLEAN_CHECK ",label,": ","PASS" if ok else "FAIL"," ",detail)
func settle() -> bool:
	var deadline:=Time.get_ticks_msec()+30000
	var stable:=0
	while Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(.1).timeout
		stable=stable+1 if game.city.pending.is_empty() else 0
		if stable>=5: return true
	return false
func move_to(point: Vector3) -> void:
	game.state="photo"
	game.player.enabled=false
	game.car.enabled=false
	game.view.current=true
	game.view.position=point+Vector3.UP*12
	game.view.look_at(point+Vector3(50,0,-40))
	game.city.focus=game.view.position
	game.city.tick=1
func route_point(target: Vector2) -> Vector3:
	var best:=INF
	var found:=target
	for road in game.roads_in(Rect2(target-Vector2(500,500),Vector2(1000,1000))):
		if road.kind not in ["residential","tertiary","secondary","primary","service"]: continue
		for i in range(1,road.points.size()):
			var a:=Vector2(road.points[i-1][0],road.points[i-1][1])
			var b:=Vector2(road.points[i][0],road.points[i][1])
			var p:=Geometry2D.get_closest_point_to_segment(target,a,b)
			if p.distance_squared_to(target)<best:
				best=p.distance_squared_to(target)
				found=p
	return Vector3(found.x,4.24,found.y)
func run(coverage: bool,stress: bool) -> Array:
	check("clean city cannot import raw scanned vehicles",game.city.clean_mode and not game.districts.enabled and not game.districts.is_processing())
	var all_clean:=true
	for tile in game.city.tiles:
		if tile.get("geometry_kind","")!="clean": all_clean=false
	check("all registered tiles are reconstructed geometry",all_clean,game.city.tiles.size())
	move_to(game.spawn)
	check("clean streamer settles",await settle())
	var tested:=0
	var discontinuities:=0
	var headroom:=0
	# Both sides of all nearby grid joins, including where the Rynek intersects z=0.
	for axis in 2:
		for border in [-256.0,0.0,256.0]:
			for along in range(-250,251,2):
				var p:=Vector3(border,5,along) if axis==0 else Vector3(along,5,border)
				var d:=Vector3(.002,0,0) if axis==0 else Vector3(0,0,.002)
				if not game.city.collision_ready_at(p-d) or not game.city.collision_ready_at(p+d): continue
				var a: Dictionary=game.city.ground_at(p-d)
				var b: Dictionary=game.city.ground_at(p+d)
				if a.is_empty() or b.is_empty(): continue
				if absf(a.position.y-4.24)<.002 and absf(b.position.y-4.24)<.002: tested+=1
				elif minf(a.position.y,b.position.y)>=4.239 and maxf(a.position.y,b.position.y)<4.5:
					# Raised sidewalks are intentional. Check continuity at the cell
					# join, not whether every walkable surface uses the road datum.
					if absf(a.position.y-b.position.y)>.003:discontinuities+=1
					else:tested+=1
	check("road and raised sidewalk seams across streaming cells",tested>80 and discontinuities==0,[tested,discontinuities])
	for x in [-60.0,-59.4,-58.8]:
		for z in [-47.0,-45.0,-43.0,-41.0]:
			var q:=PhysicsRayQueryParameters3D.create(Vector3(x,4.3,z),Vector3(x,6.25,z),1)
			if game.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): headroom+=1
	check("former scanned car footprint has full pedestrian clearance",headroom==12,headroom)
	var previous: Dictionary={}
	for id in game.city.active: previous[id]=game.city.active[id].node.get_instance_id()
	var geometry_bytes: int=game.city.mesh_bytes
	var physics_bytes: int=game.city.collision_bytes
	game.city.set_reference_materials(false)
	check("plain mode releases photographic maps",game.city.shared_material_bytes==0)
	game.city.set_reference_materials(true)
	var same_nodes:=true
	for id in previous:
		if not game.city.active.has(id) or game.city.active[id].node.get_instance_id()!=previous[id]: same_nodes=false
	check("photo materials preserve geometry and collisions",same_nodes and geometry_bytes==game.city.mesh_bytes and physics_bytes==game.city.collision_bytes)
	check("shared photographic textures counted once",game.city.shared_material_bytes>0 and game.city.shared_material_bytes<16*game.city.MIB,game.city.shared_material_bytes)
	var complete_mips:=true
	for texture in game.city.shared_material_maps.values():
		var image: Image=texture.get_image()
		if not image.has_mipmaps() or image.get_mipmap_count()!=10: complete_mips=false
	check("all nine photo maps have complete mip chains",complete_mips and game.city.shared_material_maps.size()==9)
	if coverage:
		check("complete city structural index",game.city.tiles.size()>4000,game.city.tiles.size())
		check("only nearby geometry resident",game.city.active.size()<game.city.tiles.size()/10,game.city.active.size())
		for destination in [["west",Vector2(-10518,-4046)],["northeast",Vector2(6500,-4500)],["south",Vector2(-2000,5500)],["river bridge",Vector2(270,-630)],["northern ramp",Vector2(-162,-6400)]]:
			var point:=route_point(destination[1])
			move_to(point)
			check("local district settles "+destination[0],await settle(),point)
			await get_tree().physics_frame
			var hit: Dictionary=game.city.ground_at(point)
			check("walkable street in "+destination[0],not hit.is_empty() and hit.normal.y>.99,hit.get("position",Vector3.ZERO))
		check("travelling unloads old city fragments",game.city.counters.evicted_tiles>0,game.city.counters.evicted_tiles)
	if stress:
		game.city.texture_budget_bytes=32*game.city.MIB
		game.city.mesh_budget_bytes=4*game.city.MIB
		game.city.collision_budget_bytes=2*game.city.MIB
		move_to(game.spawn)
		check("4 MiB mesh budget settles",await settle())
		var stats: Dictionary=game.city.snapshot()
		check("small budgets respected",stats.mesh_bytes<=4*game.city.MIB and stats.collision_bytes<=2*game.city.MIB and stats.pending_jobs<=1,stats)
		check("small budget keeps local walkable floor",game.city.collision_ready_at(game.spawn))
		move_to(Vector3(50000,0,50000))
		check("outside coverage settles",await settle())
		check("all distant resources released",game.city.active.is_empty() and game.city.mesh_bytes==0 and game.city.texture_bytes==0 and game.city.collision_bytes==0)
		game.city.mesh_budget_bytes=512*game.city.MIB
		game.city.texture_budget_bytes=512*game.city.MIB
		game.city.collision_budget_bytes=96*game.city.MIB
		move_to(game.spawn)
		check("return restores geometry",await settle() and game.city.collision_ready_at(game.spawn))
		check("one CPU payload at most",game.city.counters.peak_pending<=1,game.city.counters.peak_pending)
	move_to(game.spawn)
	await settle()
	game.state="play"
	game.player.camera.current=true
	game.player.enabled=true
	game.car.enabled=true
	return results
