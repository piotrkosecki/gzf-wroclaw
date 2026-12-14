extends Control

var game: Node3D
var font := preload("res://assets/fonts/DejaVuSans.ttf")
var bold := preload("res://assets/fonts/DejaVuSans-Bold.ttf")
var ink := Color("f1f3e9")
var muted := Color("bbc6bf")
var accent := Color("d6efa0")
var panel := Color(.035,.075,.065,.91)
var buttons: Array = []
var street := "Rynek"
var timer := 0.0
var stream_info: Dictionary={}
var frame_stats:=true
const HISTORY:=110
var frame_ms:=PackedFloat32Array()
var frame_head:=0
var frame_stamp:=0
var frame_count:=0
var frame_sum:=0.0
var fps:=0.0
var worst:=0.0
var frame_box:=_box(panel,8)

func _sample_frame() -> void:
	# Measure actual wall time, including stalls the engine can clamp out of delta.
	var now:=Time.get_ticks_usec()
	if frame_stamp>0:
		var ms:=(now-frame_stamp)*.001
		frame_ms[frame_head]=ms
		frame_head=(frame_head+1)%HISTORY
		frame_count+=1
		frame_sum+=ms
		if frame_sum>=350:
			fps=1000.0*frame_count/frame_sum
			worst=frame_ms[0]
			for value in frame_ms:worst=maxf(worst,value)
			frame_count=0
			frame_sum=0
	frame_stamp=now

func _draw_frames() -> void:
	var p:=Vector2(size.x-255,90)
	draw_style_box(frame_box,Rect2(p,Vector2(246,90)))
	txt("%.0f FPS"%fps,p+Vector2(12,23),16,accent,true)
	txt("max %.1f ms"%worst,p+Vector2(103,22),12,ink)
	txt("F1",p+Vector2(214,22),11,muted)
	# 1 px/ms with guides at 60 and 30 FPS. Keep the true peak in the label.
	for ms in [16.67,33.33]:
		rule(p+Vector2(13,80-ms),p+Vector2(231,80-ms))
	var graph:=PackedVector2Array()
	for i in HISTORY:
		var value:=frame_ms[(frame_head+i)%HISTORY]
		var point:=p+Vector2(13+i*2,80-minf(48,value))
		graph.append(point)
		if value>33.33:draw_line(point,point+Vector2(0,4),Color("ff986a"),2)
	draw_polyline(graph,accent,1.5,true)

func _ready() -> void:
	frame_ms.resize(HISTORY)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_PASS

func _process(delta: float) -> void:
	if frame_stats and game.state in ["photo","play"] and visible:_sample_frame()
	else:frame_stamp=0
	timer+=delta
	if timer>.6 and game.world_ready:
		timer=0
		street=game.street_name()
		if game.stream_stats: stream_info=game.city.snapshot()
	queue_redraw()

func txt(text: String, at: Vector2, size_px: int=16, color: Color=ink, heavy: bool=false) -> void:
	draw_string(bold if heavy else font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,color)

func rule(a: Vector2,b: Vector2,color: Color=Color(.9,.95,.85,.22)) -> void:
	draw_line(a,b,color,1,true)

func button(label: String, rect: Rect2, action: String, primary: bool=false) -> void:
	var hover:=rect.has_point(get_local_mouse_position())
	draw_style_box(_box(accent if primary else Color(.1,.16,.13,.94),8),rect)
	if hover: draw_rect(rect,Color(1,1,1,.5),false,1)
	txt(label,rect.position+Vector2(20,rect.size.y*.5+6),17,Color("18241c") if primary else ink,true)
	buttons.append({"rect":rect,"action":action})

func _box(color: Color, radius: int=10) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=color
	box.set_corner_radius_all(radius)
	return box

