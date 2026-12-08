extends RefCounted
## Build a short passing lane on the real walkable surface. The original street and
## the player's input stay intact, even when two people meet on the island ramp.
const Sites = preload("res://scripts/spa/sites.gd")
const LOOK_AHEAD := 8.5
const SPACING := 1.55
const RETRY := .55

static func clearance(actor:CharacterBody3D, player:CharacterBody3D) -> float:
	return actor.rig_profile.head_radii.x+player.rig_profile.head_radii.x+.13

static func flat(v:Vector3) -> Vector2:
	return Vector2(v.x,v.z)

## The head clearance also holds when a second player steps into a lane which was
## clear at planning time. Moving away from an already close player remains possible.
static func blocking_body(actor:CharacterBody3D, from:Vector3, to:Vector3, players:Array) -> CharacterBody3D:
	for player:CharacterBody3D in players:
		if not is_instance_valid(player) or player==actor or player.seated or player.sleeping or player.collision_layer==0:continue
		var gap:=to-player.position
		if absf(gap.y)>1.95 or gap.length_squared()>7.:continue
		var limit:=clearance(actor,player)-.06
		var previous:=flat(from-player.position).length_squared()
		var next:=flat(gap).length_squared()
		if next<limit*limit and next<previous-.00001:return player
	return null

static func can_advance(actor:CharacterBody3D, from:Vector3, to:Vector3, players:Array) -> bool:
	return blocking_body(actor,from,to,players)==null

static func floor_at(city:Node3D, expected:Vector3, space:PhysicsDirectSpaceState3D) -> Variant:
	if not city.can_walk(expected):return null
	var ray:=PhysicsRayQueryParameters3D.create(expected+Vector3.UP*.83,expected-Vector3.UP*1.02,8)
	var surface:=space.intersect_ray(ray)
	if surface.is_empty() or surface.normal.y<.66:return null
	return Vector3(expected.x,surface.position.y+.026,expected.z)

static func supported_between(city:Node3D, space:PhysicsDirectSpaceState3D, from:Vector3, to:Vector3) -> bool:
	var pieces:=ceili(flat(to-from).length()/.68)
	for i in range(1,pieces):
		var point:=from.lerp(to,float(i)/pieces)
		var ground:Variant=floor_at(city,point,space)
		if ground==null or absf(ground.y-point.y)>.16:return false
	return true

static func clear_segment(actor:CharacterBody3D, space:PhysicsDirectSpaceState3D, from:Vector3, to:Vector3) -> bool:
	var shapes:Array=actor.get_meta("spa_passing_shapes",[])
	if shapes.is_empty():
		for part in actor.get_children():
			if part is CollisionShape3D and not part.disabled:shapes.append(part)
		actor.set_meta("spa_passing_shapes",shapes)
	var cast:=PhysicsShapeQueryParameters3D.new()
	cast.margin=.024
	cast.collision_mask=5
	for part:CollisionShape3D in shapes:
		cast.shape=part.shape
		cast.transform=Transform3D(Basis.IDENTITY,from)*part.transform
		cast.motion=to-from
		if space.cast_motion(cast)[0]<.999:return false
		cast.transform.origin+=cast.motion
		cast.motion=Vector3.ZERO
		if not space.intersect_shape(cast,1).is_empty():return false
	return true

## Sample the actual path, including bends and elevation; never cut a corner to
## resume farther along a street than the points that have been checked.
static func sample_street(g:Dictionary, length_:float, stop:=Plane()) -> Dictionary:
	var p:Vector3=g.actor.position
	var track:PackedVector3Array=g.track
	var index:int=g.cursor
	var distance:=0.
	var points:=PackedVector3Array([p])
	while index<track.size() and distance<length_-.01:
		var target:=track[index]
		var left:=p.distance_to(target)
		if left<=.015:
			index+=1
			continue
		var step:=minf(minf(SPACING,left),length_-distance)
		var next:=p.move_toward(target,step)
		var crossed:=stop.is_point_over(next) and not stop.is_point_over(p)
		if crossed:
			var fraction:float=clampf(-stop.distance_to(p)/stop.normal.dot(next-p),0.,1.)
			step*=fraction
			next=p.lerp(next,fraction)
		p=next
		points.append(p)
		distance+=step
		if step>=left-.001:index+=1
		if crossed:break
	return {"points":points,"resume":index}

