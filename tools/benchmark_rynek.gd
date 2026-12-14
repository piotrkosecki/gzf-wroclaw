extends SceneTree
## Run with --script tools/benchmark_rynek.gd in a graphical Godot build.
## Same 600 positions per leg regardless of frame rate. Measure wall time.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node3D=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.world_ready: await process_frame
	game.state="photo"
	game.view.current=true
	game.view.position=Vector3(-106,7,0)
	game.view.look_at(Vector3(-35,12,-30))
	for i in 420: await process_frame
	for phase in ["standing","moving"]:
		var times:=PackedFloat64Array()
		var slow:=0
		var calls:=0.0
		var triangles:=0.0
		var stamp:=Time.get_ticks_usec()
		var start:=stamp
		for i in 600:
			if phase=="moving":
				var t:=i/599.0
				game.view.position=Vector3(-106+40*t,7,-90*t)
				game.view.look_at(game.view.position+Vector3(cos(t*4.0-.4),.15,sin(t*4.0-.4)))
			await process_frame
			var now:=Time.get_ticks_usec()
			var ms:=(now-stamp)*.001
			stamp=now
			times.append(ms)
			if ms>25.0: slow+=1
			calls+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			triangles+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		times.sort()
		print("BENCH ",phase," fps=%.1f p50=%.2f p95=%.2f p99=%.2f max=%.2f >25ms=%d calls=%d primitives=%d tiles=%d last_city_plan=%.2f" % [600000000.0/(stamp-start),times[299],times[569],times[593],times[599],slow,calls/600,triangles/600,game.city.active.size(),game.city.last_plan_ms])
	game.ambient.stop()
	await create_timer(.15).timeout
	quit()
