extends SceneTree
## A signed-client smoke journey over the ordinary game transport.
## Set an explicit endpoint and a private JSON file with two test logins.
const Session=preload("res://scripts/services/session.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const Catalog=preload("res://scripts/spa/catalog.gd")
const PublicLogin=preload("res://tests/fixtures/public_login.gd")
const MAP="city"
var users:Array=[]
var motion:Array=[{},{}]
var sequence:Array=[0,0]
var generations:Array=[-1,-1]
var outgoing:Array=[[],[]]
var initial_tips:=-1
var claims:Dictionary={}
var failures:Array=[]
var checks:=0
var guests_seen:Dictionary={}
var observed_players:Dictionary={}
var previous_motion_ms: Array[int]=[0,0]
var motion_gaps: Array[PackedInt32Array]=[PackedInt32Array(),PackedInt32Array()]
var endpoint:String

func _initialize() -> void:run.call_deferred()

func run() -> void:
	endpoint=OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT")
	var credential_path:=OS.get_environment("TUTU_SPA_ACCEPTANCE_LOGINS")
	if not OS.get_cmdline_user_args().has("--test") or endpoint.is_empty() or not FileAccess.file_exists(credential_path):
		printerr("Supply --test, TUTU_SPA_ACCEPTANCE_ENDPOINT and TUTU_SPA_ACCEPTANCE_LOGINS.")
		quit(2);return
	var credentials:Array=JSON.parse_string(FileAccess.get_file_as_string(credential_path))
	Engine.max_fps=60
	for i in 2:
		if not await join_user(i,credentials[i]):
			await finish();return
	initial_tips=int(users[0].spa_site(MAP).get("tips",-1))
	for i in 2:
		var x:float=-18.+(-1. if i==0 else 1.)
		if not await leave_pool_by_steps(i):
			await finish();return
		var start:=point(i)
		if not Sites.on_deck(MAP,Vector3(start.x,0,start.y)):
			for spot:Vector2 in [Vector2(1,26),Vector2(x,35),Vector2(x,42)]:
				if not await walk(i,spot):
					await finish();return
		elif start.y>=60. and (start-Vector2(x,63.5)).length()>1.:
			# A returning bather can be behind a gatepost. Follow the aisle
			# across the inner landing before walking through the opening.
			for spot:Vector2 in [Vector2(start.x,63.5),Vector2(x,63.5)]:
				if not await walk(i,spot):
					await finish();return
		if not await walk(i,Vector2(x,58 if i==0 else 64)):
			await finish();return
	if await shared_visit():await natural_tips()
	await finish()

func join_user(i:int,login:Dictionary) -> bool:
	var player:=Session.new()
	users.append(player);root.add_child(player)
	player.online_message.connect(receive.bind(i))
	var args:={"username":login.username,"password":login.password}
	var signed:Dictionary=await PublicLogin.sign_in(player,login,endpoint)
	if not signed.get("ok",false) and player.remote.connected and str(signed.get("message","")).contains("账号或密码不对"):
		signed=await player.login_online("register",args,endpoint)
	if not check(signed.get("ok",false),"ordinary account %d connects"%i):return false
	var entered:Dictionary
	if signed.get("characters",[]).is_empty():
		entered=await player.create_online_character(login.display,["bunny","panda"][i],"scarf_red")
	else:
		entered=await player.select_online_character(signed.characters[0].id)
	if not check(entered.get("ok",false),"client %d enters the released world"%i):return false
	await until(func():return motion[i].has("position"),3000)
	return check(not motion[i].is_empty() and player.spa_available() and player.spa_site(player.state().map_id).has("elements"),"client %d receives public garden and movement"%i)

func receive(data:Dictionary,i:int) -> void:
	var mine:String=users[i].active_character_id
	var movement_message:bool=data.get("type","")=="motion"
	if movement_message and mine!="":
		var now:=Time.get_ticks_msec()
		if previous_motion_ms[i]>0:motion_gaps[i].append(now-previous_motion_ms[i])
		previous_motion_ms[i]=now
	var entries:Array=data.get("actors",[]) if movement_message else [data.get("movement",{})]
	for row:Dictionary in entries:
		if not row.has("id") or mine=="":continue
		if row.get("id","")!=mine:
			if row.has("id") and not row.get("npc",false):observed_players[row.id]=row.position
			continue
		motion[i]=row
		if int(row.generation)!=generations[i]:
			generations[i]=int(row.generation);sequence[i]=int(row.ack)
			outgoing[i].clear()
	for g:Dictionary in data.get("spa_guests",[]):
		guests_seen[g.key+":"+g.phase]=true

func point(i:int) -> Vector2:
	var mark:Array=motion[i].position
	return Vector2(mark[0],mark[2])

func leave_pool_by_steps(i:int) -> bool:
	var here:=point(i)
	var site:Dictionary=users[i].spa_site(MAP)
	for row:Dictionary in site.get("elements",[]):
		if Catalog.ITEMS[row.kind].group!="pool":continue
		var place:=Sites.from_row(MAP,row)
		var local:=place.affine_inverse()*Vector3(here.x,place.origin.y,here.y)
		if not Catalog.pool_contains(row.kind,Vector2(local.x,local.z)):continue
		# A bather stands at the seat. Reach the middle before turning toward the steps.
		for target:Vector3 in [place.origin,place*Catalog.approach(row.kind)]:
			if not await walk(i,Vector2(target.x,target.z),.36):return false
			print("PUBLIC_POOL_STEPS ",i," ",row.kind," reached ",point(i))
		break
	return true

func walk(i:int,to:Vector2,tolerance:float=.64) -> bool:
	var until_ms:=Time.get_ticks_msec()+40000
	while Time.get_ticks_msec()<until_ms:
		await physics_frame
		var delta:=to-point(i)
		var radius:=delta.length()
		if radius<tolerance:
			await hold_input(i,Vector2.ZERO,18)
			if point(i).distance_to(to)<tolerance+.15:return true
			continue
		if radius<3.0:
			# At a narrow step, tap the direction and wait for the server to
			# acknowledge the stop before correcting the next half metre.
			var frames:=clampi(roundi((radius-tolerance*.5)*12.),4,14)
			await hold_input(i,delta.normalized(),frames)
			var settle:=clampi(ceili(users[i].remote.round_trip_ms*.06),18,48)
			await hold_input(i,Vector2.ZERO,settle)
		else:
			steer(i,delta.normalized(),radius>5.0)
	return check(false,"walk %d to %s, last authoritative X/Z %s"%[i,to,point(i)])

func hold_input(i:int,direction:Vector2,frames:int) -> void:
	for frame in frames:
		steer(i,direction,false)
		await physics_frame

func steer(i:int,direction:Vector2,running:bool) -> void:
	sequence[i]+=1
	# The game records inputs at 60 Hz and sends one batch every 50 ms.
	outgoing[i].append({"seq":sequence[i],"direction":[direction.x,0.,direction.y],"jump":false,"running":running})
	if outgoing[i].size()>=3:
		users[i].remote.send({"type":"motion","generation":generations[i],"inputs":outgoing[i]})
		outgoing[i]=[]

func shared_visit() -> bool:
	# Do not close the garden around a third player or disturb another builder.
	var known:Dictionary={}
	for u in users:known[u.active_character_id]=true
	for id in observed_players:
		var p:Array=observed_players[id]
		if not known.has(id) and Sites.within(MAP,Vector3(p[0],p[1],p[2]),5.):
			return check(false,"another player is visiting this garden; retry when it is quiet")
	var site:Dictionary=users[0].spa_site(MAP)
	var original:Array=site.elements.duplicate(true)
	var start_money:int=users[0].state().coins
	var opened:Dictionary=await users[0].spa_request("spa_begin")
	if not check(opened.get("ok",false),"first visitor opens the shared site"):return false
	if not check(await until(func():return users[1].spa_builder(MAP)==users[0].active_character_id,3000),"second client sees the closure"):return false
	check(not Sites.within(MAP,Vector3(point(1).x,0,point(1).y)),"other visitor moved out of the construction area")
	# Publish the actual existing design. This exercises the production commit while preserving arrangements.
	var paid:Dictionary=await users[0].spa_request("spa_finish",{"lease":opened.lease,"revision":opened.revision,"elements":original})
	if not check(paid.get("ok",false) and int(paid.cost)==0 and start_money==int(users[0].state().coins),"successful publication preserves all objects and wallet"):return false
	if not check(await until(func():return int(users[1].spa_site(MAP).revision)==int(paid.revision) and users[1].spa_builder(MAP)=="",4000),"observer receives revision and reopening"):return false
	var reopened:Dictionary=await users[1].spa_request("spa_begin")
	if not check(reopened.get("ok",false),"second visitor can also build"):return false
	var cancel:Dictionary=await users[1].spa_request("spa_cancel",{"lease":reopened.lease})
	if not check(cancel.get("ok",false),"second visitor can cancel and reopen"):return false
	var tub:Dictionary={}
	for row:Dictionary in original:
		if Catalog.ITEMS[row.kind].group=="pool":tub=row;break
	if tub.is_empty():return check(false,"no existing public pool is available")
	var front:=Sites.from_row(MAP,tub)*Catalog.approach(tub.kind)
	var aisle:=Vector2(front.x,front.z)
	if not await walk(0,Vector2(-18.8,63.5)):return false
	if not await walk(0,Vector2(front.x,63.5)):return false
	if not await walk(0,aisle):return false
	var used:Dictionary=await users[0].spa_request("spa_use",{"id":tub.id})
	if not check(used.get("ok",false),"actual pool grants a bathing seat"):return false
	check(await until(func():return users[1].spa_live(MAP).get("uses",{}).has(users[0].active_character_id),3500),"bathing seat and action reach other client")
	var released:Dictionary=await users[0].spa_request("spa_leave")
	if not check(released.get("ok",false),"bather stands and regains movement"):return false
	var landing:Array=released.position
	var landed:=Vector2(landing[0],landing[2])
	if not check(await until(func():return point(0).distance_to(landed)<.40,4000),"standing position reaches the bather before departure"):return false
	print("PUBLIC_POOL_LANDING ",point(0)," at ",landed)
	if not await leave_pool_by_steps(0):return false
	for target:Vector2 in [aisle,Vector2(front.x,63.5),Vector2(-18.8,63.5)]:
		if not await walk(0,target):return false
	return check(true,"bather walks out through the pool steps and garden aisle")

func natural_tips() -> void:
	if not await walk(0,Vector2(-19.4,58)):return
	if not await walk(1,Vector2(-16.7,58)):return
	if not check(await until(func():return guests_seen.keys().any(func(id):return id.ends_with(":use")),100000),"an independently moving visitor uses a facility"):return
	# Only claim tips generated during this visit in an initially empty, quiet box.
	if initial_tips!=0:
		if not check(int(users[0].spa_site(MAP).tips)==int(users[1].spa_site(MAP).tips),"both clients see the pre-existing public balance"):return
		print("PUBLIC_BOX_ALREADY_FUNDED balance=",initial_tips," left in place")
		var opened:Dictionary=users[0].spa_site(MAP)
		var balance_before:=int(opened.tips)
		var visits_before:=int(opened.visits)
		var new_tip:=func():
			var current:Dictionary=users[0].spa_site(MAP)
			var peer:Dictionary=users[1].spa_site(MAP)
			return int(current.visits)>visits_before and int(current.tips)>balance_before and current.tips==peer.tips and current.visits==peer.visits
		if not check(await until(new_tip,210000),"a finished ordinary visit increases the real shared balance on both clients"):return
		var after:Dictionary=users[0].spa_site(MAP)
		print("PUBLIC_NATURAL_TIP ",JSON.stringify({"opening_balance":balance_before,"closing_balance":int(after.tips),"opening_visits":visits_before,"closing_visits":int(after.visits),"claimed":false}))
		return
	if not check(await until(func():return int(users[0].spa_site(MAP).tips)>0 and int(users[0].spa_site(MAP).tips)==int(users[1].spa_site(MAP).tips),210000),"completed visits generate the same natural tip balance on both clients"):return
	var amount:int=users[0].spa_site(MAP).tips
	var wallets:=[int(users[0].state().coins),int(users[1].state().coins)]
	collect(0);collect(1)
	if not check(await until(func():return claims.size()==2,10000),"both simultaneous tip claims answered"):return
	var reward:int=(int(users[0].state().coins)-wallets[0])+(int(users[1].state().coins)-wallets[1])
	check(reward==amount and claims.values().filter(func(c):return c.get("ok",false)).size()==1,"one wallet receives the entire %d-shell tip"%amount)
	check(await until(func():return int(users[0].spa_site(MAP).tips)==0 and int(users[1].spa_site(MAP).tips)==0,4000),"both public boxes clear")

func collect(i:int) -> void:claims[i]=await users[i].spa_request("spa_collect")

func until(predicate:Callable,timeout:int) -> bool:
	var deadline:=Time.get_ticks_msec()+timeout
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func check(ok:bool,label_:String) -> bool:
	checks+=1
	print("PASS " if ok else "FAIL ",label_)
	if not ok:failures.append(label_)
	return ok

func finish() -> void:
	var latency:=[]
	var intervals:=[]
	for i in users.size():
		var u=users[i]
		if is_instance_valid(u.remote):latency.append(u.remote.round_trip_ms)
		var gaps:=motion_gaps[i]
		if not gaps.is_empty():
			gaps.sort()
			intervals.append({"samples":gaps.size(),"p95_ms":gaps[ceili(gaps.size()*.95)-1],"max_ms":gaps[-1]})
		if u.is_online():await u.leave_online()
		u.queue_free()
	for frame in 3:await process_frame
	print("SPA_RELEASE_WALK_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"visitor_phases":guests_seen.size(),"latest_rtt_ms":latency,"motion_arrivals":intervals}))
	quit(0 if failures.is_empty() else 1)
