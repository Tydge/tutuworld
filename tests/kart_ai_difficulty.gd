extends SceneTree
## Run with Godot --headless --path . --script tests/kart_ai_difficulty.gd
const Heat=preload("res://scripts/kart/heat.gd")
const STEP:=1./60.
var failures:=0

func _initialize() -> void:
	seed(60719)
	check_distribution()
	for course:String in Heat.Track.Courses.IDS:
		check_replay(course)
		check_races(course)
	print("KART_AI_DIFFICULTY_RESULT ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(1 if failures else 0)

func check(ok:bool, message:String) -> void:
	print("PASS " if ok else "FAIL ",message)
	if not ok:failures+=1

func field(course:String) -> Heat:
	var heat:=Heat.new(course)
	heat.add_driver("reference","试车手","bunny")
	heat.start()
	return heat

func check_distribution() -> void:
	var slots:=[[],[],[]]
	var fields_with_rival:=0
	var highs:=0
	var mixed:=0
	var stable:=true
	var peer:=Heat.new()
	for i in 100:
		var heat:=field("coast")
		var skills: Array[float]=[]
		for driver:Dictionary in heat.cars.values():
			if driver.bot:
				skills.append(driver.skill)
				slots[int(driver.slot)-1].append(driver.skill)
		if skills.max()>=.90:fields_with_rival+=1
		if skills.min()>.52:highs+=1
		if skills.min()<.30 and skills.max()>.72:mixed+=1
		peer.unpack_state(JSON.parse_string(JSON.stringify(heat.pack_state())))
		heat.start()
		for id in heat.cars:
			if heat.cars[id].bot:
				stable=stable and is_equal_approx(heat.cars[id].skill,peer.cars[id].skill)
	check(fields_with_rival==100 and highs>0 and mixed>=6,"Every field has a competitive rival and the remaining drivers vary")
	check(slots.all(func(values):return values.min()<.12 and values.max()>.88),"Each grid slot draws from the full skill range")
	check(stable,"The original authority draw survives repeat start and JSON snapshot replication")
	print("KART_AI_FIELDS sampled=100 with_rival=",fields_with_rival," competitive=",highs," mixed=",mixed)

func check_replay(course:String) -> void:
	var automatic:=Heat.new(course)
	var manual:=Heat.new(course)
	automatic.add_driver("driver","车手","bunny",true)
	manual.add_driver("driver","车手","bunny")
	automatic.phase="racing"
	manual.phase="racing"
	var bot:Dictionary=automatic.cars.driver
	var human:Dictionary=manual.cars.driver
	bot.skill=.94
	var exact:=true
	var boosts:=0
	for i in 8000:
		var before:Dictionary=bot.duplicate(true)
		var buttons:=automatic.bot_input(bot)
		if bot!=before or (buttons & ~(Heat.GAS|Heat.BRAKE|Heat.LEFT|Heat.RIGHT|Heat.DRIFT|Heat.BOOST))!=0:
			exact=false
			break
		if buttons&Heat.BOOST:boosts+=1
		automatic.tick(STEP,{})
		manual.tick(STEP,{"driver":buttons})
		for key in human:
			if key!="bot" and bot[key]!=human[key]:
				exact=false
				break
		if not exact or bot.finished>=0.:break
	check(exact and bot.finished>=0. and boosts>0,"Identical human inputs reproduce every physics step, nitro use and finish on "+course)

func reference_input(heat:Heat, car:Dictionary) -> int:
	var target:=heat.track.at_distance(car.s+10.5)
	var angle:=angle_difference(car.heading,(target-Vector2(car.p)).angle())
	var bits:=Heat.GAS
	if absf(angle)>.024:bits|=Heat.RIGHT if angle>0. else Heat.LEFT
	return bits

func check_races(course:String) -> void:
	var times:Array[float]=[]
	var experts_beat_reference:=0
	var icefield_contested:=0
	var max_rails:=0
	var wall_counts:Array[int]=[]
	var finishers:=0
	var controlled:Dictionary
	var mixed_skill:=false
	for run in 6:
		var heat:=field(course)
		var histories:={}
		for id in heat.cars:
			var car:Dictionary=heat.cars[id]
			histories[id]={"drifts":0,"nitro":0,"mini":0,"pad":0,"rails":0,"drifting":false,"boost":0.,"impact":0.}
			if run==0 and car.bot:car.skill=[.03,.52,.98][int(car.slot)-1]
		for i in 14000:
			heat.tick(STEP,{"reference":reference_input(heat,heat.cars.reference)})
			for id in heat.cars:
				var car:Dictionary=heat.cars[id]
				if not car.bot:continue
				var h:Dictionary=histories[id]
				if car.drifting and not h.drifting:h.drifts+=1
				if car.boost>h.boost:h[car.boost_kind]+=1
				if car.impact>h.impact and h.impact<=0. and not car.get("marker_impact",false):h.rails+=1
				h.drifting=car.drifting
				h.boost=car.boost
				h.impact=car.impact
			if heat.phase=="results":break
		var reference_time:float=heat.cars.reference.finished
		var best_rival:=INF
		for id in heat.cars:
			var car:Dictionary=heat.cars[id]
			if not car.bot:continue
			wall_counts.append(histories[id].rails)
			max_rails=maxi(max_rails,histories[id].rails)
			if car.finished<0. or car.lap!=Heat.LAPS:continue
			finishers+=1
			times.append(car.finished)
			best_rival=minf(best_rival,car.finished)
			if car.skill>.82 and car.finished<reference_time:experts_beat_reference+=1
		if best_rival<=reference_time:icefield_contested+=1
		if run==0:
			controlled={"steady_s":heat.cars.bot_1.finished,"mid_s":heat.cars.bot_2.finished,"expert_s":heat.cars.bot_3.finished,"reference_s":reference_time,"expert_drifts":histories.bot_3.drifts,"expert_nitro":histories.bot_3.nitro}
			mixed_skill=controlled.steady_s>controlled.mid_s+3. and controlled.mid_s>controlled.expert_s+3. and controlled.steady_s>reference_time and controlled.expert_s<reference_time
	wall_counts.sort()
	if course=="icefield":
		check(icefield_contested==6 and controlled.mid_s<controlled.reference_s,"Each icefield heat fields a front-runner and the mid-skill driver can keep pace")
	check(finishers==18,"All 18 opponents finish three laps on "+course)
	check(mixed_skill and experts_beat_reference>=1,"Strong opponents challenge a full-throttle reference while steady drivers finish later on "+course)
	check(controlled.expert_drifts>=3 and controlled.expert_nitro>0,"Skilled drivers earn and spend nitro through real drifts on "+course)
	check(wall_counts[wall_counts.size()/2]<=3 and max_rails<=10,"Wall contacts remain occasional over a three-lap race on "+course)
	print("KART_AI_RACES ",course," ",JSON.stringify({"range_s":[times.min(),times.max()],"finishers":finishers,"max_rail_contacts":max_rails,"median_rail_contacts":wall_counts[wall_counts.size()/2],"expert_wins_vs_reference":experts_beat_reference,"controlled_field":controlled}))
