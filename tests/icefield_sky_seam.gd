extends SceneTree
## Run in a real window with --rendering-method gl_compatibility --script res://tests/icefield_sky_seam.gd.
## Compare the real mountain panorama with transparent sky at the same camera pose and cloud time.
## For original PNGs, set TUTU_QA_OUTPUT to a local directory and pass -- --photos.
const SIZE := Vector2i(1152, 720)
const MOUNTAIN_TOP_ELEVATION := .265
const SKY_SHADER := preload("res://assets/shaders/polar_sky.gdshader")
const PANORAMA := preload("res://assets/terrain/winter/distant_alpine_v1.png")
var viewport: SubViewport
var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The polar-sky comparison requires a rendered window.")
		quit(1)
		return
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	material.set_shader_parameter("mountain_panorama", PANORAMA)
	material.set_shader_parameter("zenith_color", Color("57a5ca"))
	material.set_shader_parameter("horizon_color", Color("badbe6"))
	material.set_shader_parameter("cloud_color", Color("f5faff"))
	material.set_shader_parameter("drift", 1.)
	var sky := Sky.new()
	sky.sky_material = material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	var background := WorldEnvironment.new()
	background.environment = environment
	viewport.add_child(background)
	camera = Camera3D.new()
	viewport.add_child(camera)
	camera.fov = 58.
	camera.position = Vector3(9, 4, 9)
	camera.look_at(Vector3(-18, 6, -28))
	var mountains := await photograph()
	var empty := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	empty.fill(Color.TRANSPARENT)
	material.set_shader_parameter("mountain_panorama", ImageTexture.create_from_image(empty))
	var open_sky := await photograph()
	var seam_pixels := 0
	var mountain_pixels := 0
	for x in range(16, SIZE.x - 16):
		var edge := projected_top(x)
		for y in range(edge - 5, edge + 6):
			if pixels_differ(mountains.get_pixel(x, y), open_sky.get_pixel(x, y)):
				seam_pixels += 1
		for y in range(edge + 18, SIZE.y >> 1, 4):
			if pixels_differ(mountains.get_pixel(x, y), open_sky.get_pixel(x, y)):
				mountain_pixels += 1
	print("POLAR_SKY_SEAM edge_pixels=", seam_pixels, " visible_mountain_samples=", mountain_pixels,
		" renderer=", RenderingServer.get_current_rendering_method())
	if OS.get_cmdline_user_args().has("--photos"):
		var dir := OS.get_environment("TUTU_QA_OUTPUT")
		if dir.is_empty():
			dir = OS.get_user_data_dir().path_join("sky-regression")
		DirAccess.make_dir_recursive_absolute(dir)
		mountains.save_png(dir.path_join("polar-mountains.png"))
		open_sky.save_png(dir.path_join("polar-open-sky.png"))
	viewport.queue_free()
	await process_frame
	quit(0 if seam_pixels <= 4 and mountain_pixels > 1000 else 1)

func photograph() -> Image:
	for frame in 7:
		await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func projected_top(x: int) -> int:
	var high := 0
	var low := SIZE.y >> 1
	while low - high > 1:
		var middle := (high + low) >> 1
		var ray := camera.project_ray_normal(Vector2(x + .5, middle + .5))
		if asin(ray.y) > MOUNTAIN_TOP_ELEVATION:
			high = middle
		else:
			low = middle
	return low

func pixels_differ(a: Color, b: Color) -> bool:
	return maxi(abs(a.r8 - b.r8), maxi(abs(a.g8 - b.g8), abs(a.b8 - b.b8))) > 1
