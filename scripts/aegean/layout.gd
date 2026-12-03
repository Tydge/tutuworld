extends RefCounted
## Horizontal dimensions in metres. The town follows the west rim of a volcanic island.
const SpaSites = preload("res://scripts/spa/sites.gd")
const CENTER := Vector2(165,-36)
const RADII := Vector2(235,200)
const QUAY_Z := 64.
const LOTS := ["aegean_myrtle","aegean_fig","aegean_pumice","aegean_terrace"]
const LOT_NAMES := ["桃金娘庭","无花果院","浮石花圃","山脊露台"]
const LOT_ORIGINS := [Vector2(44,-46),Vector2(76,-46),Vector2(44,-14),Vector2(76,-14)]
const LOT_LEVEL := 41.
const BLUE := "185da7"
# id, sign, neighbourhood (longitudinal location), distance from rim, architectural plan, use
const CIVIC := [
	["pilot","引港人的值房",64,10,"terrace","chart"],["linen","蓝门织衣馆",54,24,"vault","clothes"],
	["bread","石炉面包房",72,29,"terrace","bread"],["fish","鱼市晨摊",82,14,"vault","fish"],
	["inn","风信客舍",87,31,"vault","inn"],["oil","古榨油坊",35,17,"terrace","oil"],
	["potter","红土陶坊",34,38,"vault","pot"],["glass","炉边玻璃室",13,79,"terrace","glass"],
	["chapel","圣蓝穹礼堂",-8,19,"basilica","bells"],["music","里拉琴舍",-6,52,"vault","music"],
	["letter","海峡邮局",-27,44,"terrace","post"],["archive","旧航图馆",-31,15,"dome","chart"],
	["tea","香草茶室",-44,33,"vault","tea"],["books","回声书铺",-52,11,"terrace","books"],
	["botany","草木标本所",-64,49,"terrace","herbs"],["honey","百里香蜜坊",-81,27,"vault","honey"],
	["weave","石梭织室",19,58,"terrace","weave"],["perfume","橙花香料铺",45,61,"vault","herbs"],
	["sculpt","采石人小院",70,64,"terrace","sculpt"],["hall","三钟会馆",-32,64,"dome","bells"],
	["bath","暖泉歇脚处",-60,71,"vault","bath"],["guest","蓝窗客栈",-89,70,"terrace","inn"],
	["paint","海色画室",-95,7,"vault","paint"],["observatory","落日观测台",-113,36,"dome","stars"]]
# The compact Sania quarter uses the old town's party-wall spacing. Coordinates are
# authored to leave the three terrace lanes and each front door connected.
const SANIA_HOMES := [
	[-52,-52,"cape","pot"],[-52,-31,"courtlet","weave"],[-43,-29,"cape","chart"],
	[-34,-53,"courtlet","herbs"],[-34,-6,"cape","books"],[-25,-42,"cove","weave"],
	[-25,-18,"cape","sculpt"],[-25,3,"courtlet","pot"],[-16,-53,"cove","paint"],
	[-16,9,"cape","herbs"],[-6,-42,"cape","music"],[-4,-28,"cove","books"],
	[-8,-4,"cape","weave"],[-7,10,"cove","chart"],[4,-52,"cape","paint"],
	[3,-35,"courtlet","pot"],[6,-20,"cape","music"],[5,-4,"cove","sculpt"],
	[12,-46,"courtlet","books"],[12,5,"cape","herbs"]]
static var HOUSES:Array=neighbourhood()
const PLANS := {"terrace":"aegean_terrace","vault":"aegean_vault","dome":"aegean_dome","basilica":"aegean_dome","cape":"aegean_terrace","cove":"aegean_vault","courtlet":"aegean_terrace"}
const SIZES := {"terrace":Vector2(10,8),"vault":Vector2(9,8),"dome":Vector2(10,10),"basilica":Vector2(17,12),"cape":Vector2(7,6),"cove":Vector2(8,6),"courtlet":Vector2(7.5,6.5)}
static var centers: Array[Vector2]=[]
static var cells: Dictionary={}
static func headland(z:float) -> float:
	if z<=-119. or z>=-16.:return 0.
	return 39.*pow(sin(PI*(z+119.)/103.),1.6)
