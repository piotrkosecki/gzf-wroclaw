extends Node3D

const CityScript = preload("res://scripts/city.gd")
const PlayerScript = preload("res://scripts/player.gd")
const CarScript = preload("res://scripts/car.gd")
const HudScript = preload("res://scripts/hud.gd")
const CameraCollision = preload("res://scripts/camera_collision.gd")
var city: Node3D
var player: CharacterBody3D
var car: CharacterBody3D
var view: Camera3D
var hud: Control
var environment: Environment
var state := "title"
var world_ready := false
var time_elapsed := 0.0
var spawn := Vector3(-107.5,5,0)
var car_spawn := Vector3(-111,5,0)
var chase_yaw := 0.0
var chase_pitch := -.23
var cockpit := false
var camera_anchor:=Vector3.INF
var camera_speed:=0.0
var camera_was_inside:=false
const Tour=preload("res://scripts/landmark_views.gd")
var preview_index:=-1
var photo_return:=Transform3D.IDENTITY
var photo_fov:=64.0
var map_open := false
var toast := ""
var toast_timer := 0.0
var roads: Array = []
var road_cells: Dictionary = {}
var road_cell_size := 256.0
var landmarks: Array = []
var capture_path := ""
var capture_view := "street"
var verify := false
var verify_node: Node
var low_quality := false
var ambient: AudioStreamPlayer
var interiors: Node3D
var fountain: Node3D
var neighborhoods: Node3D
var districts: Node
var import_test_path := ""
var test_output := "user://verification"
var stream_stats := false
var start_site := ""
var start_yaw := -.27

func _ready() -> void:
	# Only the physics-driven car opts in. Free cameras and streamed
	# buildings are updated on render frames and must never be resampled.
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	_register_input()
	_parse_args()
	if not import_test_path.is_empty():
		_run_import_test()
		return
	_setup_environment()
	_load_places()
	_start_location()
	city = CityScript.new()
	city.focus = car_spawn
	city.observer_position = car_spawn
	add_child(city)
	if not city.clean_mode: _setup_backdrop()
	districts=preload("res://scripts/districts.gd").new()
	districts.city=city
	add_child(districts)
	interiors = preload("res://scripts/interiors.gd").new()
	interiors.game = self
	add_child(interiors)
	fountain=preload("res://scripts/fountain_zdroj.gd").new()
	fountain.game=self
	add_child(fountain)
	fountain.update_focus(car_spawn)
	neighborhoods=preload("res://scripts/neighborhoods.gd").new()
	neighborhoods.game=self
	add_child(neighborhoods)
	if low_quality: set_quality(true)
	player = PlayerScript.new()
	player.city = city
	add_child(player)
	player.position = spawn+Vector3.UP*35
	car = CarScript.new()
	car.city = city
	add_child(car)
	car.enabled = false
	car.position = car_spawn+Vector3.UP*35
	view = Camera3D.new()
	view.fov = 64
	view.far = 2800
	view.near = .1
	add_child(view)
	view.position = spawn+Vector3(-30,65,85)
	view.look_at(Vector3(-25,15,35))
	view.current = true
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = HudScript.new()
	hud.game = self
	canvas.add_child(hud)
	ambient = AudioStreamPlayer.new()
	ambient.stream = load("res://assets/audio/city.wav")
	ambient.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ambient.stream.loop_end = 22050*24
	ambient.volume_db = -24
	add_child(ambient)
	ambient.play()

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): capture_path=arg.trim_prefix("--capture=")
		elif arg.begins_with("--view="): capture_view=arg.trim_prefix("--view=")
		elif arg.begins_with("--start-site="): start_site=arg.trim_prefix("--start-site=")
		elif arg.begins_with("--start-neighborhood="): start_site="neighborhood:"+arg.trim_prefix("--start-neighborhood=")
		elif arg == "--verify": verify=true
		elif arg == "--low": low_quality=true
		elif arg == "--stream-stats": stream_stats=true
		elif arg.begins_with("--import-test="): import_test_path=arg.trim_prefix("--import-test=")
		elif arg.begins_with("--test-output="): test_output=arg.trim_prefix("--test-output=")

