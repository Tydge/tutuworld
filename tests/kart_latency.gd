extends SceneTree
## Run the real race input, service tick and packet handler on two delayed FIFO links.
const Race = preload("res://scripts/kart/race.gd")
const Service = preload("res://server/kart_service.gd")
const Heat = preload("res://scripts/kart/heat.gd")
const Codec = preload("res://scripts/services/packet_codec.gd")
const DT := 1.0 / 60.0
const DRIVER := "test"
const KEY := "test_heat"
var failures := 0

class Wire extends Node:
	var round_trip_ms := 0.
	var messages := []
	var pawns := {}
	var remote: Node
	func send(packet: Variant, snapshot: Dictionary = {}) -> void:
		messages.append(Codec.decode(Codec.encode(packet if snapshot.is_empty() else snapshot)))
	func state() -> Dictionary:
		return {"time":1200.}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)

func run() -> void:
	check_service()
	for layout in 4:
		for rtt in [20,50,66]:
			simulate(layout,rtt,false)
		simulate(layout,20,true)
	quit(int(failures > 0))

func simulate(layout: int, rtt: int, jitter: bool) -> void:
	var host := Wire.new()
	var client := Wire.new()
	client.remote = client
	client.round_trip_ms = rtt*1000.*DT
	host.pawns[DRIVER] = Node.new()
	host.pawns[DRIVER].set_meta("peer_id",1)
	var service := Service.new()
	var heat := service.new_heat("jade","jade",layout)
	service.heats[KEY] = heat
	service.membership[DRIVER] = KEY
	heat.ready[DRIVER] = true
	heat.model.add_driver(DRIVER,"试车","bunny")
	heat.model.phase = "racing"
	heat.model.cars[DRIVER].tanks = 1
	var race := Race.new()
	race.session = client
	race.heat_id = KEY
	race.online = true
	race.self_id = DRIVER
	race.initialized = true
	race.model.unpack_state(heat.model.pack_state())
	var up := []
	var down := []
	var resets := 0
	var max_pull := 0.
	var immediate := true
	var wrong_steer := 0
	var duplicate_boost := 0
	var boosted := false
	var keys := {"move_up":Heat.GAS,"move_left":Heat.LEFT,"move_right":Heat.RIGHT,"move_down":Heat.BRAKE,"jump":Heat.BOOST,"sprint":Heat.DRIFT}
	for i in 390:
		var bits := Heat.GAS if i<220 else Heat.BRAKE
		if i>=80 and i<91:bits |= Heat.LEFT
		if i>=96 and i<111:bits |= Heat.RIGHT
		if i>=121 and i<124:bits |= Heat.BOOST
		if i>=150 and i<165:bits |= Heat.LEFT | Heat.DRIFT
		for action in keys:
			if bits & keys[action]:Input.action_press(action)
			else:Input.action_release(action)
		race._physics_process(DT)
		var c: Dictionary = race.model.cars[DRIVER]
		if i==80:immediate = c.steer<0.
		if c.boost_kind=="nitro":boosted=true
		var delay := rtt >> 1
		for message in client.messages:
			up.append([i+delay+(2 if jitter and i%17<6 else 0),message])
		client.messages.clear()
		while not up.is_empty() and up.front()[0]<=i:
			service.input(DRIVER,up.pop_front()[1])
		service.update(host,DT)
		for message in host.messages:
			var extra := 0
			if jitter:extra = 23 if i>=97 and i<121 else (i*7)%6
			down.append([i+delay+extra,message])
		host.messages.clear()
		var before:Vector2 = c.p
		var forward := Vector2.from_angle(c.course)
		while not down.is_empty() and down.front()[0]<=i:
			race.receive(down.pop_front()[1])
		c = race.model.cars[DRIVER]
		if i>=80 and i<91 and c.steer>=0. or i>=103 and i<111 and c.steer<=0.:wrong_steer+=1
		if boosted and c.tanks>0:duplicate_boost+=1
		var pull:float = (before-Vector2(c.p)).dot(forward)
		if pull>.10:resets+=1
		max_pull=maxf(max_pull,pull)
	var gap:float = race.model.cars[DRIVER].p.distance_to(heat.model.cars[DRIVER].p)
	print("KART_LATENCY ",JSON.stringify({"layout":layout,"rtt_frames":rtt,"jitter":jitter,"wrong_steer_frames":wrong_steer,"boost_restored_frames":duplicate_boost,"pulls":resets,"max_pull_m":max_pull,"stopped_error_m":gap}))
	check(immediate and wrong_steer==0,"Turn on the first tick and never lose steering to older packets")
	check(boosted and duplicate_boost==0 and heat.model.cars[DRIVER].tanks==0,"One nitro press spends one tank without flicker")
	check(gap<.05,"Brake and converge to authority")
	check(resets==0,"No backwards correction over ten centimetres")
	for action in keys:Input.action_release(action)
	for child in [race.camera,race.marks,race.hud,race.cue,race.effects]:child.free()
	race.free()
	host.pawns[DRIVER].free()
	host.free()
	client.free()

func check_service() -> void:
	var host := Wire.new()
	var service := Service.new()
	var heat := service.new_heat("jade","jade")
	service.heats[KEY] = heat
	service.membership[DRIVER] = KEY
	heat.ready[DRIVER] = true
	heat.model.add_driver(DRIVER,"试车","bunny")
	heat.model.phase = "racing"
	var car:Dictionary=heat.model.cars[DRIVER]
	car.tanks=2
	service.input(DRIVER,{"heat_id":KEY,"seq":1,"bits":Heat.GAS})
	for invalid in [1,0,-1,1.5,"7",true,INF,NAN,2147483648]:
		service.input(DRIVER,{"heat_id":KEY,"seq":invalid,"bits":Heat.BOOST})
	service.input(DRIVER,{"heat_id":"other","seq":2,"bits":Heat.BOOST})
	service.input(DRIVER,{"heat_id":KEY,"seq":2,"bits":128})
	service.update(host,DT)
	check(car.tanks==2 and car.prev==Heat.GAS and heat.receipts[DRIVER].ack==1,"Ignore stale, invalid and foreign inputs")
	service.input(DRIVER,{"heat_id":KEY,"seq":2,"bits":Heat.BOOST})
	service.input(DRIVER,{"heat_id":KEY,"seq":3,"bits":0})
	for i in 4:service.update(host,DT)
	check(car.tanks==1 and car.prev==0 and heat.receipts[DRIVER].ack==3,"Coalesced tap and release each apply once")
	service.input(DRIVER,{"heat_id":KEY,"seq":1000000,"bits":Heat.LEFT})
	for i in 4:service.update(host,DT)
	check(is_equal_approx(heat.model.clock,9*DT) and car.prev==Heat.LEFT,"Sequence jumps cannot advance the race clock or stall the input queue")
	heat.input_at[DRIVER]=Time.get_ticks_msec()-950
	service.update(host,DT)
	check(car.prev==0,"Silent driver releases controls")
	service.disconnect_driver(host,DRIVER)
	check(heat.receipts.is_empty() and heat.inputs.is_empty(),"Reconnect starts a fresh input stream")
	host.free()
