extends CanvasLayer
const UI=preload("res://scripts/ui/ui_kit.gd")
const INK=Color("173c49")
const FOAM=Color("f8f0d8")
const MINT=Color("9fe9d0")
const GOLD=Color("ffd18a")
const DARK=Color("143b49",.92)
var race
var root:Control
var standing:Label
var lap:Label
var timer:Label
var speed:Label
var boost_text:Label
var bar:ProgressBar
var prompt:Label
var callout:Label
var map:Control
var overlay:ColorRect
var contents:VBoxContainer
var flash_time:=0.
var flash_text:=""
var modal_key:=""
var instruments:Array[Control]=[]
var results:PanelContainer
var result_summary:HBoxContainer
var result_standings:HBoxContainer
var result_back:Button
var curtain:ColorRect
var meter:PanelContainer
var instruction:Label
var leave_confirm:ColorRect
var leave_copy:Label
var stay_button:Button
var skip_button:Button
var previous_focus:Control

func panel(parent:Control, anchor:Vector2, pos:Vector2, dims:Vector2) -> PanelContainer:
	var box:=UI.panel(DARK,13,15)
	parent.add_child(box)
	box.anchor_left=anchor.x
	box.anchor_right=anchor.x
	box.anchor_top=anchor.y
	box.anchor_bottom=anchor.y
	box.offset_left=pos.x
	box.offset_top=pos.y
	box.offset_right=pos.x+dims.x
	box.offset_bottom=pos.y+dims.y
	box.custom_minimum_size=dims
	return box

func label(parent:Control, words:String, pts:int, col:Color=FOAM) -> Label:
	var l:=UI.label(words,pts,col)
	parent.add_child(l)
	return l

func setup(owner_race:Node) -> void:
	race=owner_race
	root=Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.theme=UI.theme()
	var top:=panel(root,Vector2.ZERO,Vector2(25,24),Vector2(216,0))
	var col:=UI.column(0)
	top.add_child(col)
	label(col,"海 风 杯    /    "+race.model.track.title,16,MINT)
	standing=label(col,"",37)
	lap=label(col,"",19)
	timer=label(col,"",18,GOLD)
	var radar:=panel(root,Vector2(1,0),Vector2(-225,24),Vector2(200,0))
	map=preload("res://scripts/kart/minimap.gd").new()
	map.custom_minimum_size=Vector2(176,147)
	radar.add_child(map)
	map.heat=race.model
	map.me=race.self_id
	meter=panel(root,Vector2(1,1),Vector2(-267,-156),Vector2(242,0))
	var dash:=UI.column(3)
	meter.add_child(dash)
	speed=label(dash,"",34)
	boost_text=label(dash,"",17,MINT)
	bar=ProgressBar.new()
	bar.show_percentage=false
	bar.custom_minimum_size=Vector2(180,9)
	bar.add_theme_stylebox_override("background",UI.box(Color("355c64"),4,0))
	bar.add_theme_stylebox_override("fill",UI.box(GOLD,4,0))
	dash.add_child(bar)
	var guide:=panel(root,Vector2(0,1),Vector2(25,-92),Vector2.ZERO)
	instruction=label(guide,"↑ 油门   ↓ 刹车   ← → 转向   Shift 漂移\n空格 氮气    R 回正    Esc 菜单",17)
	callout=label(root,"",70,FOAM)
	callout.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	callout.offset_left=-380
	callout.offset_right=380
	callout.offset_top=-148
	callout.offset_bottom=-37
	callout.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	callout.add_theme_constant_override("outline_size",9)
	callout.add_theme_color_override("font_outline_color",INK)
	prompt=label(root,"",23,GOLD)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left=-290
	prompt.offset_right=290
	prompt.offset_top=-110
	prompt.offset_bottom=-55
	prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_constant_override("outline_size",6)
	prompt.add_theme_color_override("font_outline_color",INK)
	overlay=ColorRect.new()
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color=Color("103644",.42)
	var center:=CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sheet:=UI.panel(Color("fff5dc",.98),24,28)
	center.add_child(sheet)
	contents=UI.column(12)
	contents.custom_minimum_size.x=405
	sheet.add_child(contents)
	overlay.hide()
	instruments=[top,radar,meter,guide,callout,prompt]
	results=panel(root,Vector2(0.,1.),Vector2(25,-20),Vector2(0,0))
	results.anchor_right=1.
	results.offset_right=-25
	results.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var rows:=UI.column(8)
	results.add_child(rows)
	var header:=UI.row(14)
	rows.add_child(header)
	result_summary=UI.row(14)
	header.add_child(result_summary)
	var gap:=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(gap)
	if not race.online:header.add_child(UI.button("再跑一场",race.restart,true))
	result_back=UI.button("返回"+race.home_title(),race.request_leave)
	header.add_child(result_back)
	result_standings=UI.row(18)
	rows.add_child(result_standings)
	results.hide()
	curtain=ColorRect.new()
	root.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color=Color("102b36",0.)
	curtain.mouse_filter=Control.MOUSE_FILTER_IGNORE
	leave_confirm=ColorRect.new()
	root.add_child(leave_confirm)
	leave_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	leave_confirm.color=Color("102a35",.76)
	var align:=CenterContainer.new()
	leave_confirm.add_child(align)
	align.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card:=UI.panel(Color("fff5dc"),20,25)
	align.add_child(card)
	var dialog:=UI.column(14)
	card.add_child(dialog)
	label(dialog,"跳过本场结算？",28,INK)
	leave_copy=label(dialog,"",18,INK)
	var choices:=UI.row(14)
	dialog.add_child(choices)
	stay_button=UI.button("继续等候",cancel_leave,true)
	skip_button=UI.button("跳过结算并返回",race.leave_race)
	choices.add_child(stay_button)
	choices.add_child(skip_button)
	for b in [stay_button,skip_button]:
		var other:Button=skip_button if b==stay_button else stay_button
		b.focus_neighbor_top=b.get_path_to(b)
		b.focus_neighbor_bottom=b.get_path_to(b)
		b.focus_neighbor_left=b.get_path_to(other)
		b.focus_neighbor_right=b.get_path_to(other)
		b.focus_next=b.get_path_to(other)
		b.focus_previous=b.get_path_to(other)
	leave_confirm.hide()

