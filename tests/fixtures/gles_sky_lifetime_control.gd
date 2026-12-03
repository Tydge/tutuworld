extends SceneTree
## Standalone engine control. Run only in a disposable empty GLES project.
var stage:Node3D
func _initialize()->void:run.call_deferred()
func run()->void:
	stage=Node3D.new();root.add_child(stage)
	var cam:=Camera3D.new();stage.add_child(cam);cam.current=true
	var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_SKY
	env.environment.sky=make_sky();stage.add_child(env);await drain()
	for op:String in ["drawn_then_free","new_free_before_draw","cloned_free_before_draw","resize_then_free"]:
		for i in 5:
			var sky:=make_sky()
			if op=="new_free_before_draw":sky=null
			elif op=="cloned_free_before_draw":
				var copy:Sky=sky.duplicate(true);sky=null;copy=null
			else:
				var src:Sky=env.environment.sky;env.environment.sky=sky;await drain();env.environment.sky=src
				if op=="resize_then_free":sky.radiance_size=Sky.RADIANCE_SIZE_128
				sky=null
			await drain();print("SKY_LIFE ",op," ",i," ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))
	stage.queue_free();await drain();print("SKY_LIFE_DONE");quit()
func make_sky()->Sky:
	var s:=Sky.new();s.radiance_size=Sky.RADIANCE_SIZE_64;s.sky_material=ProceduralSkyMaterial.new();return s
func drain()->void:
	for i in 4:await RenderingServer.frame_post_draw
