extends SceneTree
## Isolated save, normal room collision, keyboard input and live lesson buttons.
const Session = preload("res://scripts/services/session.gd")
const Lessons = preload("res://scripts/jade/dance_lessons.gd")
const Routes = preload("res://scripts/services/map_routes.gd")
const Evidence = preload("res://tests/test_support.gd")
var session: Node
var game: Node
var failures: Array[String] = []
var checks := 0
var output: String
var han := RegEx.new()

func _initialize() -> void: run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok: failures.append(what)
	print("PASS " if ok else "FAIL ", what)
	return ok

func settle(frames := 5) -> void:
	for i in frames: await process_frame

func key(code: Key, hold := 1) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for i in (hold if pressed else 1):await physics_frame
	await settle(3)

func click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position=point;motion.global_position=point
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.position=point;event.global_position=point;event.pressed=down
		root.push_input(event,true)
		await process_frame
	await settle()

func wheel_down(area: ScrollContainer) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	wheel.position=area.get_global_rect().get_center()
	wheel.global_position=wheel.position
	for pressed in [true,false]:
		wheel.pressed=pressed
		root.push_input(wheel,true)
	await settle()

func capture(name_: String) -> void:
	await settle()
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg(output.path_join(name_+".jpg"),.90)

func scroll() -> ScrollContainer:
	return game.hud.content.find_children("*","ScrollContainer",true,false)[0]

func button_at(i: int) -> Button:
	var area := scroll()
	var button: Button=area.find_children("*","Button",true,false)[i]
	area.ensure_control_visible(button)
	await settle()
	return button

func panel_layout(label: String) -> void:
	var modal: Control = game.hud.modal
	check(root.get_visible_rect().encloses(modal.get_global_rect()),label+" panel fits "+str(modal.get_global_rect())+" in "+str(root.get_visible_rect()))
	for node in modal.find_children("*","Label",true,false):
		var text_: String=node.atr(node.text)
		if session.settings.language=="en":check(han.search(text_)==null,label+" localized: "+text_)
	var area := scroll()
	var rows := area.find_children("*","Button",true,false)
	check(rows.size()==6,label+" six course actions")
	if game.hud.mode=="dance_school" and root.size.x==480:
		check(area.get_global_rect().encloses(rows[0].get_global_rect()),label+" first purchase button is visible immediately")
	for button: Button in rows:
		area.ensure_control_visible(button)
		await settle(2)
		check(area.get_global_rect().encloses(button.get_global_rect()),label+" reaches "+button.atr(button.text))
		for text_: Label in button.get_parent().find_children("*","Label",true,false):
			check(text_.get_global_rect().end.x <= button.get_global_rect().position.x+1,label+" text clears action: "+text_.atr(text_.text))
	area.scroll_vertical=0
	await settle(2)

func capture_revised_lessons(locale: String) -> void:
	for index in [4,5]:
		var button:=await button_at(index)
		var row: Control=button.get_parent()
		var course: Array=Lessons.COURSES[Lessons.COURSES.keys()[index]]
		var title: Label=row.find_children("*","Label",true,false)[0]
		var description: Label=row.find_children("*","Label",true,false)[1]
		scroll().scroll_vertical+=roundi(title.global_position.y-scroll().global_position.y)-10
		await settle(2)
		check(title.atr(title.text)==session.atr(course[0]) and description.atr(description.text)==session.atr(course[2]),locale+" displays the replacement lesson title and choreography")
		await capture(locale+"-"+str(index)+"-480")
	scroll().scroll_vertical=0
	await settle(2)

