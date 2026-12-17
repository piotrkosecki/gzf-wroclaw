extends SceneTree
# Offline camera pass. Movement is in world coordinates, durations in beats at 100 BPM.
const CUTS=[["centrum", 6, [-103, 83, -91], [-97, 51, -51], [-39, 16, -21], [-30, 20, -3], 60, 57], ["rynek", 3, [-88, 6.1, -54], [-96, 11, -45], [-49, 12, -38], [-46, 14, -32], 59, 58], ["kamienice", 3, [-41, 7.3, -77], [-23, 9.8, -73], [-25, 12.5, -100], [-19, 13, -100], 55, 52], ["krzeslo", 4, [-225, 6, -303], [-213, 7, -306], [-216, 8.48, -294], [-216, 8.48, -294], 55, 59], ["uniwersytet", 4, [46, 12, -512], [94, 20, -525], [123, 19, -429], [133, 19, -429], 48, 45], ["hala-targowa", 4, [501, 7, -307], [501, 13, -287], [545, 16, -283], [545, 16, -283], 56, 53], ["ostrow", 4, [919, 8, -459], [941, 14, -454], [993, 32, -443], [993, 45, -443], 76, 78], ["muzeum", 4, [1032, 8, 2], [1068, 14, -1], [1084, 17, -63], [1084, 18, -63], 46, 46], ["panorama", 4, [825, 7, 49], [859, 12, 52], [868, 14, -4], [868, 18, -4], 59, 58], ["hala", 4, [3042, 12, 324], [3093, 31, 331], [3168, 21, 388], [3168, 23, 388], 44, 47], ["kredka", 4, [2601, 11, -464], [2598, 23, -423], [2499, 39, -450], [2499, 42, -450], 66, 58], ["pociag", 4, [-1892, 7, -328], [-1882, 9, -344], [-1866, 14, -321], [-1866, 15, -321], 55, 53], ["dworzec", 4, [317, 7, 1183], [329, 10, 1183], [308, 14, 1216], [310, 14, 1216], 60, 55], ["auto", 4, [-428, 4.24, 869], [-389, 4.24, 887.4], [0, 0, 0], [0, 0, 0], 54, 57], ["renoma", 4, [-115, 8, 644], [-102, 14, 637], [-83, 17, 684], [-83, 17, 684], 59, 52], ["sky", 8, [-1024, 7, 1732], [-1047, 22, 1776], [-930, 56, 1695], [-930, 128, 1695], 70, 64]]
var game: Dictionary
func vec(v: Array) -> Vector3:
	return Vector3(v[0],v[1],v[2])

func pose(c: Array, t: float) -> Array:
	var a:=vec(c[2])
	var b:=vec(c[3])
	var k:=t-.027*sin(TAU*t)
	if c[0]=="sky":k=1.-pow(1.-t,2.1)
	var eye:=a.lerp(b,k)
	var target:=vec(c[4]).lerp(vec(c[5]),k)
	if c[0]=="auto":
		var d:=(b-a).normalized()
		var right:=Vector3(-d.z,0,d.x)
		game.car.position=a.lerp(b,t)-right*.32
		game.car.rotation.y=atan2(-d.x,-d.z)
		for w in game.wheels:w.rotation.x=-a.distance_to(b)*t/.34
		eye=game.car.position-d*lerpf(4.8,7.5,k)+right*lerpf(-1.85,-.35,k)+Vector3.UP*lerpf(1.37,3.8,k)
		target=game.car.position+d*lerpf(2.,4.,k)+Vector3.UP*1.35
	game.view.position=eye
	game.view.fov=lerpf(c[6],c[7],k)
	return [Array([eye.x,eye.y,eye.z]),[target.x,target.y,target.z],game.view.fov,transform_array(game.car.transform),game.wheels[0].rotation.x]


func transform_array(t: Transform3D) -> Array:
	var arr: Array=[]
	for v in [t.basis.x,t.basis.y,t.basis.z,t.origin]:
		arr.append([v.x,v.y,v.z,0.0 if arr.size()<3 else 1.0])
	return arr

func _initialize():
	var cam := Camera3D.new()
	var car := Node3D.new()
	var wheel := Node3D.new()
	game={"view":cam,"car":car,"wheels":[wheel]}
	var data: Array=[]
	var frames:=0
	for cut in CUTS:
		var poses: Array=[]
		for i in cut[1]*36:
			poses.append(pose(cut,float(i)/(cut[1]*36-1.0)))
		data.append({"id":cut[0],"start":frames,"poses":poses})
		frames+=poses.size()
	var file:=FileAccess.open("res://.tools/integra/cameras.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(data,"",true,true))
	file.close()
	print("EXPORTED ",frames)
	cam.free()
	car.free()
	wheel.free()
	quit()
