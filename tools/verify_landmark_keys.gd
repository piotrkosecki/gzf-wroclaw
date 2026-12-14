extends SceneTree
var game: Node3D
var passed:=true

func _initialize() -> void:call_deferred("_test_controls")

func press(key: Key,shift:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.physical_keycode=key
	event.pressed=true
	event.shift_pressed=shift
	game._unhandled_input(event)

func check(test: String,ok: bool) -> void:
	passed=passed and ok
	print("KEYS ",test," ",ok)

func _test_controls() -> void:
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.world_ready:await process_frame
	press(KEY_ENTER)
	check("Enter",game.state=="play" and game.hud.frame_stats)
	press(KEY_F1)
	check("F1 off",not game.hud.frame_stats)
	press(KEY_F1)
	check("F1 on",game.hud.frame_stats)
	press(KEY_F4)
	check("F4",game.stream_stats)
	press(KEY_F7)
	check("F7",game.preview_index==0 and game.state=="photo")
	press(KEY_F7,true)
	check("Shift F7 wraps",game.preview_index==game.Tour.VIEWS.size()-1)
	for i in 200:await process_frame
	press(KEY_ESCAPE)
	for i in 200:await process_frame
	check("Esc",game.player.camera.current and game.state=="play" and game.preview_index==-1 and game.player.position.y>3.9)
	game.ambient.stop()
	game.player.footstep.stop()
	game.car.engine.stop()
	await create_timer(.2).timeout
	quit(0 if passed else 1)