func _draw() -> void:
	if game==null or game.city==null: return
	buttons.clear()
	var w:=size.x
	var h:=size.y
	if game.state=="title":
		# A quiet native title screen over the live, fully interactive 3D scene.
		for i in 64:
			var alpha:=.78*pow(1-float(i)/64,1.6)
			draw_rect(Rect2(i*w/64,0,w/64+1,h),Color(.025,.05,.04,alpha))
		txt("GRUBE ZAJUMANIE FURY",Vector2(64,70),17,accent,true)
		txt("GZF: Wrocław",Vector2(60,h*.43),72,ink,true)
		txt("Odkryj miasto z poziomu ulicy.",Vector2(64,h*.43+48),23)
		rule(Vector2(64,h*.43+79),Vector2(430,h*.43+79))
		txt("Rynek · Stare Miasto · nad Odrą",Vector2(64,h*.43+116),17,muted)
		txt("Spaceruj. Wsiądź do auta. Wybierz własną drogę.",Vector2(64,h*.43+146),16,muted)
		if game.world_ready:
			button("Rozpocznij spacer     ↵",Rect2(64,h-178,310,58),"start",true)
		else:
			txt("Przygotowywanie otoczenia…",Vector2(64,h-140),18,accent)
			draw_rect(Rect2(64,h-119,310,3),Color(.7,.8,.6,.2))
			draw_rect(Rect2(64,h-119,310*minf(1,float(game.city.active.size())/9),3),accent)
			if game.districts!=null and not game.districts.status.is_empty():
				txt(game.districts.status,Vector2(64,h-88),12,muted)
		txt("MODEL ROBOCZY MIASTA  /  0.6.0",Vector2(64,h-55),12,muted)
		txt("Układ miasta: © OpenStreetMap contributors · 17 X 2026",Vector2(w-490,h-35),12,muted)
		if not game.city.error_message.is_empty(): txt(game.city.error_message,Vector2(64,h-85),16,Color("ffb7a4"))
		return
	if game.state=="map":
		_draw_map_screen()
		return
	# Small location plate; the world occupies almost the entire screen.
	draw_style_box(_box(Color(.025,.06,.045,.72),8),Rect2(28,25,310,78))
	draw_circle(Vector2(48,48),3,accent)
	txt("GZF: WROCŁAW",Vector2(61,53),13,accent,true)
	var location: String=game.interiors.current_place(game.focus_position())
	if game.state=="photo" and game.preview_index>=0:location=game.Tour.NAMES[game.preview_index]
	txt(street if location.is_empty() else location,Vector2(45,83),17,ink,true)
	var mode:="ZA KIEROWNICĄ" if game.car.occupied else "SPACER"
	if game.state=="photo": mode="TRYB FOTOGRAFICZNY"
	txt(mode,Vector2(w-255,49),13,ink,true)
	txt("F7   WIDOKI MIASTA",Vector2(w-255,72),11,muted)
	if frame_stats:_draw_frames()
	if game.stream_stats and not stream_info.is_empty(): _draw_stream_stats()
	if game.state=="photo":
		txt("F7  kolejny widok    Shift + F7  poprzedni    WASD  ruch    Q / Z  wysokość    Kółko  zoom    F12  zdjęcie    Esc  powrót",Vector2(40,h-35),14)
		return
	_draw_minimap(Rect2(28,h-252,240,198))
	if game.car.occupied:
		draw_style_box(_box(panel),Rect2(w-205,h-180,177,126))
		txt("%02d"%int(round(absf(game.car.measured_speed)*3.6)),Vector2(w-183,h-99),53,ink,true)
		txt("KM/H",Vector2(w-80,h-102),11,muted)
		rule(Vector2(w-181,h-82),Vector2(w-50,h-82))
		txt("R" if game.car.speed<-.1 else "D",Vector2(w-182,h-65),12,accent,true)
		txt("ŚWIATŁA  "+("ON" if game.car.headlights else "OFF"),Vector2(w-148,h-65),10,muted)
	else:
		var distance: float=game.player.global_position.distance_to(game.car.global_position)
		if distance<4.2:
			draw_style_box(_box(panel),Rect2(w*.5-137,h-163,274,52))
			txt("E    Wsiądź do samochodu",Vector2(w*.5-117,h-130),16,accent,true)
		else:
			txt("SAMOCHÓD   %d m"%int(distance),Vector2(w-226,h-74),13,ink)
		# Small unobtrusive gaze point.
		draw_circle(size*.5,1.4,Color(1,1,1,.65))
	var controls:="WASD  ruch    Shift  bieg    Spacja  skok    E  samochód    M  mapa    Esc  menu"
	if game.car.occupied: controls="W / S  gaz / hamulec    A / D  kieruj    Spacja  ręczny    E  wysiądź    V  kamera    L  światła    M  mapa"
	txt(controls,Vector2(30,h-25),12,ink)
	if game.toast_timer>0:
		var tw:=font.get_string_size(game.toast,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		draw_style_box(_box(panel),Rect2(w*.5-tw*.5-24,118,tw+48,46))
		txt(game.toast,Vector2(w*.5-tw*.5,147),15)
	if game.districts!=null and not game.districts.status.is_empty():
		txt(game.districts.status,Vector2(30,128),13,accent)
	if game.state=="pause": _draw_pause()

func _draw_stream_stats() -> void:
	var s:=stream_info
	draw_style_box(_box(panel),Rect2(28,165,440,256))
	txt("STRUMIENIOWANIE   F4",Vector2(44,190),13,accent,true)
	txt("Tekstury miasta: %.0f / %.0f MiB"%[s.texture_bytes/1048576.0,s.texture_budget_bytes/1048576.0],Vector2(44,218),14)
	txt("Geometria: %.0f / %.0f MiB"%[s.mesh_bytes/1048576.0,s.mesh_budget_bytes/1048576.0],Vector2(44,242),14)
	txt("W pamięci: %d fragmentów · kolejka: %d"%[s.resident_tiles,s.pending_jobs],Vector2(44,266),13)
	txt("Bufor odczytu: %.1f / %.0f MiB"%[s.staging_bytes/1048576.0,s.staging_budget_bytes/1048576.0],Vector2(44,290),13)
	var levels:=""
	var buckets: Dictionary={}
	for size in s.texture_levels:
		# Atlases can be 7168/3584/etc.; show their enclosing nominal mip tier.
		var tier:=256
		while tier<int(size): tier*=2
		buckets[tier]=buckets.get(tier,0)+s.texture_levels[size]
	for level in [8192,4096,2048,1024,512,256]:
		levels+="≤%s: %d  "%[str(level),buckets.get(level,0)]
	txt(levels,Vector2(44,316),10,muted)
	txt("W tym wspólne materiały: %.1f MiB. Silnik i reszta gry osobno."%(s.get("shared_material_bytes",0)/1048576.0),Vector2(44,346),10,muted)
	var n: Dictionary=game.neighborhoods.snapshot()
	txt("Elewacje okolicy: %d · materiały %.1f / %.0f MiB · siatki %.1f MiB"%[n.buildings,n.texture_bytes/1048576.0,n.texture_budget_bytes/1048576.0,n.mesh_bytes/1048576.0],Vector2(44,373),10,muted)

	txt("Plan miasta %.2f ms  ·  Wczytanie %.2f ms  ·  Wywołania GPU %d"%[s.plan_ms,s.upload_ms,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)],Vector2(44,400),11,muted)

