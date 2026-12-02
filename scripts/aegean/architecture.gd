extends RefCounted
const L=preload("res://scripts/aegean/layout.gd")
const M=preload("res://scripts/aegean/masonry.gd")
const G=preload("res://scripts/geometry.gd")
const P=preload("res://scripts/city/prop_collisions.gd")
const HEIGHT:=4.4
static func group(parent: Node3D,id: String,pos:=Vector3.ZERO) -> Node3D:
	var n:=Node3D.new();n.name=id;n.position=pos;parent.add_child(n);return n
static func marker(parent: Node3D,id: String,pos: Vector3) -> void:
	var n:=Marker3D.new();n.name=id;n.position=pos;parent.add_child(n)
static func shell_wall(room: Node3D,plan: Dictionary,row: Dictionary,center:Vector2,face: String,color: String,idx: int) -> void:
	var data:=preload("res://scripts/building/module_factory.gd").wall_data(plan,row,center)
	var a:=Vector2(data.a[0],data.a[1]);var b:=Vector2(data.b[0],data.b[1]);var mid:=(a+b)*.5
	var panel:=group(room,face,Vector3(mid.x,0,mid.y));panel.rotation.y=-atan2(b.y-a.y,b.x-a.x)
	var len_:=a.distance_to(b);var kit:=preload("res://scripts/aegean/facades.gd")
	kit.masonry(panel,len_,data.openings,HEIGHT,.18,color,Vector2i.ONE if face in ["Front","Rear"] else -Vector2i.ONE)
	for h:Dictionary in data.openings:
		var x:float=h.offset-len_*.5
		kit.opening(panel,x,h.bottom+.18,h.width,h.height,h.form)
		if h.type=="door":
			var hinge:=group(panel,"DoorLeaf",Vector3(x-h.width*.5+.07,.18,0));hinge.rotation.y=-PI*.55;kit.leaf(hinge,h.width-.14,h.height-.05)
			camera_screen(hinge,Vector3((h.width-.14)*.5,(h.height-.05)*.5,0),Vector3(h.width-.14,h.height-.05,.14))
		elif h.type=="window":
			camera_screen(panel,Vector3(x,.18+h.bottom+h.height*.5,0),Vector3(h.width*1.37,h.height,.54))
	if face=="Front" and idx%3!=1:
		var rng:=RandomNumberGenerator.new();rng.seed=285+idx
		var vine:=M.new();preload("res://scripts/aegean/flowers.gd").espalier(vine,rng,Vector3(-len_*.44,.09,.28),1.);vine.build(panel,"Bougainvillea")
static func camera_screen(parent:Node3D,at:Vector3,dimensions:Vector3) -> void:
	var body:=StaticBody3D.new();body.name="CameraScreen";body.collision_layer=4096;body.collision_mask=0
	parent.add_child(body)
	var shape:=BoxShape3D.new();shape.size=dimensions
	var collision:=CollisionShape3D.new();collision.shape=shape;collision.position=at;body.add_child(collision)
static func amphora(m: RefCounted,p: Vector3,scale_: float,hex: String) -> void:
	var s:=scale_;m.turned(p,Vector2.ONE*s,[Vector2(.20,.02*s),Vector2(.36,.14*s),Vector2(.49,.59*s),Vector2(.41,.86*s),Vector2(.17,1.04*s),Vector2(.16,1.19*s),Vector2(.23,1.23*s),Vector2(.13,1.23*s)],hex,16)
