extends RefCounted
const C = preload("res://scripts/spa/catalog.gd")
const Pools = preload("res://scripts/spa/pools.gd")

static func box(body:StaticBody3D,p:Vector3,size_:Vector3,yaw:float=0.) -> void:
	var shape:=BoxShape3D.new()
	shape.size=size_
	var node:=CollisionShape3D.new()
	node.shape=shape;node.position=p;node.rotation.y=yaw
	body.add_child(node)

static func attach(parent:Node3D,id:String) -> void:
	if not C.ITEMS.has(id) or parent.has_node("SpaSolid"):return
	var body:=StaticBody3D.new()
	body.name="SpaSolid";body.collision_layer=4;body.collision_mask=0
	if C.ITEMS[id].group=="pool":
		var pts:=C.pool_polygon(id)
		var height:=C.surface_height(id)+.11
		for i in range(0,pts.size(),2):
			var a:=Pools.outer(pts[i],.17)
			var b:=Pools.outer(pts[(i+2)%pts.size()],.17)
			var mid:=(a+b)*.5
			if Pools.entrance_gap(mid):continue
			var axis:=b-a
			box(body,Vector3(mid.x,height*.5,mid.y),Vector3(axis.length()+.05,height,.29),-atan2(axis.y,axis.x))
		# Keep walls on the obstacle layer, but expose a continuous walkable
		# surface on layer 8 to both actor feet probes and navigation height rays.
		var front:=-INF
		for p:Vector2 in pts:
			if absf(p.x)<1.13:front=maxf(front,p.y)
		var ramp:=StaticBody3D.new()
		ramp.name="PoolWalkSurface"
		ramp.collision_layer=8
		ramp.collision_mask=0
		parent.add_child(ramp)
		var crest:=C.surface_height(id)+.039
		ramp_piece(ramp,front+1.24,-.018,front+.04,crest)
		ramp_piece(ramp,front+.04,crest,front-.15,crest)
		ramp_piece(ramp,front-.15,crest,front-1.48,-.018)
	else:
		match id:
			"sauna":
				box(body,Vector3(0,2.04,-1.64),Vector3(4.25,4.08,.15))
				for s in [-1.,1.]:
					box(body,Vector3(s*2.08,1.98,-.57),Vector3(.14,3.90,2.18))
				box(body,Vector3(1.55,.39,.46),Vector3(.72,.73,.76))
				box(body,Vector3(-.11,.24,-.74),Vector3(3.3,.47,.79))
			"vending":box(body,Vector3(0,1.18,-.14),Vector3(1.53,2.32,1.00))
			"shower":box(body,Vector3(0,.94,-.73),Vector3(1.70,1.87,.15))
			"footbath":box(body,Vector3(0,.24,-.49),Vector3(3.25,.48,.65))
			"tea":box(body,Vector3(0,.44,-.28),Vector3(2.44,.88,.91))
			"waterfall":box(body,Vector3(0,1.15,-1.10),Vector3(2.94,2.29,.50))
			"steam":box(body,Vector3(0,.44,-.23),Vector3(1.68,.87,1.07))
			"bucket":
				for s in [-1.,1.]:box(body,Vector3(s*.99,1.41,-.06),Vector3(.17,2.78,.19))
			"scrub":box(body,Vector3(0,.26,-.53),Vector3(1.63,.50,.57))
			"bench":box(body,Vector3(0,.25,-.01),Vector3(3.1,.50,.87))
			"massage":box(body,Vector3(0,.30,-.10),Vector3(1.49,.60,1.55))
			"lounger":box(body,Vector3(0,.22,-.04),Vector3(1.46,.44,2.50))
			"entrance","noren","lanterns","wind_chime":
				var half_width:float={"entrance":2.12,"noren":1.22,"lanterns":1.91,"wind_chime":.95}[id]
				for s in [-1.,1.]:box(body,Vector3(s*half_width,1.16,0),Vector3(.20,2.33,.20))
			"raked_gravel","stone_steps":pass
			"screen":box(body,Vector3(0,1.,0),Vector3(3.58,2.,.19))
			"maple":box(body,Vector3(-.05,.62,.075),Vector3(.34,1.24,.35))
			"tip_box":box(body,Vector3(0,.54,0),Vector3(1.41,1.08,1.06))
			_:
				var size_:Vector2=C.ITEMS[id]["size"]
				box(body,Vector3(0,.42,0),Vector3(size_.x*.72,.84,size_.y*.70))
	if body.get_child_count()>0:parent.add_child(body)
	else:body.free()


static func ramp_piece(body:StaticBody3D,z1:float,y1:float,z2:float,y2:float) -> void:
	var points:=PackedVector3Array()
	for x in [-1.10,1.10]:
		points.append(Vector3(x,y1,z1))
		points.append(Vector3(x,y2,z2))
		points.append(Vector3(x,-.12,z1))
		points.append(Vector3(x,-.12,z2))
	var shape:=ConvexPolygonShape3D.new()
	shape.points=points
	shape.margin=.007
	var node:=CollisionShape3D.new()
	node.shape=shape
	body.add_child(node)
