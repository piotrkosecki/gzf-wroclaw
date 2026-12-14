extends "res://scripts/verify_structures.gd"
## Exercise actual resource residency, quality switches and real city collision.
func settle() -> bool:
	var n: Node3D=game.neighborhoods
	var deadline:=Time.get_ticks_msec()+45000
	var stable:=0
	while Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(.15).timeout
		var ready: bool=n.jobs.is_empty() and n.active.size()==n.desired.size()
		for kind in n.wanted:
			if n.cache.get(kind,{}).get("tier","")!=n.wanted[kind]:ready=false
		stable=stable+1 if ready and game.city.pending.is_empty() else 0
		if stable>=6:return true
	return false

const LANDMARKS={
	"rynek":["101131393","859819576","368635824","369149647","2911712528","101205499","101200681"],
	"ostrow":["483710219","101217199","101205863"],
	"grunwaldzki":["440603987","101215404","101212302","440403932","1098844114","1098844126","1098844140","1098844159","310691966","310691967","310691968"],
	"swiebodzki":["101131226"],
	"pilsudskiego":["965881347","13386778","1023293285"],
	"renoma":["368932800"],
	"dworzec":["619189200","14086260","101142047"],
	"pociag":["1779460255"],
	"a2":["101133265"],
	"panorama":["1442961","101138266"],
	"kredka":["101207356","101192301"],
	"sky-tower":["165880544","165880546","167670413"],
	"pergola":["101134227"],
	"teki":["101130491","101141734","101139941","101144158","622428537"],
	"zoo":["478906825","309743962"]
}

func run(output_root: String) -> Array:
	var n: Node3D=game.neighborhoods
	var measurements: Array=[]
	var street_ids: Dictionary={}
	for row in n.buildings:
		if row.id in n.catalog.pilsudskiego and not row.walls.is_empty():street_ids[row.id]=true
	check("Piłsudskiego all mapped frontages have walls",street_ids.size()==n.catalog.pilsudskiego.size() and street_ids.size()>=131,street_ids.size())
	for zone in n.zones:
		await travel(v(zone.spawn))
		check(zone.id+" resources finish loading",await settle(),n.snapshot())
		var snapshot: Dictionary=n.snapshot();measurements.append({"zone":zone.id,"snapshot":snapshot})
		check(zone.id+" local facades and photographs are resident",snapshot.buildings>0 and snapshot.texture_bytes>0 and snapshot.error.is_empty(),snapshot.tiers)
		check(zone.id+" bounded geometry and texture residency",snapshot.buildings<=n.MAX_BUILDINGS and snapshot.mesh_bytes<=n.MESH_BUDGET and snapshot.texture_bytes<=n.TEXTURE_BUDGET and snapshot.pending_sets<=1,snapshot)
		for id in LANDMARKS.get(zone.id,[]):
			var valid: bool=n.active.has(id) and n.active[id].node.mesh.get_surface_count()==1
			if valid:
				var row: Dictionary=n.desired[id]
				valid=n.active[id].bytes==row.bytes
				if n.ATLAS.has(int(row.style)):valid=valid and n.cache.has(n.ATLAS[int(row.style)])
				if row.style>=15 or row.style in [7,8,11] or id=="478906825":valid=valid and row.has("skyline")
			check(zone.id+" landmark "+id+" present with expected detail",valid)
		if zone.id=="pergola":
			var hit:=ray(Vector3(3094,5.5,345),Vector3(3111,5.5,354))
			var facade: Node=n.active.get("101134227",{}).get("node")
			check("hall entrance stops movement",facade!=null and not hit.is_empty() and facade.is_ancestor_of(hit.collider))
			check("plaza approach remains open",ray(Vector3(3058,5.5,327),Vector3(3091,5.5,343)).is_empty())
		var maps_ok:=true
		for entry in n.cache.values():
			for channel in entry.maps:
				var tex: Texture2D=entry.maps[channel]
				var expected:=2048 if entry.tier=="2k" else 1024
				if entry.tier=="atlas":expected=1254
				var pixels:=tex.get_image()
				if maxi(tex.get_width(),tex.get_height())!=expected or pixels==null or not pixels.has_mipmaps():maps_ok=false
				elif pixels.get_data_size()!=n.texture_residency(tex,channel):maps_ok=false
		check(zone.id+" imported texture sizes and mip chains",maps_ok)
		# Use the actual spawn ray (from above roofs), including the pedestrian
		# offset. A ray just above the pavement would miss a fence or canopy.
		var floor_hit: Dictionary=game.city.ground_at(v(zone.spawn))
		var player_hit: Dictionary=game.city.ground_at(v(zone.spawn)+Vector3(2.8,0,0))
		check(zone.id+" car and pedestrian start on existing ground",not floor_hit.is_empty() and not player_hit.is_empty() and absf(floor_hit.position.y-4.24)<.2 and absf(player_hit.position.y-4.24)<.2,[floor_hit.get("position"),player_hit.get("position")])
		var camera_floor:=ray(v(zone.camera),v(zone.camera)-Vector3.UP*20)
		check(zone.id+" preview camera has ground below",not camera_floor.is_empty(),camera_floor.get("position"))
		var unexpected: Array=[]
		for id in n.active:
			var bodies: Array=n.active[id].node.find_children("*","CollisionObject3D",true,false)
			var expected:=1 if id in ["101134227","2911712528","1779460255"] else 0
			if bodies.size()!=expected:unexpected.append(id)
		check(zone.id+" collisions only on standalone objects",unexpected.is_empty(),unexpected)
	var ground_before:=ray(v(n.zones[-1].spawn)+Vector3.UP,v(n.zones[-1].spawn)-Vector3.UP)
	game.city.set_reference_materials(false)
	check("F5 drops local texture references",await settle() and n.texture_bytes==0 and n.cache.is_empty(),n.snapshot())
	var ground_after:=ray(v(n.zones[-1].spawn)+Vector3.UP,v(n.zones[-1].spawn)-Vector3.UP)
	check("F5 keeps street collision identical",ground_before.get("position")==ground_after.get("position") and not ground_before.is_empty())
	game.city.set_reference_materials(true)
	check("F5 restores local photographs",await settle() and n.texture_bytes>0,n.snapshot())
	game.set_quality(true)
	var low_ok:=await settle()
	for entry in n.cache.values():low_ok=low_ok and entry.tier in ["1k","atlas"]
	check("F3 low profile releases 2K variants",low_ok,n.snapshot())
	game.set_quality(false)
	check("F3 high profile restores close 2K material",await settle() and "2k" in n.snapshot().tiers.values(),n.snapshot())
	game.state="photo";game.view.current=true
	game.view.position=Vector3(50000,30,50000);game.city.tick=1
	check("far travel releases all neighborhood resources",await settle() and n.active.is_empty() and n.texture_bytes==0 and n.mesh_bytes==0 and n.jobs.is_empty(),n.snapshot())
	await travel(v(n.zones[0].spawn))
	check("return rebuilds facades without duplicate nodes",await settle() and n.active.size()>0 and n.get_child_count()==n.active.size(),n.snapshot())
	var file:=FileAccess.open(output_root.path_join("neighborhood-residency.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(measurements,"  "))
	return results
