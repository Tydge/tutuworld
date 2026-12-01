extends RefCounted
const Track = preload("res://scripts/kart/track.gd")
const LAPS := 3
const GRID := 4
const GAS := 1
const BRAKE := 2
const LEFT := 4
const RIGHT := 8
const DRIFT := 16
const BOOST := 32
const RESET := 64
var track:Track
var cars := {}
var phase := "lobby"
var clock := 0.0
var countdown := 3.0
var cutoff := 300.0

func _init(course:String="coast", layout := 0) -> void:
	track=Track.new(course, layout)

func add_driver(id: String, title: String, species: String, bot: bool=false) -> void:
	var slot := cars.size()
	var s := -4.0-floori(slot/2.0)*4.4
	var tangent := track.tangent_at(s)
	var p := track.at_distance(s)+tangent.orthogonal()*(-1.6 if slot%2==0 else 1.6)
	cars[id] = {"name":title,"species":species,"bot":bot,"slot":slot,"p":p,"heading":tangent.angle(),
		"course":tangent.angle(),"speed":0.0,"s":s,"progress":s,"lap":0,"lap_start":0.0,
		"best":0.0,"last_lap":0.0,"finished":-1.0,"out":false,"drifting":false,"turn":0,
		"drift_time":0.0,"drift_armed":false,"mini_window":0.0,"boost":0.0,"boost_kind":"","charge":0.0,
		"air":0.,"vertical_speed":0.,"landing":0.,"tanks":0,"prev":0,"reset_cd":0.0,"impact":0.0,"hit_seq":0,"hit_pitch":0.0,"hit_roll":0.0,"hit_cd":0.0,"steer":0.0,"wrong":false}

func start(residents:Array=[]) -> void:
	if phase!="lobby":return
	var pool:=residents.duplicate() if not residents.is_empty() else preload("res://scripts/kart/city_racers.gd").roster()
	pool.shuffle()
	# Draw a varied field on the authority and give each heat a competitive rival.
	var field_form:=randf_range(.65,1.35)
	var strongest:Dictionary={}
	while cars.size()<GRID:
		var resident:Dictionary=pool.pop_back()
		var id:="bot_%d"%cars.size()
		add_driver(id,resident.name,resident.species,true)
		cars[id].skill=pow(randf(),field_form)
		if strongest.is_empty() or cars[id].skill>strongest.skill:strongest=cars[id]
		cars[id].npc=resident.npc
		cars[id].equipment=resident.equipment
	if not strongest.is_empty() and strongest.skill<.90:
		strongest.skill=randf_range(.90,1.)
	phase="countdown"

func order() -> Array:
	var ids := cars.keys()
	ids.sort_custom(func(a,b):
		var x: Dictionary=cars[a]
		var y: Dictionary=cars[b]
		if (x.finished>=0)!=(y.finished>=0):return x.finished>=0
		if x.finished>=0 and x.finished!=y.finished:return x.finished<y.finished
		if x.out!=y.out:return not x.out
		if x.progress!=y.progress:return x.progress>y.progress
		return x.slot<y.slot)
	return ids

func tick(dt: float, inputs: Dictionary) -> void:
	if phase=="countdown":
		countdown-=dt
		if countdown<=0:phase="racing"
		return
	if phase!="racing":return
	clock+=dt
	var playing := false
	for id in cars:
		var c: Dictionary=cars[id]
		if c.out or c.finished>=0:continue
		if c.get("away",false):
			c.speed=0.
			continue
		var bits := bot_input(c) if c.bot else int(inputs.get(id,0))
		drive(c,bits,dt)
		if c.progress>=track.length*(c.lap+1):
			c.lap+=1
			c.last_lap=clock-float(c.lap_start)
			c.lap_start=clock
			if c.best<=0 or c.last_lap<c.best:c.best=c.last_lap
			if c.lap==LAPS:
				c.finished=clock
				c.speed=0.
				if not c.bot:cutoff=minf(cutoff,clock+60.)
		if not c.bot and c.finished<0:playing=true
	separate_karts(dt)
	# Let racers who cross first watch the rest of the field.
	if not playing and cars.values().all(func(c):return c.out or c.finished>=0):phase="results"
	if clock>=cutoff:
		for c in cars.values():
			if c.finished<0:c.out=true
		phase="results"

