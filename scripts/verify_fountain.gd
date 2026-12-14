extends "res://scripts/verify_interiors.gd"

func run(_output_root: String) -> Array:
	var center: Vector3=game.fountain.CENTER
	await travel(center+Vector3(8,0,0))
	await frames(6)
	check("Zdroj has 29 glass panes near the player",game.fountain.model!=null and game.fountain.pane_count==29)
	var root: Node3D=game.fountain.model
	if root==null:return results
	var bad: Array=[]
	var samples:=0
	for x in [-2.6,-1.8,-1.0,0.0,1.0,1.8,2.6]:
		for z in range(-11,12):
			var point: Vector3=root.to_global(Vector3(float(x),0,float(z)))
			var hit:=ray(point+Vector3.UP*.3,point-Vector3.UP)
			samples+=1
			if hit.is_empty() or hit.position.y<4.1 or hit.position.y>4.42:bad.append(point)
	check("Zdroj basin and outer pad have shallow continuous collision",bad.is_empty(),{"samples":samples,"bad":bad})
	check("Zdroj glass blocks traversal",not ray(root.to_global(Vector3(-3,1,0)),root.to_global(Vector3(3,1,0))).is_empty())
	var route: Array=[]
	for p in [Vector3(-7,0,0),Vector3(0,0,0)]:
		var point: Vector3=root.to_global(p);route.append([point.x,point.y,point.z])
	var result:=await drive_route(route,false)
	check("production car is blocked by Zdroj fountain",not result.reached and game.car.position.y>4.05 and game.car.position.y<4.6,result)
	check("camera stays outside Zdroj glass",result.camera_samples>0 and result.camera_failures==0,result.camera_failures)
	game.car.global_position=Vector3(-111,4.24,0)
	route=[]
	for p in [Vector3(-4,0,-13),Vector3(-4,0,13),Vector3(4,0,13),Vector3(4,0,-13)]:
		var point: Vector3=root.to_global(p);route.append([point.x,point.y,point.z])
	result=await drive_route(route,true)
	check("pedestrian walks around fountain without falling or camera clipping",result.reached and result.height_error<.25 and result.camera_failures==0,result)
	await travel(center+Vector3(750,0,0))
	await frames(6)
	check("Zdroj unloads outside its local streaming radius",game.fountain.model==null and game.fountain.pane_count==0)
	await travel(center+Vector3(8,0,0))
	await frames(6)
	check("Zdroj reloads once with all panes",game.fountain.model!=null and game.fountain.pane_count==29 and game.fountain.get_child_count()==1)
	return results