static func make(root: Node3D,h: Array,idx: int) -> void:
	var plan_id:String=L.PLANS[h[4]]
	var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/building_templates/"+plan_id+".json"))
	var footprint:Vector2=L.SIZES[h[4]]
	var base_floor:Dictionary=plan.elements[0]
	var original:=Vector2(base_floor.b[0]-base_floor.a[0],base_floor.b[1]-base_floor.a[1])
	if not footprint.is_equal_approx(original):
		var ratio:=footprint/original
		for row:Dictionary in plan.elements:
			for k in ["a","b","position"]:
				if row.has(k):row[k]=[139.+(row[k][0]-139.)*ratio.x,10.+(row[k][1]-10.)*ratio.y]
			if row.has("offset"):
				var wall:Dictionary=plan.elements.filter(func(part):return part.id==row.wall)[0]
				row.offset*=ratio.x if wall.a[1]==wall.b[1] else ratio.y
				if row.type=="window" and row.wall=="build_2" and footprint.x<8.1:row.offset=footprint.x-1.13
	var deck:Dictionary=plan.elements[0];var size_:=Vector2(deck.b[0]-deck.a[0],deck.b[1]-deck.a[1]);var roof:Dictionary=plan.elements.filter(func(row):return row.type=="roof")[0]
	var room:=Node3D.new();room.set_script(preload("res://scripts/aegean/room.gd"));room.floor_size=size_;room.wall_height=HEIGHT
	room.name="Shop_"+str(h[5]) if h[5] in L.shops() else "House_"+str(h[0])
	room.set_meta("house_id",h[0]);room.set_meta("build_template",plan_id);room.set_meta("use",h[5])
	root.add_child(room);room.position=L.point(L.center(h))
	var w:=size_.x;var d:=size_.y
	var rng:=RandomNumberGenerator.new();rng.seed=29383+idx*47
	var plaster:String=["f2e9d9","f1eadd","eae7dc","e5c69b","efe9df","e6c5b4","f0d5b5"][idx%7]
	foundation(room,w,d,plaster,idx)
	var ground:=M.new();ground.box(Vector3(0,.022,0),Vector3(w+.17,.17,d+.17),"d3c6b0")
	for row in range(4):
		for col in range(5):
			ground.box(Vector3((col-2)*w/5.,.109,(row-1.5)*d/4.),Vector3(w/5.-.032,.028,d/4.-.028),["e7ddc4","ddd2bb","e0d6c2"][(row+col)%3])
	ground.build(room,"LimestoneFloor")
	var slab:=StaticBody3D.new();slab.name="Slab";slab.collision_layer=8;room.add_child(slab)
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(w+.3,.3,d+.3);collision.shape=shape;collision.position.y=-.02;slab.add_child(collision)
	var wall_rows:Array=plan.elements.filter(func(row):return row.type=="wall")
	for side in wall_rows.size():shell_wall(room,plan,wall_rows[side],Vector2(139,10),["Front","Rear","West","East"][side],plaster,idx)
	var top:=group(room,"Roof");var roof_form:String=roof.form
	if h[0]=="chapel":roof_form="aegean_cathedral"
	elif h[4]=="courtlet":roof_form="aegean_loft"
	elif roof_form=="aegean_terrace" and idx%3!=0:roof_form="aegean_pergola" if idx%3==1 else "aegean_loft"
	room.set_meta("roof_form",roof_form)
	preload("res://scripts/aegean/rooftops.gd").create(top,roof_form,w,d,HEIGHT+.18)
	var sign:=G.text3d(room,h[1],Vector3(w*.30,2.91,d*.5+.24),21,Color("214973"));sign.name="ShopName";sign.visibility_range_end=24.;sign.double_sided=false
	var lamp:=M.new();lamp.box(Vector3(w*.32,2.94,d*.5+.265),Vector3(.66,.13,.15),"95673a")
	var glow:=M.new()
	for k in 2:
		var xx:=w*.32 if k==0 else -w*.38
		glow.box(Vector3(xx,2.43,d*.5+.25),Vector3(.21,.28,.20),"ffc470")
		lamp.box(Vector3(xx,2.27,d*.5+.25),Vector3(.28,.08,.25),"8a684b")
		lamp.box(Vector3(xx,2.61,d*.5+.25),Vector3(.31,.09,.28),"887558")
	lamp.build(room,"DoorLanterns")
	var luminous:=glow.build(room,"EveningGlow");luminous.material_override=G.mat("ffc785",.52,1.2)
	var furnishing:=group(room,"Furnishing")
	preload("res://scripts/aegean/interiors.gd").furnish(furnishing,h[5],w,d,idx)
## Footings and the lower retaining walls share the same whitewashed terrace as the doorway.
static func foundation(room:Node3D,w:float,d:float,paint:String,idx:int) -> void:
	var terrace:=M.new()
	var out:=.63 if idx%2 else .87
	var width_:=w+2.*out;var dep:=d+2.*out
	terrace.box(Vector3(0,-.38,0),Vector3(width_,.91,dep),paint)
	# Frame the indoor floor instead of burying another top within 3.5 mm of its tiles.
	var outer:=Vector2(width_+.12,dep+.12)
	var inner:=Vector2(w+.17,d+.17)
	var band:=(outer-inner)*.5
	for side in [-1.,1.]:
		terrace.box(Vector3(side*(inner.x+band.x)*.5,.077,0),Vector3(band.x,.085,outer.y),"e5dcca")
		terrace.box(Vector3(0,.077,side*(inner.y+band.y)*.5),Vector3(inner.x,.085,band.y),"e5dcca")
	# The approach is open across the front. On the downhill and side faces a short parapet defines the next lane.
	for side in [-1,1]:
		var x:float=side*(width_*.5-.08)
		terrace.box(Vector3(x,.32,-dep*.08),Vector3(.23,.48,dep*.77),"e4d9c5")
		terrace.box(Vector3(x,.59,-dep*.08),Vector3(.30,.083,dep*.77+.08),"eee5d6")
	var base:=terrace.build(room,"FoundationTerrace");base.visibility_range_end=190.