func _draw_minimap(rect: Rect2) -> void:
	draw_style_box(_box(panel,10),rect)
	var center:=rect.get_center()+Vector2(0,8)
	var position: Vector3=game.focus_position()
	var scale_factor:=.65
	for road in game.roads_in(Rect2(Vector2(position.x,position.z)-rect.size/scale_factor,rect.size*2/scale_factor)):
		for i in range(1,road.points.size()):
			var a:=center+(Vector2(road.points[i-1][0],road.points[i-1][1])-Vector2(position.x,position.z))*scale_factor
			var b:=center+(Vector2(road.points[i][0],road.points[i][1])-Vector2(position.x,position.z))*scale_factor
			if rect.grow(-14).has_point(a) and rect.grow(-14).has_point(b):
				draw_line(a,b,Color("728778"),3 if road.kind in ["primary","secondary","tertiary"] else 1.4,true)
	# Surveyed tile footprints are useful even when the road service is unavailable.
	if game.roads.is_empty():
		for tile in game.city.nearby(game.focus_position(),1300):
			var p:=center+(Vector2(tile.center[0],tile.center[2])-Vector2(position.x,position.z))*scale_factor
			if rect.grow(-20).has_point(p): draw_rect(Rect2(p-Vector2(22,22),Vector2(44,44)),Color(.7,.8,.6,.15),false)
	var car_p:=center+(Vector2(game.car.global_position.x,game.car.global_position.z)-Vector2(position.x,position.z))*scale_factor
	if rect.grow(-15).has_point(car_p):
		draw_circle(car_p,4,Color("e9bf7c"))
	var yaw: float=game.car.rotation.y if game.car.occupied else game.player.yaw
	var points:=PackedVector2Array()
	for v in [Vector2(0,-8),Vector2(-5,5),Vector2(0,2),Vector2(5,5)]: points.append(center+v.rotated(-yaw))
	draw_colored_polygon(points,accent)
	txt("N",rect.position+Vector2(rect.size.x-25,25),11,accent,true)
	txt("OKOLICA",rect.position+Vector2(14,24),10,muted,true)
	txt("M  mapa     © OpenStreetMap contributors",rect.position+Vector2(12,rect.size.y-13),8,muted)