func finish() -> void:
	var report:=FileAccess.open(output.path_join("dance-lessons.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"engine":Engine.get_version_info().string}, "  "))
	report.close()
	if is_instance_valid(game):
		game.navigation.stop_for_departure()
		game.queue_free();await settle()
	if is_instance_valid(session):
		session.queue_free();await settle()
	print("YUJING_DANCE_LESSONS_RESULT checks=",checks," failures=",failures)
	quit(1 if not failures.is_empty() else 0)

func walk_to(post: Vector3) -> void:
	var actor: CharacterBody3D = game.bunny
	actor.network_controlled=true
	for step in 180:
		var delta:=post-actor.position
		delta.y=0
		if delta.length()<.20:break
		actor.network_direction=delta.normalized()
		await physics_frame
	actor.network_direction=Vector3.ZERO;actor.network_controlled=false
	await settle(8)

func test_previous_repertoire(character: String) -> void:
	# Write a genuine schema-3 character record using the two build-35 IDs.
	var old: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(session.save_path))
	var record: Dictionary=old.characters[character]
	var wallet: int=record.coins
	var path:=output.path_join("previous-dance-save.json")
	for pair in [["jade_peacock",Lessons.PARASOL],["jade_fish_lantern",Lessons.LION]]:
		record.learned_dances=[Lessons.SLEEVE,pair[0]]
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(old));file.close()
		var migrated:=Session.new();migrated.save_path=path;migrated.load_save()
		check(migrated.state().learned_dances==[Lessons.SLEEVE,pair[1]],"Build 35 character inherits exactly its purchased replacement: "+pair[0])
		check(migrated.state().coins==wallet,"Reading a legacy lesson preserves the wallet")
		check(migrated.save_game(),"Save migrated character")
		var reopened:=Session.new();reopened.save_path=path;reopened.load_save()
		check(reopened.state().learned_dances==[Lessons.SLEEVE,pair[1]] and reopened.state().coins==wallet,"Migrated lesson survives another save and reload")
		reopened.free();migrated.free()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	output=Evidence.output_dir()
	han.compile("[\\x{3400}-\\x{9fff}]")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	session=Session.new();session.name="Session";root.add_child(session)
	session.settings.reduce_motion=true;session.settings.background_throttle=false;session.settings.sound=false
	session.save_path=output.path_join("qa-save.json")
	var who: Dictionary=session.create_character("绒球验课","bunny","scarf_red")
	check(who.ok,"Create isolated character")
	session.state().erase("learned_dances")
	check(session.restore_state(session.snapshot()).state.learned_dances==[],"An older save starts with an empty repertoire")
	var before: int=session.state().coins
	check(not session.dispatch("learn_dance",{"dance":Lessons.DRUM}).ok and session.state().coins==before,"No lessons away from teacher")
	session.state().player_position=Routes.arrival("city")
	check(session.dispatch("travel",{"destination":"jade"}).ok,"Buy a real ferry ticket to Yujing")
	session.state().time=1850
	game=load(Routes.scene("jade")).instantiate();root.add_child(game);current_scene=game
	while game.preparing:await process_frame
	var hall: Node3D=game.scenery.get_node("Hall_stage")
	var post: Vector3=game.targets[Lessons.TEACHER].node.global_position
	check(hall.contains_position(post),"Teacher stands inside Riverside Theater")
	game.bunny.position=hall.to_global(Vector3(-1.4,.2,6.15))
	game.bunny.velocity=Vector3.ZERO;game.bunny.reset_physics_interpolation()
	await settle(8)
	check(not hall.contains_position(game.bunny.position),"Begin outside the theater threshold")
	await walk_to(post+Vector3(1.42,0,.46))
	game.update_target()
	if not check(game.current_target==Lessons.TEACHER,"Walk through the theater doorway to Lingyin, selected="+game.current_target):
		await finish();return
	await capture("teacher")
	for id: String in Lessons.COURSES:
		game.handle_emote(id)
		check(game.bunny.emote.is_empty() and game.hud.toast_label.text==Lessons.LOCKED,"Untrained character cannot perform "+id)
	await key(KEY_Y)
	if not check(game.hud.mode=="dance_book","Y opens player repertoire"):await finish();return
	check(scroll().find_children("*","Button",true,false).all(func(b):return b.disabled),"All six new dances locked in the book")
	game.hud.toast.hide()
	await capture("zh-book-locked")
	root.size=Vector2i(480,320);await settle(6)
	await panel_layout("Chinese locked book 480x320")
	root.size=Vector2i(1280,800);await settle(6)
	await key(KEY_ESCAPE)
	await key(KEY_E)
	if not check(game.hud.mode=="dance_school","E opens the teacher's lesson list"):await finish();return
	await panel_layout("Chinese")
	await capture("zh-lessons")
	root.size=Vector2i(480,320);await settle(6)
	await panel_layout("Chinese lessons 480x320")
	await capture("zh-lessons-480")
	await capture_revised_lessons("zh")
	await key(KEY_ESCAPE)
	root.size=Vector2i(640,480)
	session.settings.language="en";session.apply_language()
	await settle()
	game.update_target()
	check(game.hud.prompt.atr(game.hud.prompt.text)=="E   Take a lesson with Lingyin","English interaction prompt translates the teacher’s name")
	await key(KEY_E)
	await panel_layout("English 640x480")
	await capture("en-lessons-640")
	await wheel_down(scroll())
	check(scroll().scroll_vertical>0,"The mouse wheel scrolls the lesson list")
	scroll().scroll_vertical=roundi(scroll().get_v_scroll_bar().max_value)
	await capture("en-lessons-640-bottom")
	root.size=Vector2i(480,320)
	await settle(8)
	check(root.get_visible_rect().encloses(game.hud.modal.get_global_rect()),"Open menu follows a live resize to 480x320")
	await key(KEY_ESCAPE)
	await key(KEY_E)
	await panel_layout("English 480x320")
	await capture("en-lessons-480")
	await capture_revised_lessons("en")
	var balance: int=session.state().coins
	session.state().coins=2
	game.hud.rebuild();await settle()
	check(scroll().find_children("*","Button",true,false).all(func(b):return b.disabled),"Insufficient balance disables every course")
	check(not session.dispatch("learn_dance",{"dance":Lessons.DRUM}).ok and session.state().coins==2,"Rejected lesson leaves wallet unchanged")
	session.state().coins=balance
	session.test_mode=false
	game.hud.rebuild();await settle()
	var index:=0
	for id: String in Lessons.COURSES:
		var fee: int=Lessons.COURSES[id][1]
		var button:=await button_at(index)
		check(not button.disabled and button.atr(button.text).contains(str(fee)),"Can select "+id+" at advertised price "+str(fee))
		await click(button)
		balance-=fee
		if not check(session.state().coins==balance and Lessons.may_perform(session.state(),id),"Purchase charges exactly once for "+id):
			await finish();return
		check(not session.dispatch("learn_dance",{"dance":id}).ok and session.state().coins==balance,"Repeated purchase is free of side effects: "+id)
		index+=1
	await key(KEY_ESCAPE)
	root.size=Vector2i(1280,800)
	await settle()
	await key(KEY_Y)
	await panel_layout("English learned")
	game.hud.toast.hide()
	await capture("en-book-learned")
	root.size=Vector2i(480,320);await settle(6)
	await panel_layout("English learned book 480x320")
	root.size=Vector2i(1280,800);await settle(6)
	await key(KEY_ESCAPE)
	for i in Lessons.COURSES.size():
		var id: String=Lessons.COURSES.keys()[i]
		await key(KEY_Y)
		await click(await button_at(i))
		check(game.bunny.emote==id and game.bunny.dance_rig!=null,"Learned repertoire action performs "+id)
		check(session.background_music.dance_id==id and session.background_music.dance_voice.playing,"Matching accompaniment plays for "+id)
		await key(KEY_SPACE if i%2 else KEY_D,5)
		check(game.bunny.emote.is_empty() and game.bunny.dance_rig==null and session.background_music.dance_id=="","Walking or jumping ends movement and its accompaniment: "+id)
		for frame in 60:
			if game.bunny.can_emote():break
			await physics_frame
	game.hud.open_panel("settings");await settle()
	var control_text: Array=game.hud.content.find_children("*","Label",true,false).filter(func(n):return n.text.contains("Y 舞谱"))
	check(control_text.size()==1 and control_text[0].atr(control_text[0].text).contains("Y Dance Book"),"English settings include the dance-book shortcut")
	game.hud.close_panel()
	session.save_game()
	var disk := Session.new();disk.save_path=session.save_path;disk.load_save()
	check(disk.active_character_id==who.id and disk.state().learned_dances.size()==6 and disk.state().coins==balance,"Fresh session restores learned dances and exact balance from disk")
	disk.free()
	test_previous_repertoire(who.id)
	var other: Dictionary=session.create_character("小松新生","panda","bow_rose")
	check(other.ok and not Lessons.may_perform(session.state(),Lessons.DRUM),"Second character starts without lessons")
	check(session.select_character(who.id).ok and session.state().learned_dances.size()==6 and session.state().coins==balance,"Switching back restores first character's paid repertoire")
	session.test_mode=true
	await finish()
