extends "res://tests/kart_playtest_online.gd"
## Registers three real loopback clients into two simultaneous heats and checks
## authoritative tickets, NPC rosters, route replication and independent exits.
var packets:Dictionary={}

func watch(key:String,packet:Dictionary) -> void:
	if packet.get("type")=="kart_state":packets[key]=packet.duplicate(true)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(1)
		return
	OS.set_environment("TUTU_KART_FIXTURE_MAPS",JSON.stringify({"海风联机试车":"valley","联机验收0":"valley","联机验收1":"icefield"}))
	screenshots=Evidence.output_dir()
	if not await prepare_people() or not await connect_guest(0) or not await connect_guest(1):
		await finish_online()
		return
	session.online_message.connect(func(packet:Dictionary):watch("owner",packet))
	clients[0].message_received.connect(func(packet:Dictionary):watch("friend",packet))
	clients[1].message_received.connect(func(packet:Dictionary):watch("visitor",packet))
	var forbidden:Dictionary=await session.request_online("kart_join",{"course":"jade"})
	check(not forbidden.get("ok",true),"The authority refuses an unrelated course at the valley marshal")
	var owner:Dictionary=await session.request_online("kart_join")
	var friend:Dictionary=await clients[0].request("kart_join",{"course":"valley"})
	var visitor:Dictionary=await clients[1].request("kart_join",{"course":"icefield"})
	if not check(owner.get("ok",false) and friend.get("ok",false) and visitor.get("ok",false),"All three clients register at their local marshals"):
		await finish_online()
		return
	check(owner.get("origin_map")== "valley" and owner.get("course")=="valley" and visitor.get("origin_map")=="icefield" and visitor.get("course")=="icefield","Tickets preserve the registering region")
	check(owner.heat_id==friend.heat_id and owner.heat_id!=visitor.heat_id,"Only players who choose the same circuit share a starting grid")
	var again:Dictionary=await session.request_online("kart_join",{"course":"valley"})
	check(again.get("heat_id")==owner.heat_id,"A repeated registration retains its heat")
	check(owner.layout==0 and visitor.layout==0,"Clients without route-layout support receive their original circuits")
	check(owner.layout == friend.layout and again.layout == owner.layout and owner.layout == owner.snapshot.layout, "Shared lobby and repeated registration retain the authority's route draw")
	var valley:Dictionary={"heat_id":owner.heat_id}
	var ice:Dictionary={"heat_id":visitor.heat_id}
	await session.request_online("kart_ready",valley)
	await clients[1].request("kart_ready",ice)
	var early:Dictionary=await session.request_online("kart_start",valley)
	check(not early.get("ok",true),"A driver still entering the same heat holds its start")
	await clients[0].request("kart_ready",valley)
	var start:Dictionary=await session.request_online("kart_start",valley)
	var ice_start:Dictionary=await clients[1].request("kart_start",ice)
	check(start.get("ok",false) and ice_start.get("ok",false),"Separate heats start independently")
	var deadline:=Time.get_ticks_msec()+9000
	while Time.get_ticks_msec()<deadline:
		if racing_packet("owner") and racing_packet("friend") and racing_packet("visitor"):break
		await process_frame
	if racing_packet("owner") and racing_packet("friend") and racing_packet("visitor"):
		var model=Heat.new()
		model.unpack_state(packets.owner.state)
		check(model.track.id=="valley" and model.cars.size()==4,"The live client restores the valley course and its four grid positions")
		var other=Heat.new()
		other.unpack_state(packets.visitor.state)
		check(other.track.id=="icefield" and other.cars.size()==4,"The other heat independently restores its ice circuit")
		check(model.cars.has(owner_id) and model.cars.has(ids[0]) and not model.cars.has(ids[1]),"No real drivers leak across courses")
		var bots:=0
		var same:=true
		for id in model.cars:
			var car:Dictionary=model.cars[id]
			if car.bot:
				bots+=1
				var replicated:Dictionary=packets.friend.state.cars.get(id,{})
				same=same and replicated.get("name")==car.name and replicated.get("species")==car.species and replicated.get("equipment")==car.equipment
		check(bots==2 and same and model.cars.values().all(func(driver):return not driver.bot or driver.name in ["潘达","叶芽","溪豆"]),"Peers see the same authority-selected NPC names, species and clothes")
	else:check(false,"Both heats broadcast active race snapshots to their correct entrants")
	var recovered:=preload("res://server/kart_service.gd").new()
	var profiles:={}
	for id in [owner_id,ids[0],ids[1]]:profiles[id]=true
	recovered.restore(fixture_dir.path_join("state/kart-heats.json"),profiles)
	check(recovered.membership.get(owner_id)==owner.heat_id and recovered.membership.get(ids[0])==owner.heat_id and recovered.membership.get(ids[1])==visitor.heat_id,"Server restart preserves both independent heats and their reservations")
	if recovered.membership.has(owner_id):
		var saved:=recovered.ticket(owner_id)
		check(saved.snapshot.cars[owner_id].away and not saved.snapshot.cars[owner_id].out,"A recovered driver is reserved at the original grid position")
	var left:Dictionary=await clients[0].request("kart_leave",valley)
	var foreign:Dictionary=await clients[0].request("kart_start",ice)
	check(left.get("ok",false) and not foreign.get("ok",true),"A withdrawing driver cannot act in another course")
	var other_left:Dictionary=await clients[1].request("kart_leave",ice)
	check(other_left.get("ok",false),"The second course remains independently accessible")
	await session.request_online("kart_leave",valley)
	check(session.state().map_id=="valley" and snapshots[0].get("state",{}).get("map_id")=="valley" and snapshots[1].get("state",{}).get("map_id")=="icefield","Each withdrawing client retains its precise registration world")
	print("KART_COURSES_NETWORK_RESULT ","PASS" if failures==0 else "FAIL")
	await finish_online()

func racing_packet(peer:String) -> bool:
	return packets.has(peer) and packets[peer].get("state",{}).get("phase")=="racing"