func _start_location() -> void:
	if start_site.is_empty(): return
	if start_site.begins_with("neighborhood:"):
		var areas: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/quest-neighborhoods.json"))
		for zone in areas.zones:
			if zone.id!=start_site.trim_prefix("neighborhood:"):continue
			car_spawn=Vector3(zone.spawn[0],zone.spawn[1],zone.spawn[2])
			spawn=car_spawn+Vector3(2.8,0,0)
			var target:=Vector3(zone.look[0],car_spawn.y,zone.look[2])
			start_yaw=atan2(-(target.x-car_spawn.x),-(target.z-car_spawn.z))
			return
	if start_site=="mosiezna":
		car_spawn=Vector3(-2250,4.24,1040)
		spawn=Vector3(-2250,4.24,1037.6)
		start_yaw=1.86
		return
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/interiors.json"))
	for site in catalog.sites:
		if site.id!=start_site.get_slice("/",0):continue
		var entrance_id:=start_site.get_slice("/",1)
		var route: Array=[]
		for entrance in site.entrances:
			if entrance_id.is_empty() or entrance.id==entrance_id:
				route=entrance.route
				break
		if route.is_empty():break
		car_spawn=Vector3(route[0][0],route[0][1],route[0][2])
		var direction:=(Vector3(route[1][0],route[1][1],route[1][2])-car_spawn).normalized()
		var right:=Vector3(-direction.z,0,direction.x)
		if site.id=="sky-tower":
			car_spawn+=right*(1.8 if entrance_id=="gwiazdzista" else 2.1)
			spawn=car_spawn-right*2.4
		else:
			spawn=car_spawn+right*2.4
		start_yaw=atan2(-direction.x,-direction.z)
		return
	push_warning("Unknown --start-site: "+start_site)
	start_site=""

func _register_input() -> void:
	var actions := {"forward":KEY_W,"back":KEY_S,"left":KEY_A,"right":KEY_D,
		"sprint":KEY_SHIFT,"jump":KEY_SPACE,"interact":KEY_E,"reset":KEY_R,
		"lights":KEY_L,"map":KEY_M,"photo":KEY_F6,"camera":KEY_V,"quality":KEY_F3,
		"up":KEY_Q,"down":KEY_Z,"hide_hud":KEY_F2}
	actions["frame_stats"]=KEY_F1
	actions["stream_stats"]=KEY_F4
	actions["materials"]=KEY_F5
	for action in actions:
		InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = actions[action]
		InputMap.action_add_event(action,event)
	for pair in [["forward",KEY_UP],["back",KEY_DOWN],["left",KEY_LEFT],["right",KEY_RIGHT]]:
		var event := InputEventKey.new()
		event.physical_keycode = pair[1]
		InputMap.action_add_event(pair[0],event)

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/textures/sky.hdr")
	panorama.energy_multiplier = 1.0
	sky.sky_material = panorama
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.sky = sky
	# Neutral daylight fill keeps shaded photographic facades legible without
	# baking the unusually dark blue panorama into every wall's base colour.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(.75,.80,.86)
	environment.ambient_light_energy = .55
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	environment.fog_enabled = true
	environment.fog_light_color = Color(.70,.78,.84)
	environment.fog_density = .0003
	environment.fog_sky_affect = .12
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42,-142,0)
	sun.light_color = Color(1,.94,.84)
	sun.light_energy = .9
	sun.shadow_enabled = true
	sun.shadow_bias = .1
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95
	add_child(sun)
	RenderingServer.set_default_clear_color(Color(.7,.8,.9))

func _setup_backdrop() -> void:
	# A georeferenced photograph below the survey fills the distant horizon.
	# It has no collision: movement still requires a fully prepared 3D tile.
	if not ResourceLoader.exists("res://assets/textures/orthophoto.jpg"): return
	var plane:=PlaneMesh.new()
	plane.size=Vector2(8192,8192)
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture=load("res://assets/textures/orthophoto.jpg")
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var backdrop:=MeshInstance3D.new()
	backdrop.mesh=plane
	backdrop.material_override=material
	backdrop.position.y=-6
	backdrop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)

