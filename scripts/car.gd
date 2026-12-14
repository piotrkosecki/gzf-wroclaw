extends CharacterBody3D
## Arcade bicycle handling with collision response and four ground probes.

var occupied := false
var enabled := true
const MAX_SPEED := 50.0 # 180 km/h; one world unit is one metre.
var speed := 0.0
var measured_speed := 0.0
var steering := 0.0
var city: Node3D
var model: Node3D
var wheels: Array[Node3D] = []
var roll := 0.0
var headlights := false
var lamps: Array[SpotLight3D] = []
var engine: AudioStreamPlayer3D
var ground_y := 0.0
var last_safe := Vector3.ZERO
var grounded := false
var suspension_pitch := 0.0
var suspension_roll := 0.0
var steering_wheel: Node3D
var speed_needle: Node3D

func _ready() -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = .65
	floor_max_angle = deg_to_rad(40)
	var box := BoxShape3D.new()
	box.size = Vector3(1.75,1.0,3.9)
	var col := CollisionShape3D.new()
	col.shape = box
	col.position.y = .88
	add_child(col)
	model = load("res://assets/models/car.glb").instantiate()
	add_child(model)
	_collect_wheels(model)
	_build_cockpit()
	for x in [-.64,.64]:
		var light := SpotLight3D.new()
		light.position = Vector3(x,.65,-2.16)
		light.rotation.x = -.06
		light.light_color = Color(1,.92,.78)
		light.light_energy = .9
		light.spot_range = 42
		light.spot_angle = 31
		light.visible = false
		add_child(light)
		lamps.append(light)
	engine = AudioStreamPlayer3D.new()
	engine.stream = load("res://assets/audio/engine.wav")
	engine.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	engine.stream.loop_end = 22050*4
	engine.volume_db = -16
	engine.max_distance = 45
	engine.unit_size = 7
	add_child(engine)

func _collect_wheels(node: Node) -> void:
	if node.name.begins_with("wheel_"): wheels.append(node as Node3D)
	for child in node.get_children(): _collect_wheels(child)

