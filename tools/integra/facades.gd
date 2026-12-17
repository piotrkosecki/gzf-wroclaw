extends SceneTree
# Use the game's geometry builder, with a fixed set of visible buildings per shot.
const Neighborhoods = preload("res://scripts/neighborhoods.gd")
const DEST = "res://.tools/integra/geometry/"

func _initialize() -> void:
	var shots = JSON.parse_string(FileAccess.get_file_as_string("res://tools/integra/scene.json"))
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/processed/quest-neighborhoods.json"))
	var wanted := {}
	for shot in shots:
		for id in shot.active:
			wanted[id] = true
	var builder := Neighborhoods.new()
	builder.materials.resize(catalog.styles.size())
	for row in catalog.buildings:
		if not wanted.has(row.id):
			continue
		row.style = int(row.style)
		row.landmark = row.has("skyline") or row.style in [3, 8, 9, 10, 11, 12, 13]
		builder.staging = Neighborhoods.FacadeBuffer.new()
		builder.staging.id = row.id
		while builder.staging != null:
			builder._build(row)
		var node: MeshInstance3D = builder.active[row.id].node
		var m := node.mesh.surface_get_arrays(0)
		var file := FileAccess.open(DEST + row.id + ".dat", FileAccess.WRITE)
		if file == null:
			printerr("Cannot export ", row.id)
			quit(1)
			return
		file.store_32(m[Mesh.ARRAY_VERTEX].size())
		for key in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
			file.store_buffer(m[key].to_byte_array())
		file.close()
		wanted.erase(row.id)
	print("Exported facades: ", builder.active.size())
	builder.free()
	if not wanted.is_empty():
		printerr("Missing buildings: ", wanted.keys())
		quit(1)
		return
	quit(0)
