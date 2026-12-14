extends SceneTree
## Test every reconstructed footprint against real Godot collision geometry.
const IO=preload("res://scripts/tile_io.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var output:="res://data/street-repair-validation.json"
	var world:=Node3D.new()
	root.add_child(world)
	var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://assets/city/manifest.json"))
	var results: Array=[]
	var failed:=0
	var samples:=0
	for tile in manifest.tiles:
		var folder: String="res://assets/city/"+tile.id
		if not FileAccess.file_exists(folder+"/street-repair.json"): continue
		var report=JSON.parse_string(FileAccess.get_file_as_string(folder+"/street-repair.json"))
		var body:=StaticBody3D.new()
		body.position=Vector3(tile.center[0],tile.center[1],tile.center[2])
		var shape:=ConcavePolygonShape3D.new()
		shape.backface_collision=true
		shape.set_faces(IO.read_collision(folder+"/collision.wcol"))
		var collider:=CollisionShape3D.new()
		collider.shape=shape
		body.add_child(collider)
		world.add_child(body)
		await physics_frame
		await physics_frame
		for repair in report.repairs:
			var b=repair.repair_bounds
			var plane=repair.ground_plane
			var origin=repair.ground_origin
			var missing:=0
			var raised:=0
			var maximum_error:=0.0
			var checks:=0
			for ix in 11:
				for iz in 11:
					var x: float=lerpf(b[0]+.025,b[2]-.025,ix/10.0)
					var z: float=lerpf(b[1]+.025,b[3]-.025,iz/10.0)
					var expected: float=(x-origin[0])*plane[0]+(z-origin[1])*plane[1]+plane[2]
					# Overlapping footprints use the first accepted plane, matching the mesh.
					for earlier in report.repairs:
						var e=earlier.repair_bounds
						if x>=e[0] and x<=e[2] and z>=e[1] and z<=e[3]:
							var ep=earlier.ground_plane
							var eo=earlier.ground_origin
							expected=(x-eo[0])*ep[0]+(z-eo[1])*ep[1]+ep[2]
							break
					var query:=PhysicsRayQueryParameters3D.create(Vector3(x,expected+1.95,z),Vector3(x,expected-1,z))
					query.hit_back_faces=true
					var hit:=world.get_world_3d().direct_space_state.intersect_ray(query)
					checks+=1
					if hit.is_empty():
						missing+=1
					else:
						var error: float=absf(hit.position.y-expected)
						maximum_error=maxf(maximum_error,error)
						if error>.3: raised+=1
			var passed:=missing==0 and raised==0
			if not passed: failed+=1
			samples+=checks
			results.append({"tile":tile.id,"vehicle":repair.vehicle.id,"samples":checks,"missing_ground":missing,"height_errors":raised,"maximum_error_metres":maximum_error,"passed":passed})
		body.queue_free()
		await physics_frame
		await physics_frame
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"regions":results.size(),"clearance_metres":1.95,"ray_samples":samples,"failed_regions":failed,"results":results},"  "))
	print("REPAIR_PHYSICS regions=",results.size()," samples=",samples," failures=",failed)
	quit(1 if failed else 0)
