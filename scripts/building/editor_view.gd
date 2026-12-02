extends RefCounted
## Shared camera framing for parcel and public-garden construction.
static func frame(camera: Camera3D, pivot:Vector3, yaw:float, pitch:float, distance:float, top_down:bool, viewport_height:float, catalog_height:float=326.) -> void:
	var half_span:=distance*tan(deg_to_rad(camera.fov)*.5)
	if top_down:
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		camera.size=2.*half_span
		var center:=pivot+Vector3.BACK*camera.size*minf(.19,catalog_height*.5/viewport_height)
		camera.position=center+Vector3.UP*40.
		camera.look_at(center,Vector3.FORWARD)
		return
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(pivot)
	camera.look_at(pivot-camera.global_basis.y*half_span*minf(.38,catalog_height/viewport_height))
