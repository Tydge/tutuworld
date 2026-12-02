extends RefCounted

const UI = preload("res://scripts/ui/ui_kit.gd")
const DESTINATIONS = [
	{"id":"aegean", "title":"蓝穹海城", "description":"沿着白墙蓝顶的火山崖，逛织衣馆与港口集市。", "color":Color("dbeaf0")},
	{"id":"jade", "title":"玉京城", "description":"从南津上岸，穿灯市、渡玉带河，循白石御道入宫。", "color":Color("f0e3ce")},
	{"id":"valley", "title":"眠风山谷", "description":"沿溪桥登上山腰，可以采木、挖矿、采石和摘橘子。", "color":Color("e1ead8")},
	{"id":"icefield", "title":"冰原岛", "description":"到雪山下的暖灯小镇，在蓝冰原滑行。记得带好采集工具。", "color":Color("e0ecf1")},
]

static func panel_size(viewport: Vector2) -> Vector2:
	return Vector2(940,550).min((viewport - Vector2(24,24)).max(Vector2.ZERO))

static func build(hud: CanvasLayer) -> void:
	var note := UI.label("每程 10 贝壳币 · 返回海岛城免费",18,UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.content.add_child(note)

	var scroll := ScrollContainer.new()
	scroll.name = "FerryRoutes"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.content.add_child(scroll)
	var cards := GridContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("h_separation",12)
	cards.add_theme_constant_override("v_separation",12)
	scroll.add_child(cards)
	scroll.resized.connect(func(): cards.columns = 2 if scroll.size.x >= 660 else 1)

	for destination in DESTINATIONS:
		var card := UI.panel(destination.color,20,16)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var column := UI.column(6)
		card.add_child(column)
		column.add_child(UI.label(destination.title,24))
		var description := UI.label(destination.description,17)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(description)
		var button := UI.button("前往"+destination.title+"  ·  10 贝壳币",func():
			hud.close_panel()
			preload("res://scripts/valley/boat_travel.gd").go(hud.city,destination.id),true)
		button.name = "Travel_"+destination.id
		button.disabled = int(hud.session.state().coins) < 10
		if hud.session.is_online() and not hud.session.online_map_ids.has(destination.id):
			button.text = "当前服务器尚未开通这条航线"
			button.disabled = true
		column.add_child(button)
