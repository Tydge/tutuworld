extends CanvasLayer
const UI = preload("res://scripts/ui/ui_kit.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Rules = preload("res://scripts/spa/rules.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const ICONS = preload("res://assets/ui/spa_icons.res")
static var icon_cache:Dictionary={}
const TEAL := Color("285955")
var editor:Node
var body:Control
var status:Label
var balance:Label
var items:HBoxContainer
var tabs:HBoxContainer
var command_bar:HBoxContainer
var water:OptionButton
var temperature_buttons:Dictionary={}
var finish_button:Button
var group:="pool"
var cards:Dictionary={}
var notice:ConfirmationDialog

func _ready() -> void:
	layer=12
	body=Control.new()
	body.theme=UI.theme()
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header:=UI.panel(Color("f4f2df",.97),14,12)
	header.position=Vector2(15,13)
	body.add_child(header)
	var stats:=UI.column(1)
	header.add_child(stats)
	stats.add_child(UI.label(Sites.MAPS[editor.city.map_id].name+" · 公共温泉施工",21,TEAL))
	balance=UI.label("",16,UI.INK)
	stats.add_child(balance)
	var footer:=UI.panel(Color("f6f3e8",.98),16,10)
	body.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left=10;footer.offset_right=-10;footer.offset_top=-218;footer.offset_bottom=-8
	var layout:=UI.column(4)
	footer.add_child(layout)
	command_bar=UI.row(5)
	var command_scroll:=ScrollContainer.new()
	command_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	command_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	layout.add_child(command_scroll);command_scroll.add_child(command_bar)
	command("选择","SpaSelect",editor.select_tool)
	command("移动","SpaMove",editor.begin_move)
	command("旋转 R","SpaRotate",editor.turn)
	command("收回","SpaRemove",editor.remove_selected)
	command("撤销","SpaUndo",editor.undo)
	command("重做","SpaRedo",editor.redo)
	command("俯视 / 斜视","SpaView",editor.toggle_view)
	command("放弃施工","SpaDiscard",confirm_close)
	finish_button=command("确认完成","SpaPublish",editor.publish,true)
	tabs=UI.row(6)
	var strip:=ScrollContainer.new()
	strip.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	layout.add_child(strip);strip.add_child(tabs)
	for g:String in ["pool","facility","decor"]:
		var tab:=small({"pool":"汤池","facility":"SPA 设施","decor":"庭院"}[g],choose_group.bind(g))
		tab.name="SpaTab_"+g
		tabs.add_child(tab)
	water=OptionButton.new()
	water.name="SpaWater";water.tooltip_text="选择新汤池或当前选中池子的泉质"
	water.custom_minimum_size=Vector2(130,30)
	for state in ["normal","hover","pressed","hover_pressed"]:
		var style:=UI.box(Color("d3e8dc") if state=="normal" else Color("badacb"),10,6)
		style.shadow_size=0
		water.add_theme_stylebox_override(state,style)
	for key in ["font_color","font_hover_color","font_pressed_color","icon_normal_color"]:
		water.add_theme_color_override(key,TEAL)
	water.get_popup().add_theme_stylebox_override("panel",UI.box(UI.CREAM,10,8))
	water.get_popup().add_theme_stylebox_override("hover",UI.box(Color("c6e1cf"),8,4))
	for key in ["font_color","font_hover_color"]:water.get_popup().add_theme_color_override(key,TEAL)
	for w:String in Catalog.WATERS:
		water.add_item(Catalog.WATERS[w].name)
		water.set_item_metadata(water.item_count-1,w)
	water.item_selected.connect(func(i:int):editor.choose_water(water.get_item_metadata(i)))
	tabs.add_child(water)
	var temperatures:=ButtonGroup.new()
	for choice:String in ["hot","cold"]:
		var hot:=choice=="hot"
		var button:=small("热汤" if hot else "冷泉",editor.choose_temperature.bind(choice))
		button.name="TemperatureHot" if hot else "TemperatureCold"
		button.tooltip_text="热水，水面升起蒸汽" if hot else "冷水，水面清透无蒸汽"
		button.toggle_mode=true
		button.button_group=temperatures
		button.add_theme_stylebox_override("pressed",UI.box(Color("f1cf98") if hot else Color("a6d8e3"),9,6))
		tabs.add_child(button)
		temperature_buttons[choice]=button
	status=UI.label("",15,TEAL)
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	layout.add_child(status)
	var scroll:=ScrollContainer.new()
	scroll.name="SpaCatalogScroll"
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	items=UI.row(5);scroll.add_child(items)
	notice=ConfirmationDialog.new()
	notice.name="SpaCloseConfirmation"
	notice.title="结束温泉施工"
	notice.dialog_text="确认完成后才扣款并开放温泉。"
	notice.ok_button_text="确认完成"
	notice.cancel_button_text="继续施工"
	notice.add_button("放弃草稿",true,"discard")
	notice.confirmed.connect(editor.publish)
	notice.custom_action.connect(func(action:StringName):
		if action=="discard":
			notice.hide();editor.discard())
	add_child(notice)
	choose_group(group)

func small(caption:String, action:Callable, accent:=false) -> Button:
	var button:=UI.button(caption,action,accent)
	button.custom_minimum_size.y=30
	button.add_theme_font_size_override("font_size",15)
	for state in ["normal","hover","pressed","disabled"]:
		var box:StyleBoxFlat=button.get_theme_stylebox(state).duplicate()
		box.content_margin_top=4;box.content_margin_bottom=4
		box.content_margin_left=10;box.content_margin_right=10
		button.add_theme_stylebox_override(state,box)
	return button

func command(caption:String,id:String,action:Callable,accent:=false) -> Button:
	var button:=small(caption,action,accent)
	button.name=id;command_bar.add_child(button)
	return button

func choose_group(value:String) -> void:
	group=value
	cards.clear()
	UI.clear(items)
	for id:String in Catalog.ITEMS:
		var data:Dictionary=Catalog.ITEMS[id]
		if data.group!=group:continue
		var b:=small(data.name+"\n"+str(data.price)+" 贝",editor.choose_kind.bind(id))
		b.name="SpaItem_"+id
		b.custom_minimum_size=Vector2(132,76)
		b.vertical_icon_alignment=VERTICAL_ALIGNMENT_CENTER
		b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width",71)
		b.tooltip_text="%s · %s\n%s"%[data.name,str(data.size)+" m",data.description]
		items.add_child(b);cards[id]=b
		b.icon=catalog_icon(id)
	refresh()

func refresh() -> void:
	var quote:=Rules.quote(editor.base_site,editor.draft)
	var wallet:=int(editor.city.session.state().coins)
	balance.text="钱包 %d 贝   ·   本次新购 %d 贝   ·   结余 %d 贝"%[wallet,quote.cost,wallet-int(quote.cost)]
	balance.modulate=Color("a24d42") if int(quote.cost)>wallet else Color.WHITE
	finish_button.disabled=editor.pending or quote.cost>wallet or not editor.access_issue.is_empty()
	finish_button.tooltip_text=editor.access_issue
	for id:String in cards:
		var stock:=int(quote.stock.get(id,0))
		cards[id].text=Catalog.ITEMS[id].name+"\n"+("库内 ×%d"%stock if stock>0 else "%d 贝"%Catalog.ITEMS[id].price)
		cards[id].modulate=Color("ace1d0") if id==editor.brush else Color.WHITE
	var selected:Dictionary=editor.selected_row()
	var has_selection:=not selected.is_empty()
	command_bar.get_node("SpaMove").disabled=not has_selection
	command_bar.get_node("SpaRemove").disabled=not has_selection
	command_bar.get_node("SpaRotate").disabled=not has_selection and editor.brush==""
	command_bar.get_node("SpaUndo").disabled=editor.history.is_empty()
	command_bar.get_node("SpaRedo").disabled=editor.future.is_empty()
	for g:String in ["pool","facility","decor"]:
		tabs.get_node("SpaTab_"+g).modulate=Color("a9d3c2") if g==group else Color.WHITE
	water.visible=group=="pool" or (has_selection and Catalog.ITEMS[selected.kind].group=="pool")
	water.select(maxi(0,Catalog.WATERS.keys().find(editor.water)))
	for key:String in temperature_buttons:
		var button:Button=temperature_buttons[key]
		button.visible=water.visible
		button.set_pressed_no_signal(key==editor.chosen_temperature())
	message(editor.help_text() if editor.access_issue.is_empty() else editor.access_issue,not editor.access_issue.is_empty())

func message(value:String, bad:=false) -> void:
	status.text=value;status.tooltip_text=value
	status.modulate=Color("ac4b37") if bad else Color.WHITE

static func catalog_icon(id:String) -> Texture2D:
	if not icon_cache.has(id):
		var image:=Image.new()
		var sources:Dictionary=ICONS.get_meta("images")
		if not sources.has(id) or image.load_png_from_buffer(sources[id])!=OK:return null
		icon_cache[id]=ImageTexture.create_from_image(image)
	return icon_cache[id]

func confirm_close() -> void:
	if editor.pending:return
	notice.popup_centered()