static func clear_of_players(actor:CharacterBody3D, from:Vector3, to:Vector3, players:Array) -> bool:
	var segment:=flat(to-from)
	var length_squared:=segment.length_squared()
	for player:CharacterBody3D in players:
		if not is_instance_valid(player) or player==actor or player.seated or player.sleeping or player.collision_layer==0:continue
		var t:=clampf(flat(player.position-from).dot(segment)/maxf(.00001,length_squared),0.,1.)
		var closest:=from.lerp(to,t)
		if absf(closest.y-player.position.y)>1.95:continue
		var closest_sq:=flat(closest-player.position).length_squared()
		var radius:=clearance(actor,player)-.06
		# A body which has already approached too closely may step away.
		if closest_sq<radius*radius and closest_sq<flat(from-player.position).length_squared()-.00001:return false
	return true

static func lane(city:Node3D, g:Dictionary, street:PackedVector3Array, side:Vector2, width:float, players:Array, first_bend:=Vector2.ZERO) -> PackedVector3Array:
	var path:=PackedVector3Array()
	var space:=city.get_world_3d().direct_space_state
	var previous:Vector3=g.actor.position
	for i in street.size()+1:
		var base:=street[mini(i,street.size()-1)]
		var offset:=Vector3(side.x,0.,side.y)*width if i<street.size() else Vector3.ZERO
		if i==0:offset+=Vector3(first_bend.x,0.,first_bend.y)
		var grounded:Variant=floor_at(city,base+offset,space)
		if grounded==null or not clear_of_players(g.actor,previous,grounded,players):return PackedVector3Array()
		if not supported_between(city,space,previous,grounded) or not clear_segment(g.actor,space,previous,grounded):return PackedVector3Array()
		path.append(grounded)
		previous=grounded
	return path

## Two residents may approach the same merge point from opposite shoulders.
## Keep one on its own side for a few more metres, then rejoin its original route.
static func staggered_merge(city:Node3D, g:Dictionary, other:CharacterBody3D, obstacles:Array) -> Dictionary:
	var actor:CharacterBody3D=g.actor
	var away:=flat(actor.position-other.position)
	var cursor:int=g.cursor
	var track:PackedVector3Array=g.track
	# At the bend the common waypoint can already be alongside both heads.
	# The new lane checks the ground from this actual position to the outgoing segment.
	if cursor+1<track.size() and flat(track[cursor]-actor.position).length()<2.1:
		cursor+=1
	var outgoing:={"actor":actor,"cursor":cursor,"track":track}
	for reach:float in [3.7,2.5,5.5,8.]:
		var street:=sample_street(outgoing,reach)
		var points:PackedVector3Array=street.points
		if points.size()<2:continue
		var heading:=flat(points[-1]-actor.position).normalized()
		var side:=Vector2(-heading.y,heading.x)
		if side.dot(away)<0.:side=-side
		for width:float in [.45,.95,1.65]:
			var path:=lane(city,g,points,side,width,obstacles)
			if not path.is_empty():return {"points":path,"cursor":0,"resume":street.resume}
	return {}