static func west(z: float) -> float:return cliff_crest(z)-headland(z)
static func cliff_crest(z: float) -> float:
	var t:=clampf((z-CENTER.y)/RADII.y,-1.,1.)
	return CENTER.x-RADII.x*sqrt(maxf(0.,1.-t*t))+7.*sin(z*.028)+3.*sin(z*.071)
static func east(z: float) -> float:
	var t:=clampf((z-CENTER.y)/RADII.y,-1.,1.)
	return CENTER.x+RADII.x*sqrt(maxf(0.,1.-t*t))+6.*sin(z*.044)-headland(z)
static func center(h: Array) -> Vector2:return Vector2(roundf(cliff_crest(h[2])+h[3]),h[2])
static func dock() -> Vector2:return Vector2(west(QUAY_Z)-3.,QUAY_Z)
static func can_walk(p: Vector3) -> bool:
	if not p.is_finite():return false
	if absf(p.z-QUAY_Z)<3. and p.x>dock().x-1. and p.x<west(p.z)+2.:return true
	return absf(p.z-CENTER.y)<RADII.y-1. and p.x>=west(p.z)+.7 and p.x<=east(p.z)-.7
# The pilgrim street drops in three flights from the upper flower court to the church door.
const SACRED_WAY:=[Vector3(-5,28.2,25),Vector3(-16,28.2,23),Vector3(-27,23.6,16),Vector3(-34,23.6,14),Vector3(-40,20.1,7),Vector3(-47,20.1,7),Vector3(-51,17.9,2),Vector3(-51,17.9,-1)]
const RIDGE_WALK := [Vector3(-5,28.2,25),Vector3(-.2,27.75,26.9),Vector3(5.8,26.28,27.4),Vector3(11.5,27.55,28.6),Vector3(19.4,30.95,29.5),Vector3(26.8,33.9,28.5),Vector3(34.9,36.7,30.8),Vector3(36.6,37.25,26.6)]
static var harbour_points:Array[Vector3]=[]
static func harbour_walk() -> Array[Vector3]:
	if harbour_points.is_empty():
		harbour_points.append(Vector3(dock().x+.8,1.16,QUAY_Z))
		for row in [[62.,1.52],[56.,2.45],[49.,3.85],[42.,5.64],[35.,7.49],[28.,9.72],[21.,11.85],[14.,14.17],[9.,16.10]]:
			harbour_points.append(Vector3(west(row[0])+5.45,row[1],row[0]))
		# Join at the church's level forecourt. Cutting across the descending
		# flight would present the harbour walker with its raised side edge.
		harbour_points.append_array([Vector3(-56.4,17.20,4.1),Vector3(-56.5,17.9,-.7),SACRED_WAY[-1]])
	return harbour_points
static func avenue(p:Vector2) -> Vector2:return along(p,SACRED_WAY)
static func along(p:Vector2,way:Array) -> Vector2:
	var best:=INF;var level:=0.
	for i in range(1,way.size()):
		var v:Vector3=way[i-1];var w:Vector3=way[i]
		var a:=Vector2(v.x,v.z);var b:=Vector2(w.x,w.z);var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
		var gap:=q.distance_squared_to(p)
		if gap<best:best=gap;level=lerpf(v.y,w.y,q.distance_to(a)/a.distance_to(b))
	return Vector2(sqrt(best),level)