func _load_places() -> void:
	if FileAccess.file_exists("res://data/processed/roads.json"):
		roads = JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/roads.json"))
	if FileAccess.file_exists("res://data/processed/road-index.json"):
		var index=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/road-index.json"))
		road_cells=index.cells
		road_cell_size=float(index.cell_size)
	if FileAccess.file_exists("res://data/processed/landmarks.json"):
		landmarks = JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/landmarks.json"))

func _process(delta: float) -> void:
	if not import_test_path.is_empty(): return
	time_elapsed += delta
	toast_timer = maxf(0,toast_timer-delta)
	if not world_ready:
		_try_spawn()
		return
	city.focus = player.global_position if not car.occupied else car.global_position
	if state == "title":
		var angle := time_elapsed*.012
		view.position = spawn+Vector3(-sin(angle)*45,55,80)
		view.look_at(Vector3(-30,13,30))
	elif state == "play" and car.occupied:
		_update_car_camera(delta)
	elif state == "play":
		player.update_camera()
	elif state == "photo":
		var input := Input.get_vector("left","right","forward","back")
		var direction := view.global_basis*Vector3(input.x,0,input.y)
		direction.y += Input.get_action_strength("up")-Input.get_action_strength("down")
		view.position += direction*delta*(45 if Input.is_action_pressed("sprint") else 10)
		city.focus = view.position
	fountain.update_focus(city.focus)
	var active_camera:=get_viewport().get_camera_3d()
	if active_camera!=null:
		city.observer_position=active_camera.global_position
		city.observer_forward=-active_camera.global_basis.z

func _try_spawn() -> void:
	if city.active.size()<mini(9,city.tiles.size()) or city.tiles.is_empty(): return
	var hit: Dictionary = city.ground_at(spawn)
	var car_hit: Dictionary = city.ground_at(car_spawn)
	if hit.is_empty() or car_hit.is_empty(): return
	spawn = hit.position+Vector3.UP*.08
	car_spawn = car_hit.position+Vector3.UP*.12
	player.position = spawn
	player.yaw = -1.25
	player.pitch = -.18
	player.look(Vector2.ZERO)
	player.avatar.rotation.y=0
	player.last_safe = spawn
	car.position = car_spawn
	car.rotation.y = start_yaw
	car.reset_physics_interpolation()
	car.last_safe = car_spawn
	car.enabled = true
	world_ready = true
	print("WORLD_READY tiles=",city.tiles.size()," spawn=",spawn," car=",car_spawn)
	if verify:
		verify_node = load("res://scripts/verify.gd").new()
		verify_node.game=self
		add_child(verify_node)
	elif not capture_path.is_empty():
		_capture_when_ready()
	elif not start_site.is_empty():
		player.yaw=start_yaw
		player.look(Vector2.ZERO)
		start_game()

