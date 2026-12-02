extends SceneTree
## Draw each actual catalog model on the same stage. Water samples all use the same pool.
const Catalog = preload("res://scripts/spa/catalog.gd")
const Models = preload("res://scripts/spa/models.gd")
const Evidence = preload("res://tests/test_support.gd")
const TILE := Vector2i(360, 248)
const COLUMNS := 4

var studio := SubViewport.new()
var camera := Camera3D.new()
var title := Label.new()
var stage := Node3D.new()
var failures: Array[String] = []
var output: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The spa catalog review requires a GPU viewport.")
		quit(2)
		return
	output = Evidence.output_dir()
	root.size = TILE
	studio.size = TILE
	studio.own_world_3d = true
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	studio.add_child(stage)
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("d3dfde")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff4df")
	environment.ambient_light_energy = .90
	var sky := WorldEnvironment.new()
	sky.environment = environment
	stage.add_child(sky)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -32, 0)
	light.light_energy = 1.05
	light.shadow_enabled = true
	stage.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(120, 120)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a4b6b0")
	ground.material = material
	floor_mesh.mesh = ground
	floor_mesh.position.y = -.025
	stage.add_child(floor_mesh)
	studio.add_child(title)
	title.position = Vector2(8,210)
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_constant_override("outline_size", 4)
	title.add_theme_color_override("font_outline_color", Color("1b302d"))
	var groups := {"pool":[],"water":Catalog.WATERS.keys(),"facility":[],"decor":[]}
	for id: String in Catalog.ITEMS:
		var group: String = Catalog.ITEMS[id].group
		if groups.has(group):
			groups[group].append(id)
	for category: String in groups:
		var minimum := 8 if category in ["pool", "water"] else 12
		if groups[category].size() < minimum:
			failures.append("%s has fewer than %d entries" % [category,minimum])
		if not groups[category].is_empty():
			await render_page(category, groups[category])
	print("SPA_CATALOG_REVIEW_RESULT ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)

func render_page(category: String, ids: Array) -> void:
	var atlas := Image.create(TILE.x*COLUMNS, TILE.y*ceili(float(ids.size())/COLUMNS), false, Image.FORMAT_RGBA8)
	var signatures := {}
	for index in ids.size():
		var id: String = ids[index]
		var model: Node3D = Models.make("pool_cedar",id) if category == "water" else Models.make(id,"clear")
		stage.add_child(model)
		var bounds := model_bounds(model)
		if bounds.size.length_squared() < .01:
			failures.append("Missing renderable geometry: "+id)
		var target := bounds.get_center()
		var direction := Vector3(.9,.88,1.28).normalized()
		camera.position = target + direction * 24.
		camera.look_at(target,Vector3.UP)
		camera.size = maxf(1.3,maxf(bounds.size.y+maxf(bounds.size.x,bounds.size.z)*.68, maxf(bounds.size.x,bounds.size.z)*.93)) * 1.22
		title.hide()
		for draw in 5:
			await RenderingServer.frame_post_draw
		var sample := studio.get_texture().get_image()
		if sample == null or sample.is_empty():
			failures.append("Unable to read GPU image for "+id)
			model.free()
			continue
		sample.resize(64,48, Image.INTERPOLATE_BILINEAR)
		var signature := sample.get_data().hex_encode().sha256_text()
		if signatures.has(signature):
			failures.append("Identical unlabeled catalog images: %s / %s" % [id,signatures[signature]])
		signatures[signature] = id
		var row = Catalog.WATERS[id] if category == "water" else Catalog.ITEMS[id]
		title.text = str(row.get("name",id)) if row is Dictionary else str(id)
		title.show()
		await RenderingServer.frame_post_draw
		var tile := studio.get_texture().get_image()
		tile.convert(Image.FORMAT_RGBA8)
		atlas.blit_rect(tile,Rect2i(Vector2i.ZERO,TILE),Vector2i(index%COLUMNS*TILE.x,floori(float(index)/COLUMNS)*TILE.y))
		model.free()
	if atlas.save_png(output.path_join(category+".png")) != OK:
		failures.append("Could not save "+category)
	print("SPA_CATALOG_GALLERY ",category," rendered=",ids.size()," distinct=",signatures.size())

func model_bounds(model: Node3D) -> AABB:
	var bounds := AABB()
	for instance: GeometryInstance3D in model.find_children("*","GeometryInstance3D",true,false):
		if not (instance is MeshInstance3D or instance is MultiMeshInstance3D) or not instance.is_visible_in_tree():
			continue
		var local: AABB = (model.global_transform.affine_inverse()*instance.global_transform) * instance.get_aabb()
		if local.size == Vector3.ZERO:
			continue
		bounds = local if bounds.size == Vector3.ZERO else bounds.merge(local)
	return bounds
