extends RefCounted
## Return through the title's normal save/character buttons, keeping only weak references to the previous garden.
const Evidence = preload("res://tests/test_support.gd")

func census(tree: SceneTree) -> Dictionary:
	var textures := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	return {
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": tree.get_node_count(), "orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"engine_reported_texture_bytes": textures, "texture_counter_valid": textures >= 0,
		"buffer_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	}

func run(qa: SceneTree) -> void:
	var titles: Array[Dictionary] = []
	var gardens: Array[Dictionary] = []
	var revision: int = qa.session.spa_site(qa.map_id).revision
	var actor_id: String = qa.session.active_character_id
	var isolated_save := Evidence.output_dir().path_join("garden-character.json")
	qa.session.save_path = isolated_save
	for visit in 3:
		var owned: Array[WeakRef] = [weakref(qa.game), weakref(qa.game.bunny)]
		for item: Node3D in qa.game.spa.models.values():owned.append(weakref(item))
		for neighbor: CharacterBody3D in qa.game.npcs:owned.append(weakref(neighbor))
		qa.session.test_mode = false
		var saved: bool = qa.session.save_game()
		qa.session.test_mode = true
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(isolated_save)) if saved else null
		if not qa.check(stored is Dictionary and stored.get("active_character") == actor_id and stored.world.spa_sites[qa.map_id].elements.size() == 180, "该角色及全园180件实物已写入独立验收存档"):
			return
		qa.game.return_to_title()
		await qa.scene_changed
		var until := Time.get_ticks_msec() + 45000
		while (not qa.current_scene or not qa.current_scene.get("characters_ready")) and Time.get_ticks_msec() < until:
			await qa.process_frame
		var title: Node3D = qa.current_scene
		if not qa.check(title != null and title.get("characters_ready"), "满额庭院能真实返回已有角色的标题界面 " + str(visit + 1)):
			return
		for frame in 65:await RenderingServer.frame_post_draw
		var result := census(qa)
		result.resident_or_model_nodes_still_alive = owned.filter(func(ref: WeakRef): return ref.get_ref() != null).size()
		result.watched_previous_world_nodes = owned.size()
		titles.append(result)
		qa.check(result.resident_or_model_nodes_still_alive == 0, "离岛后上一座满园的地图、原居民、玩家和180件物品均已释放")
		title.start_button.pressed.emit()
		var menu: Control = title.character_menu
		if not qa.check(menu.visible and menu.mode == "choose" and not menu.primary.disabled, "标题的正常选角界面能继续使用同一角色"):
			return
		menu.primary.pressed.emit()
		await qa.scene_changed
		qa.game = qa.current_scene
		until = Time.get_ticks_msec() + 45000
		while is_instance_valid(qa.game) and (qa.game.preparing or not qa.game.get("spa") or qa.game.spa.models.size() < 180) and Time.get_ticks_msec() < until:
			await qa.process_frame
		if not qa.check(qa.game.map_id == qa.map_id and qa.game.spa.models.size() == 180 and qa.session.active_character_id == actor_id and qa.session.spa_site(qa.map_id).revision == revision, "同一选角重进，仍是自己建好的180件庭院和原修订"):
			return
		for frame in 65:await RenderingServer.frame_post_draw
		gardens.append(census(qa))
	var growing := []
	for key: String in ["orphan_nodes","resources","nodes"]:
		if titles[0][key] < titles[1][key] and titles[1][key] < titles[2][key]:
			growing.append(key)
	if titles.all(func(d:Dictionary):return d.texture_counter_valid):
		if titles[0].engine_reported_texture_bytes < titles[1].engine_reported_texture_bytes and titles[1].engine_reported_texture_bytes < titles[2].engine_reported_texture_bytes:
			growing.append("engine_reported_texture_bytes")
	var result := {"title_after_leaving":titles,"fully_reloaded_gardens":gardens,"steadily_growing_title_metrics":growing}
	print("SPA_FULL_GARDEN_LIFETIME ",JSON.stringify(result))
	qa.check(growing.is_empty(),"三次从满额庭院回到同一标题画面，可用的孤立节点、资源、节点及有效纹理计数没有连续增长")
	var file := FileAccess.open(Evidence.output_dir().path_join("full-garden-lifetime.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(result,"  "))