func _draw_map_screen() -> void:
	var w:=size.x; var h:=size.y
	draw_rect(Rect2(Vector2.ZERO,size),Color("0c1b17"))
	txt("GZF: Wrocław",Vector2(45,67),32,ink,true)
	txt("Okolica gracza",Vector2(46,99),16,muted)
	button("Wróć do gry   M",Rect2(w-255,35,210,48),"map",true)
	var map_rect:=Rect2(40,130,w-365,h-195)
	draw_style_box(_box(Color("142720")),map_rect)
	var here_world: Vector3=game.focus_position()
	var bounds:=Rect2(Vector2(here_world.x,here_world.z)-Vector2(1000,800),Vector2(2000,1600))
	var scale_factor:=minf(map_rect.size.x/bounds.size.x,map_rect.size.y/bounds.size.y)
	var origin:=map_rect.get_center()-bounds.get_center()*scale_factor
	for tile in game.city.nearby(game.focus_position(),1300):
		var a:=origin+Vector2(tile.minimum[0],tile.minimum[2])*scale_factor
		var b:=origin+Vector2(tile.maximum[0],tile.maximum[2])*scale_factor
		var footprint:=Rect2(a,b-a)
		if footprint.intersects(map_rect): draw_rect(footprint.intersection(map_rect),Color(.3,.43,.33,.22),true)
	for road in game.roads_in(bounds):
		var pts:=PackedVector2Array()
		for p in road.points: pts.append(origin+Vector2(p[0],p[1])*scale_factor)
		for i in range(1,pts.size()):
			if map_rect.has_point(pts[i-1]) and map_rect.has_point(pts[i]):
				draw_line(pts[i-1],pts[i],Color("718678"),2.5 if road.kind in ["primary","secondary","tertiary"] else 1.0,true)
	for place in game.landmarks:
		var point:=origin+Vector2(place.position[0],place.position[2])*scale_factor
		if not map_rect.grow(-110).has_point(point): continue
		draw_circle(point,4,accent)
		txt(place.name,point+Vector2(8,-7),11,ink)
	var here_label:="JESTEŚ TUTAJ"
	for place in game.interiors.sites:
		for entrance in place.entrances:
			var point:=origin+Vector2(entrance.point[0],entrance.point[2])*scale_factor
			if map_rect.grow(-12).has_point(point):
				if place.id=="sky-tower":
					var level:=int(entrance.target_level)
					var tint:=Color("65efb0") if level>0 else (Color("ffc266") if level==-2 else Color("81c6ec"))
					if point.distance_to(map_rect.get_center())<19:
						here_label="JESTEŚ TUTAJ   ·   P %+d"%level
						continue
					draw_circle(point,11,tint)
					txt("%+d"%level,point+Vector2(-8,4),11,Color("10202c"),true)
					continue
				draw_circle(point,6,Color("81c6ec"))
				txt("P" if place.kind=="parking" else "↓",point+Vector2(-4,4),11,Color("10202c"),true)
	var pos: Vector3=game.focus_position()
	var here:=origin+Vector2(pos.x,pos.z)*scale_factor
	draw_circle(here,8,Color(.8,1,.65,.3))
	draw_circle(here,4,accent)
	txt(here_label,here+Vector2(12,18),11,accent,true)
	var car_p:=origin+Vector2(game.car.global_position.x,game.car.global_position.z)*scale_factor
	if map_rect.grow(-80).has_point(car_p):
		draw_circle(car_p,4,Color("e9bf7c"))
		if pos.distance_to(game.car.global_position)>20:
			txt("Samochód",car_p+Vector2(8,12),11,Color("e9bf7c"))
	txt("PARKINGI I PODZIEMIA",Vector2(w-285,166),12,accent,true)
	var y:=200.0
	for place in game.interiors.sites:
		var distance:=Vector2(place.position[0]-pos.x,place.position[2]-pos.z).length()
		if y>h-115: break
		txt(place.name,Vector2(w-285,y),12,ink)
		var info:="%d m · %d wejść"%[int(distance),place.entrances.size()]
		if place.id=="sky-tower":info="%d m · −1 Galeria · −2 Biura · +3 Apartamenty"%int(distance)
		txt(info,Vector2(w-285,y+18),10,muted)
		y+=32
	txt("P  wjazd do parkingu    ↓  tunel",Vector2(w-285,h-90),12,muted)
	txt("Wnętrza mają uproszczony układ.",Vector2(w-285,h-67),11,muted)
	txt("© OpenStreetMap contributors · ODbL  |  Dane mapy: 17 X 2026",Vector2(42,h-29),11,muted)