func start_game() -> void:
	if not world_ready: return
	state = "play"
	player.enabled = not car.occupied
	player.camera.current = not car.occupied
	if car.occupied: view.current=true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if start_site.get_slice("/",0)=="sky-tower":
		show_toast("Sky Tower   •   Galeria −1    Biura −2    Apartamenty +3")
	elif start_site=="wroclaw-glowny":
		show_toast("Wrocław Główny  •  od Peronowej do Piłsudskiego przez parking −1")
	else:
		show_toast("Witaj we Wrocławiu. Samochód czeka kilka kroków od Ciebie.")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if state=="play" and not car.occupied:
			player.look(event.relative)
		elif state=="photo":
			view.rotation.y -= event.relative.x*.0022
			view.rotation.x = clampf(view.rotation.x-event.relative.y*.0022,-1.5,1.5)
		elif state=="play" and car.occupied:
			chase_yaw -= event.relative.x*.0022
			chase_pitch = clampf(chase_pitch-event.relative.y*.0022,-.7,.25)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if map_open:
				toggle_map()
			elif state=="photo": toggle_photo()
			elif state=="play":
				state="pause"
				player.enabled=false
				car.enabled=false
				Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			elif state=="pause": resume_game()
		elif event.keycode == KEY_ENTER and state=="title": start_game()
		elif event.keycode==KEY_F7 and state in ["play","photo"] and city.clean_mode:
			var step:=-1 if event.shift_pressed else 1
			var index:=0 if preview_index<0 and step>0 else posmod(maxi(0,preview_index)+step,Tour.VIEWS.size())
			preview_landmark(index)
		elif event.keycode == KEY_F12: save_screenshot()
		elif event.keycode == KEY_F11:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif event.is_action_pressed("map") and state in ["play","map"]: toggle_map()
		elif event.is_action_pressed("photo") and state in ["play","photo"]: toggle_photo()
		elif event.is_action_pressed("hide_hud"): hud.visible=not hud.visible
		elif event.is_action_pressed("quality"): set_quality(not low_quality)
		elif event.is_action_pressed("frame_stats"): hud.frame_stats=not hud.frame_stats
		elif event.is_action_pressed("stream_stats"): stream_stats=not stream_stats
		elif event.is_action_pressed("materials") and city.clean_mode:
			city.set_reference_materials(not city.reference_materials)
			show_toast("Materiały ze zdjęć" if city.reference_materials else "Uproszczone materiały — kontrola geometrii")
		elif state=="play":
			if event.is_action_pressed("interact"): interact()
			elif event.is_action_pressed("lights"): car.toggle_lights()
			elif event.is_action_pressed("camera") and car.occupied: cockpit=not cockpit
			elif event.is_action_pressed("reset"): reset_position()
	if event is InputEventMouseButton and event.pressed and state=="photo":
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: view.fov=maxf(25,view.fov-3)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: view.fov=minf(100,view.fov+3)

func interact() -> bool:
	if car.occupied:
		if absf(car.speed)>1.5:
			show_toast("Zatrzymaj samochód, aby wysiąść.")
			return false
		# Try both doors, then behind the car; verify room for the capsule.
		for offset in [Vector3(-1.55,0,0),Vector3(1.55,0,0),Vector3(0,0,3.1)]:
			var point: Vector3 = car.global_position+car.global_basis*offset
			var q := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.8,point-Vector3.UP*3,1)
			var ground := get_world_3d().direct_space_state.intersect_ray(q)
			if ground.is_empty(): continue
			point = ground.position+Vector3.UP*.1
			var shape := PhysicsShapeQueryParameters3D.new()
			var capsule := CapsuleShape3D.new()
			capsule.radius=.32
			capsule.height=1.7
			shape.shape=capsule
			shape.transform=Transform3D(Basis(),point+Vector3.UP*.9)
			shape.collision_mask=1|4
			if not get_world_3d().direct_space_state.intersect_shape(shape,1).is_empty(): continue
			car.occupied=false
			player.global_position=point
			player.velocity=Vector3.ZERO
			player.enabled=true
			player.avatar.visible=true
			player.collision_layer=2
			player.camera.current=true
			player.yaw=car.rotation.y
			player.look(Vector2.ZERO)
			player.avatar.rotation.y=0
			return true
		show_toast("Drzwi są zablokowane. Przestaw samochód.")
		return false
	if player.global_position.distance_to(car.global_position)>4.2:
		show_toast("Podejdź do samochodu, aby wsiąść.")
		return false
	car.occupied=true
	if toast.begins_with("Sky Tower   •"):toast_timer=0
	player.avatar.visible=false
	player.enabled=false
	player.collision_layer=0
	player.velocity=Vector3.ZERO
	chase_yaw=0
	chase_pitch=-.23
	_update_car_camera(1.0)
	view.current=true
	return true

