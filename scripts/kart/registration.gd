extends RefCounted
const Track = preload("res://scripts/kart/track.gd")
const G = preload("res://scripts/geometry.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")

const Routes = preload("res://scripts/services/map_routes.gd")
const MARSHALS := {
	"aegean":{"name":"伊里斯", "species":"cat_teacher", "site":"白崖渡口旁的方格旗"},
	"city":{"name":"阿浪", "species":"cat_teacher", "site":"中央广场东南侧的方格旗"},
	"valley":{"name":"山岚", "species":"panda", "site":"南岸码头西北的林道旁"},
	"icefield":{"name":"雪芽", "species":"bunny", "site":"南岸码头西北的雪路旁"},
	"jade":{"name":"云辔", "species":"cat_teacher", "site":"南津渡北侧入城路的东侧"}
}

static func course_for_map(map_id: String) -> String:
	return "coast" if map_id=="city" else map_id

static func location(map_id: String) -> Vector3:
	match map_id:
		"aegean":
			var island=preload("res://scripts/aegean/layout.gd")
			return island.point(Vector2(island.west(69.)+4.6,69.))+Vector3.UP*.02
		"valley":
			return Vector3(-28.,preload("res://scripts/valley/valley_layout.gd").walk_height(-28.,82.) + .02,82.)
		"icefield":
			return Vector3(-110.,preload("res://scripts/icefield/icefield_layout.gd").walk_height(-110.,109.) + .02,109.)
		"jade":
			return preload("res://scripts/jade/layout.gd").point(6.5,191.) + Vector3.UP*.02
	return Track.MARSHAL

static func attach(city: Node3D, visible_model: bool=true) -> void:
	if not MARSHALS.has(city.map_id):return
	var station: Node3D = preload("res://scripts/kart/marshal_station.gd").new() if visible_model else Node3D.new()
	station.name="KartMarshal"
	city.scenery.add_child(station)
	var marshal: Dictionary=MARSHALS[city.map_id]
	station.position=location(city.map_id)
	city.targets["kart_marshal"]={"kind":"kart","name":marshal.name,"radius":3.15,"position":station.position,"node":station,"course":course_for_map(city.map_id)}
	G.solid_cylinder(station,Vector3(0,.55,0),.42,1.1)
	if not visible_model:return
	var cat:=preload("res://scripts/characters/animal_factory.gd").create(marshal.species)
	station.add_child(cat)
	cat.name = "Marshal"
	cat.network_replica = true
	cat.network_grounded = true
	station.city = city
	station.marshal = cat
	station.rest_heading = {"city":-1.9,"valley":.95,"icefield":.56,"jade":-.55,"aegean":-2.4}[city.map_id]
	cat.collision_layer=0
	cat.collision_mask=0
	cat.set_visual_heading(station.rest_heading)
	var uniforms := {
		"aegean":{"body":"aegean_chiton","head":"aegean_laurel","neck":"aegean_beads"},
		"city":{"body":"oxford_shirt_tide","head":"beret_rose","neck":"silk_bowtie_claret"},
		"valley":{"body":"overalls_sage","head":"beret_honey","neck":"kerchief_pine"},
		"icefield":{"body":"duffle_berry","head":"pompom_cap_frost","neck":"loop_cowl_pine"},
		"jade":{"body":"ferry_coat","head":"indigo_wrap","neck":"knot_cord"}}
	preload("res://scripts/city/outfit.gd").apply(cat,uniforms[city.map_id])
	G.cylinder(station,Vector3(1,1.4,0),.046,2.8,G.mat("39475a"))
	for row in 3:
		for col in 5:
			G.box(station,Vector3(1.12+col*.24,2.68-row*.24,0),Vector3(.244,.244,.06),G.mat("fff3ce" if (row+col)%2==0 else "263f50"))
	var label:=G.text3d(station,"发车员 · %s\n海风杯报名"%marshal.name,Vector3(0,3.35,0),27,Color("fff5ce"))
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size=8
	label.outline_modulate=Color("284957")
	label.visibility_range_end=20.

