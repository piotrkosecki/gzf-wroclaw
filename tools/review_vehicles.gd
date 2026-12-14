extends SceneTree
## Native contact sheet for reviewing detections, never used as a game texture.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var input:="res://screenshots/review-rynek-before.png.vehicles.json"
	var start:=0
	var limit:=36
	var output:="res://screenshots/vehicle-review.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="): start=int(arg.get_slice("=",1))
		elif arg.begins_with("--input="): input=arg.trim_prefix("--input=")
		elif arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	var data=JSON.parse_string(FileAccess.get_file_as_string(input))
	var picture:=Image.load_from_file(data.image)
	var texture:=ImageTexture.create_from_image(picture)
	var geo=JSON.parse_string(FileAccess.get_file_as_string(data.image+".json"))
	var view:=SubViewport.new()
	view.size=Vector2i(1800,maxi(300,ceili(mini(limit,data.vehicles.size()-start)/6.0)*300))
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	for i in mini(limit,data.vehicles.size()-start):
		var r=data.vehicles[start+i]
		var b=r.bounds_pixels
		var center:=Vector2((b[0]+b[2])/2,(b[1]+b[3])/2)
		var side:float=maxf(12.0, maxf(b[2]-b[0],b[3]-b[1])*float(geo.side_metres)/picture.get_width()+5.0)/float(geo.side_metres)*picture.get_width()
		var rect:=Rect2(center-Vector2.ONE*side/2,Vector2.ONE*side)
		var atlas:=AtlasTexture.new()
		atlas.atlas=texture
		atlas.region=rect
		var tile:=TextureRect.new()
		tile.texture=atlas
		tile.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		tile.size=Vector2(294,264)
		tile.position=Vector2(i%6*300,i/6*300)
		view.add_child(tile)
		var marker:=Panel.new()
		var style:=StyleBoxFlat.new()
		style.bg_color=Color.TRANSPARENT
		style.border_color=Color(1,.3,.1)
		style.set_border_width_all(2)
		marker.add_theme_stylebox_override("panel",style)
		marker.position=tile.position+(Vector2(b[0],b[1])-rect.position)*Vector2(294,264)/side
		marker.size=Vector2(b[2]-b[0],b[3]-b[1])*Vector2(294,264)/side
		view.add_child(marker)
		var label:=Label.new()
		label.text="%02d  %s"%[start+i,r.id] if r.has("id") else "%02d  %s  %.2f"%[start+i,r.label,r.score]
		label.position=tile.position+Vector2(4,266)
		label.add_theme_font_size_override("font_size",20)
		view.add_child(label)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(output)
	print("CONTACT_SAVED ",output)
	quit()
