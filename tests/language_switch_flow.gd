extends SceneTree
## Exercise the three player-facing language controls and the text players own.
const Session = preload("res://scripts/services/session.gd")
const Routes = preload("res://scripts/services/map_routes.gd")
const WorldChat = preload("res://scripts/ui/world_chat.gd")
const PLAYER_NAME := "返回"
const CHAT_TEXT := "海岛邮局"

var failures: Array[String] = []
var han := RegEx.new()
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, description: String) -> void:
	checks += 1
	print("PASS " if value else "FAIL ", description)
	if not value:
		failures.append(description)

func settle() -> void:
	for i in 8:
		await process_frame

func click(point: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		root.push_input(mouse, true)
		await process_frame

func choose(picker: OptionButton, index: int) -> void:
	if not is_instance_valid(picker):
		expect(false, "Language control is present")
		return
	await click(picker.get_global_rect().get_center())
	var menu := picker.get_popup()
	await settle()
	expect(menu.visible, "Clicking the language selector opens both choices")
	if not menu.visible:
		return
	expect(menu.item_count == 2 and menu.get_item_text(0) == "中文" and menu.get_item_text(1) == "English", "Both choices use their native names")
	await create_timer(.35).timeout
	var point := Vector2(menu.position) + Vector2(menu.size.x * .45, menu.size.y * (index + .5) / 2.)
	await click(point)
	await settle()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(2)
		return
	root.gui_embed_subwindows = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	han.compile("[\\x{3400}-\\x{9fff}]")
	var session := Session.new()
	session.name = "Session"
	root.add_child(session)
	session.settings.reduce_motion = true
	session.settings.background_throttle = false
	session.create_character(PLAYER_NAME, "bunny", "scarf_green")

	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var title := current_scene
	while not title.characters_ready:
		await process_frame
	var corner := title.find_child("LanguagePicker", true, false) as OptionButton
	expect(is_instance_valid(corner), "The title has a language selector")
	if not corner:
		quit(1)
		return
	var viewport := root.get_visible_rect()
	var frame := corner.get_global_rect()
	expect(viewport.encloses(frame) and frame.position.x > viewport.size.x * .75 and frame.end.y < viewport.size.y * .18, "The title selector fits at the upper right")
	expect(corner.selected == 0 and session.settings.language == "zh" and TranslationServer.get_locale() == "zh", "A fresh player starts in Chinese")
	var original_title: String = title.start_button.atr(title.start_button.text)
	await choose(corner, 1)
	expect(session.settings.language == "en" and TranslationServer.get_locale() == "en", "The title switch enables English")
	var stamp_rule = preload("res://scripts/jade/rounds/workshop.gd")
	expect(tr("石青") == "Shiqing" and tr(stamp_rule.INKS[1]) == "Azurite", "The jade carver and the blue pigment have distinct names")
	for nickname in ["Quill", "设置", "山路甲乙"]:
		expect(tr(nickname + "正在使用") == nickname + " is using this.", "The occupied prompt preserves " + nickname)
		expect(tr(nickname + "正在使用，稍等一下吧。") == nickname + " is using this. Please wait a moment.", "The server reply preserves " + nickname)
	expect(tr("东郊苹果林") == "East Apple Orchard" and tr("西郊橘林") == "West Orange Grove", "Orchard names use English map word order")
	expect(tr("正在烹饪杏仁酥，完成后才会使用材料。").begins_with("Cooking "), "Cooking notices keep the verb before the recipe name")
	var english_title: String = title.start_button.atr(title.start_button.text)
	expect(english_title != original_title and han.search(english_title) == null, "The already-visible Play button changes to English")
	title.settings_card.show()
	await settle()
	var title_settings := title.settings_card.find_child("LanguagePicker", true, false) as OptionButton
	expect(is_instance_valid(title_settings) and title_settings.selected == 1, "Title settings reflects the corner selector")
	await choose(title_settings, 0)
	expect(corner.selected == 0 and title.start_button.atr(title.start_button.text) == original_title, "Title settings restores the Chinese title immediately")
	await choose(title_settings, 1)
	title.settings_card.hide()
	title.character_menu.open()
	await settle()
	var portrait: Label = title.character_menu.portrait_name
	expect(portrait.atr(portrait.text) == PLAYER_NAME, "The roster portrait preserves a player name identical to a translated menu word")
	var retained := false
	for b: Button in title.character_menu.find_children("*", "Button", true, false):
		if b.has_meta("character_id") and b.atr(b.text).contains(PLAYER_NAME):
			retained = true
	expect(retained, "The combined name, species and XP row also preserves the player name")

	change_scene_to_file(Routes.scene("city"))
	await scene_changed
	var city := current_scene
	while city.preparing:
		await process_frame
	city.hud.open_panel("settings")
	await settle()
	var in_game := city.hud.content.find_child("LanguagePicker", true, false) as OptionButton
	expect(is_instance_valid(in_game) and in_game.selected == 1, "The in-game settings inherit English from the title")
	await choose(in_game, 0)
	expect(city.hud.mode == "settings" and session.settings.language == "zh", "Switching to Chinese keeps settings open")
	in_game = city.hud.content.find_child("LanguagePicker", true, false) as OptionButton
	await choose(in_game, 1)
	expect(city.hud.mode == "settings" and session.settings.language == "en", "Switching back keeps the current world and settings")
	city.hud.close_panel()
	await settle()
	var name_tag: Label = city.hud.player_status.name_label
	expect(name_tag.atr(name_tag.text) == PLAYER_NAME, "The HUD preserves the player name")
	var chat := WorldChat.new()
	city.hud.root_ui.add_child(chat)
	chat.setup(session)
	chat.add_line({"id":"qa", "name":PLAYER_NAME, "text":CHAT_TEXT, "expires":Time.get_ticks_msec() + 20000})
	var message := chat.lines.get_child(0) as RichTextLabel
	expect(message.get_parsed_text().contains(PLAYER_NAME) and message.get_parsed_text().contains(CHAT_TEXT), "Public chat keeps verbatim Chinese names and messages")
	expect(session.state().character_name == PLAYER_NAME, "Switching languages leaves the saved character name intact")
	city.queue_free()
	await settle()
	session.queue_free()
	await settle()
	print("LANGUAGE_SWITCH_RESULT ", checks, " checks, failures=", failures)
	quit(0 if failures.is_empty() else 1)
