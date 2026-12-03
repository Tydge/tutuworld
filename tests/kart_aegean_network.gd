extends "res://tests/kart_playtest_online.gd"
## Two independent clients book four successive Aegean heats on a private WebSocket server.
var observations:Dictionary={}
var positions:Dictionary={}

func watch(peer:String, packet:Dictionary) -> void:
	if packet.get("type")=="kart_state":observations[peer]=packet
	if packet.get("type","")=="motion":
		var self_id:String=owner_id if peer=="owner" else ids[0]
		for actor:Dictionary in packet.get("actors",[]):
			if actor.get("id","")==self_id:positions[peer]=actor;break

func walk_back_to_marshal(peer:String) -> bool:
	# Players may dismount just outside the registration radius when the quay is crowded.
	positions.erase(peer)
	var end:=Time.get_ticks_msec()+5000
	var generation:=-1
	var sequence:=0
	var station:Vector3=preload("res://scripts/kart/registration.gd").location("aegean")
	var transport:Node=session.remote if peer=="owner" else clients[0]
	while Time.get_ticks_msec()<end:
		if not positions.has(peer):await process_frame;continue
		var row:Dictionary=positions[peer]
		var xyz:Array=row.position
		var here:=Vector3(xyz[0],xyz[1],xyz[2])
		if here.distance_to(station)<3.0:return true
		if int(row.generation)!=generation:
			generation=int(row.generation)
			sequence=int(row.ack)
		var direction:=(station-here).slide(Vector3.UP).normalized()
		var inputs:=[]
		for step in 3:
			sequence+=1
			inputs.append({"seq":sequence,"direction":[direction.x,0.,direction.z],"running":false,"jump":false})
			await physics_frame
		transport.send({"type":"motion","generation":generation,"inputs":inputs})
	return false

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(1)
		return
	OS.set_environment("TUTU_KART_FIXTURE_MAPS",JSON.stringify({"海风联机试车":"aegean","联机验收0":"aegean"}))
	screenshots=Evidence.output_dir()
	if not await prepare_people() or not await connect_guest(0):
		await finish_online()
		return
	session.online_message.connect(func(packet:Dictionary):watch("owner",packet))
	clients[0].message_received.connect(func(packet:Dictionary):watch("guest",packet))
	var layouts:={}
	for draw in 4:
		if draw>0:
			if not check(await walk_back_to_marshal("owner") and await walk_back_to_marshal("guest"),"Returning drivers approach the marshal again"):break
		var owner:Dictionary=await session.request_online("kart_join",{"course":"aegean","kart_layouts":true})
		var guest:Dictionary=await clients[0].request("kart_join",{"course":"aegean","kart_layouts":true})
		if not check(owner.get("ok",false) and guest.get("ok",false),"Both local drivers can enter the caldera heat"):
			print("Registration replies ",owner.get("message","OK")," / ",guest.get("message","OK"));break
		var heat_key:String=owner.heat_id
		var layout:=int(owner.layout)
		check(guest.heat_id==heat_key and guest.layout==layout and not layouts.has(layout),"Both entrants receive the same unused route")
		layouts[layout]=true
		var args:={"heat_id":heat_key}
		await session.request_online("kart_ready",args)
		await clients[0].request("kart_ready",args)
		var start:Dictionary=await session.request_online("kart_start",args)
		if not check(start.get("ok",false),"The regional starting grid accepts both drivers"):break
		var end:=Time.get_ticks_msec()+10000
		while Time.get_ticks_msec()<end and not (racing("owner",heat_key) and racing("guest",heat_key)):await process_frame
		if not check(racing("owner",heat_key) and racing("guest",heat_key),"Both clients observe the caldera race start"):break
		var state:Dictionary=observations.guest.state
		check(state.course=="aegean" and state.layout==layout and observations.owner.state.layout==layout,"The driving authority streams the booked course")
		var local_rivals:=0
		for car:Dictionary in state.cars.values():
			if car.bot and str(car.npc).begins_with("Caldera") and not car.equipment.is_empty():local_rivals+=1
		check(local_rivals==2,"The two vacant grid positions have clothed Aegean residents")
		var first:Dictionary=await clients[0].request("kart_leave",args)
		var last:Dictionary=await session.request_online("kart_leave",args)
		if not check(first.get("ok",false) and last.get("ok",false),"Both players leave without losing access to registration"):break
	check(layouts.size()==4,"The authority draws all four caldera circuits")
	print("AEGEAN_NETWORK_LAYOUTS ",layouts.keys())
	await finish_online()

func racing(peer:String,heat_key:String) -> bool:
	var packet:Dictionary=observations.get(peer,{})
	return packet.get("heat_id","")==heat_key and packet.get("state",{}).get("phase","")=="racing"