## The porch opens out from a narrow bridge. A straight shoulder may hit the
## bridge rail or the gatepost even though a curved path around the desk is free.
static func porch_passage(city:Node3D, g:Dictionary, players:Array, reach:float) -> Dictionary:
	var center:=Sites.center(city.map_id)
	var outward:=Sites.shore_direction(city.map_id)
	var crossway:=outward.cross(Vector3.UP)
	var start:Vector3=g.actor.position
	var along:float=(start-center).dot(outward)
	if along<14. or along>36. or absf((start-center).dot(crossway))>6.:return {}
	# Resume the surveyed street on the first part of the bridge. In Jade
	# the landing leads directly onto a steep ramp with a timber joint.
	var rejoin:=Sites.PORCH_END+1.25
	var end_plane:=Plane(outward,center+outward*rejoin) if along<rejoin-.02 else Plane()
	var street:=sample_street(g,maxf(reach+4.,13.),end_plane)
	var goal:Vector3=street.points[-1]
	var goal_along:float=(goal-center).dot(outward)
	if absf(goal_along-along)<2. or minf(along,goal_along)>25.5 or maxf(along,goal_along)<20.:return {}
	var space:=city.get_world_3d().direct_space_state
	# Each shoulder curves inside the bridge railing, outside the gatepost,
	# then back through the garden. A placed object or a body can close either.
	var shoulder:=[Vector2(.65,25.55),Vector2(1.55,24.63),Vector2(2.75,24.12),
		Vector2(3.65,23.65),Vector2(3.65,20.25),Vector2(3.4,18.86),Vector2(1.65,18.20),Vector2(0.,18.9)]
	if goal_along>along:shoulder.reverse()
	for side:float in [-1.,1.]:
		var points:=PackedVector3Array([start])
		for bend:Vector2 in shoulder:
			if bend.y<minf(along,goal_along)-4. or bend.y>maxf(along,goal_along)+4.:continue
			var sample:=center+outward*bend.y+crossway*bend.x*side
			sample.y=Sites.floor_height(city.map_id,sample)
			var ground:Variant=floor_at(city,sample,space)
			if ground!=null:points.append(ground)
		points.append(goal)
		# Work backwards so a dead end by the tip box never wins just because
		# it was the first bend reachable from the bridge.
		var next:=PackedInt32Array()
		next.resize(points.size());next.fill(-1)
		var end:=points.size()-1
		next[end]=end
		for i in range(end-1,-1,-1):
			for j in range(end,i,-1):
				if next[j]<0 or not clear_of_players(g.actor,points[i],points[j],players):continue
				if supported_between(city,space,points[i],points[j]) and clear_segment(g.actor,space,points[i],points[j]):
					next[i]=j
					break
		if next[0]<0:continue
		var path:=PackedVector3Array()
		var index:=0
		while index!=end:
			index=next[index]
			path.append(points[index])
		return {"points":path,"cursor":0,"resume":street.resume}
	return {}

## If the fixed shoulders are occupied, search the actual porch and ramp.
## Only a few candidate edges are checked each tick, even with several stuck guests.
const PORCH_CELL := .85
const PORCH_EDGE := 1.8
const PORCH_SEARCH_STEPS := 7

static func porch_detour(city:Node3D,g:Dictionary) -> Dictionary:
	if g.phase not in ["approach","return","exit"]:return {}
	var center:=Sites.center(city.map_id)
	var outward:=Sites.shore_direction(city.map_id)
	var crossway:=outward.cross(Vector3.UP)
	var start:Vector3=g.actor.position
	var along:float=(start-center).dot(outward)
	if along<17. or along>37. or absf((start-center).dot(crossway))>5.5:return {}
	var goals:Array[Dictionary]=[]
	for reach:float in [4.5,6.5,8.5,11.]:
		var street:=sample_street(g,reach)
		var point:Vector3=street.points[-1]
		if flat(point-start).length()<3.0:continue
		if goals.is_empty() or point.distance_squared_to(goals[-1].position)>.12:
			goals.append({"position":point,"resume":street.resume})
	if goals.is_empty():return {}
	var cell:=Vector2i(roundi((start-center).dot(crossway)/PORCH_CELL),roundi(along/PORCH_CELL))
	return {
		"center":center,"outward":outward,"crossway":crossway,"start":start,"goals":goals,
		"frontier":[cell],"positions":{cell:start},"costs":{cell:0.},"parents":{},
		"closed":{},"neighbors":[],"low":maxi(19,cell.y-11),"high":mini(47,cell.y+15)
	}

static func detour_priority(at:Vector3,goals:Array[Dictionary]) -> float:
	var distance:=INF
	for goal:Dictionary in goals:distance=minf(distance,at.distance_to(goal.position))
	return distance

