extends SceneTree
## Render the default architecture cards through the same studio as custom finishes.
const Studio = preload("res://scripts/building/thumbnail_studio.gd")
const Catalog = preload("res://scripts/building/catalog.gd")
const Structures = preload("res://scripts/building/structure_catalog.gd")
const Templates = preload("res://scripts/building/templates.gd")

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Structure icons need a rendering device. Run this tool with a graphical Godot driver.")
		quit(2)
		return
	var studio := Studio.new()
	studio.use_baked_icons=false
	root.add_child(studio)
	var keys: Array = ["room","floor","wall","window","door","roof","stairs","railing"]
	keys.append_array(Structures.FINISH_TOOLS.keys())
	for id: String in Catalog.OBJECTS:
		if Catalog.OBJECTS[id].category=="结构" and not Catalog.is_house_plan(id):keys.append(id)
	for id: String in Templates.SAMPLE_NAMES:
		if id.begins_with("aegean_"):keys.append("template:"+id)

	var images := {}
	for id: String in keys:
		studio.request(id)
		while not studio.pending.is_empty() or studio.busy:
			await RenderingServer.frame_post_draw
		if not studio.cache.has(id):
			push_error("Could not render building card "+id)
			quit(1)
			return
		images[id]=studio.cache[id].get_image().save_png_to_buffer()
	var pack := Resource.new()
	pack.set_meta("images",images)
	var result := ResourceSaver.save(pack,Studio.STRUCTURE_ICONS)
	print("BAKED_STRUCTURE_ICONS count=",images.size()," result=",result)
	studio.free()
	quit(0 if result==OK else 1)