func _update_car_camera(delta: float) -> void:
	# Follow the exact pose the renderer uses, including between physics ticks.
	var pose: Transform3D=car.get_global_transform_interpolated()
	var target:=pose.origin+Vector3.UP*1.15
	var snap:=delta>=.5 or camera_was_inside!=cockpit or camera_anchor.distance_squared_to(target)>64
	camera_was_inside=cockpit
	var speed:=minf(absf(car.measured_speed),50)
	camera_speed=speed if snap else lerpf(camera_speed,speed,1.0-exp(-delta*5.0))
	if cockpit:
		view.global_transform=pose*Transform3D(Basis(Vector3.UP,chase_yaw)*Basis(Vector3.RIGHT,-.04),Vector3(-.36,1.14,.19))
		view.fov=78
		camera_anchor=target
		return
	var orbit:=pose.basis*Basis(Vector3.UP,chase_yaw)*Basis(Vector3.RIGHT,chase_pitch)
	var desired:=target+orbit*Vector3(0,1.0,6.5+camera_speed*.035)
	var space:=get_world_3d().direct_space_state
	desired=CameraCollision.constrain(space,target,desired)
	# Move the arm along with the car, then damp the orbit. A world-space
	# lerp added speed-dependent lag and oscillated with the physics tick.
	var smoothed:=desired
	if not snap:
		var movement:=target-camera_anchor
		movement.y=0.0
		smoothed=(view.global_position+movement).lerp(desired,1.0-exp(-delta*8.0))
	camera_anchor=target
	view.global_position=CameraCollision.constrain(space,target,smoothed)
	view.look_at(target-pose.basis.z*.7)
	var fov:=67.0+camera_speed*.27
	view.fov=fov if snap else lerpf(view.fov,fov,1.0-exp(-delta*3.0))

func toggle_map() -> void:
	map_open=not map_open
	state="map" if map_open else "play"
	player.enabled=not map_open and not car.occupied
	car.enabled=not map_open
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if map_open else Input.MOUSE_MODE_CAPTURED

func preview_landmark(index: int) -> void:
	if state=="play":toggle_photo()
	preview_index=index
	Tour.apply(view,index)
	city.focus=view.position
	city.tick=1
	neighborhoods.dirty=true

func toggle_photo() -> void:
	if state=="photo":
		preview_index=-1
		view.global_transform=photo_return
		view.fov=photo_fov
		city.focus=focus_position()
		city.tick=1
		state="play"
		camera_anchor=Vector3.INF
		player.enabled=not car.occupied
		car.enabled=true
		if not car.occupied: player.camera.current=true
	else:
		state="photo"
		var current := get_viewport().get_camera_3d()
		photo_return=current.global_transform
		photo_fov=current.fov
		view.global_transform=photo_return
		view.current=true
		player.enabled=false
		car.enabled=false
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func resume_game() -> void:
	state="play"
	car.enabled=true
	player.enabled=not car.occupied
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func reset_position() -> void:
	if car.occupied:
		car.reset_car(car_spawn)
		camera_anchor=Vector3.INF
	else:
		player.global_position=spawn+Vector3.UP
		player.velocity=Vector3.ZERO
	show_toast("Powrót na początek trasy")

func show_toast(message: String) -> void:
	toast=message
	toast_timer=4.5

func set_quality(low: bool) -> void:
	low_quality=low
	city.high_radius=115 if low else 190
	city.far_radius=(city.LOW_RADIUS if low else city.STREET_RADIUS) if city.clean_mode else (650 if low else 850)
	city.texture_budget_bytes=(128 if low else 512)*city.MIB
	city.mesh_budget_bytes=(256 if low else 512)*city.MIB
	city.max_texture_size=4096 if low else 8192
	city.tick=1
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	show_toast("Jakość: oszczędna" if low else "Jakość: wysoka")

func save_screenshot(path: String="") -> void:
	if path.is_empty():
		path="user://GZF-Wroclaw-"+Time.get_datetime_string_from_system().replace(":","-")+".png"
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error==OK: show_toast("Zapisano zdjęcie: "+ProjectSettings.globalize_path(path))
	else: show_toast("Nie udało się zapisać zdjęcia.")