static func neighbourhood() -> Array:
	var result:=CIVIC.duplicate(true)
	var candidates:Array=[["lantern_chapel","渔灯小堂",46,39,"dome","bells"]]
	for row in range(13):
		for col in range(7):
			# The trading hill is a compact neighbourhood. Beyond it the island opens to orchards.
			if col==6 or (col==5 and row in [0,1,2,10,11,12]):continue
			var zz:float=-111+row*16+(col%2)*3.
			var depth:float=8.+col*20.+3.*sin(row*1.8+col)
			var forms:Array=["terrace","vault","terrace","terrace","vault"]
			var uses:Array=["books","herbs","weave","pot","chart","paint","music","sculpt"]
			var titles:Array=["白榴院","墨蓝小筑","面海书屋","藤阴小院","赤陶居","橄榄巷居","织帆人家","柠檬花院"]
			candidates.append(["courtyard_%d_%d"%[row,col],titles[(row+col)%8]+" · "+str(row+1),zz,depth,forms[(row*2+col)%5],uses[(row*3+col)%8]])
	for h:Array in candidates:
		var p:=center(h);var margin:=(SIZES[h[4]] as Vector2)*.5
		if along(p,harbour_walk()).x<margin.x+3.15:continue
		if Rect2(38,-53,72,72).has_point(p) or avenue(p).x<9.:continue
		var clear:=true
		for existing:Array in result:
			var offset:=(p-center(existing)).abs();var half:Vector2=margin+SIZES[existing[4]]*.5
			if offset.x<half.x+3.1 and offset.y<half.y+8.:clear=false;break
		if clear:result.append(h)
	# The sheltered headland rises behind the church. Small adjoining houses follow its three irregular contours.
	for belt in range(3):
		for j in range(6):
			var zz:float=-103.+j*12.7+belt*2.1
			var rim:=headland(zz)
			if rim<18.:continue
			var depth:float=-rim*(.76-.26*belt)+.9*sin(j*2.8+belt)
			var kind:String=["cape","cove","courtlet"][(j+belt*2)%3]
			var row_:=["cape_%d_%d"%[belt,j],["旧染户","桨匠人家","风下小院","渔人故居","石砌客舍","制帆人家"][j]+" · "+str(belt+1),roundf(zz),depth,kind,["weave","chart","books","pot","herbs","paint"][j]]
			var front:float=roundf(zz)+SIZES[kind].y*.5+6.2
			row_[3]=maxf(depth,west(front)+5.1-cliff_crest(zz))
			var here:=center(row_);var clear:=true
			for existing:Array in result:
				var gap:Vector2=(here-center(existing)).abs()-(SIZES[kind]+SIZES[existing[4]])*.5
				if gap.x<1.4 and gap.y<5.6:clear=false;break
			if clear:result.append(row_)
	var streets:=["织帆巷","盐商阶街","石榴花巷","油坊横巷","蓝钟上街"]
	for i in SANIA_HOMES.size():
		var spec:Array=SANIA_HOMES[i]
		result.append(["sania_%02d"%i,streets[i/4]+" · "+["陶罐院","露台居","藤窗院","石榴院"][i%4],spec[1],spec[0]-cliff_crest(spec[1]),spec[2],spec[3]])
	return result
# Street residents yield in the narrow approach to a public door. Wall and
# ground collision remain authoritative throughout the passage.
static var door_approaches: Dictionary = {}
static func in_door_approach(p: Vector3) -> bool:
	if door_approaches.is_empty():
		for house: Array in HOUSES:
			var door := center(house) + Vector2(0, SIZES[house[4]].y * .5)
			for z in range(floori(door.y - 2.2), ceili(door.y + 7.0)):
				for x in range(floori(door.x - 2.25), ceili(door.x + 2.25)):
					door_approaches[Vector2i(x,z)] = true
	return door_approaches.has(Vector2i(floori(p.x),floori(p.z)))

static func base(x: float,z: float) -> float:
	var rim:=maxf(0.,x-west(z))
	var shoulder:=clampf((x+70.)*.255-z*.073+11.+sin(z*.017)*1.8,3.,46.)
	if headland(z)>0.:
		var depth:=x-west(z)
		shoulder+=headland(z)*.24*smoothstep(8.,76.,depth)
	var near_harbor:=Vector2(x-(dock().x+3.),(z-QUAY_Z)*.80).length()
	var low:=1.15+maxf(0.,near_harbor-5.5)*.28
	var town:=lerpf(minf(shoulder,low),shoulder,smoothstep(23.,67.,near_harbor))
	if Rect2(-72,-26,88,69).has_point(Vector2(x,z)):
		var ruler:=avenue(Vector2(x,z))
		town=lerpf(ruler.y,town,smoothstep(3.25,15.,ruler.x))
	if Rect2(-74,-7,52,83).has_point(Vector2(x,z)):
		var climb:=along(Vector2(x,z),harbour_walk())
		town=lerpf(climb.y,town,smoothstep(2.65,8.,climb.x))
	if rim>100.:town+=minf(rim-100.,180.)*.065*sin(z*.014+1.)
	return town