static func detour_path(search:Dictionary,cell:Vector2i,goal:Dictionary) -> Dictionary:
	var path:=PackedVector3Array([goal.position])
	while search.parents.has(cell):
		path.append(search.positions[cell])
		cell=search.parents[cell]
	path.reverse()
	return {"points":path,"cursor":0,"resume":goal.resume}

static func step_porch_detour(city:Node3D,g:Dictionary,search:Dictionary,obstacles:Array) -> Dictionary:
	var actor:CharacterBody3D=g.actor
	var space:=city.get_world_3d().direct_space_state
	for attempt in PORCH_SEARCH_STEPS:
		if search.neighbors.is_empty():
			if search.frontier.is_empty():return {"done":true}
			var best:=0
			var score:=INF
			for i in search.frontier.size():
				var cell:Vector2i=search.frontier[i]
				var priority:float=search.costs[cell]+detour_priority(search.positions[cell],search.goals)
				if priority<score:
					best=i;score=priority
			var current:Vector2i=search.frontier.pop_at(best)
			search.current=current
			search.closed[current]=true
			var at:Vector3=search.positions[current]
			for goal:Dictionary in search.goals:
				var point:Vector3=goal.position
				if flat(point-at).length()>PORCH_EDGE:continue
				if clear_of_players(actor,at,point,obstacles) and supported_between(city,space,at,point) and clear_segment(actor,space,at,point):
					var path:=detour_path(search,current,goal)
					if clear_of_players(actor,actor.position,path.points[0],obstacles):
						return {"done":true,"path":path}
			for y in range(-1,2):
				for x in range(-1,2):
					var cell:=current+Vector2i(x,y)
					if not search.closed.has(cell) and absi(cell.x)<=5 and cell.y>=search.low and cell.y<=search.high:
						search.neighbors.append(cell)
			continue
		var next:Vector2i=search.neighbors.pop_back()
		var previous:Vector3=search.positions[search.current]
		var sample:Vector3=search.center+(search.crossway*next.x+search.outward*next.y)*PORCH_CELL
		sample.y=Sites.floor_height(city.map_id,sample)
		var ground:Variant=floor_at(city,sample,space)
		if ground==null or flat(ground-previous).length()>PORCH_EDGE:continue
		var traveled:float=search.costs[search.current]+ground.distance_to(previous)
		if traveled>=float(search.costs.get(next,INF)):continue
		if not clear_of_players(actor,previous,ground,obstacles) or not supported_between(city,space,previous,ground) or not clear_segment(actor,space,previous,ground):continue
		search.positions[next]=ground
		search.costs[next]=traveled
		search.parents[next]=search.current
		if next not in search.frontier:search.frontier.append(next)
	return {}

## At a corner, a player can approach across the resident's short current leg.
## Follow the actual street around the player's line of travel, then rejoin at
## the surveyed cursor. The straight shoulder checks still cover every bend.
static func crossing_lane(city:Node3D, g:Dictionary, players:Array, obstacles:Array) -> Dictionary:
	if g.phase not in ["approach","return"]:return {}
	var actor:CharacterBody3D=g.actor
	for player:CharacterBody3D in players:
		if not is_instance_valid(player) or player==actor or player.seated or player.sleeping or player.collision_layer==0:continue
		var intent:Vector2=player.walking_intent
		var relative:=actor.position-player.position
		if intent.length_squared()<.09 or absf(relative.y)>1.95:continue
		var forward:=intent.normalized()
		var distance:=flat(relative).dot(forward)
		var normal:=Vector2(-forward.y,forward.x)
		var spacing:=clearance(actor,player)+.18
		if distance<-.15 or distance>6. or absf(flat(relative).dot(normal))>spacing+.25:continue
		# Include the bend and enough of the outgoing street for the resident
		# to come back behind the traveler, even when the next waypoint is close.
		var street:=sample_street(g,maxf(6.5,distance+2.6))
		if street.points.size()<2:continue
		var left:=.35
		var right:=.35
		for point:Vector3 in street.points:
			var across:=flat(point-player.position).dot(normal)
			left=maxf(left,spacing-across)
			right=maxf(right,spacing+across)
		var options:=[left,-right] if left<=right else [-right,left]
		# If a neighbor occupies one shoulder, stepping straight across to the
		# other can catch the approaching player's head. Bend the first step
		# away from that player before joining the clear side of the street.
		for first_bend:Vector2 in [Vector2.ZERO,forward*spacing*.66]:
			for width:float in options:
				if absf(width)>4.5:continue
				var path:=lane(city,g,street.points,normal,width,obstacles,first_bend)
				if not path.is_empty():return {"points":path,"cursor":0,"resume":street.resume}
	return {}

