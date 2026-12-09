extends OptionButton

var session: Node

func setup(owner_session: Node) -> void:
	session = owner_session
	const UI = preload("res://scripts/ui/ui_kit.gd")
	name = "LanguagePicker"
	add_theme_stylebox_override("normal", UI.box(UI.CREAM, 14, 11))
	add_theme_stylebox_override("hover", UI.box(Color("e5edda"), 14, 11))
	add_theme_stylebox_override("pressed", UI.box(Color("d3e3d2"), 14, 11))
	add_theme_stylebox_override("hover_pressed", UI.box(Color("d3e3d2"), 14, 11))
	var ring := UI.box(Color.TRANSPARENT, 14, 11)
	ring.draw_center = false
	ring.set_border_width_all(2)
	ring.border_color = UI.GREEN
	add_theme_stylebox_override("focus", ring)
	for key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","icon_normal_color","icon_hover_color","icon_pressed_color"]:
		add_theme_color_override(key, UI.INK)
	var popup := get_popup()
	popup.add_theme_stylebox_override("panel", UI.box(UI.CREAM, 12, 9))
	popup.add_theme_stylebox_override("hover", UI.box(UI.GREEN, 8, 5))
	popup.add_theme_color_override("font_color", UI.INK)
	popup.add_theme_color_override("font_hover_color", UI.CREAM)
	add_item("中文")
	add_item("English")
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	custom_minimum_size = Vector2(144, 42)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sync_language("language")
	session.settings_changed.connect(sync_language)
	item_selected.connect(choose_language)

func sync_language(key: String) -> void:
	if key != "language": return
	select(1 if session.settings.language == "en" else 0)
	tooltip_text = "Language" if selected == 1 else "语言"
	accessibility_name = tooltip_text

func choose_language(index: int) -> void:
	session.set_setting("language", "en" if index == 1 else "zh")

static func add_row(parent: Control, session: Node) -> void:
	const UI = preload("res://scripts/ui/ui_kit.gd")
	var row := UI.row()
	var label := UI.label("语言", 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var picker := new()
	picker.setup(session)
	row.add_child(picker)
	parent.add_child(row)
