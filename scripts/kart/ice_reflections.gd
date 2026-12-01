extends Node
## Both ice surfaces sample one mirrored world view. Only native scenery and
## visible kart geometry participate, so a capture cannot sample itself.
const REFLECTED_LAYER:=1<<18
const LAKE_LEVEL:=.44
var race:Node
var capture:=SubViewport.new()
var mirror:=Camera3D.new()
var materials:Array[ShaderMaterial]=[]
var captured:=false
var registered:Dictionary={}
var age:=0.
var ice_bounds:Array[Vector4]=[]

func setup(owner_race:Node) -> void:
	race=owner_race
	var art:Node=race.circuit
	var region:Node=art.lighting.region
	materials=[region.daylight_materials[0],art.lighting.road]
	# Bound the two reflective surfaces conservatively. A near camera looking
	# away from both no longer submits a second full-resolution 3D view.
	ice_bounds.append(Vector4(66.,LAKE_LEVEL,-6.,48.))
	var track=race.model.track
	var first:float=track.length*track.ice_limits.x
	var span:float=track.length*(track.ice_limits.y-track.ice_limits.x)
	var sections:=ceili(span/12.)
	for i in sections:
		var station:=first+span*(i+.5)/sections
		var center:Vector3=track.xyz(track.at_distance(station))
		ice_bounds.append(Vector4(center.x,center.y,center.z,15.))
	process_priority=38
	capture.name="IceMirror"
	capture.world_3d=race.get_world_3d()
	capture.gui_disable_input=true
	capture.msaa_3d=race.get_viewport().msaa_3d
	capture.positional_shadow_atlas_size=0
	capture.mesh_lod_threshold=4.
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(capture)
	mirror.cull_mask=REFLECTED_LAYER
	mirror.near=.2
	mirror.far=240.
	mirror.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	capture.add_child(mirror)
	mirror.current=true
	for mesh in region.get_children():
		if mesh is MultiMeshInstance3D or mesh.name=="RegionalGround":mesh.layers|=REFLECTED_LAYER
	for mat in materials:
		mat.set_shader_parameter("reflection_texture",capture.get_texture())
		mat.set_shader_parameter("skip_clear_ice_cells",true)

func _process(dt:float) -> void:
	if not race.initialized:return
	for id in race.views:
		var kart:Node3D=race.views[id]
		if registered.get(id,0)==kart.get_instance_id():continue
		registered[id]=kart.get_instance_id()
		for mesh in kart.find_children("*","GeometryInstance3D",true,false):
			if (mesh is MeshInstance3D or mesh is MultiMeshInstance3D) and mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:mesh.layers|=REFLECTED_LAYER
	var cam:Camera3D=race.camera
	var pos:=cam.global_position
	age+=dt
	# Reprojection between captures keeps the bank silhouettes anchored to the
	# ice. Only nearby moving cars need a higher sampling cadence.
	var near_bay:=Vector2(pos.x-66.,(pos.z+6.)*.76).length()<76.
	if age < (1./30. if near_bay else 1./8.):return
	if not ice_in_view(cam):return
	age=0.
	var original:=cam.global_basis
	var forward:Vector3=-original.z
	forward.y=-forward.y
	var up:Vector3=-original.y
	up.y=-up.y
	var plane:=LAKE_LEVEL
	mirror.global_position=Vector3(pos.x,2.*plane-pos.y,pos.z)
	mirror.look_at(mirror.global_position+forward,up)
	mirror.fov=cam.fov
	var dims:=race.get_viewport().get_visible_rect().size
	# Match the star shader's pixel footprint to the main view. Nearby ice needs
	# fine silhouettes as well as fine stars, while distant ice reuses the last capture.
	var limit:=1920 if race.session.settings.get("render_quality","balanced")=="native" else 1280
	var width:=mini(roundi(race.get_viewport().size.x*race.get_viewport().scaling_3d_scale),limit)
	var size_:=Vector2i(width,maxi(100,roundi(width*dims.y/maxf(dims.x,1.))))
	if capture.size!=size_:capture.size=size_
	var projection:=mirror.get_camera_projection()*Projection(mirror.global_transform.affine_inverse())
	for mat in materials:
		mat.set_shader_parameter("reflection_matrix",projection)
		mat.set_shader_parameter("reflection_ready",captured)
	capture.render_target_update_mode=SubViewport.UPDATE_ONCE
	captured=true

func ice_in_view(cam:Camera3D) -> bool:
	var planes:=cam.get_frustum()
	for sphere in ice_bounds:
		var center:=Vector3(sphere.x,sphere.y,sphere.z)
		var visible:=true
		for plane in planes:
			if plane.distance_to(center)>sphere.w:
				visible=false
				break
		if visible:return true
	return false

func _exit_tree() -> void:
	for mat in materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("reflection_ready",false)
			mat.set_shader_parameter("reflection_texture",null)

