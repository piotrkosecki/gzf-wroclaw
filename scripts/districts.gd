extends Node
## Native background download/cache for the rest of Wroclaw, beyond the offline
## starting district. One public-source request at a time; conversion on a worker.
signal district_ready(meta: Dictionary, folder: String)
var city: Node3D
var enabled := true
var status := ""
var catalog_count := 0
var grid: Dictionary={}
var known: Dictionary={}
var retry_after: Dictionary={}
var http: HTTPRequest
var converter := Thread.new()
var current: Dictionary={}
var download_path := ""
var cache_root := ""
var timer := 0.0
var last_touch: Dictionary={}
var cancelled_downloads:=0
const CELL := 128.0
const MAX_CACHE_BYTES := 12*1024*1024*1024

func _ready() -> void:
	if city.clean_mode:
		enabled=false
		catalog_count=city.tiles.size()
		set_process(false)
		return
	cache_root=ProjectSettings.globalize_path("user://city-cache")
	DirAccess.make_dir_recursive_absolute(cache_root)
	city.tile_used.connect(_touch_tile)
	for tile in city.tiles: known[tile.id]=true
	if FileAccess.file_exists("res://data/processed/city-catalog.json"):
		var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/city-catalog.json"))
		for tile in catalog.tiles:
			var key:=Vector2i(floori(tile.center[0]/CELL),floori(tile.center[2]/CELL))
			if not grid.has(key): grid[key]=[]
			grid[key].append(tile)
		catalog_count=catalog.tiles.size()
	var dir:=DirAccess.open(cache_root)
	if dir!=null:
		for name in dir.get_directories():
			var folder:=cache_root.path_join(name)
			if not FileAccess.file_exists(folder.path_join("meta.json")): continue
			var meta=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("meta.json")))
			if meta is Dictionary and meta.has("id") and not known.has(meta.id):
				known[meta.id]=true
				city.register_tile(meta,folder)
	http=HTTPRequest.new()
	http.timeout=180
	http.use_threads=true
	http.request_completed.connect(_download_finished)
	add_child(http)
	_trim_cache()

func _process(delta: float) -> void:
	if converter.is_started() and not converter.is_alive():
		var result: Dictionary=converter.wait_to_finish()
		DirAccess.remove_absolute(download_path)
		if result.has("error"):
			status=result.error
			retry_after[current.id]=Time.get_ticks_msec()+60000
		else:
			known[current.id]=true
			city.register_tile(result.meta,result.folder)
			district_ready.emit(result.meta,result.folder)
			status=""
			_trim_cache()
		current={}
	if not current.is_empty():
		if not converter.is_started():
			var distance:=Vector2(current.center[0]-city.focus.x,current.center[2]-city.focus.z).length()
			if distance>800 or not enabled:
				current={}
				http.cancel_request()
				DirAccess.remove_absolute(download_path)
				status=""
				cancelled_downloads+=1
				return
			var mb:=http.get_downloaded_bytes()/1048576.0
			status="Pobieranie otoczenia · %.1f MB"%mb
		return
	timer+=delta
	if timer<1 or not enabled: return
	timer=0
	var center:=Vector2i(floori(city.focus.x/CELL),floori(city.focus.z/CELL))
	var ahead: Vector3=city.focus+city.travel_velocity*4
	var nearest: Dictionary={}
	var nearest_distance:=450.0*450.0
	for x in range(center.x-6,center.x+7):
		for z in range(center.y-6,center.y+7):
			for tile in grid.get(Vector2i(x,z),[]):
				if known.has(tile.id) or retry_after.get(tile.id,0)>Time.get_ticks_msec(): continue
				var distance:=Vector2(tile.center[0]-city.focus.x,tile.center[2]-city.focus.z).length_squared()
				var ahead_distance:=Vector2(tile.center[0]-ahead.x,tile.center[2]-ahead.z).length_squared()
				if distance>450*450 and ahead_distance>250*250: continue
				# Missing ground immediately around the player always comes first.
				distance=distance-100000 if distance<100*100 else minf(distance,ahead_distance+10000)
				if distance<nearest_distance:
					nearest=tile
					nearest_distance=distance
	if nearest.is_empty(): return
	# The catalog contains only the public GUGiK 2025 survey; never follow arbitrary URLs.
	if not nearest.source.begins_with("https://opendata.geoportal.gov.pl/DaneFotogrametryczne/Mesh/"): return
	if "/" in nearest.id or ".." in nearest.id: return
	current=nearest
	download_path=cache_root.path_join(current.id+".zip")
	http.download_file=download_path
	var error:=http.request(current.source)
	if error!=OK:
		retry_after[current.id]=Time.get_ticks_msec()+60000
		current={}
		status="Nie udało się rozpocząć pobierania otoczenia."

func _download_finished(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if current.is_empty(): return
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		status="Otoczenie nie jest jeszcze dostępne. Ponowienie za minutę."
		retry_after[current.id]=Time.get_ticks_msec()+60000
		current={}
		DirAccess.remove_absolute(download_path)
		return
	status="Przygotowywanie nowej części miasta…"
	converter.start(_convert.bind(download_path,current.duplicate(),cache_root.path_join(current.id)))

func _convert(archive: String, meta: Dictionary, folder: String) -> Dictionary:
	return preload("res://scripts/tile_importer.gd").convert(archive,meta,folder)

func _touch_tile(id: String) -> void:
	var stamp:=cache_root.path_join(id).path_join(".last_used")
	if not DirAccess.dir_exists_absolute(cache_root.path_join(id)): return
	if Time.get_ticks_msec()-last_touch.get(id,-60001)<60000: return
	last_touch[id]=Time.get_ticks_msec()
	var f:=FileAccess.open(stamp,FileAccess.WRITE)
	if f!=null: f.store_64(int(Time.get_unix_time_from_system()))

func _trim_cache() -> void:
	var dir:=DirAccess.open(cache_root)
	var total:=0
	var entries: Array=[]
	for name in dir.get_directories():
		var folder:=cache_root.path_join(name)
		var bytes:=0
		for file in DirAccess.get_files_at(folder):
			var f:=FileAccess.open(folder.path_join(file),FileAccess.READ)
			if f!=null: bytes+=f.get_length()
		total+=bytes
		var stamp:=folder.path_join(".last_used")
		entries.append({"id":name,"folder":folder,"bytes":bytes,"time":FileAccess.get_modified_time(stamp if FileAccess.file_exists(stamp) else folder.path_join("meta.json"))})
	entries.sort_custom(func(a,b):return a.time<b.time)
	for entry in entries:
		if total<=MAX_CACHE_BYTES: break
		if city.is_in_use(entry.id): continue
		for file in DirAccess.get_files_at(entry.folder): DirAccess.remove_absolute(entry.folder.path_join(file))
		DirAccess.remove_absolute(entry.folder)
		total-=entry.bytes
		known.erase(entry.id)
		last_touch.erase(entry.id)
		city.unregister_tile(entry.id)

func _exit_tree() -> void:
	if http!=null: http.cancel_request()
	if converter.is_started(): converter.wait_to_finish()
