extends SceneTree
## Checks the driving surface and medal tops independently of the race simulation.
## The optional GPU pass follows the same painted points from 54 camera positions.
const Heat=preload("res://scripts/kart/heat.gd")
const Courses=preload("res://scripts/kart/courses.gd")
const Podium=preload("res://scripts/kart/podium.gd")
const Circuit=preload("res://scripts/kart/circuit_art.gd")
const Marks=preload("res://scripts/kart/tyre_marks.gd")

class StandHost extends Node:
	var model
	func driver_look(_id:String) -> Dictionary:
		return {"equipment":{},"designs":{}}

var failed:=0
var stage:=Node3D.new()

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool, description:String) -> void:
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",description)

func run() -> void:
	root.size=Vector2i(960,600)
	root.add_child(stage)
	var host:=StandHost.new()
	stage.add_child(host)
	for course in Courses.IDS:
		host.model=Heat.new(course)
		var track=host.model.track
		var podium:=Podium.new()
		stage.add_child(podium)
		podium.build(host)
		if course!="coast":
			check(podium.position.is_equal_approx(track.xyz(track.podium_center(),.3)),course+" awards stand is on its own ground")
		for place in Podium.PLACES:
			var surfaces:=0
			for part in podium.get_children():
				if part is MeshInstance3D and part.mesh is BoxMesh:
					var box:AABB=part.transform*part.mesh.get_aabb()
					if absf(box.end.y-place.y)<.0001 and box.position.x<place.x and box.end.x>place.x:
						surfaces+=1
			check(surfaces==1,course+" has a single top surface at height "+str(place.y))
		var road:=Circuit.new()
		road.track=track
		stage.add_child(road)
		road.add_child(road.lighting)
		road.lighting.build(course)
		road.add_road()
		check(is_equal_approx(road.lighting.road.get_shader_parameter("course_length"),track.length),course+" asphalt paint follows the driving distance")
		if course=="icefield":
			check(road.lighting.road.get_shader_parameter("ice_limits")==track.ICE_LIMITS and road.lighting.road.get_shader_parameter("ice_ramp_m")==track.ICE_RAMP_M,"Ice paint follows the physics boundaries")
		check_tyre_seams(track,course)
		road.free()
		if course=="coast" and DisplayServer.get_name()!="headless":
			await check_moving_samples(podium)
		podium.free()
	stage.free()
	print("KART_SURFACE_STABILITY_RESULT ", "PASS" if failed==0 else "FAIL", " failures=",failed)
	quit(0 if failed==0 else 1)

func check_tyre_seams(track:RefCounted, course:String) -> void:
	var marks:=Marks.new()
	stage.add_child(marks)
	marks.track=track
	var car:={"p":Vector2.ZERO,"heading":0.,"drifting":true,"out":false,"finished":-1.,"air":0.}
	for i in 3:
		var s:float=track.length*.4+float(i)*.9
		car.p=track.at_distance(s)
		car.heading=track.tangent_at(s).angle()
		marks.trace("driver",car)
	check(marks.multimesh.visible_instance_count==8,course+" has two joined triangles per tyre step")
	# The near-right and far-right vertex of adjoining strips must be exactly the same.
	if DisplayServer.get_name()!="headless":
		var before:=marks.multimesh.get_instance_transform(0)
		var after:=marks.multimesh.get_instance_transform(4)
		check((before*Vector3.BACK).is_equal_approx(after*Vector3.RIGHT),course+" skid segments share the same wheel edge")
	car.air=.5
	marks.trace("driver",car)
	check(marks.previous.is_empty(),course+" breaks the skid at takeoff")
	marks.free()

func check_moving_samples(podium:Node3D) -> void:
	var env:=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=.85
	var ambient:=WorldEnvironment.new()
	ambient.environment=env
	stage.add_child(ambient)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-50,18,0)
	sun.light_energy=.85
	stage.add_child(sun)
	var camera:=Camera3D.new()
	stage.add_child(camera)
	camera.current=true
	var samples:=PackedVector3Array()
	for place in Podium.PLACES:
		for ix in range(-5,6):
			for iz in range(1,6):
				samples.append(podium.to_global(place+Vector3(ix*.16,.0001,iz*.145)))
	var teal_samples:=0
	for frame in 54:
		camera.global_position=podium.to_global(Vector3(-1.8+float(frame)*.025,4.35,9.1))
		camera.look_at(podium.to_global(Vector3(0,.9,0)))
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		for point in samples:
			var uv:=camera.unproject_position(point)/root.get_visible_rect().size
			var color:=image.get_pixelv(Vector2i(uv*Vector2(image.get_size())))
			# All three metal tops are warm or neutral. The teal underframe is distinct.
			if color.g>color.r*1.10 and color.b>color.r*1.15:teal_samples+=1
	check(teal_samples==0,"Moving camera keeps 8,910 medal-top samples free of the teal body (%d contaminated)"%teal_samples)
	camera.free()
	sun.free()
	ambient.free()
