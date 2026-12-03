extends RefCounted
## Metres, centred on the model; +Z is the public approach and display front.
## Facilities give a seat surface for sitting poses and a floor mark for standing ones.

const SURFACE_SEATS := ["sauna","massage","footbath","lounger","scrub","bench"]
const POOLS := [
	["pool_cedar", "桧木桶汤", 4.8, 5.0, 86, 2, "铜箍束住一圈桧木板，竹引水口下留有两席。"],
	["pool_rock", "抱石野汤", 7.4, 6.6, 128, 4, "苔石环抱的温池，岸边有四处可以依靠的石座。"],
	["pool_tile", "琉璃方汤", 6.2, 5.6, 112, 3, "青瓷拼花围住三席宽池，入口铺了浅色石阶。"],
	["pool_moon", "月牙汤", 7.4, 6.0, 152, 3, "弯月般的白石岸在一侧内收，弯角留下安静的一席。"],
	["pool_lotus", "莲瓣汤", 6.5, 6.5, 174, 3, "浅粉石雕沿水畔舒展成八片莲瓣。"],
	["pool_terrace", "山岚叠泉", 7.2, 6.5, 188, 4, "后岸的小岩台层层落水，前岸始终平缓可达。"],
	["pool_obsidian", "黑曜六角汤", 6.2, 6.2, 162, 3, "玄武岩柱排成六角，浅铜线嵌在深色池沿。"],
	["pool_marble", "白崖回廊汤", 7.1, 6.4, 206, 4, "暖白石柱与蓝色镶边环抱椭圆水庭。"]
]

const FACILITIES := [
	["sauna", "桧木桑拿屋", 4.6, 4.0, 115, 2, "sauna", "坐到热石炉旁，蒸汽在屋檐下慢慢散开。"],
	["vending", "牛奶自动售货机", 1.8, 2.0, 72, 1, "drink", "选一瓶冰牛奶，灯箱亮起后从取货口拿走。"],
	["massage", "软垫按摩椅", 2.0, 2.5, 74, 1, "massage", "靠进厚坐垫，椅背轻颤，扶手上的灯随之亮起。"],
	["shower", "竹林冲淋架", 2.1, 2.1, 42, 1, "shower", "扳动铜阀，站在花洒落下的细水中。"],
	["footbath", "并坐足汤", 3.6, 2.5, 58, 2, "footbath", "坐在桧木长凳上把双脚放进浅浅的暖泉。"],
	["tea", "煎茶水屋", 2.8, 2.2, 58, 1, "tea", "在半帘茶屋接一盏热茶，茶壶升起细烟。"],
	["lounger", "藤编日光榻", 2.1, 3.1, 52, 1, "rest", "躺进弯曲的藤床与棉垫，仰面看看天空。"],
	["waterfall", "肩背瀑泉", 3.2, 3.2, 86, 1, "cascade", "石壁的宽出水口把温水浇向肩背。"],
	["steam", "草木蒸颜台", 2.0, 2.0, 49, 1, "aroma", "微微俯身，闻陶盆里草药升起的清香。"],
	["bucket", "木桶冷淋架", 2.5, 2.5, 55, 1, "cool", "拉下绳子，悬桶翻转，一阵清凉的水浇下来。"],
	["scrub", "木盆沐洗席", 2.1, 2.1, 38, 1, "wash", "坐到小凳上，舀一瓢皂香温水擦洗。"],
	["bench", "松木听风榻", 3.3, 1.8, 42, 2, "sit", "两人并排坐下，歇息、喝奶，或者闲聊。"]
]