func _capture_when_ready() -> void:
	await get_tree().create_timer(5).timeout
	if capture_view.begins_with("neighborhood:"):
		for zone in neighborhoods.zones:
			if zone.id!=capture_view.trim_prefix("neighborhood:"):continue
			state="photo";view.current=true;player.enabled=false;car.enabled=false;hud.visible=false
			view.position=Vector3(zone.camera[0],zone.camera[1],zone.camera[2])
			view.look_at(Vector3(zone.look[0],zone.look[1],zone.look[2]));view.fov=66
	elif capture_view.begins_with("interior:"):
		var sid:=capture_view.trim_prefix("interior:")
		for site in interiors.sites:
			if site.id!=sid:continue
			var route: Array=site.entrances[0].route
			var q: Array=route[-1] if site.kind=="parking" else route[route.size()/2]
			var point:=Vector3(q[0],q[1],q[2])
			state="photo"
			car.enabled=false
			car.position=point+Vector3.UP*.05
			car.occupied=true
			player.enabled=false
			player.avatar.visible=false
			view.position=point+Vector3(9,2.8,8)
			view.look_at(point+Vector3.UP)
			if site.kind!="parking":
				var qi: Array=route[mini(route.size()-1,route.size()/2+3)]
				var direction:=(Vector3(qi[0],point.y,qi[2])-point).normalized()
				view.position=point-direction*7+Vector3.UP*2.1
				view.look_at(point+direction*8+Vector3.UP*1.4)
				car.rotation.y=atan2(-direction.x,-direction.z)
			view.fov=70
			view.current=true
			hud.visible=false
	elif capture_view=="mosiezna":
		state="photo"
		view.current=true
		player.enabled=false
		car.enabled=false
		view.position=Vector3(-2315,58,1080)
		view.look_at(Vector3(-2335,12,951))
	elif capture_view=="mosiezna-gate":
		state="photo"
		view.current=true
		player.enabled=false
		car.enabled=false
		hud.visible=false
		car.position=Vector3(-2319.4,4.3,1022)
		car.rotation.y=0
		view.position=Vector3(-2327,6.5,1046)
		view.look_at(Vector3(-2319.3,8.5,1023))
		view.fov=72
	elif capture_view=="mosiezna-fence":
		state="photo"
		view.current=true
		player.enabled=false
		car.enabled=false
		hud.visible=false
		view.position=Vector3(-2385,6.8,941)
		view.look_at(Vector3(-2367,5.3,939.5))
		view.fov=68
	elif capture_view=="dominika-approach":
		state="photo"
		view.current=true
		player.enabled=false
		car.enabled=false
		view.position=Vector3(290,12,306)
		view.look_at(Vector3(438,2,250))
	elif capture_view=="ramp-detail":
		state="photo"
		view.current=true
		player.enabled=false
		car.enabled=false
		hud.visible=false
		view.position=Vector3(-64,6.6,720)
		view.look_at(Vector3(-40,6.6,707))
	elif capture_view=="street":
		start_game()
		player.yaw=-1.25
		player.pitch=-.18
		player.look(Vector2.ZERO)
	elif capture_view=="car":
		state="photo"
		car.enabled=false
		view.position=car.global_position+Vector3(5,2.3,6)
		view.look_at(car.global_position+Vector3.UP*.9)
		view.fov=50
		view.current=true
	elif capture_view=="cockpit" or capture_view=="driving":
		start_game()
		interact()
		cockpit=capture_view=="cockpit"
	elif capture_view=="map":
		start_game()
		toggle_map()
	elif capture_view=="fountain":
		state="photo"
		hud.visible=false
		view.position=Vector3(-107,7.5,-8)
		view.look_at(Vector3(-65,5.6,-47))
		view.fov=65
		view.current=true
	elif capture_view=="river":
		state="photo"
		view.position=Vector3(400,145,-530)
		view.look_at(Vector3(650,5,-1000))
		view.fov=60
		view.current=true
	elif capture_view in ["bridge","ramp","fence"]:
		var samples: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/structure-probes.json"))
		var sample: Dictionary=samples[capture_view][0]
		var point:=Vector3(sample.point[0],sample.point[1],sample.point[2])
		state="photo"
		view.position=point+Vector3(sample.normal[0]*28,10,sample.normal[1]*28)
		view.look_at(point-Vector3.UP*2)
		view.fov=60
		view.current=true
	elif capture_view in ["legnicka","legnicka-junction"]:
		state="photo"
		var point:=Vector3(-970,5,-302) if capture_view=="legnicka" else Vector3(-1785,5,-382)
		view.position=point+Vector3(25,25,35)
		view.look_at(point)
		view.fov=65
		view.current=true
	elif capture_view=="south":
		state="photo"
		view.position=Vector3(80,105,1120)
		view.look_at(Vector3(125,7,820))
		view.fov=55
		view.current=true
	elif capture_view=="aerial":
		state="photo"
		view.position=Vector3(-210,250,290)
		view.look_at(Vector3(-20,15,0))
		view.fov=50
		view.current=true
	await get_tree().create_timer(4).timeout
	var limit:=Time.get_ticks_msec()+25000
	while not city.pending.is_empty() and Time.get_ticks_msec()<limit:
		await get_tree().create_timer(.25).timeout
	if neighborhoods.enabled:
		var neighborhood_limit:=Time.get_ticks_msec()+20000
		while (not neighborhoods.jobs.is_empty() or neighborhoods.active.size()<neighborhoods.desired.size()) and Time.get_ticks_msec()<neighborhood_limit:
			await get_tree().create_timer(.25).timeout
	toast_timer=0
	await save_screenshot(capture_path)
	ambient.stop();player.footstep.stop();car.engine.stop()
	await get_tree().create_timer(.12).timeout
	print("CAPTURE_SAVED ",capture_path," loaded=",city.active.size())
	print("NEIGHBORHOOD_STREAMING ",JSON.stringify(neighborhoods.snapshot()))
	get_tree().quit()

