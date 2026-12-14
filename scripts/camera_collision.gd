extends RefCounted
## Sweep the camera's near-plane envelope, including after interpolation.
const RADIUS := .28

static func constrain(space: PhysicsDirectSpaceState3D, anchor: Vector3, desired: Vector3, mask: int=1, exclude: Array[RID]=[]) -> Vector3:
	var motion:=desired-anchor
	if motion.length_squared()<.000001:return anchor
	var sphere:=SphereShape3D.new()
	sphere.radius=RADIUS
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=sphere
	query.transform=Transform3D(Basis.IDENTITY,anchor)
	query.motion=motion
	query.margin=.035
	query.collision_mask=mask
	query.exclude=exclude
	var fraction:=space.cast_motion(query)
	var safe:=maxf(0.0,float(fraction[0])-.025/motion.length()) if fraction[0]<1 else 1.0
	# A ray also handles an anchor initially touching a concave mesh: cast_motion
	# intentionally ignores initial overlaps. Never let smoothing cross a slab.
	var ray:=PhysicsRayQueryParameters3D.create(anchor,anchor+motion*safe,mask,exclude)
	ray.hit_back_faces=true
	var hit:=space.intersect_ray(ray)
	if not hit.is_empty():safe=minf(safe,maxf(0.0,(anchor.distance_to(hit.position)-RADIUS-.04)/motion.length()))
	return anchor+motion*safe