static func plan(city:Node3D, g:Dictionary, players:Array, street_bodies:Array=[]) -> Dictionary:
	var obstacles:=players if street_bodies.is_empty() else street_bodies
	var actor:CharacterBody3D=g.actor
	var track:PackedVector3Array=g.track
	var index:int=g.cursor
	while index<track.size() and actor.position.distance_squared_to(track[index])<.16:index+=1
	if index>=track.size():return {}
	var step:=track[index]-actor.position
	var direction:=flat(step).normalized()
	if direction.length_squared()<.9:return {}
	var side:=Vector2(-direction.y,direction.x)
	var furthest:=-INF
	var left:=0.
	var right:=0.
	var oncoming:=false
	var slope:=step.y/maxf(.05,flat(step).length())
	for player:CharacterBody3D in players:
		if not is_instance_valid(player) or player==actor or player.seated or player.sleeping or player.collision_layer==0:continue
		var delta:=player.position-actor.position
		var gap:=flat(delta)
		var ahead:=gap.dot(direction)
		if ahead<-.45 or ahead>LOOK_AHEAD or absf(delta.y-clampf(slope,-.8,.8)*ahead)>2.05:continue
		var separation:=clearance(actor,player)
		var across:=gap.dot(side)
		if absf(across)>separation+.25:continue
		furthest=maxf(furthest,ahead)
		left=maxf(left,across+separation)
		right=maxf(right,separation-across)
		if ahead<5. and (flat(player.velocity).dot(direction)<-.6 or player.walking_intent.dot(direction)<-.2):oncoming=true
	if furthest==-INF:return crossing_lane(city,g,players,obstacles)
	var porch:=porch_passage(city,g,obstacles,furthest)
	if not porch.is_empty():return porch
	var street:=sample_street(g,clampf(furthest+2.65,3.4,LOOK_AHEAD+2.65))
	if street.points.size()<2:return {}
	# Pick the shoulder farther from the group. Try the other if a railing,
	# furniture or the edge of a cliff makes the first shoulder impassable.
	var options:=[left,-right] if left<=right else [-right,left]
	for width:float in options:
		var path:=lane(city,g,street.points,side,width,obstacles)
		if not path.is_empty():return {"points":path,"cursor":0,"resume":street.resume}
	var crossing:=crossing_lane(city,g,players,obstacles)
	if not crossing.is_empty():return crossing
	# If players fill the width of a bridge, step back towards the last wider
	# patch. A stationary group can wait here without being moved by the NPC.
	if oncoming:
		var back_index:=index-1
		while back_index>0 and actor.position.distance_to(track[back_index])<.5:back_index-=1
		var previous:=track[back_index] if back_index>=0 and actor.position.distance_to(track[back_index])>.5 else actor.position-step.normalized()*2.7
		var back:=actor.position.move_toward(previous,2.7)
		var space:=city.get_world_3d().direct_space_state
		var support:Variant=floor_at(city,back,space)
		if support!=null and actor.position.distance_to(support)>.35 and clear_of_players(actor,actor.position,support,obstacles) and supported_between(city,space,actor.position,support) and clear_segment(actor,space,actor.position,support):
			return {"points":PackedVector3Array([support]),"cursor":0,"resume":maxi(0,back_index+1),"retreat":true}
	return {}