func focus_position() -> Vector3:
	return car.global_position if car.occupied else player.global_position

func roads_in(bounds: Rect2) -> Array:
	if road_cells.is_empty(): return roads
	var found: Dictionary={}
	var result: Array=[]
	var first:=Vector2i(floori(bounds.position.x/road_cell_size),floori(bounds.position.y/road_cell_size))
	var last:=Vector2i(floori(bounds.end.x/road_cell_size),floori(bounds.end.y/road_cell_size))
	for x in range(first.x,last.x+1):
		for z in range(first.y,last.y+1):
			for id in road_cells.get("%d:%d"%[x,z],[]):
				var key:=int(id)
				if found.has(key): continue
				found[key]=true
				result.append(roads[key])
	return result

func street_name() -> String:
	var pos:=focus_position()
	var nearest:=1000000.0
	var result:="Stare Miasto"
	for road in roads_in(Rect2(Vector2(pos.x,pos.z)-Vector2(80,80),Vector2(160,160))):
		for i in range(1,road.points.size()):
			var a:=Vector2(road.points[i-1][0],road.points[i-1][1])
			var b:=Vector2(road.points[i][0],road.points[i][1])
			var p:=Geometry2D.get_closest_point_to_segment(Vector2(pos.x,pos.z),a,b)
			var d:=p.distance_squared_to(Vector2(pos.x,pos.z))
			if d<nearest:
				nearest=d
				result=road.name
	return result if nearest<6400 else "Wrocław"

func _run_import_test() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_output))
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/city-catalog.json"))
	var record: Dictionary={}
	for tile in catalog.tiles:
		if tile.source.ends_with(import_test_path.get_file()):
			record=tile
			break
	if record.is_empty():
		get_tree().quit(2)
		return
	var begin:=Time.get_ticks_msec()
	var result=preload("res://scripts/tile_importer.gd").convert(import_test_path,record,ProjectSettings.globalize_path(test_output.path_join(record.id)))
	var report:={"exported":not OS.has_feature("editor"),"seconds":(Time.get_ticks_msec()-begin)/1000.0,"result":result}
	var f:=FileAccess.open(test_output.path_join("native-import.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	print("NATIVE_IMPORT_TEST ",report)
	get_tree().quit(1 if result.has("error") else 0)