## Soft bumper contact. A glancing pass moves the cars apart without spinning either driver.
func separate_karts(dt:float) -> void:
	var drivers:=cars.values()
	for i in drivers.size():
		var a:Dictionary=drivers[i]
		if a.out or a.finished>=0 or a.get("away",false):continue
		for j in range(i+1,drivers.size()):
			var b:Dictionary=drivers[j]
			if b.out or b.finished>=0 or b.get("away",false):continue
			var delta:Vector2=b.p-a.p
			if delta.length_squared()>8.:continue
			var axis:=track.tangent_at(a.s)
			var side:=axis.orthogonal()
			var lateral:=delta.dot(side)
			var along:=delta.dot(axis)
			var overlap_x:=1.92-absf(lateral)
			var overlap_z:=2.65-absf(along)
			if overlap_x<=0. or overlap_z<=0.:continue
			var normal:Vector2
			var push:float
			if overlap_x<=overlap_z:
				normal=side*(1. if lateral>=0 else -1.)
				push=overlap_x
			else:
				normal=axis*(1. if along>=0 else -1.)
				push=overlap_z
				var trailing:=a if along>=0 else b
				trailing.speed=move_toward(trailing.speed,minf(a.speed,b.speed),dt*13.)
			var relative:=Vector2.from_angle(a.course)*float(a.speed)-Vector2.from_angle(b.course)*float(b.speed)
			var closing:=relative.dot(normal)
			if closing>2.4:
				record_impact(a,normal*minf(closing/16.,1.))
				record_impact(b,-normal*minf(closing/16.,1.))
			var shift:=normal*minf(push*.5,dt*3.6)
			nudge(a,-shift)
			nudge(b,shift)

func nudge(car:Dictionary, shift:Vector2) -> void:
	var road:=track.sample(car.p+shift,car.s)
	if absf(road.side)>Track.WIDTH+.83:return
	car.p+=shift
	car.progress+=wrapf(float(road.s)-float(car.s),-track.length*.5,track.length*.5)
	car.s=road.s

func bot_input(c: Dictionary) -> int:
	var skill:=float(c.get("skill",.65))
	var ahead:=4.3+float(c.speed)*lerpf(.36,.48,skill)
	var aim_s:=float(c.s)+ahead
	var lane:=(float(c.slot)-1.5)*1.15
	var bend:=angle_difference(track.tangent_at(c.s+2.).angle(),track.tangent_at(aim_s+lerpf(3.,10.,skill)).angle())
	var severity:=absf(bend)
	# Aim toward the inside of a bend, then return to the grid lane on exit.
	lane=lerpf(lane,-signf(bend)*3.2,smoothstep(.18,.95,severity)*skill)
	var aim:=track.at_distance(aim_s)+track.tangent_at(aim_s).orthogonal()*lane
	var angle:=angle_difference(c.heading,(aim-Vector2(c.p)).angle())
	var pace:=lerpf(19.6,25.,skill)-smoothstep(.35,1.5,severity)*lerpf(4.,1.5,skill)
	if track.id=="aegean" and skill<.55:
		# Inexperienced local drivers lift before the blind crests and steep descents.
		var grade:=absf(track.elevation(aim)-track.elevation(c.p))/maxf(ahead,1.)
		pace-=lerpf(3.3,8.2,smoothstep(.025,.17,grade))*(1.-smoothstep(.04,.55,skill))
	var bits:=GAS if c.speed<pace else 0
	if c.speed>pace+1.5 and severity>.6:bits|=BRAKE
	if absf(angle)>lerpf(.055,.025,skill):bits|=RIGHT if angle>0. else LEFT
	if c.drifting:
		if c.drift_time<.20 or angle*c.turn>.055:
			bits|=DRIFT
		else:
			bits&=~(RIGHT|LEFT)
	elif c.speed>13. and c.boost<=0. and c.mini_window<=0. and severity>lerpf(1.12,.35,skill) and angle*bend>.05:
		bits|=DRIFT
	if c.mini_window>0. and severity<lerpf(.65,1.55,skill):
		if c.prev&GAS:bits&=~GAS
		else:bits|=GAS
	if c.tanks>0 and c.boost<=0. and not c.drifting and severity<lerpf(.15,.38,skill) and absf(angle)<.15:
		bits|=BOOST
	return bits

# An event is replicated once; sustained contact does not restart the animation.
func record_impact(c: Dictionary, toward: Vector2) -> void:
	if c.get("hit_cd",0.)>0.:return
	var forward:=Vector2.from_angle(c.heading)
	c.hit_pitch=clampf(toward.dot(forward),-1.,1.)
	c.hit_roll=clampf(forward.cross(toward),-1.,1.)
	c.hit_seq=int(c.get("hit_seq",0))+1
	c.hit_cd=.48