func ask_leave(finished:bool) -> void:
	if leave_confirm.visible:return
	previous_focus=get_viewport().gui_get_focus_owner()
	leave_copy.text="现在返回%s，会跳过本场颁奖台结算画面。\n%s确定返回吗？"%[race.home_title(),"你的完赛成绩会保留。" if finished else ""]
	stay_button.text="继续等候" if finished else "留在比赛"
	overlay.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	results.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	leave_confirm.show()
	stay_button.grab_focus()

func cancel_leave() -> void:
	if race.busy:return
	leave_confirm.hide()
	overlay.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_INHERITED
	results.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():previous_focus.grab_focus()

static func stamp(t:float) -> String:
	var ms:=maxi(0,roundi(t*1000))
	return "%d:%02d.%03d"%[floori(ms/60000.),floori(ms/1000.)%60,ms%1000]

func flash(words:String, duration:float=1.8) -> void:
	flash_text=words
	flash_time=duration

func refresh(dt:float) -> void:
	var h=race.model
	if not h.cars.has(race.self_id):return
	var c:Dictionary=h.cars[race.self_id]
	var order_:Array=h.order()
	if race.podium or c.finished>=0. or c.out or h.phase=="results":
		if race.connection_issue=="" and not race.menu_open:
			show_finish(order_,c)
			return
	if results.visible:
		results.hide()
		for widget in instruments:widget.show()
	standing.text="第 %d 名  /  %d"%[order_.find(race.self_id)+1,order_.size()]
	lap.text="第 %d / %d 圈"%[mini(c.lap+1,h.LAPS),h.LAPS]
	var remaining:=maxi(0,ceili(h.cutoff-h.clock))
	timer.text=stamp(c.finished if c.finished>=0 else h.clock)
	if h.phase=="racing" and remaining<=60:
		timer.text+="  ·  剩余 %d 秒"%remaining
	speed.text="%03d  km/h"%roundi(c.speed*3.6)
	boost_text.text="氮气  %d / 2"%int(c.tanks)
	bar.value=c.charge*100.
	map.queue_redraw()
	flash_time=maxf(0.,flash_time-dt)
	callout.text=str(clampi(ceili(h.countdown),1,3)) if h.phase=="countdown" else ("出发！" if h.phase=="racing" and h.clock<.9 else "")
	callout.visible=callout.text!=""
	if race.online and race.connection_issue=="" and race.sample_age>.28:
		prompt.text="网络延迟，正在同步…" if race.sample_age<3. else "等待服务器恢复　·　Esc 菜单"
	elif c.wrong:prompt.text="逆向行驶　·　按 R 回正"
	elif c.impact>0:
		prompt.text="碰到障碍，绕开后继续加速" if c.get("marker_impact",false) else "转向驶回赛道　·　按 R 回正"
	elif c.mini_window>0:prompt.text="松开油门，再按 ↑ / W 小喷"
	elif c.drifting:prompt.text="反打方向　·　收漂"
	elif flash_time>0:prompt.text=flash_text
	elif c.tanks>0:prompt.text="空格　·　释放氮气"
	else:prompt.text=""
	var screen:=""
	if race.connection_issue!="":screen="connection"
	elif race.menu_open:screen="menu"
	elif h.phase=="lobby":screen="lobby"
	var sig:=screen
	if screen=="lobby":sig+=str(h.cars.keys())+str(race.ready_count)+str(race.busy)
	if screen=="connection":sig+=race.connection_issue
	if screen=="menu":sig+=str(race.busy)
	if sig==modal_key:return
	modal_key=sig
	overlay.visible=screen!=""
	UI.clear(contents)
	if screen=="":return
	label(contents,"海风杯   /   "+race.model.track.title,16,Color("397d77"))
	match screen:
		"lobby":
			label(contents,"发车区",34,INK)
			for id in h.cars:
				var driver:=label(contents,"●   "+str(h.cars[id].name),20,INK)
				if not h.cars[id].bot: driver.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
			label(contents,"%d / %d 位车手就绪，空位由当地车手补齐。"%[race.ready_count,h.cars.size()],16,Color("56706c"))
			var start:=UI.button("发车",race.start_online,true)
			contents.add_child(start)
			start.disabled=race.busy or race.ready_count<h.cars.size()
		"menu":
			label(contents,"比赛菜单",32,INK)
			label(contents,"同场车手仍在比赛中。" if race.online else "本局已暂停。",18,INK)
			contents.add_child(UI.button("继续比赛",race.toggle_menu,true))
		"connection":
			label(contents,race.connection_issue,24,INK)
	var exit_text:String="退出联机，返回标题" if screen=="connection" and not race.session.online_joined else "返回"+race.home_title()
	var back:=UI.button(exit_text,race.request_leave)
	contents.add_child(back)
	back.disabled=race.busy
	focus_buttons(contents)

