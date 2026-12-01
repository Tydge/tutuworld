extends RefCounted
## Stepped public courts below the bell tower. Courtyards and stairs connect real houses.
const Land = preload("res://scripts/aegean/layout.gd")
const Mason = preload("res://scripts/aegean/masonry.gd")
const Arch = preload("res://scripts/aegean/architecture.gd")
const Flowers = preload("res://scripts/aegean/flowers.gd")
const CORE = Rect2(-67,-59,91,74)
const TREAD = ["d3c8b8","d9cfbf","cbbfaf","d4c9b9"]

static func build(root:Node3D) -> void:
	var quarter:=Arch.group(root,"SaniaTerraces")
	var mesh:=Mason.new()
	var floors:=PackedVector3Array()
	var courts:Array[Dictionary]=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=61741
	for i in Land.HOUSES.size():
		var house:Array=Land.HOUSES[i]
		var center:=Land.center(house)
		if not CORE.has_point(center) or house[0]=="chapel":continue
		var size_:Vector2=Land.SIZES[house[4]]
		var floor_y:=Land.foot(center.x,center.y)+.15
		var forecourt:=Vector3(center.x,floor_y,center.y+size_.y*.5+1.80)
		courts.append({"point":forecourt,"width":size_.x,"index":i})
		make_court(mesh,floors,rng,center,size_,floor_y,i)
	for i in courts.size():
		var left:Dictionary=courts[i]
		var next:Dictionary={}
		for right:Dictionary in courts:
			var delta:Vector3=right.point-left.point
			if delta.x<4. or delta.x>16. or absf(delta.z)>3.75:continue
			if absf(delta.y)/delta.x>.44:continue
			if next.is_empty() or delta.x<next.point.x-left.point.x:next=right
		if not next.is_empty():link_courts(mesh,floors,left,next)
	ridge_gallery(quarter,mesh,floors,rng)
	mesh.build(quarter,"CourtsGalleriesAndStairLanes")
	var body:=StaticBody3D.new()
	body.collision_layer=8
	quarter.add_child(body)
	var shape:=ConcavePolygonShape3D.new()
	shape.backface_collision=true
	shape.set_faces(floors)
	var collision:=CollisionShape3D.new()
	collision.shape=shape
	body.add_child(collision)

static func paving(m:RefCounted,faces:PackedVector3Array,a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:String) -> void:
	m.face(a,b,c,d,Vector3.UP,color)
	faces.append_array(PackedVector3Array([a,b,c,a,c,d]))

static func make_court(m:RefCounted,faces:PackedVector3Array,rng:RandomNumberGenerator,c:Vector2,size_:Vector2,h:float,idx:int) -> void:
	var z:=c.y+size_.y*.5
	var x0:=c.x-size_.x*.5-.54
	var x1:=c.x+size_.x*.5+.54
	var far_z:=z+3.04
	var lip:=z-.07
	var tint:String=["e3d4bc","e6d8c4","dbd0be","ecdbc3"][idx%4]
	# These retaining faces meet the original grade below the house foundations.
	for row in [[Vector2(x0,c.y-size_.y*.5),Vector2(x0,far_z),Vector3.LEFT],[Vector2(x0,far_z),Vector2(x1,far_z),Vector3.BACK]]:
		var a:Vector2=row[0];var b:Vector2=row[1]
		var face_normal:Vector3=row[2]
		for band in 4:
			var p:=a.lerp(b,band*.25)
			var q:=a.lerp(b,(band+1)*.25)
			var near:=Vector2(face_normal.x,face_normal.z)*1.3
			var floor_p:=minf(h-.30,Land.foot(p.x+near.x,p.y+near.y)-.42)
			var floor_q:=minf(h-.30,Land.foot(q.x+near.x,q.y+near.y)-.42)
			m.face(Vector3(p.x,floor_p,p.y),Vector3(q.x,floor_q,q.y),Vector3(q.x,h,q.y),Vector3(p.x,h,p.y),face_normal,tint)
	for row in 2:
		for col in 5:
			var a:=Vector3(lerpf(x0,x1,col*.20),h+.018,lerpf(lip,far_z,row*.5))
			var b:=Vector3(lerpf(x0,x1,(col+1)*.20),a.y,a.z)
			var d:=Vector3(a.x,a.y,lerpf(lip,far_z,(row+1)*.5))
			paving(m,faces,a,b,Vector3(b.x,a.y,d.z),d,TREAD[(col+row+idx)%4])
	# Wide openings in the middle make a common alley in front of the blue doors.
	var side:float=-1. if idx%2==0 else 1.
	var end:=Vector3(c.x+side*(size_.x*.5-.46),h,far_z-.15)
	m.box(end+Vector3.UP*.32,Vector3(1.96,.64,.29),tint)
	m.box(end+Vector3.UP*.67,Vector3(2.03,.09,.35),"f1e7d3")
	if idx%3==0:
		Arch.amphora(m,end+Vector3(-side*.29,.72,0),.46,"bf9071")
		for sprig in 4:Flowers.spray(m,rng,end+Vector3(rng.randf_range(-.6,.1)*side,1.38+rng.randf_range(-.18,.16),.06),.30)
	elif idx%3==1:
		# Street benches are inset against the short walls. Each interior also has usable seating.
		m.box(end+Vector3(0,.37,-.29),Vector3(1.58,.13,.36),"b99a72")