func drive(c: Dictionary, bits: int, dt: float, report_impact:bool=true) -> void:
	var pressed := bits & ~int(c.prev)
	c.prev=bits
	var turn := int(bool(bits&RIGHT))-int(bool(bits&LEFT))
	c.steer=move_toward(c.steer,turn,dt*7.)
	c.reset_cd=maxf(0.,c.reset_cd-dt)
	c.impact=maxf(0.,c.impact-dt)
	c.hit_cd=maxf(0.,float(c.get("hit_cd",0.))-dt)
	c.mini_window=maxf(0.,c.mini_window-dt)
	c.boost=maxf(0.,c.boost-dt)
	var pinned:=float(c.get("pinned_time",0.))
	if (pressed&RESET or pinned>=1.5) and c.reset_cd<=0.:
		c.pinned_time=0.
		var line := track.tangent_at(c.s)
		c.p=track.at_distance(c.s)
		c.heading=line.angle()
		c.course=c.heading
		c.speed=0.
		c.drifting=false
		c.mini_window=0.
		c.boost=0.
		c.reset_cd=1.
		c.wrong=false
		c.air=0.
		c.vertical_speed=0.
		c.landing=0.
		return
	if pressed&DRIFT:c.drift_armed=true
	elif not bits&DRIFT:c.drift_armed=false
	if c.drift_armed and turn!=0 and c.speed>7. and not c.drifting:
		c.drift_armed=false
		c.drifting=true
		c.turn=turn
		c.drift_time=0.
		c.mini_window=0.
	if c.drifting:
		c.drift_time+=dt
		if c.speed<5. or (c.drift_time>.12 and (turn==-int(c.turn) or (not bits&DRIFT and turn==0))):
			c.drifting=false
			if c.drift_time>=.18 and c.speed>6.:c.mini_window=.85
	if pressed&GAS and c.mini_window>0.:
		if c.boost<.63:
			c.boost=.63
			c.boost_kind="mini"
		c.mini_window=0.
	if pressed&BOOST and c.tanks>0:
		c.tanks-=1
		c.boost=2.0
		c.boost_kind="nitro"
	var top := 23.
	var target := top if bits&GAS else 0.
	var acceleration := (8.2 if c.speed>13. else 11.5) if bits&GAS else 2.25
	if c.boost>0.:
		target=33. if c.boost_kind=="nitro" else 29.
		acceleration=24.
	if bits&BRAKE:
		target=0.
		acceleration=20.
	if c.drifting:
		target=minf(target,18.)
		c.charge+=dt*(.31+absf(angle_difference(c.course,c.heading))*.32)
		if c.charge>=1.:
			if c.tanks<2:c.tanks+=1
			c.charge=fmod(c.charge,1.)
	var direction:=Vector2.from_angle(c.course)
	var ice:=track.ice_amount(c.s)
	var terrain_driving:=track.id != "coast" or track.layout > 0
	var grade:=0.
	if terrain_driving:
		grade=(track.elevation(c.p+direction*.70)-track.elevation(c.p-direction*.70))/1.4
		if bits&BRAKE:acceleration*=lerpf(1.,.57,ice)
		elif bits&GAS or c.boost>0.:
			acceleration=maxf(2.,acceleration-9.81*grade)
			target=maxf(0.,target-grade*12.)
		elif c.speed>.1:acceleration=maxf(-1.4,acceleration+9.81*grade)
	if c.get("air",0.)>.025:
		acceleration=minf(acceleration,.9)
	c.speed=maxf(0.,move_toward(c.speed,target,acceleration*dt))
	var yaw := float(c.steer)*lerpf(1.68,1.13,clampf(c.speed/top,0.,1.))
	if c.drifting:yaw=float(c.turn)*(1.34+.63*absf(c.steer))
	yaw*=lerpf(1.,.81,ice)*(.36 if c.get("air",0.)>.025 else 1.)
	c.heading=wrapf(c.heading+yaw*dt*clampf(c.speed/4.,0.,1.),-PI,PI)
	c.course=lerp_angle(c.course,c.heading,1.-exp(-dt*(2.65 if c.drifting else 10.)*lerpf(1.,.29,ice)*(.32 if c.get("air",0.)>.025 else 1.)))
	var next: Vector2=c.p+Vector2.from_angle(c.course)*float(c.speed)*dt
	var road := track.sample(next,c.s)
	var offset := absf(road.side)
	if offset>Track.WIDTH-1. and c.speed>12.:c.speed=move_toward(c.speed,12.,dt*9.)
	if offset>Track.WIDTH+.9:
		var normal: Vector2=-road.tangent.orthogonal()*signf(road.side)
		next=road.point+normal*(Track.WIDTH+.85)
		var velocity:=Vector2.from_angle(c.course)
		if velocity.dot(normal)>.04:
			var closing:=float(c.speed)*velocity.dot(normal)
			if report_impact and c.impact<=0. and closing>2.4:record_impact(c,normal*minf(closing/16.,1.))
			var along: Vector2=velocity.slide(normal)
			if along.length()>.12:
				c.course=along.angle()
				c.heading=lerp_angle(c.heading,c.course,.48)
			if c.impact<=0.:c.speed*=.65
			c.impact=.35
			c.marker_impact=false
			c.drifting=false
			c.mini_window=0.
	var advance:=wrapf(float(road.s)-float(c.s),-track.length*.5,track.length*.5)
	if track.pad_station >= 0.0 and advance > 0.0 and c.get("air",0.) < .4:
		var lateral: float = (next - Vector2(road.point)).dot(Vector2(road.tangent).orthogonal())
		if fposmod(track.pad_station - float(c.s), track.length) < advance and absf(lateral-track.pad_lane) < 2.0:
			if c.boost < 1.15:
				c.boost = 1.15
				c.boost_kind = "pad"
		for i in track.marker_stations.size():
			var marker := track.marker_stations[i]
			if absf(wrapf(float(road.s)-marker.x,-track.length*.5,track.length*.5)) > 3.0:continue
			var center := track.marker_centers[i]
			var separation := next - center
			if separation.length_squared() >= 1.45*1.45:continue
			# Yield toward the open middle lane on a square hit, so a stopped kart can accelerate out.
			var free_side: Vector2 = -Vector2(road.tangent).orthogonal()*signf(marker.y)
			var normal := (separation.normalized()+free_side*.75).normalized()
			if normal.length_squared()<.1:normal=free_side
			next = center + normal*1.46
			if c.impact <= 0.:
				c.speed *= .65
				if report_impact:record_impact(c,-normal*.45)
			c.impact=.32
			c.marker_impact=true
			c.course=lerp_angle(c.course,(Vector2(road.tangent)+free_side*.45).angle(),.45)
			road = track.sample(next,c.s)
			advance = wrapf(float(road.s)-float(c.s),-track.length*.5,track.length*.5)
	if terrain_driving:
		# While supported the wheels follow the road tangent. At a convex crest
		# gravity may no longer hold them down. Integrate until the next contact.
		var old_ground:=track.elevation(c.p)
		var new_ground:=track.elevation(next)
		var air:float=c.get("air",0.)
		var vz:float=c.get("vertical_speed",0.)
		var expected:=old_ground+air+vz*dt-.5*12.5*dt*dt
		c.landing=maxf(0.,float(c.get("landing",0.))-dt*2.8)
		if expected>new_ground+.0006 and c.speed>4.:
			c.air=expected-new_ground
			c.vertical_speed=vz-12.5*dt
		else:
			var support_v:float=grade*c.speed
			if air>.003:c.landing=clampf((support_v-vz)*.14,0.,1.)
			c.air=0.
			c.vertical_speed=(new_ground-old_ground)/maxf(dt,.001)
	# Only sustained throttle against a barrier qualifies. Braking, parking and
	# ordinary glancing contact must leave the chosen line alone.
	if c.impact>0. and bits&GAS and not bits&BRAKE and next.distance_squared_to(c.p)<dt*dt*.64:
		c.pinned_time=pinned+dt
	elif pinned>0.:c.pinned_time=0.
	c.progress+=advance
	c.s=road.s
	c.p=next
	c.wrong=c.speed>3. and Vector2.from_angle(c.course).dot(road.tangent)<-.35

func pack_state() -> Dictionary:
	var rows := {}
	for id in cars:
		var row: Dictionary=cars[id].duplicate()
		var p: Vector2=row.p
		row.p=[p.x,p.y]
		rows[id]=row
	return {"course":track.id,"layout":track.layout,"phase":phase,"clock":clock,"countdown":countdown,"cutoff":cutoff,"cars":rows}

func unpack_state(state: Dictionary) -> void:
	var course:String=state.get("course","coast")
	var layout := int(state.get("layout", 0))
	if track.id!=course or track.layout!=layout:track=Track.new(course, layout)
	phase=state.phase
	clock=state.clock
	countdown=state.countdown
	cutoff=state.cutoff
	cars=state.cars.duplicate(true)
	for c in cars.values():
		c.p=Vector2(c.p[0],c.p[1])

