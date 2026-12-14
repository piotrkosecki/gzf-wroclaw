extends RefCounted
## Runtime OBJ -> streamed tile conversion. No Python/editor needed in builds.
## Input is the public, single-material GUGiK photogrammetry ZIP format.

const ORIGIN_E := 6432215.345944106
const ORIGIN_N := 5664332.702474518
const ORIGIN_H := 115.0

static func convert(archive: String, metadata: Dictionary, folder: String) -> Dictionary:
	var zip:=ZIPReader.new()
	if zip.open(archive)!=OK: return {"error":"Nie można odczytać pobranego archiwum."}
	var obj_name:=""
	var image_name:=""
	var image_count:=0
	for name in zip.get_files():
		if name.ends_with(".obj"): obj_name=name
		if name.to_lower().ends_with(".jpg"):
			image_name=name
			image_count+=1
	if obj_name.is_empty() or image_count!=1:
		zip.close()
		return {"error":"Nieobsługiwany układ materiałów fragmentu miasta."}
	var text:=zip.read_file(obj_name).get_string_from_utf8()
	var picture:=zip.read_file(image_name)
	zip.close()
	var center:=Vector3(metadata.center[0],0,metadata.center[2])
	var source_v:=PackedVector3Array()
	var source_n:=PackedVector3Array()
	var source_uv:=PackedVector2Array()
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var solid_indices:=PackedInt32Array()
	var vertex_map: Dictionary={}
	var minimum:=Vector3(INF,INF,INF)
	var maximum:=Vector3(-INF,-INF,-INF)
	for line in text.split("\n",false):
		if line.begins_with("v "):
			var values:=line.split(" ",false)
			if values.size()<4: return {"error":"Nieprawidłowy wierzchołek."}
			# Subtract survey coordinates as doubles BEFORE converting to Vector3.
			var p:=Vector3(float(values[1])-ORIGIN_E-center.x,float(values[3])-ORIGIN_H,ORIGIN_N-float(values[2])-center.z)
			source_v.append(p)
			minimum=minimum.min(p)
			maximum=maximum.max(p)
		elif line.begins_with("vn "):
			var values:=line.split(" ",false)
			source_n.append(Vector3(float(values[1]),float(values[3]),-float(values[2])))
		elif line.begins_with("vt "):
			var values:=line.split(" ",false)
			source_uv.append(Vector2(float(values[1]),1-float(values[2])))
		elif line.begins_with("f "):
			var corners:=line.strip_edges().split(" ",false)
			if corners.size()!=4: return {"error":"Oczekiwano siatki trójkątów."}
			for j in [3,2,1]:
				var key: String=corners[j]
				var components:=key.split("/")
				if components.size()!=3: return {"error":"Brak współrzędnych tekstury."}
				var vi:=int(components[0])-1
				var ti:=int(components[1])-1
				var ni:=int(components[2])-1
				if vi<0 or vi>=source_v.size() or ti<0 or ti>=source_uv.size() or ni<0 or ni>=source_n.size():
					return {"error":"Indeks poza zakresem danych."}
				solid_indices.append(vi)
				if not vertex_map.has(key):
					vertex_map[key]=vertices.size()
					vertices.append(source_v[vi])
					normals.append(source_n[ni])
					uv.append(source_uv[ti])
				indices.append(vertex_map[key])
	if vertices.is_empty() or indices.is_empty(): return {"error":"Pusty fragment miasta."}
	text=""
	vertex_map.clear()
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	var importer:=ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays)
	importer.generate_lods(25,60,[])
	var low_indices:=indices
	if importer.get_surface_lod_count(0)>0:
		low_indices=importer.get_surface_lod_indices(0,importer.get_surface_lod_count(0)-1)
	DirAccess.make_dir_recursive_absolute(folder)
	_write_mesh(folder.path_join("high.wmesh"),arrays)
	_write_mesh(folder.path_join("low.wmesh"),_compact(arrays,low_indices))
	# Collision geometry has no UV splits, so it can simplify considerably further.
	var solid: Array=[]
	solid.resize(Mesh.ARRAY_MAX)
	solid[Mesh.ARRAY_VERTEX]=source_v
	solid[Mesh.ARRAY_INDEX]=solid_indices
	var solid_importer:=ImporterMesh.new()
	solid_importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,solid)
	solid_importer.generate_lods(60,60,[])
	var collision_indices:=solid_indices
	for i in solid_importer.get_surface_lod_count(0):
		var lod:=solid_importer.get_surface_lod_indices(0,i)
		collision_indices=lod
		if lod.size()<54000: break
	var faces:=PackedVector3Array()
	faces.resize(collision_indices.size())
	for i in collision_indices.size(): faces[i]=source_v[collision_indices[i]]
	var cf:=FileAccess.open(folder.path_join("collision.wcol"),FileAccess.WRITE)
	if cf==null: return {"error":"Brak miejsca na dysku."}
	cf.store_buffer("WCL1".to_ascii_buffer())
	cf.store_buffer(faces.to_byte_array())
	cf.close()
	var img:=Image.new()
	if img.load_jpg_from_buffer(picture)!=OK: return {"error":"Nieprawidłowa tekstura."}
	img.convert(Image.FORMAT_RGB8)
	var low_img: Image=img.duplicate()
	var ratio:=1024.0/maxi(img.get_width(),img.get_height())
	low_img.resize(maxi(4,roundi(img.get_width()*ratio)),maxi(4,roundi(img.get_height()*ratio)),Image.INTERPOLATE_LANCZOS)
	_write_texture(folder.path_join("low.wtex"),low_img)
	_write_texture(folder.path_join("high.wtex"),img)
	var result:=metadata.duplicate()
	result.minimum=[minimum.x+center.x,minimum.y,minimum.z+center.z]
	result.maximum=[maximum.x+center.x,maximum.y,maximum.z+center.z]
	result.triangles=indices.size()/3
	result.collision_triangles=collision_indices.size()/3
	result.low_triangles=low_indices.size()/3
	result.lod_version=3
	result.texture_limit=8192 if OS.has_feature("editor") else 4096
	result.cached_unix=Time.get_unix_time_from_system()
	var meta_file:=FileAccess.open(folder.path_join("meta.json"),FileAccess.WRITE)
	meta_file.store_string(JSON.stringify(result))
	meta_file.close()
	return {"meta":result,"folder":folder}