static func menu(hud: CanvasLayer) -> void:
	var card:=UI.panel(Color("e1eee6"),18,24)
	hud.content.add_child(card)
	var column:=UI.column(14)
	card.add_child(column)
	var map_id: String=hud.city.map_id
	var course:=course_for_map(map_id)
	column.add_child(UI.label(Routes.title(map_id) + "巡回赛",32))
	var titles := PackedStringArray()
	var tour:bool=not hud.session.is_online() or hud.session.online_kart_layouts
	for layout in (4 if tour else 1):titles.append(Track.Courses.title_for(course,layout))
	column.add_child(UI.label(("随机赛道　" if tour else "本场赛道　") + " · ".join(titles),17,UI.GREEN))
	column.add_child(UI.label("3 圈　·　4 辆赛车　·　免费参赛",19,UI.GREEN))
	var about:="同一候场区的车手一起发车，空位由本地车手补齐。" if hud.session.is_online() else "%s为你留了一个发车位，三位%s居民会与你同场。"%[MARSHALS[map_id].name,Routes.title(map_id)]
	column.add_child(UI.label(about,19))
	column.add_child(UI.label("压过路面的箭头可加速，路上立起的障碍要绕开。",18))
	column.add_child(UI.label("↑ / W 油门　·　↓ / S 刹车　·　转向时按 Shift 起漂\n反打收漂，松开再按油门小喷　·　空格或 Ctrl 用氮气　·　R 回正",18,UI.MUTED))
	var button:=UI.button("进入候场区" if hud.session.is_online() else "开始比赛",func(): enter(hud.city),true)
	button.name="KartRegister"
	if hud.session.is_online() and not hud.session.online_kart_courses.has(course):
		button.text="当前多人服务器尚未开放本赛道"
		button.disabled=true
	column.add_child(button)
	if not button.disabled:button.grab_focus.call_deferred()

static func enter(city: Node3D) -> void:
	if city.preparing:return
	var map_id: String=city.map_id
	var course:=course_for_map(map_id)
	if city.bunny.position.distance_to(location(map_id))>3.6:
		city.hud.close_panel()
		city.hud.notify("发车员%s在%s等你报名。"%[MARSHALS[map_id].name,MARSHALS[map_id].site])
		return
	if not city.session.job().is_empty():
		city.hud.close_panel()
		city.hud.notify("请先结束手上的事情，再来报名。")
		return
	city.preparing=true
	var session: Node=city.session
	var ticket: Dictionary={}
	if session.is_online():
		ticket=await session.request_online("kart_join",{"course":course,"kart_layouts":true})
		if not ticket.get("ok",false):
			city.preparing=false
			city.hud.notify(ticket.get("message","报名未成功"))
			return
	else:
		ticket.layout=Track.Courses.draw(course,session.kart_course_draws)
		ticket.residents=preload("res://scripts/kart/city_racers.gd").roster(city)
		session.set_player_position(city.bunny.position)
		if not session.save_game():
			city.preparing=false
			city.hud.notify("暂时无法保存出发位置，请稍后再报名。")
			return
	ticket.origin_map=map_id
	ticket.course=course
	session.set_meta("kart_ticket",ticket)
	switch_map(city,"res://scenes/kart_race.tscn","正在前往%s…"%Track.Courses.title_for(course,int(ticket.get("layout",0))))

static func switch_map(origin:Node, path:String, message:String) -> void:
	var tree:=origin.get_tree()
	var entering:=path=="res://scenes/kart_race.tscn"
	var cover:=preload("res://scripts/kart/loading_screen.gd").new()
	tree.root.add_child(cover)
	var note := ""
	var assets:Array[String]=[]
	if entering:
		var ticket: Dictionary=origin.session.get_meta("kart_ticket",{})
		var course: String=ticket.get("course","coast")
		var layout := int(ticket.get("layout",0))
		var route := Track.Courses.definition(course,layout)
		note = Track.Courses.NOTES[course] if route.is_empty() else route.note
		if course!="coast":
			assets.append("res://assets/kart/"+course+".res")
			assets.append(Track.Courses.ROAD_DETAIL[course])
		assets.append(Track.Courses.road_path(course,layout))
		if course=="icefield":
			assets.append(Track.Courses.ICE_LAKE_MESH)
			assets.append_array(Track.Courses.ICE_ASSETS.values())
		for rig_path:String in preload("res://scripts/characters/animal_catalog.gd").SCENES.values():
			assets.append(rig_path)
	else:
		assets.append(Routes.scenery(origin.session.state().map_id))
	cover.open(message,note)
	cover.transfer.call_deferred(origin,path,assets,entering)
