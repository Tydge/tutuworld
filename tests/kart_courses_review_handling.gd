extends SceneTree
## Compare the same steering and braking inputs in real authority integration.
const Heat=preload("res://scripts/kart/heat.gd")
const STEP:=1./60.
var failures:=0

func _initialize() -> void:
	for course in Heat.Track.Courses.IDS:check_recovery(course)
	var ice=Heat.new("icefield")
	ice.add_driver("driver","试车手","bunny")
	if not ice.track.has_method("ice_amount"):
		check(false,"Ice surface exists on the authority")
		quit(1)
		return
	var track=ice.track
	var ice_s:float=track.length*.35
	var dry_s:float=track.length*.68
	check(track.ice_amount(ice_s)>.95 and track.ice_amount(dry_s)<.02,"Ice has a distinct entry and exit")
	var edge_samples:=0
	var max_change:=0.
	var previous:float=track.ice_amount(0.)
	for i in range(1,ceili(track.length)+1):
		var weight:float=track.ice_amount(i)
		if weight>.01 and weight<.99:edge_samples+=1
		max_change=maxf(max_change,absf(weight-previous))
		previous=weight
	check(edge_samples>=4 and max_change<.55,"Ice blends continuously at both boundaries")
	var brake_dry:=speed_after(ice,dry_s,0)-speed_after(ice,dry_s,Heat.BRAKE)
	var brake_ice:=speed_after(ice,ice_s,0)-speed_after(ice,ice_s,Heat.BRAKE)
	var dry_slip:=yaw_error(ice,dry_s)
	var ice_slip:=yaw_error(ice,ice_s)
	check(brake_ice>0. and brake_ice<brake_dry*.95,"Identical braking removes less speed on ice")
	check(ice_slip>dry_slip+.005,"Identical steering leaves more lateral slip on ice")
	print("KART_ICE_PHYSICS ",JSON.stringify({"dry_brake_loss_mps":brake_dry,"ice_brake_loss_mps":brake_ice,"dry_slip_rad":dry_slip,"ice_slip_rad":ice_slip,"edge_samples":edge_samples}))
	for course:String in ["valley","jade"]:
		var model=Heat.new(course)
		model.add_driver("driver","试车手","bunny")
		track=model.track
		var extrema:=[{"grade":-INF,"s":0.},{"grade":INF,"s":0.}]
		for i in ceili(track.length):
			var grade:float=(track.elevation(track.at_distance(i+1.))-track.elevation(track.at_distance(i-1.)))*.5
			if grade>extrema[0].grade:extrema[0]={"grade":grade,"s":i}
			if grade<extrema[1].grade:extrema[1]={"grade":grade,"s":i}
		var uphill:=speed_after(model,extrema[0].s,Heat.GAS)
		var downhill:=speed_after(model,extrema[1].s,Heat.GAS)
		check(extrema[0].grade>.035 and extrema[1].grade<-.035 and downhill>uphill+.02,"Matching throttle accelerates differently uphill and downhill on "+course)
		print("KART_SLOPE_PHYSICS ",course," ",JSON.stringify({"grades":extrema,"up_speed":uphill,"down_speed":downhill}))
	var valley=Heat.new("valley")
	valley.add_driver("driver","试车手","bunny")
	valley.start()
	var high:=0.
	var landing:=0.
	var airborne_frames:=0
	for i in 14000:
		var c:Dictionary=valley.cars.driver
		var aim:Vector2=valley.track.at_distance(c.s+10.5)
		var turn:=angle_difference(c.heading,(aim-Vector2(c.p)).angle())
		var gas:=Heat.GAS
		if absf(turn)>.024:gas|=Heat.RIGHT if turn>0. else Heat.LEFT
		valley.tick(STEP,{"driver":gas})
		if c.air>.025:airborne_frames+=1
		high=maxf(high,c.air)
		landing=maxf(landing,c.landing)
		if c.lap>=1:break
	check(airborne_frames>2 and high>.035 and landing>.01,"Real valley lap unloads over the crest and lands")
	print("KART_CREST_PHYSICS ",JSON.stringify({"max_air_m":high,"air_frames":airborne_frames,"landing":landing}))
	print("KART_COURSES_HANDLING_RESULT ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)

func check(ok:bool,message:String) -> void:
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",message)

func check_recovery(course:String) -> void:
	var model:=Heat.new(course)
	model.add_driver("driver","路肩试车手","bunny")
	var station:=model.track.length*.32
	var tangent:=model.track.tangent_at(station)
	for side:float in [-1.,1.]:
		var car:=rolling(model,station)
		car.p+=tangent.orthogonal()*side*6.7
		car.speed=0.
		var parked:Vector2=car.p
		for i in 90:model.drive(car,0,STEP)
		check(car.speed==0. and parked.distance_to(car.p)<.01,"Coasting from rest keeps either shoulder stationary on "+course)
		car.heading=(tangent.orthogonal()*side).angle()
		car.course=car.heading
		for i in 260:model.drive(car,Heat.GAS,STEP)
		check(car.progress>station+4.,"Sustained throttle escapes a nose-first barrier contact on "+course)
		var before:float=car.progress
		model.drive(car,Heat.RESET,STEP)
		check(is_equal_approx(before,car.progress) and car.p.distance_to(model.track.at_distance(car.s))<.02,"Manual recovery preserves race distance on "+course)

func rolling(model,s:float) -> Dictionary:
	var car:Dictionary=model.cars.driver.duplicate(true)
	car.s=s
	car.progress=s
	car.p=model.track.at_distance(s)
	car.heading=model.track.tangent_at(s).angle()
	car.course=car.heading
	car.speed=15.
	var grade:float=(model.track.elevation(model.track.at_distance(s+.25))-model.track.elevation(model.track.at_distance(s-.25)))/.5
	car.vertical_speed=grade*car.speed
	return car

func speed_after(model,s:float,input:int) -> float:
	var car:=rolling(model,s)
	for tick in 8:model.drive(car,input,STEP)
	return car.speed

func yaw_error(model,s:float) -> float:
	var car:=rolling(model,s)
	car.course=car.heading+.26
	for tick in 8:model.drive(car,Heat.RIGHT|Heat.GAS,STEP)
	return absf(angle_difference(car.course,car.heading))