static func _compact(arrays: Array, selected: PackedInt32Array) -> Array:
	var v:=PackedVector3Array()
	var n:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var idx:=PackedInt32Array()
	var remap: Dictionary={}
	for old in selected:
		if not remap.has(old):
			remap[old]=v.size()
			v.append(arrays[Mesh.ARRAY_VERTEX][old])
			n.append(arrays[Mesh.ARRAY_NORMAL][old])
			uv.append(arrays[Mesh.ARRAY_TEX_UV][old])
		idx.append(remap[old])
	var result: Array=[]
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX]=v
	result[Mesh.ARRAY_NORMAL]=n
	result[Mesh.ARRAY_TEX_UV]=uv
	result[Mesh.ARRAY_INDEX]=idx
	return result

static func _write_mesh(path: String, arrays: Array) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer("WMS1".to_ascii_buffer())
	f.store_32(arrays[Mesh.ARRAY_VERTEX].size())
	f.store_32(arrays[Mesh.ARRAY_INDEX].size())
	f.store_buffer(arrays[Mesh.ARRAY_VERTEX].to_byte_array())
	f.store_buffer(arrays[Mesh.ARRAY_NORMAL].to_byte_array())
	f.store_buffer(arrays[Mesh.ARRAY_TEX_UV].to_byte_array())
	f.store_buffer(arrays[Mesh.ARRAY_INDEX].to_byte_array())
	f.close()

static func _write_texture(path: String, img: Image) -> void:
	img.generate_mipmaps()
	# Official release templates omit the BC encoder. Avoid calling that missing
	# function; retain high-quality 4K RGB mipmaps in the portable native build.
	var compression:=ERR_UNAVAILABLE
	if OS.has_feature("editor"): compression=img.compress(Image.COMPRESS_S3TC)
	if compression!=OK:
		# A build without the compressor can still play, with a smaller RGB texture.
		img.clear_mipmaps()
		var ratio:=minf(1,4096.0/maxi(img.get_width(),img.get_height()))
		img.resize(roundi(img.get_width()*ratio),roundi(img.get_height()*ratio),Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer("WTX2".to_ascii_buffer())
	f.store_32(img.get_width())
	f.store_32(img.get_height())
	f.store_32(img.get_format())
	f.store_buffer(img.get_data())
	f.close()