static func link_courts(m:RefCounted,faces:PackedVector3Array,left:Dictionary,right:Dictionary) -> void:
	var a:Vector3=left.point
	var b:Vector3=right.point
	# Carry the lane over the gap from the edge of each level court.
	var run:=b-a
	var cut:float=minf(.30,left.width*.25/run.x)
	var end:float=1.-minf(.30,right.width*.25/run.x)
	var start:=a.lerp(b,cut)
	var finish:=a.lerp(b,end)
	start.y=a.y+.039;finish.y=b.y+.039
	var length_:=Vector2(finish.x-start.x,finish.z-start.z).length()
	if absf(finish.y-start.y)>length_*.55:return
	var edge:=(finish-start).cross(Vector3.UP)
	edge.y=0.;edge=edge.normalized()*1.05
	var steps_:=maxi(1,ceili(absf(finish.y-start.y)/.17))
	for i in steps_:
		var p:=start.lerp(finish,float(i)/steps_)
		var q:=start.lerp(finish,float(i+1)/steps_)
		var alt:=maxf(p.y,q.y)
		var l:=p-edge;var r:=p+edge;var rr:=q+edge;var ll:=q-edge
		faces.append_array(PackedVector3Array([l,r,rr,l,rr,ll]))
		l.y=alt;r.y=alt;rr.y=alt;ll.y=alt
		m.face(l,r,rr,ll,Vector3.UP,TREAD[i%4])
		var f:=(p-q).normalized() if q.y>p.y else (q-p).normalized()
		var v:=l if q.y>p.y else ll;var w:=r if q.y>p.y else rr
		m.face(v-Vector3.UP*.19,w-Vector3.UP*.19,w,v,f,"d8cbb6")
		for pair in [[l,ll,-edge],[r,rr,edge]]:
			var low_a:=minf(alt-.23,Land.foot(pair[0].x,pair[0].z)-.22)
			var low_b:=minf(alt-.23,Land.foot(pair[1].x,pair[1].z)-.22)
			m.face(Vector3(pair[0].x,low_a,pair[0].z),Vector3(pair[1].x,low_b,pair[1].z),pair[1],pair[0],pair[2].normalized(),"d5c7b2")

## The public skyline walk is the continuation of the street from the boat, not a separate viewpoint.
static func ridge_gallery(root:Node3D,m:RefCounted,faces:PackedVector3Array,rng:RandomNumberGenerator) -> void:
	var route:Array=Land.RIDGE_WALK
	for i in range(1,route.size()):
		var a:Vector3=route[i-1];var b:Vector3=route[i]
		var prev:Vector3=route[maxi(0,i-2)];var next:Vector3=route[mini(route.size()-1,i+1)]
		var l0:=(b-prev).cross(Vector3.UP).normalized()*1.63
		var l1:=(next-a).cross(Vector3.UP).normalized()*1.63
		var count:=maxi(1,ceili(absf(a.y-b.y)/.16))
		for j in count:
			var f:=float(j)/count;var g:=float(j+1)/count
			var p:=a.lerp(b,f);var q:=a.lerp(b,g)
			var lo:=p-l0.lerp(l1,f);var hi:=p+l0.lerp(l1,f)
			var rr:=q+l0.lerp(l1,g);var ll:=q-l0.lerp(l1,g)
			var lift:=Vector3.UP*.13
			faces.append_array(PackedVector3Array([lo+lift,hi+lift,rr+lift,lo+lift,rr+lift,ll+lift]))
			var top:=maxf(p.y,q.y)+.14
			lo.y=top;hi.y=top;rr.y=top;ll.y=top
			for k in 4:
				var u:=k*.25;var v:=(k+1)*.25
				m.face(lo.lerp(hi,u),lo.lerp(hi,v),ll.lerp(rr,v),ll.lerp(rr,u),Vector3.UP,TREAD[(k+j+i)%4])
			var first:=lo if q.y>=p.y else ll;var second:=hi if q.y>=p.y else rr
			m.face(first-Vector3.UP*.17,second-Vector3.UP*.17,second,first,(p-q).normalized() if q.y>=p.y else (q-p).normalized(),"d8cbbb")
		if i<4:continue # The weaving shop shares the lower street apron.
		var v:=a-l0*1.12;var w:=b-l1*1.12
		var side:=(-l0-l1).normalized()
		var gallery:=preload("res://scripts/aegean/sacred_way.gd")
		gallery.coping(m,v,w,side,.34,-.88,.56,"deceb8")
		if i in [4,6]:
			var planter:Vector3=v.lerp(w,.31)+Vector3.UP*.61
			Arch.amphora(m,planter,.64,"b58364")
			for sprig in 7:Flowers.spray(m,rng,planter+Vector3(rng.randf_range(-.41,.40),rng.randf_range(.75,1.12),rng.randf_range(-.25,.25)),.32)
	var waypoint:Vector3=route[4]+Vector3(.0,.11,2.35)
	m.box(waypoint+Vector3.UP*.59,Vector3(.13,1.18,.13),"8a7459")
	m.box(waypoint+Vector3.UP*1.30,Vector3(2.12,.57,.14),"47718a")
	var name_:=preload("res://scripts/geometry.gd").text3d(root,"圣堂花街　·　临海长廊",waypoint+Vector3(0,1.31,.078),16,Color("f4ebd7"))
	name_.visibility_range_end=21.
