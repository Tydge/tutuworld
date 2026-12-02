extends SceneTree
## Bake the public spa catalog from the same geometry and camera used in the editor.
const Studio = preload("res://scripts/building/thumbnail_studio.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Models = preload("res://scripts/spa/models.gd")

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Spa thumbnails require a graphical Godot renderer.")
		quit(2)
		return
	var studio:=Studio.new()
	studio.model_provider=Models.make
	studio.use_baked_icons=false
	root.add_child(studio)
	var images:={}
	for id:String in Catalog.ITEMS:
		if Catalog.ITEMS[id].group=="service":continue
		studio.request(id)
		while studio.busy or not studio.pending.is_empty():
			await RenderingServer.frame_post_draw
		if not studio.cache.has(id):
			push_error("The renderer returned no image for "+id)
			quit(1)
			return
		images[id]=studio.cache[id].get_image().save_png_to_buffer()
	var pack:=Resource.new()
	pack.set_meta("images",images)
	var result:=ResourceSaver.save(pack,"res://assets/ui/spa_icons.res")
	print("BAKED_SPA_ICONS count=",images.size()," result=",result)
	studio.free()
	quit(0 if result==OK else 1)
