extends RefCounted
## The baking survey chooses real streets in walking distance of each resident's home.
const Land = preload("res://scripts/aegean/layout.gd")
const People = preload("res://scripts/aegean/residents.gd")
const DIRECTIONS = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const DIAGONALS = [Vector2i(1,1), Vector2i(-1,1), Vector2i(-1,-1), Vector2i(1,-1)]

static func bake(nav:Node) -> Array:
	var routes:Array=[]
	var thresholds:Dictionary={}
	for h:Array in Land.HOUSES:
		var center:=Land.center(h);var size_:Vector2=Land.SIZES[h[4]]
		var door:=center+Vector2(0,size_.y*.5)
		for x in range(floori(door.x-1.5),ceili(door.x+1.5)+1):
			for z in range(floori(door.y-.65),ceili(door.y+5.5)+1):
				thresholds[Vector2i(x,z)]=true
	var used:Array[Vector2i]=[]
	for i in People.PEOPLE.size():
		var house:Array=Land.HOUSES[i]
		var door:=Land.center(house)+Vector2(3.65,Land.SIZES[house[4]].y*.5+2.85)
		var origin:=Vector2i(door.round())
		var best:=origin
		var score:=-INF
		for z in range(-13,14):
			for x in range(-13,14):
				if z*z+x*x>169:continue
				var c:=origin+Vector2i(x,z)
				if thresholds.has(c) or not nav.component_of.has(c):continue
				var total:=0
				var long_arms:=0
				for dir:Vector2i in DIRECTIONS:
					var length_:=clear_run(nav,c,dir)
					total+=length_
					if length_>=4:long_arms+=1
				if long_arms==0:continue
				var rank:=long_arms*2.3+total*.40-sqrt(float(z*z+x*x))*.57
				for other:Vector2i in used:
					rank-=maxf(0.,6.-other.distance_to(c))*1.7
				if rank>score:score=rank;best=c
		used.append(best)
		var points:=PackedVector3Array()
		points.append(Vector3(best.x,nav.floor_heights[best],best.y))
		var destinations:=walkable_region(nav,best)
		var selected:Array[Vector2i]=[best]
		for dir:Vector2i in DIRECTIONS+DIAGONALS:
			var choice:=best;var highest:=-INF
			for cell:Vector2i in destinations:
				if thresholds.has(cell):continue
				var offset:=Vector2(cell-best)
				if offset.length_squared()<12.:continue
				var spacing:=INF
				for old:Vector2i in selected:spacing=minf(spacing,old.distance_to(cell))
				if spacing<2.:continue
				var rank:=offset.dot(Vector2(dir).normalized())-absf(offset.length()-7.5)*.74+minf(spacing,4.)*.40
				if rank>highest:highest=rank;choice=cell
			if choice!=best:
				selected.append(choice)
				points.append(Vector3(choice.x,nav.floor_heights[choice],choice.y))
		routes.append(points)
	return routes

static func clear_run(nav:Node,c:Vector2i,dir:Vector2i) -> int:
	var last:=c
	for i in range(1,8):
		var next:=c+dir*i
		if not nav.component_of.has(next) or absf(nav.floor_heights[next]-nav.floor_heights[last])>.33:return i-1
		last=next
	return 7

static func walkable_region(nav:Node,origin:Vector2i) -> Array[Vector2i]:
	var queue:Array[Vector2i]=[origin]
	var visited:Dictionary={origin:true}
	var index:=0
	while index<queue.size():
		var c:=queue[index];index+=1
		for step:Vector2i in DIRECTIONS:
			var next:=c+step
			if visited.has(next) or origin.distance_squared_to(next)>100:continue
			if not nav.component_of.has(next) or absf(nav.floor_heights[next]-nav.floor_heights[c])>.38:continue
			visited[next]=true;queue.append(next)
	return queue
