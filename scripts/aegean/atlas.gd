extends Control
const L=preload("res://scripts/aegean/layout.gd")
const UI=preload("res://scripts/ui/ui_kit.gd")
var city:Node3D
static func build(hud:CanvasLayer) -> void:
	var map=load("res://scripts/aegean/atlas.gd").new();map.city=hud.city;map.custom_minimum_size=Vector2(770,440);hud.content.add_child(map)
	var description:=UI.label("蓝穹礼堂在港口以北，东坡有四处宅地。落日观测台东北的橄榄坡通往白崖星汤。",16,UI.MUTED)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hud.content.add_child(description)
const SCALE := Vector2(2.85,1.35)
func loc(p:Vector2) -> Vector2:return (p+Vector2(100.,190.))*SCALE+Vector2(14.,10.)
func _draw() -> void:
	var font:=ThemeDB.fallback_font;draw_rect(Rect2(Vector2.ZERO,size),Color("98bbc6"));var polygon:=PackedVector2Array()
	for z in range(-200,138,2):polygon.append(loc(Vector2(L.west(z),z)))
	polygon.append(Vector2(size.x,size.y));polygon.append(Vector2(size.x,0));draw_colored_polygon(polygon,Color("eee6d3"))
	for depth:float in [5.,23.,47.,82.]:
		var lane:=PackedVector2Array()
		for z in range(-127,103,3):lane.append(loc(Vector2(L.west(z)+depth,z)))
		draw_polyline(lane,Color("d8c8a9"),3.,true)
	for h:Array in L.HOUSES:
		var pos:=loc(L.center(h));draw_rect(Rect2(pos-Vector2(5,3),Vector2(10,6)),Color("5684a1") if h[4]=="dome" else Color("ab9477"))
	for pair in [["linen","织衣馆",Vector2(12,-5)],["chapel","蓝穹礼堂",Vector2(-84,-3)],["observatory","落日观测台",Vector2(7,-6)],["hall","三钟会馆",Vector2(9,-4)],["fish","晨市",Vector2(-38,-2)]]:
		for h:Array in L.CIVIC:
			if h[0]==pair[0]:draw_string(font,loc(L.center(h))+pair[2],tr(pair[1]),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("28465a"))
	for origin:Vector2 in L.LOT_ORIGINS:draw_rect(Rect2(loc(origin),Vector2(24,20)*SCALE),Color("afbd8c"))
	draw_string(font,loc(Vector2(16,26)),tr("临海长廊"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("425f70"))
	draw_string(font,loc(Vector2(23,-54)),tr("临海眺台"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("425f70"))
	draw_string(font,loc(Vector2(68,-39)) if TranslationServer.get_locale()=="en" else loc(Vector2(48,-48)),tr("东坡宅地"),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("4b6757"))
	draw_string(font,loc(L.dock())+Vector2(-64,12),tr("渡船"),HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("294b69"))
	draw_string(font,Vector2(12,25),tr("北 ↑"),HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("294b69"))
	if city.session.spa_available():
		const Sites=preload("res://scripts/spa/sites.gd")
		draw_set_transform(loc(Vector2.ZERO),0,SCALE)
		Sites.draw_map_site(self,"aegean")
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		draw_string(font,loc(Sites.bounds("aegean").get_center())+Vector2(65,5),tr("白崖星汤"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("28465a"))
	var marshal: Dictionary=city.targets.get("kart_marshal",{})
	if not marshal.is_empty():
		var station: Vector3=marshal.position
		var flag:=loc(Vector2(station.x,station.z))
		draw_line(flag,flag+Vector2(0,-12),Color("315260"),1.5)
		for y in 2:
			for x in 3:draw_rect(Rect2(flag+Vector2(x*3,-12+y*3),Vector2(3,3)),Color("354e61") if (x+y)%2 else Color("fff6da"))
		draw_string(font,flag+Vector2(12,2),tr("巡回赛"),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("294b69"))
	var here:=loc(Vector2(city.bunny.position.x,city.bunny.position.z))
	var point:=here.clamp(Vector2.ONE*7,size-Vector2.ONE*7)
	if not here.is_equal_approx(point):
		var direction:="东" if here.x>size.x else "西" if here.x<0. else ""
		direction+=("南" if here.y>size.y else "北" if here.y<0. else "")
		draw_string(font,Vector2(25,size.y-12),tr("你位于临海街区以"+direction+"的城郊"),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("294b69"))
	draw_circle(point,7,Color("fff5df"));draw_circle(point,4,Color("b64553"))
