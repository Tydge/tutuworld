extends "res://tests/spa_release_walk.gd"
## A paying visitor takes the ordinary public ferry and receives each island's own garden.
const Routes=preload("res://scripts/services/map_routes.gd")
const Rules=preload("res://scripts/spa/rules.gd")

func run() -> void:
	endpoint=OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT")
	var path:=OS.get_environment("TUTU_SPA_ACCEPTANCE_LOGINS")
	if not OS.get_cmdline_user_args().has("--test") or endpoint.is_empty() or not FileAccess.file_exists(path):
		printerr("Supply --test, the ordinary server and a dedicated visitor login.")
		quit(2);return
	Engine.max_fps=60
	var account:Array=JSON.parse_string(FileAccess.get_file_as_string(path))
	if await join_user(0,account[0]):
		await visit_islands()
	await finish()

func visit_islands() -> void:
	var player:Node=users[0]
	var current:String=player.state().map_id
	if current!="city" and not await return_home(current):return
	var quay:=Routes.dock("city")
	if point(0).distance_to(quay)>4.0:
		for mark:Vector2 in [Vector2(1,26),Vector2(12,32),quay]:
			if not await walk(0,mark):return
	for destination:String in ["valley","icefield","jade","aegean"]:
		var balance:int=player.state().coins
		if not await sail(destination):return
		check(int(player.state().coins)==balance-10,destination+" outbound ticket costs 10")
		var site:Dictionary=player.spa_site(destination)
		var rows:Array=site.get("elements",[])
		var summary:=[]
		for row:Dictionary in rows:
			summary.append(str(row.kind)+("/"+str(row.water) if row.has("water") else ""))
		check(site.has("stock") and site.has("visits") and site.has("tips"),destination+" receives the island's layout, inventory and ledger")
		if int(site.get("revision",-1))==0:
			var starter:Array=Rules.STARTERS[destination]
			check(rows.size()==7 and summary.has(starter[0]+"/"+starter[1]),destination+" undeveloped garden has its regional bath and seven furnishings")
		print("PUBLIC_FERRY_GARDEN ",JSON.stringify({"map":destination,"objects":summary,"revision":site.get("revision",-1)}))
		if not await return_home(destination):return
		check(int(player.state().coins)==balance-10,destination+" return journey is free")

func return_home(island:String) -> bool:
	var quay:=Routes.dock(island)
	if island=="valley":
		# Follow the riverbank onto the foot of the pier before taking its deck.
		if not await walk(0,Vector2(-20.6,quay.y)):return false
	elif island=="icefield":
		if not await walk(0,Vector2(-106.5,quay.y)):return false
	if not await walk(0,quay):return false
	return await sail("city")

func sail(destination:String) -> bool:
	var player:Node=users[0]
	var previous_generation:int=generations[0]
	var result:Dictionary=await player.request_online("travel",{"destination":destination})
	if not check(result.get("ok",false),"ferry to "+destination+" "+result.get("message","")):return false
	return check(await until(func():return player.state().map_id==destination and player.spa_site(destination).has("elements") and generations[0]!=previous_generation,5000),destination+" arrival delivers an authoritative position and current garden")
