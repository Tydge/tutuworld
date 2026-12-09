extends SceneTree
## Capture a complete cycle from the shipped character rig inside the actual
## Riverside Theater. Usage: -- --stills /tmp/frames, or -- /tmp/frames.
const Score := preload("res://scripts/characters/dance_score.gd")
const Animals := preload("res://scripts/characters/animal_factory.gd")
const Outfit := preload("res://scripts/city/outfit.gd")
const Cast := [
	["bunny","peony_pin","apron_sage"], ["panda","indigo_wrap","field_jacket"],
	["cat_teacher","peony_pin","vest_rose"], ["bunny","peony_pin","field_jacket"],
	["cat_teacher","star_circlet","vest_sage"], ["panda","indigo_wrap","ferry_coat"]
]
var stage := Node3D.new()
var camera := Camera3D.new()
var screen := SubViewport.new()
var title: Label

func _initialize() -> void: call_deferred("record")

func lighting() -> void:
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode=Environment.BG_COLOR
	ambient.environment.background_color=Color("e2ceb0")
	ambient.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color=Color("fff3dd")
	ambient.environment.ambient_light_energy=.66
	stage.add_child(ambient)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-49,-24,0)
	sun.shadow_enabled=true
	sun.shadow_bias=.10
	sun.light_energy=1.1
	sun.light_color=Color("ffebcc")
	stage.add_child(sun)

func record() -> void:
	var args := OS.get_cmdline_user_args()
	var output := args[-1]
	screen.size=Vector2i(1280,720)
	screen.own_world_3d=true
	screen.msaa_3d=Viewport.MSAA_2X
	screen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(screen)
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	screen.add_child(stage)
	var island: Node3D=load("res://scenes/jade_map.scn").instantiate()
	var theatre: Node3D=island.get_node("Hall_stage")
	island.remove_child(theatre)
	island.free()
	stage.add_child(theatre)
	theatre.position=Vector3.ZERO
	theatre.set_process(false)
	for part in ["Exterior","Front","UpperFloor","HouseName","DistantShell"]:
		if theatre.has_node(part):theatre.get_node(part).hide()
	lighting()
	stage.add_child(camera)
	camera.current=true
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var labels := CanvasLayer.new()
	screen.add_child(labels)
	var strip := PanelContainer.new()
	strip.position=Vector2(32,615)
	var style := StyleBoxFlat.new()
	style.bg_color=Color("392a26ed")
	style.border_color=Color("d8a85b")
	style.border_width_left=4
	style.content_margin_left=19;style.content_margin_right=19
	style.content_margin_top=8;style.content_margin_bottom=9
	strip.add_theme_stylebox_override("panel",style)
	labels.add_child(strip)
	var texts := VBoxContainer.new()
	strip.add_child(texts)
	for row in [["玉京城  /  枕河戏楼",16],["",29]]:
		var label := Label.new()
		label.add_theme_font_override("font", load("res://assets/fonts/NotoSansSC.ttf"))
		label.add_theme_font_size_override("font_size", row[1])
		label.add_theme_color_override("font_color",Color("f4ce96") if row[1]==16 else Color("fff7e5"))
		label.text=row[0]
		texts.add_child(label)
		title=label
	RenderingServer.set_render_loop_enabled(false)
	for i in 5:await process_frame
	var index := 0
	for id: String in Score.Yujing.ARMS:
		if "--revised" in args and id not in [Score.L.SLEEVE,Score.L.PARASOL,Score.L.LION]:
			index+=1
			continue
		var folder := output.path_join(id)
		DirAccess.make_dir_recursive_absolute(folder)
		var actor := Animals.create(Cast[index][0])
		stage.add_child(actor)
		actor.set_physics_process(false)
		actor.network_replica=true
		actor.position=Vector3(1.85,.08,3.4)
		Outfit.apply(actor,{"head":Cast[index][1],"body":Cast[index][2]})
		var height := 1.74 if Cast[index][0]=="bunny" else 1.25
		var lens := CameraAttributesPractical.new()
		lens.dof_blur_far_enabled=true
		lens.dof_blur_far_distance=8.9
		lens.dof_blur_far_transition=2.8
		lens.dof_blur_amount=.13
		camera.attributes=lens
		camera.position=actor.position+Vector3(1.55 if id==Score.L.PIPA else -1.65,height+.82,7.7)
		camera.look_at(actor.position+Vector3(0,height-.10,0))
		var span := 4.8 if id in [Score.L.LION,Score.L.SLEEVE] else (4.32 if id==Score.L.PARASOL else (4.55 if Cast[index][0]=="bunny" else 3.84))
		camera.set_orthogonal(span,.05,100.)
		camera.reset_physics_interpolation()
		actor.reset_physics_interpolation()
		for warmup in 3:
			await process_frame
			RenderingServer.force_draw()
		title.text=Score.L.COURSES[id][0]
		actor.trigger_emote(id)
		var frames := roundi(30.*float(Score.DURATIONS[id]))
		for frame in frames:
			actor.animate_pose(1./60.)
			actor.animate_pose(1./60.)
			if args.has("--stills") and frame not in [5,roundi(frames*.22),roundi(frames*.40),roundi(frames*.64),roundi(frames*.83)]: continue
			await process_frame
			RenderingServer.force_draw()
			var picture := screen.get_texture().get_image()
			picture.save_jpg(folder.path_join("%04d.jpg"%frame),.95)
		actor.stop_emote()
		actor.free()
		index+=1
		print("RECORDED ",id," frames=",frames)
	screen.free()
	await process_frame
	quit()