const DECOR := [
	["stone_lantern", "雪见石灯笼", 1.7, 1.7, 32, "矮足宽檐，镂空的灯窗透出暖光。"],
	["bamboo", "青竹小景", 2.4, 1.8, 24, "细竹从方形石槽伸展，枝梢布满竹叶。"],
	["maple", "朱叶羽枫", 3.6, 3.3, 46, "深朱到金红的枫叶在镜头下投出细碎斑影。"],
	["pine", "岛松盆景", 3.1, 2.5, 46, "弯曲枝干托起三层针叶云片。"],
	["screen", "青海波竹屏", 3.6, 0.8, 24, "竹绳编出的庭院隔断，留出上方的雪景。"],
	["wind_chime", "玻璃风铃架", 2.4, 1.1, 23, "彩色短笺挂在透明感的玻璃铃下。"],
	["raked_gravel", "枯山水庭", 3.6, 2.5, 31, "细砂围着三块卧石梳成水纹。"],
	["stone_steps", "青石汀步", 2.1, 3.0, 14, "行走时踩过错落的圆石和细砾。"],
	["hydrangea", "绣球花屿", 2.4, 2.0, 27, "蓝紫花球沿着岩石开成一簇。"],
	["spring_deer", "竹筒添水", 2.0, 2.0, 33, "引泉的竹筒悬在石盆与卵石之上。"],
	["noren", "靛染暖帘", 3.0, 1.0, 24, "靛蓝开叉门帘下留有通行空间。"],
	["lanterns", "雨夜灯串", 4.2, 1.0, 38, "一弓弧线挑起五盏纸灯，夜里泛起琥珀光。"]
]

const WATERS := {
	"clear": {"name":"澄明清泉", "color":"69c5bf", "edge":"bde9d2", "description":"能透见石底，水面有细小的金色焦散。"},
	"milk": {"name":"绢白矿泉", "color":"c8d9d8", "edge":"eff5e7", "description":"乳白的泉面缓缓翻起淡青色矿纹。"},
	"yuzu": {"name":"柚香暖汤", "color":"b5ba65", "edge":"f1d892", "description":"清金色泉面上漂着带叶的整颗柚子。"},
	"herbal": {"name":"艾草青汤", "color":"719770", "edge":"c8d193", "description":"鼠尾草绿的水中有一簇簇漂叶。"},
	"sakura": {"name":"山樱花汤", "color":"d59eab", "edge":"f0d6ca", "description":"桃粉水面浮着轻轻起伏的花瓣。"},
	"mineral": {"name":"琥珀铁泉", "color":"b47a48", "edge":"e6be84", "description":"茶琥珀色的矿泉被波纹划出金色脉络。"},
	"soda": {"name":"蓝晶气泡泉", "color":"63a7b8", "edge":"c4e3e0", "description":"青蓝泉水中白色气泡连续冒起、破开。"},
	"lavender": {"name":"薰衣草香泉", "color":"aca2c5", "edge":"e0d8df", "description":"淡紫的泉面漂着几枝细细的紫色花穗。"}
}

static var ITEMS: Dictionary = _items()
static var _contours: Dictionary = {}

static func default_temperature(water: String) -> String:
	return "cold" if water == "soda" else "hot"

static func temperature_for(row: Dictionary) -> String:
	return row.get("temperature", default_temperature(row.get("water", "clear")))

static func uses_towel(kind: String) -> bool:
	return kind.begins_with("pool_") or kind in ["sauna", "shower", "footbath", "waterfall", "steam", "bucket", "scrub"]

static func _items() -> Dictionary:
	var result := {}
	for row: Array in POOLS:
		result[row[0]] = _item(row, "pool", row[5], "bathe", row[6])
	for row: Array in FACILITIES:
		result[row[0]] = _item(row, "facility", row[5], row[6], row[7])
	for row: Array in DECOR:
		result[row[0]] = _item(row, "decor", 0, "", row[5])
	result["entrance"] = _item(["entrance","温泉山门",5.2,1.8,0],"service",0,"entrance","大门是浴客入场、返程与开启施工的地方。")
	result["tip_box"] = _item(["tip_box","贝壳小费箱",1.8,1.6,0],"service",1,"tips","来客的谢意留在这里，任意玩家都能收取。")
	return result

static func _item(row: Array, group: String, capacity: int, action: String, description: String) -> Dictionary:
	return {"name":row[1], "group":group, "category":group, "size":Vector2(row[2],row[3]),
		"price":int(row[4]), "capacity":capacity, "action":action, "description":description}

