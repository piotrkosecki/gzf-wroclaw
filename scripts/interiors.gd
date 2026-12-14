extends Node3D
## Geometry streams with city tiles. A fixed pool bounds all interior lighting.
const MAX_LIGHTS := 16
var game: Node3D
var catalog: Dictionary = {}
var sites: Array = []
var lights: Array[OmniLight3D] = []
var signs: Dictionary = {}
var timer := 0.0
var active_light_count := 0

func _ready() -> void:
	if not FileAccess.file_exists("res://data/processed/interiors.json"): return
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/interiors.json"))
	sites = catalog.sites
	for i in MAX_LIGHTS:
		var light := OmniLight3D.new()
		light.visible = false
		light.shadow_enabled = false
		light.omni_attenuation = 1.2
		add_child(light)
		lights.append(light)

func point(a: Array) -> Vector3: return Vector3(a[0],a[1],a[2])

func _process(delta: float) -> void:
	if catalog.is_empty() or not game.world_ready: return
	timer += delta
	if timer < .2: return
	timer = 0
	var focus: Vector3 = game.view.global_position if game.state == "photo" else game.focus_position()
	var nearby: Array = []
	for entry in catalog.lights:
		var p := point(entry.point)
		var distance := p.distance_squared_to(focus+Vector3.UP*2)
		if distance < 46*46 and absf(p.y-focus.y-2) < 5 and game.city.collision_ready_at(p):
			nearby.append({"distance":distance,"entry":entry})
	nearby.sort_custom(func(a,b): return a.distance < b.distance)
	active_light_count = mini(MAX_LIGHTS,nearby.size())
	for i in lights.size():
		var light := lights[i]
		light.visible = i < active_light_count
		if not light.visible: continue
		var e: Dictionary = nearby[i].entry
		light.global_position = point(e.point)
		light.light_color = Color(e.color[0],e.color[1],e.color[2])
		light.light_energy = e.energy
		light.omni_range = e.range
	var wanted: Dictionary = {}
	for i in catalog.labels.size():
		var entry: Dictionary = catalog.labels[i]
		var p := point(entry.point)
		if p.distance_squared_to(focus)>140*140 or absf(p.y-focus.y)>8 or not game.city.collision_ready_at(p): continue
		wanted[i] = true
		if signs.has(i): continue
		var label := Label3D.new()
		label.text = entry.text
		label.font = load("res://assets/fonts/DejaVuSans.ttf")
		label.font_size = entry.size
		label.pixel_size = entry.get("scale",.014)
		if entry.has("normal"):
			label.rotation.y=atan2(entry.normal[0],entry.normal[1])
			label.double_sided=false
		else:
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(entry.color[0],entry.color[1],entry.color[2])
		label.outline_modulate = Color(.015,.025,.035)
		label.outline_size = 2 if entry.has("normal") else 10
		label.no_depth_test = false
		add_child(label)
		label.global_position = p
		signs[i] = label
	for i in signs.keys():
		if not wanted.has(i):
			signs[i].queue_free()
			signs.erase(i)

func current_place(p: Vector3) -> String:
	for site in sites:
		if site.kind != "parking": continue
		var b: Array = site.bounds
		if p.x < b[0] or p.x > b[2] or p.z < b[1] or p.z > b[3]: continue
		var best := 99.0
		var level := 0
		for anchor in site.anchors:
			if anchor.kind != "parking": continue
			var difference := absf(p.y-float(anchor.point[1]))
			if difference < best:
				best=difference
				level=anchor.level
		if best<2.8: return "%s · P %+d" % [site.name,level]
	return ""