static func init_houses() -> void:
	if not centers.is_empty():return
	for i in HOUSES.size():
		var p:=center(HOUSES[i]);centers.append(p)
		var key:=Vector2i(floori(p.x/16.),floori(p.y/16.))
		for xx in range(-2,3):
			for zz in range(-2,3):
				var k:=key+Vector2i(xx,zz)
				if not cells.has(k):cells[k]=[]
				cells[k].append(i)
static func foot(x: float,z: float) -> float:
	var level:=base(x,z)
	# The northern olive terrace joins the street behind the observatory.
	# The older streets, stair foundations and their doorstep heights stay outside it.
	if z < -119. and x > -14. and x < 53. and z > -195. and SpaSites.landscape_distance("aegean",Vector2(x,z))<6.5:
		return SpaSites.landscaped_height("aegean",Vector2(x,z),level)
	if Rect2(-74,-7,52,83).has_point(Vector2(x,z)):
		var climb:=along(Vector2(x,z),harbour_walk())
		if climb.x<2.60:return climb.y
	if Rect2(-58,-9,61,43).has_point(Vector2(x,z)):
		var corridor:=avenue(Vector2(x,z))
		if corridor.x<3.5:return corridor.y
	if Rect2(-9,20,54,17).has_point(Vector2(x,z)):
		var ridge:=along(Vector2(x,z),RIDGE_WALK)
		if ridge.x<2.1:return ridge.y
	if x>34. and x<110. and z> -56. and z<16.:
		var delta:=Vector2(x,z).distance_to(Vector2(x,z).clamp(Vector2(41,-49),Vector2(103,9)))
		level=lerpf(LOT_LEVEL,level,smoothstep(0.,7.,delta))
	init_houses()
	var combined:=0.;var weights:=0.;var influence:=0.
	for i: int in cells.get(Vector2i(floori(x/16.),floori(z/16.)),[]):
		var c:=centers[i];var half_size:Vector2=SIZES[HOUSES[i][4]]*.5
		var local:=Vector2(x,z)-c
		var inside_gap:=(local.abs()-half_size-Vector2.ONE*.55).max(Vector2.ZERO).length()
		var apron:=6.85 if HOUSES[i][0] in ["sania_15","sania_18"] else 5.5
		var doorstep:=Vector2(maxf(absf(local.x)-2.15,0.),maxf(maxf(local.y-half_size.y-apron,-local.y+half_size.y),0.)).length()
		var gap:=minf(inside_gap,doorstep)
		if gap>=8.:continue
		var foundation:float=SACRED_WAY[-1].y if HOUSES[i][0]=="chapel" else base(c.x,c.y)
		if gap<.01:return foundation
		var blend:=1.-smoothstep(0.,8.,gap)
		combined+=(foundation-level)*blend*blend
		weights+=blend*blend
		influence=maxf(influence,blend)
	if weights>0.:level+=combined/weights*influence
	return level
static func point(p: Vector2) -> Vector3:return Vector3(p.x,foot(p.x,p.y),p.y)
static func arrival() -> Array:
	var d:=dock();return [d.x+.6,1.25,d.y]
static func shops() -> Dictionary:
	var result:={}
	for i in HOUSES.size():
		var h:Array=HOUSES[i]
		if h[5] in ["clothes","bread","fish","oil","honey","tea"]:
			result[h[5]]=center(h)+Vector2(-.9,(SIZES[h[4]] as Vector2).y*.5-1.65)
	return result
# NPCs roam the connected inhabited rim. Explorers can range over the whole island.
const NAVIGATION:=Rect2i(-124,-129,234,238)
