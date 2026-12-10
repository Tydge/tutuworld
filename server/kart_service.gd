extends RefCounted
## Heats are short-lived. The saved position remains on the map where the driver registered.
const Heat = preload("res://scripts/kart/heat.gd")
const Registration = preload("res://scripts/kart/registration.gd")
const Track = preload("res://scripts/kart/track.gd")
var heats := {}
var membership := {}
var serial := 0
var course_draws := {}
var accumulator := 0.
var broadcast_elapsed := 0.
const BROADCAST_INTERVAL:=1./15.
const LOAD_GRACE_MS:=20000
const MAX_LOAD_MS:=90000
const RECONNECT_SECONDS:=600.
var journal_path:=""
var journal_elapsed:=0.
var journal_task:=-1

func new_heat(course:String,origin:String,layout:=0) -> Dictionary:
	return {"origin_map":origin,"model":Heat.new(course,layout),"inputs":{},"ready":{},"input_at":{},"receipts":{},"pulses":{},"looks":{},"send_looks":true,"loading":{},"detached":{}}

func save_heats(immediate:bool=true) -> void:
	if journal_path.is_empty():return
	if journal_task>=0:
		if not immediate and not WorkerThreadPool.is_task_completed(journal_task):return
		WorkerThreadPool.wait_for_task_completion(journal_task)
		journal_task=-1
	var active:={}
	for key:String in heats:
		var h:Dictionary=heats[key]
		if h.model.phase=="lobby":continue
		var entrants:Array=[]
		for id in h.model.cars:
			if membership.get(id,"")==key:entrants.append(id)
		active[key]={"origin_map":h.origin_map,"snapshot":h.model.pack_state(),"looks":h.looks,"entrants":entrants,"detached":h.detached.duplicate()}
	journal_elapsed=0.
	var record:={"saved_at":Time.get_unix_time_from_system(),"heats":active}
	if immediate:write_journal(journal_path,record)
	else:journal_task=WorkerThreadPool.add_task(write_journal.bind(journal_path,record))

static func write_journal(path:String,record:Dictionary) -> void:
	if not preload("res://scripts/services/atomic_file.gd").write(path,JSON.stringify(record,"",false,true),false):
		push_warning("未能写入赛车恢复记录。")

func restore(path:String,characters:Dictionary) -> void:
	journal_path=path
	if not FileAccess.file_exists(path):return
	var record=JSON.parse_string(FileAccess.get_file_as_string(path))
	var now:=Time.get_unix_time_from_system()
	if not record is Dictionary or not record.get("heats") is Dictionary:return
	var saved_at=record.get("saved_at")
	if not (saved_at is float or saved_at is int) or not is_finite(saved_at):return
	for key:String in record.heats:
		var saved=record.heats[key]
		if not saved is Dictionary or not preload("res://scripts/kart/race_checkpoint.gd").valid_state(saved.get("snapshot")):continue
		if not saved.get("origin_map") is String or Registration.course_for_map(saved.origin_map)!=saved.snapshot.course:continue
		if not saved.get("looks") is Dictionary or not saved.get("entrants") is Array or not saved.get("detached",{}) is Dictionary:continue
		var h:=new_heat(saved.snapshot.course,saved.origin_map)
		h.model.unpack_state(saved.snapshot)
		h.looks=saved.looks
		for id in saved.entrants:
			if not id is String or not characters.has(id) or not h.model.cars.has(id):continue
			var until=saved.get("detached",{}).get(id,saved_at+RECONNECT_SECONDS)
			if not (until is float or until is int) or not is_finite(until) or until<=now:
				if h.model.cars[id].finished<0.:h.model.cars[id].out=true
				continue
			membership[id]=key
			h.detached[id]=until
			h.ready[id]=true
			h.model.cars[id].away=true
		if not h.detached.is_empty():heats[key]=h
		serial=maxi(serial,key.trim_prefix("heat_").to_int())

func lock_pawn(pawn:CharacterBody3D) -> void:
	pawn.reset_network_motion()
	pawn.velocity=Vector3.ZERO
	pawn.is_running=false
	if not pawn.has_meta("kart_layer"):pawn.set_meta("kart_layer",pawn.collision_layer)
	pawn.collision_layer=0
	pawn.set_physics_process(false)

func resume(host:Node,id:String,pawn:CharacterBody3D) -> Dictionary:
	if not membership.has(id):return {}
	var h:Dictionary=heats[membership[id]]
	if h.detached.get(id,0.)<=Time.get_unix_time_from_system():
		leave(host,id)
		return {}
	h.detached.erase(id)
	h.model.cars[id].away=false
	h.ready[id]=true
	h.send_looks=true
	lock_pawn(pawn)
	return ticket(id)

func disconnect_driver(host:Node,id:String) -> void:
	if not membership.has(id):return
	var h:Dictionary=heats[membership[id]]
	if h.model.phase=="lobby":
		leave(host,id)
		return
	h.detached[id]=Time.get_unix_time_from_system()+RECONNECT_SECONDS
	h.model.cars[id].away=true
	h.inputs.erase(id)
	h.receipts.erase(id)
	h.input_at.erase(id)
	h.pulses.erase(id)
	save_heats()

