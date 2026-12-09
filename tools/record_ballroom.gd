extends SceneTree
const G = preload("res://scripts/geometry.gd")
const Animals = preload("res://scripts/characters/animal_factory.gd")
const Motions = preload("res://scripts/characters/emote_motion.gd")
const Outfit = preload("res://scripts/city/outfit.gd")
var cast: Array[CharacterBody3D] = []
var title: Label
var nameplates: Array[Label] = []
var camera: Camera3D

func _initialize() -> void:
	call_deferred("run")

func label(layer: CanvasLayer, value: String, position: Vector2, size: Vector2, fontsize: int) -> Label:
	var result := Label.new()
	result.text = value
	result.position = position
	result.size = size
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_override("font", load("res://assets/fonts/NotoSansSC.ttf"))
	result.add_theme_font_size_override("font_size", fontsize)
	result.add_theme_color_override("font_color", Color("395a50"))
	layer.add_child(result)
	return result

func stage() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_2X
	var scene := Node3D.new()
	root.add_child(scene)
	var lights := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("d9eee5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fdf2e5")
	env.ambient_light_energy = .46
	lights.environment = env
	scene.add_child(lights)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, -28, 0)
	sun.light_color = Color("fff2de")
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	sun.shadow_bias = .1
	sun.shadow_normal_bias = .65
	scene.add_child(sun)
	G.box(scene,Vector3(0,-.20,0),Vector3(200,.35,200),G.mat("afc8bc"))
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.20 if OS.get_cmdline_user_args().has("--dance") else 5.65
	scene.add_child(camera)
	camera.position = Vector3(0,4.3,12)
	camera.look_at(Vector3(0,1.48,-.27))
	camera.current = true
	var floor_line := G.mat("96b8ab")
	for x in range(-7,8):
		G.box(scene,Vector3(x,-.025,0),Vector3(.012,.003,12.),floor_line)
	for z in range(-6,7):
		G.box(scene,Vector3(0,-.025,z),Vector3(14.,.003,.012),floor_line)
	var labels := CanvasLayer.new()
	scene.add_child(labels)
	title = label(labels,"",Vector2(0,20),Vector2(1280,55),29)
	for i in range(3):
		var species: String = Animals.Catalog.ids()[i]
		var creature := Animals.create(species)
		creature.position = Vector3((i-1)*3.02,0,0)
		scene.add_child(creature)
		creature.set_physics_process(false)
		creature.network_replica = true
		Outfit.apply(creature,[{"head":"bow_rose"},{"neck":"bell_red"},{"body":"vest_sage"}][i])
		cast.append(creature)
		nameplates.append(label(labels,Animals.Catalog.display_name(species),Vector2.ZERO,Vector2(160,32),21))

func run() -> void:
	stage()
	var output := OS.get_cmdline_user_args()[-1]
	DirAccess.make_dir_recursive_absolute(output)
	RenderingServer.set_render_loop_enabled(false)
	for i in range(8):
		await process_frame
	title.position.x = 0
	title.size.x = root.get_visible_rect().size.x
	for i in range(cast.size()):
		var projected := camera.unproject_position(cast[i].global_position)
		nameplates[i].position = Vector2(projected.x-80.,root.get_visible_rect().size.y*.90)
	var dancing := OS.get_cmdline_user_args().has("--dance")
	var ids: Array = Motions.BALLROOM_KEYS.values() if dancing else Motions.ENCORES
	var titles: Array = ["J    国标拉丁 · 恰恰", "K    桑巴", "L    维也纳华尔兹"] if dancing else Motions.ENCORE_NAMES
	var frame_number := 0
	for index in ids.size():
		var id: String = ids[index]
		title.text = titles[index] if dancing else "Shift + %d     %s" % [(index+1)%10,titles[index]]
		for creature in cast:
			creature.trigger_emote(id)
		var frames := roundi(30.*float(Motions.Score.DURATIONS[id])) if dancing else 72
		for i in frames:
			for creature in cast:
				creature.animate_pose(1./60.)
				creature.animate_pose(1./60.)
			await process_frame
			RenderingServer.force_draw()
			var img := root.get_texture().get_image()
			if img.get_width()>1280:
				img.resize(1280,roundi(1280.*img.get_height()/img.get_width()),Image.INTERPOLATE_LANCZOS)
			img.save_jpg(output.path_join("%05d.jpg"%frame_number),.92)
			frame_number+=1
		for creature in cast:
			creature.stop_emote()
			for i in 40:
				creature.animate_pose(1./60.)
	print("BALLROOM_PREVIEW frames=",frame_number)
	quit()