func _part(mesh: Mesh, material: Material, parent: Node3D, pos: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var instance:=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=material
	instance.position=pos
	parent.add_child(instance)
	return instance

func _build_cockpit() -> void:
	# The CC0 exterior has a basic cabin shell; add readable driving controls.
	var leather:=StandardMaterial3D.new()
	leather.albedo_color=Color(.018,.021,.023)
	leather.roughness=.65
	var metal:=StandardMaterial3D.new()
	metal.albedo_color=Color(.2,.23,.25)
	metal.metallic=.7
	metal.roughness=.3
	var mount:=Node3D.new()
	mount.position=Vector3(-.36,.91,-.02)
	mount.rotation.x=-.28
	model.add_child(mount)
	steering_wheel=Node3D.new()
	mount.add_child(steering_wheel)
	var rim:=TorusMesh.new()
	rim.inner_radius=.151
	rim.outer_radius=.181
	rim.rings=48
	rim.ring_segments=12
	_part(rim,leather,steering_wheel).rotation.x=PI*.5
	var hub:=CylinderMesh.new()
	hub.top_radius=.067
	hub.bottom_radius=.067
	hub.height=.05
	_part(hub,leather,steering_wheel,Vector3(0,0,.01)).rotation.x=PI*.5
	for angle in [PI*.5,-PI*.5,PI]:
		var spoke:=BoxMesh.new()
		spoke.size=Vector3(.034,.13,.022)
		var part:=_part(spoke,metal,steering_wheel,Vector3(-sin(angle)*.09,cos(angle)*.09,0))
		part.rotation.z=angle
	var face:=StandardMaterial3D.new()
	face.albedo_color=Color(.012,.015,.016)
	face.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var mark:=StandardMaterial3D.new()
	mark.albedo_color=Color(.84,.9,.82)
	mark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var needle_mat:=StandardMaterial3D.new()
	needle_mat.albedo_color=Color(1,.24,.07)
	needle_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	for x in [-.44,-.28]:
		var gauge:=Node3D.new()
		gauge.position=Vector3(x,.965,-.34)
		model.add_child(gauge)
		var disk:=CylinderMesh.new()
		disk.top_radius=.066
		disk.bottom_radius=.066
		disk.height=.006
		_part(disk,face,gauge).rotation.x=PI*.5
		for i in 11:
			var a:=deg_to_rad(-130+i*26)
			var tick:=BoxMesh.new()
			tick.size=Vector3(.003,.009,.002)
			var p:=_part(tick,mark,gauge,Vector3(-sin(a)*.054,cos(a)*.054,.005))
			p.rotation.z=a
		var pivot:=Node3D.new()
		gauge.add_child(pivot)
		var hand:=BoxMesh.new()
		hand.size=Vector3(.003,.045,.002)
		_part(hand,needle_mat,pivot,Vector3(0,.02,.007))
		pivot.rotation.z=deg_to_rad(-130)
		if x<-.3: speed_needle=pivot

func toggle_lights() -> void:
	headlights = not headlights
	for lamp in lamps: lamp.visible = headlights

func _physics_process(delta: float) -> void:
	if not enabled: return
	var throttle := Input.get_action_strength("forward") if occupied else 0.0
	var brake := Input.get_action_strength("back") if occupied else 0.0
	var handbrake := occupied and Input.is_action_pressed("jump")
	var turn := Input.get_action_strength("left")-Input.get_action_strength("right") if occupied else 0.0
	steering = move_toward(steering,turn,delta*3.8)
	steering_wheel.rotation.z=steering*1.7
	speed_needle.rotation.z=deg_to_rad(-130+minf(1,absf(measured_speed)*3.6/200)*260)
	if throttle>0:
		speed = move_toward(speed,MAX_SPEED,delta*(lerpf(9.0,3.5,clampf(speed/MAX_SPEED,0,1)) if speed>=0 else 18.0))
	elif brake>0:
		speed = move_toward(speed,-8.0,delta*(15.0 if speed>0.2 else 4.0))
	else:
		speed = move_toward(speed,0.0,delta*(1.5+absf(speed)*.05))
	if handbrake or not occupied: speed = move_toward(speed,0,delta*19)
	var road_speed := absf(measured_speed)
	# Limit lateral acceleration at speed; retain full parking steering lock.
	var steering_lock := minf(.52,atan(9.5*2.6/maxf(road_speed*road_speed,1.0)))
	var yaw_speed := speed / 2.6 * tan(steering*steering_lock)
	rotate_y(yaw_speed*delta)
	var forward := -global_basis.z
	velocity.x = forward.x*speed
	velocity.z = forward.z*speed
	if not is_on_floor(): velocity.y -= 22*delta
	else: velocity.y = -.8
	var previous := global_position
	var heights: Array[float] = []
	var contact_heights: Array[float] = []
	for wheel_point in [Vector3(-.74,0,-1.43),Vector3(.74,0,-1.43),Vector3(-.74,0,1.25),Vector3(.74,0,1.25)]:
		var probe: Vector3 = global_position+global_basis*wheel_point
		var query := PhysicsRayQueryParameters3D.create(probe+Vector3.UP*1.1,probe-Vector3.UP*1.6,1)
		var contact := get_world_3d().direct_space_state.intersect_ray(query)
		if not contact.is_empty():
			heights.append(contact.position.y)
			contact_heights.append(contact.position.y)
		else: contact_heights.append(global_position.y)
	grounded=heights.size()>=2
	if grounded:
		heights.sort()
		ground_y=heights[heights.size()/2] if heights.size()%2 else (heights[heights.size()/2-1]+heights[heights.size()/2])*.5
		velocity.y=clampf((ground_y-global_position.y)*12,-5,5)
		suspension_pitch=clampf(atan2((contact_heights[0]+contact_heights[1]-contact_heights[2]-contact_heights[3])*.5,2.68),-.25,.25)
		suspension_roll=clampf(atan2((contact_heights[1]+contact_heights[3]-contact_heights[0]-contact_heights[2])*.5,1.48),-.18,.18)
	if city.covers(global_position+velocity*delta) and city.collision_ready_at(global_position+velocity*delta):
		# Small kerbs/scan noise should not stop a car with 15 cm ground clearance.
		if absf(speed)>.2 and grounded and test_move(global_transform,velocity*delta):
			var raised := global_transform
			raised.origin.y += .18
			if not test_move(raised,velocity*delta) and not test_move(global_transform,Vector3.UP*.18):
				global_position.y += .18
		move_and_slide()
	else: speed = move_toward(speed,0,delta*40)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if absf(collision.get_normal().y)<.6:
			speed *= maxf(0,1-absf(forward.dot(collision.get_normal()))*.65)
	if grounded: last_safe=global_position
	if global_position.y < -35: reset_car(last_safe)
	# Wheel rotation uses actual distance, so blocked wheels don't spin at road speed.
	var displacement := global_position-previous
	measured_speed = Vector2(displacement.x,displacement.z).length()/delta*signf(displacement.dot(forward))
	var distance := measured_speed*delta
	if absf(speed)>1 and absf(distance)<absf(speed)*delta*.25:
		speed=move_toward(speed,0,delta*35)
	roll -= distance/.34
	for w in wheels:
		w.rotation = Vector3(roll,steering*.40 if "front" in str(w.name) else 0,0)
	model.rotation.x = lerpf(model.rotation.x,suspension_pitch,delta*7)
	model.rotation.z = lerpf(model.rotation.z,suspension_roll-steering*speed*.0016,delta*5)
	engine.pitch_scale = .65+absf(measured_speed)*.031+throttle*.12
	if occupied and not engine.playing: engine.play()
	elif not occupied and engine.playing: engine.stop()

func reset_car(point: Vector3) -> void:
	speed = 0
	measured_speed = 0
	velocity = Vector3.ZERO
	global_position = point+Vector3.UP
	rotation = Vector3(0,-.27,0)
	reset_physics_interpolation()