func command(host: Node, id: String, verb: String, args: Dictionary) -> Dictionary:
	if verb=="kart_join":
		if membership.has(id):
			var current:=ticket(id)
			if str(args.get("course",current.course))!=current.course:return host.fail("请先退出当前比赛，再报名其他赛道。")
			return current
		var actor=host.actors[id]
		var pawn=host.pawns[id]
		var map_id: String=actor.state.map_id
		var marshal: Dictionary=host.maps[map_id].targets.get("kart_marshal",{})
		if marshal.is_empty() or pawn.position.distance_to(marshal.position)>3.6:
			return host.fail("请到本地发车员身旁报名。")
		var course:=Registration.course_for_map(map_id)
		if str(args.get("course",course))!=course:
			return host.fail("本地发车员仅受理%s巡回赛的报名。"%Registration.Routes.title(map_id))
		if not actor.job.is_empty() or not actor.state.get("net_pose",{}).is_empty() or host.building.owned_site(id)!="":
			return host.fail("请先结束手上的事情，再来报名。")
		var tour:bool=args.get("kart_layouts",false)==true
		var key:=""
		for existing in heats:
			var h=heats[existing].model
			if h.phase=="lobby" and h.track.id==course and h.cars.size()<Heat.GRID and (tour or h.track.layout==0):
				key=existing
				break
		if key=="":
			serial+=1
			key="heat_%d"%serial
			heats[key]=new_heat(course,map_id,Track.Courses.draw(course,course_draws) if tour else 0)
		membership[id]=key
		var now:=Time.get_ticks_msec()
		heats[key].loading[id]={"joined":now,"advanced":now,"percent":0}
		heats[key].model.add_driver(id,actor.actor_name(),actor.state.species)
		var equipment:Dictionary=actor.state.equipment.duplicate()
		var designs:=preload("res://scripts/appearance/clothing_designs.gd").worn(equipment,actor.state.get("clothing_designs",{}))
		heats[key].looks[id]={"equipment":equipment,"designs":designs}
		heats[key].send_looks=true
		lock_pawn(pawn)
		return ticket(id)
	if not membership.has(id):
		return {"ok":true} if verb=="kart_leave" else host.fail("这场比赛已经结束，请重新报名。")
	var key: String=membership[id]
	if str(args.get("heat_id",""))!=key:return host.fail("场次已改变，请返回当前比赛。")
	var heat: Dictionary=heats[key]
	match verb:
		"kart_ready":
			heat.ready[id]=true
			heat.loading.erase(id)
			heat.send_looks=true
		"kart_start":
			if heat.model.phase=="lobby":
				if heat.ready.size()!=heat.model.cars.size():return host.fail("同场车手正在入场，请稍候。")
				heat.model.start(preload("res://scripts/kart/city_racers.gd").roster(host.maps[heat.origin_map]))
				save_heats()
		"kart_leave":
			leave(host,id)
			host.send_snapshot(host.pawns[id].get_meta("peer_id"))
		_:return host.fail("未知的比赛操作。")
	return {"ok":true}

func ticket(id: String) -> Dictionary:
	var key: String=membership[id]
	return {"ok":true,"heat_id":key,"course":heats[key].model.track.id,"layout":heats[key].model.track.layout,"origin_map":heats[key].origin_map,"snapshot":heats[key].model.pack_state(),"looks":heats[key].looks}

func loading_progress(id:String,packet:Dictionary) -> void:
	if not membership.has(id) or membership[id]!=packet.get("heat_id"):return
	var h:Dictionary=heats[membership[id]]
	if not h.loading.has(id):return
	var percent=packet.get("percent")
	if not (percent is int or percent is float) or not is_finite(percent):return
	var state:Dictionary=h.loading[id]
	if percent>100. or percent<1. or int(percent)<=state.percent:return
	state.percent=int(percent)
	state.advanced=Time.get_ticks_msec()

func input(id: String, packet: Dictionary) -> void:
	var key: String=membership.get(id,"")
	if key=="" or key!=str(packet.get("heat_id","")):return
	var value: Variant=packet.get("bits")
	if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(value) or value<0 or value>127:return
	var heat: Dictionary=heats[key]
	var bits:=int(value)
	if packet.has("seq"):
		var seq:Variant=packet.seq
		if not (seq is int or seq is float) or not is_finite(seq) or seq!=floorf(seq) or seq<1 or seq>2147483647:return
		if not heat.receipts.has(id):
			heat.receipts[id]={"last":0,"ack":0,"held":0,"cursor":int(seq)-1,"queue":[]}
		var receipt:Dictionary=heat.receipts[id]
		if seq<=receipt.last:return
		receipt.last=int(seq)
		# Absorb up to three ticks of arrival jitter. A late packet takes
		# effect on the very next step. Never build up a long steering queue.
		receipt.cursor=clampi(receipt.cursor,int(seq)-4,int(seq)-1)
		receipt.queue.append(Vector2i(int(seq),bits))
		heat.input_at[id]=Time.get_ticks_msec()
		return
	if heat.receipts.has(id):return
	heat.input_at[id]=Time.get_ticks_msec()
	apply_input(heat,id,bits)

