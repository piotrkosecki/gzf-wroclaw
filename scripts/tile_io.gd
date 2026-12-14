extends RefCounted
## No RenderingServer, ImageTexture or scene objects on workers.

# Main thread accounting for already imported BC textures.
static func compressed_bytes(tex: Texture2D, bytes_per_block: int) -> int:
	# Imported BC1 colour/roughness and BC5 normals, including the complete
	# mip chain. Do not read pixels back from the GPU during traversal.
	# The compressor pads the top level to complete 4 x 4 blocks before
	# deriving smaller mips. Texture2D reports the original logical size.
	var width:=ceili(tex.get_width()/4.0)*4
	var height:=ceili(tex.get_height()/4.0)*4
	var bytes:=0
	while true:
		bytes+=maxi(1,ceili(width/4.0))*maxi(1,ceili(height/4.0))*bytes_per_block
		if width==1 and height==1:break
		width=maxi(1,width/2);height=maxi(1,height/2)
	return bytes

static func file_size(path: String) -> int:
	var f:=FileAccess.open(path,FileAccess.READ)
	return f.get_length() if f!=null else 0

static func describe_texture(path: String) -> Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null: return {}
	var magic:=f.get_buffer(4).get_string_from_ascii()
	if magic not in ["WTX1","WTX2"]: return {}
	var w:=f.get_32()
	var h:=f.get_32()
	var format:=f.get_32() if magic=="WTX2" else Image.FORMAT_DXT1
	if w<1 or h<1 or w>16384 or h>16384: return {}
	var levels: Array=[]
	var offset:=f.get_position()
	while true:
		var bytes:=level_bytes(w,h,format)
		if bytes<=0: return {}
		levels.append({"width":w,"height":h,"offset":offset})
		offset+=bytes
		if w==1 and h==1: break
		w=maxi(1,w/2)
		h=maxi(1,h/2)
	if offset!=f.get_length(): return {}
	for level in levels: level.bytes=offset-level.offset
	return {"path":path,"format":format,"levels":levels,"length":offset}

static func level_bytes(w: int,h: int,format: int) -> int:
	match format:
		Image.FORMAT_DXT1: return maxi(1,(w+3)/4)*maxi(1,(h+3)/4)*8
		Image.FORMAT_DXT3,Image.FORMAT_DXT5: return maxi(1,(w+3)/4)*maxi(1,(h+3)/4)*16
		Image.FORMAT_RGB8: return w*h*3
		Image.FORMAT_RGBA8: return w*h*4
	return 0

static func texture_slice(description: Dictionary,limit: int) -> Dictionary:
	if description.is_empty(): return {}
	for level in description.levels:
		if maxi(level.width,level.height)<=limit:
			var result: Dictionary=level.duplicate()
			result.path=description.path
			result.format=description.format
			result.limit=maxi(level.width,level.height)
			return result
	return {}

static func read_texture(part: Dictionary) -> PackedByteArray:
	var f:=FileAccess.open(part.path,FileAccess.READ)
	if f==null or part.offset+part.bytes!=f.get_length(): return PackedByteArray()
	# Seek past large mips: a 512px request never reads/decodes the 8K image.
	f.seek(part.offset)
	return f.get_buffer(part.bytes)

static func read_mesh(path: String) -> Array:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_buffer(4).get_string_from_ascii()!="WMS1": return []
	var nv:=f.get_32()
	var ni:=f.get_32()
	if nv<1 or nv>4000000 or ni<3 or ni>24000000 or f.get_length()!=12+nv*32+ni*4: return []
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=f.get_buffer(nv*12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL]=f.get_buffer(nv*12).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV]=f.get_buffer(nv*8).to_vector2_array()
	arrays[Mesh.ARRAY_INDEX]=f.get_buffer(ni*4).to_int32_array()
	return arrays

static func read_collision(path: String) -> PackedVector3Array:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_buffer(4).get_string_from_ascii()!="WCL1" or (f.get_length()-4)%36!=0:
		return PackedVector3Array()
	return f.get_buffer(f.get_length()-4).to_vector3_array()

static func read_job(job: Dictionary) -> Dictionary:
	var result:=job.duplicate()
	match job.kind:
		"base":
			result.arrays=read_mesh(job.folder.path_join("low.wmesh"))
			result.pixels=read_texture(job.texture)
		"mesh": result.arrays=read_mesh(job.folder.path_join(job.detail+".wmesh"))
		"texture": result.pixels=read_texture(job.texture)
		"collision": result.faces=read_collision(job.folder.path_join("collision.wcol"))
	return result
