extends RefCounted
## Authored in metres. Control points follow the driving line in race order.
const Tour = preload("res://scripts/kart/tour_routes.gd")
const Aegean = preload("res://scripts/kart/aegean_courses.gd")
const IDS := ["coast","valley","icefield","jade","aegean"]
const ICE_LAKE_MESH:="res://assets/kart/icefield_lake.res"
const ROAD_DETAIL:={"aegean":"res://assets/terrain/village_stone_paving_v1.png","valley":"res://assets/terrain/packed_earth_path_v1.png","icefield":"res://assets/terrain/winter/powder_snow_v1.png","jade":"res://assets/jade/courtyard_flags.png"}
const ICE_ASSETS:={"road":"res://assets/shaders/kart_ice_road.gdshader","lake":"res://assets/shaders/polar_ice.gdshader","sky":"res://assets/shaders/polar_sky.gdshader","panorama":"res://assets/terrain/winter/distant_alpine_v1.png"}
const TITLES := {"coast":"灯塔海岸","valley":"眠风溪谷","icefield":"极光冰湾","jade":"玉京灯街"}
const NOTES := {"coast":"海岛城 · 海岸长直道与灯塔发卡弯","valley":"眠风山谷 · 两渡溪桥与林间连续弯","icefield":"冰原岛 · 雪镇折返与蓝冰高速大弯","jade":"玉京城 · 宫前大道与市巷直角弯"}
const LINES := {
	"coast":[Vector2(-28,48),Vector2(10,48),Vector2(44,45),Vector2(65,31),Vector2(70,8),Vector2(61,-8),Vector2(41,-14),Vector2(32,-28),Vector2(41,-42),Vector2(34,-58),Vector2(6,-63),Vector2(-19,-54),Vector2(-32,-38),Vector2(-52,-32),Vector2(-72,-17),Vector2(-72,0),Vector2(-64,13),Vector2(-60,25),Vector2(-51,40)],
	"valley":[Vector2(-45,51),Vector2(-17,51),Vector2(10,48),Vector2(27,32),Vector2(55,38),Vector2(78,27),Vector2(80,4),Vector2(61,-7),Vector2(49,-22),Vector2(56,-41),Vector2(63,-60),Vector2(44,-72),Vector2(16,-67),Vector2(-4,-49),Vector2(-31,-51),Vector2(-53,-36),Vector2(-47,-16),Vector2(-59,0),Vector2(-82,9),Vector2(-87,29),Vector2(-69,47)],
	"icefield":[Vector2(-59,42),Vector2(-24,48),Vector2(3,61),Vector2(35,64),Vector2(69,52),Vector2(89,30),Vector2(96,0),Vector2(91,-28),Vector2(71,-53),Vector2(38,-63),Vector2(10,-60),Vector2(-3,-42),Vector2(5,-25),Vector2(28,-12),Vector2(30,6),Vector2(12,15),Vector2(-13,0),Vector2(-34,-26),Vector2(-56,-42),Vector2(-78,-36),Vector2(-87,-10),Vector2(-85,22)],
	"jade":[Vector2(-39,66),Vector2(5,66),Vector2(55,66),Vector2(76,61),Vector2(82,45),Vector2(82,20),Vector2(73,6),Vector2(46,3),Vector2(34,-8),Vector2(35,-29),Vector2(63,-36),Vector2(70,-50),Vector2(65,-67),Vector2(44,-72),Vector2(-9,-72),Vector2(-53,-72),Vector2(-73,-65),Vector2(-78,-43),Vector2(-77,-13),Vector2(-61,0),Vector2(-38,5),Vector2(-31,22),Vector2(-42,34),Vector2(-66,37),Vector2(-75,51),Vector2(-65,64)]
}

static func road_path(course: String, layout := 0) -> String:
	var suffix := "" if layout == 0 else "_%d" % layout
	return "res://assets/kart/" + course + suffix + "_road.res"

static func title_for(course: String, layout: int) -> String:
	return TITLES[course] if layout == 0 and course != "aegean" else definition(course,layout).title

static func definition(course: String, layout: int) -> Dictionary:
	if course == "aegean":return Aegean.ROUTES[layout]
	return {} if layout == 0 else Tour.ROUTES[course][layout-1]

static func valid_layout(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 3 and value == floor(value)

static func draw(course: String, draws: Dictionary) -> int:
	# A shuffled set of four lets regular players discover every local route.
	var bag: Array = draws.get(course, [])
	if bag.is_empty():
		bag = [0, 1, 2, 3]
		bag.shuffle()
		if bag.back() == draws.get(course + "_last", -1):
			var swap := randi_range(0, 2)
			bag[3] = bag[swap]
			bag[swap] = draws[course + "_last"]
	draws[course] = bag
	var selected: int = bag.pop_back()
	draws[course + "_last"] = selected
	return selected