func apply_input(heat:Dictionary,id:String,bits:int) -> void:
	# Preserve short taps that begin and end between two authority steps.
	var before:=int(heat.inputs.get(id,0))
	heat.pulses[id]=int(heat.pulses.get(id,0))|(bits & ~before)
	heat.inputs[id]=bits

func advance_inputs(heat:Dictionary) -> void:
	for id in heat.receipts:
		var receipt:Dictionary=heat.receipts[id]
		receipt.cursor+=1
		if receipt.ack>0:receipt.held+=1
		while not receipt.queue.is_empty() and receipt.queue.front().x<=receipt.cursor:
			var sample:Vector2i=receipt.queue.pop_front()
			apply_input(heat,id,sample.y)
			receipt.ack=sample.x
			receipt.held=0

func update(host: Node, delta: float) -> void:
	if heats.is_empty():
		accumulator=0.
		return
	var now:=Time.get_unix_time_from_system()
	var now_ms:=Time.get_ticks_msec()
	var running:=false
	for key in heats.keys():
		var h:Dictionary=heats[key]
		for id in h.detached.keys():
			if h.detached[id]<=now:leave(host,id)
		if not heats.has(key):continue
		if h.model.phase=="lobby" and not h.ready.is_empty():
			for id in h.loading.keys():
				var load_state:Dictionary=h.loading[id]
				if now_ms-load_state.advanced<LOAD_GRACE_MS and now_ms-load_state.joined<MAX_LOAD_MS:continue
				if host.pawns.has(id):
					host.send(host.pawns[id].get_meta("peer_id"),{"type":"kart_expired","heat_id":key})
				leave(host,id)
		else:
			running=running or h.model.phase in ["countdown","racing"] and h.detached.size()<h.ready.size()
	journal_elapsed+=delta
	var record_results:=false
	accumulator+=minf(delta,.25)
	broadcast_elapsed+=delta
	while accumulator>=1./60.:
		accumulator-=1./60.
		for heat in heats.values():
			advance_inputs(heat)
			if heat.ready.is_empty() or heat.detached.size()==heat.ready.size():continue
			var controls: Dictionary=heat.inputs.duplicate()
			for id in controls:
				if Time.get_ticks_msec()-int(heat.input_at[id])>900:heat.inputs[id]=0
				controls[id]=int(heat.inputs[id])|int(heat.pulses.get(id,0))
			var was_racing:bool=heat.model.phase=="racing"
			heat.model.tick(1./60.,controls)
			if was_racing and heat.model.phase=="results":record_results=true
			heat.pulses.clear()
	if record_results or running and journal_elapsed>=2.:save_heats(record_results)
	if broadcast_elapsed<BROADCAST_INTERVAL:return
	broadcast_elapsed=fmod(broadcast_elapsed,BROADCAST_INTERVAL)
	for key in heats:
		var heat: Dictionary=heats[key]
		var message:={"type":"kart_state","heat_id":key,"state":heat.model.pack_state(),"ready":heat.ready.size(),"world_time":host.state().time}
		if heat.send_looks:
			message.looks=heat.looks
			heat.send_looks=false
		for id in heat.model.cars:
			if membership.get(id,"")!=key or not host.pawns.has(id) or heat.detached.has(id):continue
			var outgoing:=message.duplicate()
			if heat.receipts.has(id):
				outgoing.input_ack=heat.receipts[id].ack
				outgoing.input_held=heat.receipts[id].held
			host.send(host.pawns[id].get_meta("peer_id"),outgoing)

func leave(host: Node, id: String) -> void:
	if not membership.has(id):return
	var key: String=membership[id]
	membership.erase(id)
	var heat: Dictionary=heats[key]
	for table in [heat.ready,heat.inputs,heat.pulses,heat.input_at,heat.receipts,heat.loading,heat.detached]:table.erase(id)
	var h=heat.model
	if h.phase=="lobby":
		heat.looks.erase(id)
		heat.send_looks=true
		h.cars.erase(id)
		# Compact the grid after departures so newcomers always get a free lane.
		var roster: Dictionary=h.cars.duplicate()
		h.cars.clear()
		for driver in roster:h.add_driver(driver,roster[driver].name,roster[driver].species)
	elif h.cars[id].finished<0:
		h.cars[id].out=true
		h.cars[id].speed=0.
	if key not in membership.values():heats.erase(key)
	if h.phase!="lobby":save_heats()
	if host.pawns.has(id):
		var pawn=host.pawns[id]
		var landing:Dictionary=host.safe_position(heat.origin_map,pawn.position,id,pawn)
		if not landing.is_empty():pawn.position=landing.position
		host.actors[id].state.player_position=host.vector_array(pawn.position)
		pawn.collision_layer=pawn.get_meta("kart_layer",2)
		if pawn.has_meta("kart_layer"):pawn.remove_meta("kart_layer")
		pawn.reset_network_motion()
		pawn.set_physics_process(true)

