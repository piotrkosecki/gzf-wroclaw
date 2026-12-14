extends SceneTree
## Visual regression route. Run locally with --script tools/review_landmarks.gd.
const Tour=preload("res://scripts/landmark_views.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node3D=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.world_ready:await process_frame
	game.state="play"
	game.set_process_unhandled_input(false)
	game.player.camera.current=true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var initial: Vector3=game.player.position
	game.hud.visible=false
	game.view.fov=66
	game.car.enabled=false
	var selection:=OS.get_cmdline_user_args()
	var failed:=false
	for id in Tour.VIEWS:
		if not selection.is_empty() and not id in selection:continue
		game.preview_landmark(Tour.VIEWS.keys().find(id))
		var n: Node3D=game.neighborhoods
		var stable:=0
		for i in 560:
			await process_frame
			stable=stable+1 if game.city.pending.is_empty() and n.jobs.is_empty() and n.staging==null and n.build_queue.is_empty() and not n.dirty and n.last_focus.distance_to(game.view.position)<4 else 0
			if stable>18:break
		if stable<19 or not n.error_message.is_empty():failed=true
		await RenderingServer.frame_post_draw
		var err:=root.get_texture().get_image().save_png("res://screenshots/check-"+id+".png")
		if err!=OK:failed=true
		print("REVIEW ",id," ",n.active.size()," ",n.error_message)
	game.toggle_photo()
	if game.state!="play" or not game.player.camera.current or initial.distance_to(game.player.position)>1:failed=true
	game.ambient.stop()
	await create_timer(.35).timeout
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
