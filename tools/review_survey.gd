extends SceneTree
## Actual textured survey renderer for repeatable, georeferenced visual review.
const IO=preload("res://scripts/tile_io.gd")
var root3d:=Node3D.new()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var cx:=-90.0
	var cz:=10.0
	var side:=400.0
	var output:="res://screenshots/review-rynek-before.png"
	var folder:="res://assets/city"
	var repaired:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--x="): cx=float(arg.get_slice("=",1))
		elif arg.begins_with("--z="): cz=float(arg.get_slice("=",1))
		elif arg.begins_with("--side="): side=float(arg.get_slice("=",1))
		elif arg.begins_with("--out="): output=arg.trim_prefix("--out=")
		elif arg.begins_with("--city-dir="): folder=arg.trim_prefix("--city-dir=")
		elif arg=="--repaired": repaired=true
	var target_view:=SubViewport.new()
	target_view.size=Vector2i(1800,1800)
	target_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(target_view)
	target_view.add_child(root3d)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(.12,.14,.15)
	world.environment=env
	root3d.add_child(world)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=side
	camera.far=2000
	root3d.add_child(camera)
	camera.position=Vector3(cx,600,cz)
	camera.look_at(Vector3(cx,0,cz),Vector3(0,0,-1))
	camera.current=true
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("manifest.json")))
	var ids: Array=[]
	for tile in manifest.tiles:
		if tile.maximum[0]<cx-side/2 or tile.minimum[0]>cx+side/2 or tile.maximum[2]<cz-side/2 or tile.minimum[2]>cz+side/2: continue
		var path: String=folder.path_join(tile.id)
		var arrays:=IO.read_mesh(path.path_join("high.wmesh"))
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var part:=IO.texture_slice(IO.describe_texture(path.path_join("high.wtex")),8192)
		var image:=Image.create_from_data(part.width,part.height,true,part.format,IO.read_texture(part))
		var mat:=ShaderMaterial.new()
		var shader:=Shader.new()
		shader.code="shader_type spatial; render_mode unshaded,cull_disabled; uniform sampler2D survey_texture:source_color,filter_linear_mipmap_anisotropic; void fragment(){ALBEDO=texture(survey_texture,UV).rgb;}"
		mat.shader=shader
		mat.set_shader_parameter("survey_texture",ImageTexture.create_from_image(image))
		var instance:=MeshInstance3D.new()
		instance.mesh=mesh
		instance.material_override=mat
		instance.position=Vector3(tile.center[0],tile.center[1],tile.center[2])
		root3d.add_child(instance)
		ids.append(tile.id)
		await process_frame
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	target_view.get_texture().get_image().save_png(output)
	var receipt:={"center":[cx,cz],"side_metres":side,"pixels":[1800,1800],"north":"top","tiles":ids}
	var f:=FileAccess.open(output+".json",FileAccess.WRITE)
	f.store_string(JSON.stringify(receipt,"  "))
	print("REVIEW_SAVED ",output," ",ids.size()," tiles")
	quit()
