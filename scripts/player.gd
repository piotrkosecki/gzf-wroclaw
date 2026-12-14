extends CharacterBody3D
const CameraCollision = preload("res://scripts/camera_collision.gd")

var yaw := 0.0
var pitch := -0.18
var enabled := false
var camera: Camera3D
var head: Node3D
var arm: SpringArm3D
var avatar: Node3D
var city: Node3D
var step_time := 0.0
var travelled := 0.0
var last_safe := Vector3.ZERO
var footstep: AudioStreamPlayer

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(48)
	wall_min_slide_angle = deg_to_rad(10)
	var capsule := CapsuleShape3D.new()
	capsule.radius = .30
	capsule.height = 1.75
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = .90
	add_child(shape)
	head = Node3D.new()
	head.position = Vector3(.35,1.42,0)
	add_child(head)
	arm = SpringArm3D.new()
	arm.spring_length = 4.2
	arm.margin = .16
	arm.collision_mask = 1 | 4
	var camera_shape := SphereShape3D.new()
	camera_shape.radius = CameraCollision.RADIUS
	arm.shape = camera_shape
	head.add_child(arm)
	arm.add_excluded_object(get_rid())
	camera = Camera3D.new()
	camera.fov = 70
	camera.near = .08
	camera.far = 2600
	arm.add_child(camera)
	avatar = preload("res://scripts/avatar.gd").new()
	add_child(avatar)
	footstep = AudioStreamPlayer.new()
	footstep.stream = load("res://assets/audio/footstep.wav")
	footstep.volume_db = -14
	add_child(footstep)

func look(relative: Vector2) -> void:
	yaw -= relative.x*.0022
	pitch = clampf(pitch-relative.y*.0022,-.85,.35)
	# Orbit freely around an idle character; feet turn towards movement.
	avatar.rotation.y += rotation.y-yaw
	rotation.y = yaw
	head.rotation.x = pitch

func update_camera() -> void:
	# Final render-frame clamp from the character centre, so a shoulder pivot
	# against a wall cannot start the sweep inside that wall.
	var anchor:=global_position+Vector3.UP*1.42
	var desired:=head.global_position+head.global_basis.z*arm.spring_length
	camera.global_position=CameraCollision.constrain(get_world_3d().direct_space_state,anchor,desired,1|4,[get_rid()])

func _physics_process(delta: float) -> void:
	if not enabled: return
	var input := Input.get_vector("left","right","forward","back")
	var wish := (transform.basis * Vector3(input.x,0,input.y)).normalized()
	var speed := 6.4 if Input.is_action_pressed("sprint") else 3.0
	var target := wish*speed
	velocity.x = move_toward(velocity.x,target.x,delta*24)
	velocity.z = move_toward(velocity.z,target.z,delta*24)
	if not is_on_floor(): velocity.y -= 19.6*delta
	elif Input.is_action_just_pressed("jump"): velocity.y = 5.6
	else: velocity.y = -0.5
	var start := global_position
	# Step over kerbs and small reconstruction noise, never through walls.
	if is_on_floor() and wish.length_squared() > .1 and test_move(global_transform,wish*.30):
		var raised := global_transform
		raised.origin.y += .36
		if not test_move(raised,wish*.35) and not test_move(global_transform,Vector3.UP*.36):
			global_position.y += .36
	if city.covers(global_position+velocity*delta) and city.collision_ready_at(global_position+velocity*delta):
		move_and_slide()
	else:
		velocity.x = 0
		velocity.z = 0
	var distance := Vector2(global_position.x-start.x,global_position.z-start.z).length()
	travelled += distance
	if is_on_floor():
		last_safe = global_position
		step_time += distance
		if step_time > (1.5 if speed>4 else 1.2):
			step_time=0
			footstep.pitch_scale = randf_range(.9,1.1)
			footstep.play()
	if wish.length_squared()>.01:
		avatar.rotation.y=lerp_angle(avatar.rotation.y,atan2(-input.x,-input.y),1-exp(-delta*12))
	avatar.animate(distance,distance/delta,is_on_floor(),velocity.y,delta)
	if global_position.y < -35:
		global_position = last_safe+Vector3.UP
		velocity = Vector3.ZERO