static func approach(id: String) -> Vector3:
	if not ITEMS.has(id):
		return Vector3.ZERO
	var size: Vector2 = ITEMS[id]["size"]
	return Vector3(0,0,size.y*.5+.55)

static func surface_height(id: String) -> float:
	return .98 if id == "pool_cedar" else 1.01

static func slots(id: String) -> Array[Vector3]:
	var points: Array[Vector3] = []
	if not ITEMS.has(id):
		return points
	var count: int = ITEMS[id].capacity
	if ITEMS[id].group == "pool":
		var offsets: Array = {
			2:[Vector2(-.44,-.14),Vector2(.44,-.14)],
			3:[Vector2(-.44,-.21),Vector2(.10,-.49),Vector2(.54,.14)],
			4:[Vector2(-.44,-.30),Vector2(.37,-.36),Vector2(-.50,.28),Vector2(.48,.26)]}[count]
		if id == "pool_moon":
			offsets = [Vector2(-.49,-.29),Vector2(.16,-.35),Vector2(-.49,.37)]
		elif id == "pool_lotus":
			offsets[2] = Vector2(.47,.09)
		var size: Vector2 = ITEMS[id]["size"]
		for offset: Vector2 in offsets:
			points.append(Vector3(offset.x*size.x*.5,.055,offset.y*size.y*.5-.23))
		return points
	var coords: Array = {
		"sauna":[Vector3(-.88,.49,-.73),Vector3(.70,.49,-.73)],
		"vending":[Vector3(.0,0,.86)], "massage":[Vector3(0,.54,.02)],
		"shower":[Vector3(0,.06,.24)], "footbath":[Vector3(-.73,.50,-.37),Vector3(.73,.50,-.37)],
		"tea":[Vector3(.0,0,.75)], "lounger":[Vector3(0,.52,.02)],
		"waterfall":[Vector3(0,.08,.10)], "steam":[Vector3(0,0,.67)],
		"bucket":[Vector3(0,.06,.12)], "scrub":[Vector3(0,.33,.18)],
		"bench":[Vector3(-.72,.53,0),Vector3(.72,.53,0)],
		"tip_box":[Vector3(0,0,.96)]}.get(id,[])
	for point: Vector3 in coords:
		points.append(point)
	return points

static func slot_yaw(id: String, index: int) -> float:
	if ITEMS.has(id) and ITEMS[id].group == "pool":
		var points := slots(id)
		if index >= 0 and index < points.size():
			return atan2(-points[index].x,-points[index].z)
	if id in ["vending","tea","steam","scrub"]:
		return PI
	return 0.0

static func pool_polygon(id: String) -> PackedVector2Array:
	if _contours.has(id):
		return _contours[id]
	var polygon := PackedVector2Array()
	if not ITEMS.has(id) or ITEMS[id].group != "pool":
		return polygon
	var size: Vector2 = ITEMS[id]["size"]
	var r := (size - Vector2(.89,1.45))*.5
	for i in 64:
		var a := TAU*i/64.
		var c := cos(a)
		var s := sin(a)
		var p := Vector2(c,s)
		match id:
			"pool_rock": p *= .91+.044*sin(3.*a+.65)+.043*cos(5.*a-.6)
			"pool_tile": p = Vector2(signf(c)*pow(absf(c),.37),signf(s)*pow(absf(s),.37))
			"pool_moon": p.x -= .64*pow(maxf(0.,c),2.5)*(1.-absf(s))
			"pool_lotus": p *= .90+.09*cos(8.*a)
			"pool_terrace": p = Vector2(signf(c)*pow(absf(c),.58),signf(s)*pow(absf(s),.56))*(.92+.052*cos(6.*a+.4))
			"pool_obsidian": p *= cos(PI/6.)/cos(fposmod(a+PI/6.,TAU/6.)-PI/6.)
		polygon.append(p*r+Vector2(0,-.29))
	_contours[id] = polygon
	return polygon

static func pool_contains(id: String, point: Vector2) -> bool:
	var polygon := pool_polygon(id)
	return polygon.size() >= 3 and Geometry2D.is_point_in_polygon(point,polygon)
