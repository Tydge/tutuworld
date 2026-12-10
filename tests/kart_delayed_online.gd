extends "res://tests/kart_playtest_online.gd"
## The primary driver takes a delayed loopback path. Guests use the direct
## socket so the server can independently report the driver's finish.
var proxy_pid := -1
var direct_endpoint := ""
var receipts := 0
var worst_rtt := 0.
var positions := 0
var backwards := 0
var previous_position := Vector3.ZERO
var previous_course := 0.
var intervals := []
var last_draw := 0

func launch_server() -> bool:
	if not await super.launch_server():return false
	direct_endpoint = endpoint
	var listener := TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Reserve a private proxy port"):return false
	var port := listener.get_local_port()
	listener.stop()
	var delay := OS.get_environment("TUTU_KART_DELAY_MS")
	if delay.is_empty():delay="167"
	var proxy := OS.get_environment("TUTU_LATENCY_PROXY")
	if proxy.is_empty():proxy=ProjectSettings.globalize_path("res://tools/latency_proxy.py")
	if not check(FileAccess.file_exists(proxy),"Local TCP latency fixture exists"):return false
	var python:=OS.get_environment("TUTU_QA_PYTHON")
	proxy_pid=OS.create_process("python3" if python.is_empty() else python,[proxy,"--listen",str(port),"--target",direct_endpoint.get_slice(":",2),"--delay-ms",delay,"--jitter-ms","25","--stall-after","37","--stall-ms","480"])
	if not check(proxy_pid>0,"Start the delayed link"):return false
	endpoint="ws://127.0.0.1:%d"%port
	await create_timer(.7).timeout
	return true

func join_guests() -> bool:
	endpoint=direct_endpoint
	session.online_message.connect(func(msg:Dictionary):
		if msg.get("type")=="kart_state" and msg.get("input_ack",0)>0:receipts+=1)
	return await super.join_guests()

func shot(label:String) -> void:
	# PNG readback and compression would stall the timed driving sample.
	if label not in ["04-drift","05-lap"]:await super.shot(label)

func measure(race:Node) -> void:
	if not is_instance_valid(race) or race.model.phase!="racing":return
	var car:Dictionary=race.model.cars[owner_id]
	if car.finished>=0. or car.out:return
	var p:Vector3=race.views[owner_id].position
	var now:=Time.get_ticks_usec()
	if last_draw:
		var delta:=p-previous_position
		if Vector2(delta.x,delta.z).dot(Vector2.from_angle(previous_course))<-.1:backwards+=1
		intervals.append((now-last_draw)*.001)
	last_draw=now
	previous_position=p
	previous_course=car.course
	positions+=1
	worst_rtt=maxf(worst_rtt,session.remote.round_trip_ms)

func drive(race:Node) -> bool:
	var sample:=measure.bind(race)
	process_frame.connect(sample)
	var done:=await super.drive(race)
	process_frame.disconnect(sample)
	intervals.sort()
	if not intervals.is_empty():
		print("DELAYED_KART ",JSON.stringify({"course":race.model.track.id,"layout":race.model.track.layout,"frames":positions,"backwards_over_10cm":backwards,"frame_p95_ms":intervals[floori(intervals.size()*.95)],"frame_max_ms":intervals.back(),"ack_packets":receipts,"peak_ping_ms":worst_rtt}))
	check(receipts>100 and positions>300 and worst_rtt>250.,"Receive input acknowledgements over a delayed real WebSocket")
	return done

func finish_online() -> void:
	if is_instance_valid(session) and session.is_online():await session.leave_online()
	if proxy_pid>0 and OS.is_process_running(proxy_pid):OS.kill(proxy_pid)
	await super.finish_online()