func focus_buttons(container:Control) -> void:
	var first:Button=null
	for button in container.get_children():
		if button is Button:
			button.add_theme_color_override("font_focus_color",button.get_theme_color("font_color"))
			var ring:=StyleBoxFlat.new()
			ring.draw_center=false
			ring.set_corner_radius_all(18)
			ring.set_border_width_all(2)
			ring.border_color=Color("326d72")
			button.add_theme_stylebox_override("focus",ring)
			if not button.disabled and first==null:first=button
	if first and first.is_visible_in_tree() and not leave_confirm.visible:first.grab_focus()


func show_finish(order_:Array,c:Dictionary) -> void:
	var opening:=not results.visible
	if opening:
		for widget in instruments:widget.hide()
		overlay.hide()
		results.show()
	var ceremony:bool=is_instance_valid(race.podium)
	var signature:=str([ceremony,race.busy])
	for id in order_:
		var result:Dictionary=race.model.cars[id]
		signature+=str([id,result.finished,result.out])
	if modal_key==signature:return
	modal_key=signature
	# A standings update can arrive between mouse-down and mouse-up.
	# Keep the action buttons in the tree for the entire results screen.
	result_back.disabled=race.busy
	if opening:focus_buttons(result_back.get_parent())
	UI.clear(result_summary)
	label(result_summary,"海 风 杯",18,MINT)
	label(result_summary,"颁奖典礼" if ceremony else "等待其余车手冲线",26)
	var personal:="第 %d 名"%[order_.find(race.self_id)+1] if c.finished>=0. else ("超时未完赛" if race.model.clock>=race.model.cutoff else "未完赛")
	label(result_summary,"你的成绩   "+personal,19,GOLD)
	if c.best>0:label(result_summary,"最快圈   "+stamp(c.best),17)
	UI.clear(result_standings)
	for i in order_.size():
		var id:String=order_[i]
		var driver:Dictionary=race.model.cars[id]
		var line:=UI.row(8)
		result_standings.add_child(line)
		line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label(line,"%02d"%(i+1),18,GOLD if i==0 else MINT)
		var driver_name:=label(line,driver.name,18,FOAM)
		if not driver.bot: driver_name.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
		driver_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		driver_name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label(line,stamp(driver.finished) if driver.finished>=0. else ("未完赛" if driver.out else "比赛中"),16,MINT)
