extends RefCounted
const L=preload("res://scripts/aegean/layout.gd")
const M=preload("res://scripts/aegean/masonry.gd")
const G=preload("res://scripts/geometry.gd")
const Art=preload("res://scripts/aegean/architecture.gd")
static func build(root:Node3D) -> void:
	var n:=Art.group(root,"HarbourClimb");var m:=M.new();var faces:=PackedVector3Array();var path:=L.harbour_walk()
	for i in range(1,path.size()):
		var a:Vector3=path[i-1];var b:Vector3=path[i]
		var prev:Vector3=path[maxi(0,i-2)];var next:Vector3=path[mini(i+1,path.size()-1)]
		var e0:=(b-prev).cross(Vector3.UP).normalized()*1.98;var e1:=(next-a).cross(Vector3.UP).normalized()*1.98
		var steps_:=maxi(1,ceili(absf(a.y-b.y)/.16))
		for j in steps_:
			var f:=float(j)/steps_;var g:=float(j+1)/steps_
			var p:=a.lerp(b,f);var q:=a.lerp(b,g);var x:=e0.lerp(e1,f);var y:=e0.lerp(e1,g)
			var v0:=p-x;var v1:=p+x;var v2:=q+y;var v3:=q-y
			faces.append_array(PackedVector3Array([v0+Vector3.UP*.105,v1+Vector3.UP*.105,v2+Vector3.UP*.105,v0+Vector3.UP*.105,v2+Vector3.UP*.105,v3+Vector3.UP*.105]))
			var alt:=q.y+.11;v0.y=alt;v1.y=alt;v2.y=alt;v3.y=alt
			for k in 5:
				var lo:=k/5.;var hi:=(k+1)/5.;var left:=v0.lerp(v1,lo);var right:=v0.lerp(v1,hi)
				m.face(left,right,v3.lerp(v2,hi),v3.lerp(v2,lo),Vector3.UP,["cbc2ad","c7beab","d9ceba","c9bda8","d0c8b5"][(k+j)%5])
				m.face(left-Vector3.UP*.17,right-Vector3.UP*.17,right,left,(p-q).normalized(),"e3dac7")
		if i in [3,6,8]:
			var post:=a+e0*1.15
			m.box(post+Vector3.UP*.52,Vector3(.47,1.04,.47),"dfd4bd");m.box(post+Vector3.UP*1.07,Vector3(.58,.13,.58),"ede2c8")
			m.ellipsoid(post+Vector3.UP*1.27,Vector3(.17,.21,.17),"e5c28b")
	var terrain:=m.build(n,"PumiceSteps");var body:=StaticBody3D.new();body.collision_layer=8;terrain.add_child(body)
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(faces);var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision)
	for spec in [[path[1],"沿白石阶上行\n圣蓝穹礼堂　↑"],[path[5],"圣堂花街　↑\n织衣馆　→"]]:
		var marker:=Art.group(n,"PortDirection",spec[0]+Vector3(2.24,.05,0))
		G.box(marker,Vector3(0,.83,0),Vector3(.14,1.65,.16),G.mat("867357"))
		G.box(marker,Vector3(0,1.65,0),Vector3(2.,.81,.14),G.mat("355d77"))
		var name_:=G.text3d(marker,spec[1],Vector3(0,1.65,.082),17,Color("f2e9d0"));name_.visibility_range_end=22.
