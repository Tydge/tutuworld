extends SceneTree
## Measure still-camera stability at foreground geometry, then photograph the real live scene at native resolution.
const Sites = preload("res://scripts/spa/sites.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Routes = preload("res://scripts/services/map_routes.gd")
const Session = preload("res://scripts/services/session.gd")
const Evidence = preload("res://tests/test_support.gd")
var session: Node
var world: Node3D
var output: String
var failures: Array[String] = []
var rows := []
var seam_pixels := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--test"):
		quit(2)
		return
	output=Evidence.output_dir()
	root.size=Vector2i(2304,1440)
	session=Session.new()
	session.name="Session"
	root.add_child(session)
	session.create_character("汤庭摄影","panda","scarf_green")
	session.settings.background_throttle=false
	session.settings.render_quality="native"
	session.settings.sound=false
	Engine.max_fps=60
	for map_id: String in ["icefield","aegean","city","jade","valley"]:
		var c:=Sites.center(map_id)
		var entry:=Sites.outside(map_id)
		session.state().map_id=map_id
		session.state().player_position=[entry.x,entry.y,entry.z]
		session.set_testing_time(16,35)
		change_scene_to_file(Routes.scene(map_id))
		await scene_changed
		world=current_scene
		while world.preparing or not is_instance_valid(world.camera) or not world.navigation.ready_for_paths:await physics_frame
		if not is_instance_valid(world.get("spa")):
			failures.append("场地缺失 "+map_id)
			continue
		var spring: Dictionary=session.spa_site(map_id).elements[0]
		var front:=Sites.from_row(map_id,spring)*Catalog.approach(spring.kind)
		await test_camera(front,"pool/"+map_id)
		if map_id in ["icefield","aegean"]:
			await test_camera(entry,"bridge/"+map_id)
		await place(front)
		world.hud.toggle_photo()
		var promo:=Camera3D.new()
		world.add_child(promo)
		promo.current=true
		var toward_land:=Sites.shore_direction(map_id)
		var tangent:=toward_land.cross(Vector3.UP)
		await measure_paving(map_id, promo, c, toward_land)
		await photograph(promo,map_id+"-garden",c-toward_land*25.+tangent*19.+Vector3.UP*13.,c+toward_land*3.5+Vector3.UP*1.0,53.)
		if map_id in ["icefield","aegean"]:
			await photograph(promo,map_id+"-by-the-pool",front+Vector3(2.5,2.1,4.8),front+Vector3(-1.2,.65,-1.65),53.)
			session.set_testing_time(18,35)
			world.update_lighting()
			await photograph(promo,map_id+"-evening",c-toward_land*20.-tangent*18.+Vector3.UP*7.2,c+toward_land*2.5+Vector3.UP*1.5,57.)
		if map_id=="aegean":
			session.set_testing_time(17,15);world.update_lighting()
			await photograph(promo,"aegean-sunset-town",Vector3(-110.,31.,71.),Vector3(-14,22.,-10.),51.)
		if map_id in ["aegean","icefield"]:await photograph_completed_garden(map_id,promo)
		promo.queue_free()
		world.camera.current=true
		await process_frame
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
		await process_frame
	if is_instance_valid(session):session.queue_free()
	await process_frame
	await process_frame
	var json:=FileAccess.open(output.path_join("camera.json"),FileAccess.WRITE)
	if json:json.store_string(JSON.stringify({"measurements":rows,"seam_pixels":seam_pixels,"failures":failures},"  "))
	print("SPA_CAMERA_REVIEW_RESULT ","PASS" if failures.is_empty() else "FAIL"," scenes=",rows.size()," failures=",failures)
	quit(0 if failures.is_empty() else 1)

func test_camera(position_: Vector3, label_text: String) -> void:
	await place(position_)
	for angle in [Vector3(.30,.19,6.5),Vector3(2.7,.25,10.0),Vector3(4.2,.67,16.0)]:
		world.yaw=angle.x
		world.pitch=angle.y
		world.distance_=angle.z
		for i in 65:await process_frame
		var prior: Vector3=world.camera.position-world.bunny.get_global_transform_interpolated().origin
		var peak:=0.
		for i in 28:
			await process_frame
			var now: Vector3=world.camera.position-world.bunny.get_global_transform_interpolated().origin
			peak=maxf(peak,prior.distance_to(now))
			prior=now
		var measurement:={"venue":label_text,"yaw":angle.x,"pitch":angle.y,"desired_radius_m":angle.z,"measured_radius_m":prior.length(),"max_stationary_step_m":peak}
		rows.append(measurement)
		if peak>.015:failures.append("%s %.2f rad, camera jerk %.3f m"%[label_text,angle.x,peak])
		print("SPA_LENS ",JSON.stringify(measurement))

func place(at: Vector3) -> void:
	world.bunny.position=at+Vector3.UP*.06
	world.bunny.velocity=Vector3.ZERO
	world.bunny.reset_physics_interpolation()
	session.set_player_position(world.bunny.position)
	for i in 12:await physics_frame

## An orthographic dolly changes the depth-buffer values while leaving every stone
## in the same screen pixel. The return shot also measures ordinary lighting noise.
func measure_paving(map_id: String, camera: Camera3D, center: Vector3, land: Vector3) -> void:
	var tangent:=land.cross(Vector3.UP)
	camera.set_orthogonal(4.8,.09,180.)
	for seam:float in [20.4, Sites.PORCH_END]:
		var focus:=center+land*seam+tangent*.65
		var start:=focus+land*3.8+Vector3.UP*5.5
		camera.global_position=start
		camera.look_at(focus)
		camera.reset_physics_interpolation()
		var first:=await paving_crop(14)
		camera.global_position=start+(focus-start).normalized()*.075
		camera.reset_physics_interpolation()
		var moved:=await paving_crop(6)
		camera.global_position=start
		camera.reset_physics_interpolation()
		var returned:=await paving_crop(6)
		var changed:=0
		var control:=0
		var count:=first.get_width()*first.get_height()
		for y in first.get_height():
			for x in first.get_width():
				var reference:=first.get_pixel(x,y)
				if strong_change(reference,moved.get_pixel(x,y)):changed+=1
				if strong_change(reference,returned.get_pixel(x,y)):control+=1
		var row:={"map":map_id,"seam_metres":seam,"camera_travel_cm":7.5,"pixels":count,"strong_changes":changed,"return_changes":control}
		seam_pixels.append(row)
		print("SPA_RENDERED_SEAM ",JSON.stringify(row))
		if changed>count*.02 or control>count*.02:failures.append("实拍铺面接缝出现连续跳色 "+str(row))
	camera.set_perspective(53.,.05,4000.)

func paving_crop(frames: int) -> Image:
	for i in frames:await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	var size_:=Vector2i(160,52)
	return picture.get_region(Rect2i((picture.get_size()-size_)/2,size_))

func strong_change(a: Color, b: Color) -> bool:
	return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>.13

func photograph(camera: Camera3D, label_text: String, at: Vector3, subject: Vector3, field: float) -> void:
	camera.global_position=at
	camera.look_at(subject)
	camera.fov=field
	camera.reset_physics_interpolation()
	for i in 12:await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.save_png(output.path_join(label_text+".png"))!=OK:failures.append("绘图读回失败 "+label_text)

## A player-paid garden demonstrates what grows out of the seven-piece starter.
func photograph_completed_garden(map_id:String, camera:Camera3D) -> void:
	var c:=Sites.center(map_id)
	await place(Sites.outside(map_id))
	session.state().coins=10000
	var opened:Dictionary=await session.spa_request("spa_begin")
	if not opened.get("ok",false):failures.append("无法建造摄影用庭园 "+map_id);return
	var main_pool:="pool_marble" if map_id=="aegean" else "pool_rock"
	var items:Array=[
		["hero",main_pool,2.,2.,0,"soda" if map_id=="aegean" else "yuzu"],
		["western","pool_terrace",-11.,-7.,1,"herbal"], ["north","pool_lotus",3.,-9.,0,"sakura"],
		["sauna","sauna",13.,-12.,0], ["tea","tea",11.,-3.,3], ["fern","bamboo",14.,-.5,0],
		["foot","footbath",-10.,13.,0], ["entry_lamps","lanterns",3.,13.,0], ["machine","vending",12.5,5.5,3],
		["relax","lounger",12.,11.,3], ["maple","maple",-5.5,7.5,0], ["pine","pine",-4.5,-11.,0],
		["bamboo","bamboo",7.,-14.,0], ["moss","raked_gravel",-10.,5.,1], ["light","stone_lantern",7.5,6.5,0],
		["blossom","hydrangea",6.5,-2.5,0], ["blossom2","hydrangea",-2.5,-3.5,1], ["gardenlight","stone_lantern",-16.5,-2.5,0],
		["stone","spring_deer",-3.,1.,1], ["screen","screen",11.,-16.,0], ["blossom3","hydrangea",-9.,9.,0],
		["red","maple",-13.,0.,0], ["chime","wind_chime",-3.,-16.,0], ["smallpine","pine",15.5,14.5,0],
	]
	var elements:=[]
	for data:Array in items:
		var row:={"id":data[0],"kind":data[1],"x":data[2],"z":data[3],"rot":data[4]}
		if data.size()==6:row.water=data[5]
		elements.append(row)
	var result:Dictionary=await session.spa_request("spa_finish",{"lease":opened.lease,"revision":opened.revision,"elements":elements})
	if not result.get("ok",false):failures.append("摄影用庭园布置未通过: "+str(result));return
	while world.spa.models.size()<elements.size():await process_frame
	var center_:=c+Vector3(2,0,2)
	await place(center_)
	await world.spa.use("hero")
	if world.spa.local_use.get("id","")!="hero":failures.append("摄影庭园主池无法使用 "+map_id);return
	session.set_testing_time(15,45);world.update_lighting()
	var along:=Sites.shore_direction(map_id)
	var side:=along.cross(Vector3.UP)
	await photograph(camera,map_id+"-operating-garden",c-along*23.+side*16.+Vector3.UP*14.,c+along*2.+Vector3.UP*1.4,51.)
	var spot:=center_-along*6.6+side*5.4+Vector3.UP*4.1
	await photograph(camera,map_id+"-bathing-detail",spot,center_+along*.5+Vector3.UP*1.1,48.)
	session.set_testing_time(17,22);world.update_lighting()
	await photograph(camera,map_id+"-afternoon-spa",center_-along*12.-side*9.4+Vector3.UP*6.4,center_+along*.8+Vector3.UP*1.6,53.)
	await world.spa.leave()