func _draw_pause() -> void:
	var w:=size.x; var h:=size.y
	draw_rect(Rect2(Vector2.ZERO,size),Color(.015,.035,.025,.78))
	var x:=w*.5-220
	txt("Chwila przerwy",Vector2(x,h*.24),38,ink,true)
	button("Kontynuuj",Rect2(x,h*.24+38,440,54),"resume",true)
	button("Jakość: "+("oszczędna" if game.low_quality else "wysoka")+"   F3",Rect2(x,h*.24+106,440,50),"quality")
	button("Tryb fotograficzny   F6",Rect2(x,h*.24+170,440,50),"photo")
	button("Powrót na start   R",Rect2(x,h*.24+234,440,50),"reset")
	button("Zakończ grę",Rect2(x,h*.24+298,440,50),"quit")
	txt("F11  pełny ekran      F2  ukryj interfejs      F12  zrzut ekranu",Vector2(x,h*.24+393),12,muted)
	txt("Model roboczy Wrocławia i wnętrz · OSM 17 X 2026",Vector2(x,h*.24+421),12,muted)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for item in buttons:
			if not item.rect.has_point(event.position): continue
			match item.action:
				"start": game.start_game()
				"resume": game.resume_game()
				"map": game.toggle_map()
				"quality": game.set_quality(not game.low_quality)
				"photo":
					game.resume_game()
					game.toggle_photo()
				"reset":
					game.reset_position()
					game.resume_game()
				"quit": get_tree().quit()
			accept_event()
			break
