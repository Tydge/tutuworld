extends RefCounted
const Lessons := preload("res://scripts/jade/dance_lessons.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")

static func build(hud, teaching: bool) -> void:
	var state: Dictionary = hud.session.state()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.content.add_child(scroll)
	var rows := UI.column(8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var intro := UI.label("绫音：挑一支喜欢的舞吧。学过一回，往后在哪儿都能跳。" if teaching else "按 Y 翻开舞谱。走动或跳跃即可收势。", 17)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var wallet := UI.label(hud.tr("学费余额 · %d 贝壳币") % int(state.coins) if teaching else "新舞在玉京城枕河戏楼向绫音学习。", 16, Color("75543d"))
	wallet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(wallet)
	for id: String in Lessons.COURSES:
		var course: Array = Lessons.COURSES[id]
		var learned := Lessons.may_perform(state, id)
		var card := UI.panel(Color("f5efdf"), 12, 12)
		rows.add_child(card)
		var line := UI.row(14)
		card.add_child(line)
		var copy := UI.column(3)
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(copy)
		var nameplate := UI.label(course[0], 19)
		nameplate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(nameplate)
		var description := UI.label(course[2], 15, Color("52665a"))
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(description)
		var buy := teaching and not learned
		var label: String = (hud.tr("学习 · %d 贝") % int(course[1])) if buy else ("起舞" if learned else "尚未学习")
		var action := UI.button(label, act.bind(hud, id, buy), learned or buy)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action.disabled = (not learned and not buy) or (buy and (state.coins < course[1] or hud.lesson_pending))
		line.add_child(action)
	rows.add_child(intro)

static func act(hud, id: String, buy: bool) -> void:
	if hud.lesson_pending: return
	if not buy:
		hud.close_panel()
		hud.city.handle_emote(id)
		return
	if not Lessons.at_teacher(hud.city, hud.city.bunny):
		hud.close_panel()
		hud.notify(Lessons.COME_CLOSER)
		return
	hud.lesson_pending = true
	var session = hud.session
	var args := {"dance":id}
	if session.is_online():
		var response: Dictionary = await session.request_online("learn_dance", args)
		if not is_instance_valid(hud): return
		hud.notify(str(response.get("message","")))
	else:
		session.set_player_position(hud.city.bunny.position)
		session.dispatch("learn_dance",args)
	hud.lesson_pending = false
	if hud.mode == "dance_school": hud.rebuild()

