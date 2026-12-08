extends RefCounted
## Common authority for both the local session and the dedicated multiplayer world.
const Catalog = preload("res://scripts/spa/catalog.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Rules = preload("res://scripts/spa/rules.gd")
const Paths = preload("res://scripts/spa/paths.gd")
const Visitors = preload("res://scripts/spa/visitors.gd")
const TTL_MS := 90000
const DRINK_PRICE := 3
var leases := {}
var visits := {}
var uses := {}

static func arr(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

static func point(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func builder(map_id: String) -> String:
	return leases.get(map_id,{}).get("owner", "")

func clock(map_id: String) -> Visitors:
	if not visits.has(map_id):visits[map_id] = Visitors.new()
	return visits[map_id]

func bind_residents(city: Node3D) -> void:
	clock(city.map_id).bind(city)

func unbind_residents(city: Node3D) -> void:
	var visit: Visitors = visits.get(city.map_id)
	if visit and visit.host and visit.host.get_ref() == city:
		visit.reset()
		visits.erase(city.map_id)

func active_uses(map_id: String) -> Dictionary:
	if not uses.has(map_id):uses[map_id] = {}
	return uses[map_id]

func live(map_id: String) -> Dictionary:
	var rows := {}
	for id in active_uses(map_id):
		var use: Dictionary = uses[map_id][id]
		rows[id] = {"id":use.id,"kind":use.kind,"slot":use.slot,"action":use.action}
	var visitors: Array = visits[map_id].packed() if visits.has(map_id) else []
	return {"builder":builder(map_id), "uses":rows, "guests":visitors}

func release(actor_id: String) -> void:
	for map_id in leases.keys():
		if builder(map_id) == actor_id:leases.erase(map_id)
	for map_uses: Dictionary in uses.values():map_uses.erase(actor_id)

func step(map_id: String, site: Dictionary, delta: float) -> bool:
	var map_uses := active_uses(map_id)
	for use: Dictionary in map_uses.values():use.seconds += delta
	return clock(map_id).step(map_id, site, map_uses, delta, builder(map_id).is_empty())

func close_grounds(map_id: String) -> void:
	active_uses(map_id).clear()
	if visits.has(map_id):visits[map_id].close_gate()

func begin(map_id: String, site: Dictionary, id: String, at: Vector3) -> Dictionary:
	if not Sites.saved_position(map_id,at) or not (Sites.within(map_id,at) or at.distance_to(Sites.entrance(map_id)) <= 5.5):
		return Rules.fail("请到温泉入口或庭园内开始施工。")
	if not builder(map_id).is_empty():return Rules.fail("这里已有玩家正在施工，请在门廊稍候。")
	for old: Dictionary in leases.values():
		if old.owner == id:return Rules.fail("请先完成当前温泉的施工。")
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	leases[map_id] = {"owner":id,"token":token,"revision":int(site.revision),"expires":Time.get_ticks_msec()+TTL_MS}
	return {"ok":true,"message":"温泉进入施工状态。","lease":token,"revision":int(site.revision)}

func leased(map_id: String, site: Dictionary, actor: RefCounted, verb: String, args: Dictionary) -> Dictionary:
	var lease: Dictionary = leases.get(map_id,{})
	if lease.is_empty() or lease.owner != actor.state.player_id or lease.token != args.get("lease"):
		return Rules.fail("这次施工已结束，请重新进入温泉建造。")
	if verb == "spa_ping":
		lease.expires = Time.get_ticks_msec() + TTL_MS
		return {"ok":true,"message":""}
	if verb == "spa_cancel":
		leases.erase(map_id)
		return {"ok":true,"message":"已放弃施工草稿，温泉重新开放。"}
	if not Rules.number(args.get("revision")) or float(args.revision) != float(site.revision) or int(site.revision) != int(lease.revision):
		return Rules.fail("温泉布局版本已经变化，请重新开始施工。")
	var checked := Rules.validate(map_id,args.get("elements"))
	if not checked.ok:return checked
	var bill := Rules.quote(site,checked.elements)
	if int(actor.state.coins) < int(bill.cost):return Rules.fail("本次新购需要 %d 贝壳币，当前余额 %d。" % [bill.cost,actor.state.coins])
	actor.state.coins -= bill.cost
	site.stock = bill.stock
	site.elements = checked.elements
	site.revision += 1
	leases.erase(map_id)
	return {"ok":true,"message":"温泉重新开放，新购花费 %d 贝壳币。" % bill.cost,"cost":bill.cost,"revision":int(site.revision)}

func command(sites: Dictionary, actor: RefCounted, at: Vector3, verb: String, args: Dictionary) -> Dictionary:
	var id: String = actor.state.player_id
	var map_id: String = actor.state.map_id
	if not sites.has(map_id):return Rules.fail("这张地图没有开放温泉。")
	var site: Dictionary = sites[map_id]
	if verb == "spa_begin":return begin(map_id,site,id,at)
	if verb in ["spa_finish", "spa_cancel", "spa_ping"]:return leased(map_id,site,actor,verb,args)
	var map_uses := active_uses(map_id)
	if verb == "spa_leave":
		if not map_uses.has(id):return Rules.fail("当前没有在使用温泉设施。")
		var use: Dictionary = map_uses[id]
		var points := mini(8,floori(float(use.seconds)/5.))
		if use.kind == "vending" and float(use.seconds) >= 2.:points = maxi(points,3)
		var before := float(actor.state.stamina)
		actor.state.stamina = minf(actor.stamina_max(),before+points)
		var restored := snappedf(float(actor.state.stamina)-before,.01)
		var receipt := ""
		if restored > 0.:
			receipt = "休息好了，恢复 %s 点耐力。" % str(restored)
		elif is_equal_approx(float(actor.state.stamina),actor.stamina_max()):
			receipt = "休息好了，耐力已满。"
		map_uses.erase(id)
		return {"ok":true,"message":receipt, "position":use.exit}
	if not builder(map_id).is_empty():return Rules.fail("温泉正在施工，开放后再来吧。")
	if verb == "spa_collect":
		if at.distance_to(Sites.entrance(map_id)) > 5.5:return Rules.fail("请来到入口的小费箱旁。")
		var amount := int(site.tips)
		if amount < 1:return Rules.fail("箱里还没有小费，稍后再来看看。")
		if int(actor.state.coins)+amount > Rules.WALLET_LIMIT:return Rules.fail("钱包余量不足以收下小费。")
		actor.state.coins += amount
		site.tips = 0
		return {"ok":true,"amount":amount,"message":"已收取 %d 贝壳币，小费箱已清空。" % amount}
	if verb != "spa_use" or not args.get("id") is String:return Rules.fail("请选择温泉里的可用设施。")
	if map_uses.has(id):return Rules.fail("请先结束当前设施的使用。")
	var row := Rules.find(site,args.id)
	if row.is_empty() or int(Catalog.ITEMS[row.kind].capacity) <= 0:return Rules.fail("这件摆设不能使用。")
	var transform := Sites.from_row(map_id,row)
	var local := transform.affine_inverse()*at
	var approach := Catalog.approach(row.kind)
	var inside: bool = Catalog.ITEMS[row.kind].group == "pool" and Catalog.pool_contains(row.kind,Vector2(local.x,local.z))
	if absf(local.y) > 2.7 or (not inside and Vector2(local.x,local.z).distance_to(Vector2(approach.x,approach.z)) > 3.1):
		return Rules.fail("请走到设施正面或进入温泉池再使用。")
	var slot := clock(map_id).free_slot(row,map_uses)
	if slot < 0:return Rules.fail("座位都有人了，等一会儿或试试旁边的设施。")
	if row.kind == "vending":
		if int(actor.state.coins) < DRINK_PRICE:return Rules.fail("一瓶冰牛奶需要 %d 贝壳币。" % DRINK_PRICE)
		actor.state.coins -= DRINK_PRICE
	var seat: Vector3 = transform*Catalog.slots(row.kind)[slot]
	var exit_at := Vector3(seat.x,transform.origin.y+.035,seat.z) if Catalog.ITEMS[row.kind].group == "pool" else transform*approach+Vector3.UP*.04
	var use := {"id":row.id,"kind":row.kind,"action":Catalog.ITEMS[row.kind].action,"slot":slot,"seconds":0.,"exit":arr(exit_at)}
	map_uses[id] = use
	return {"ok":true,"message":"已取出一瓶冰牛奶（3 贝壳币）。" if row.kind == "vending" else "", "id":row.id,"kind":row.kind,"action":use.action,"slot":slot,"position":arr(seat),"yaw":int(row.rot)*PI/2.+Catalog.slot_yaw(row.kind,slot)}

static func exit_allowed(map_id: String, site: Dictionary, use: Dictionary, p: Vector3) -> bool:
	if not Sites.within(map_id,p):return false
	if Catalog.ITEMS[use.kind].group != "pool":return true
	var row := Rules.find(site,use.id)
	if row.is_empty():return false
	var local := Sites.from_row(map_id,row).affine_inverse()*p
	return Catalog.pool_contains(row.kind,Vector2(local.x,local.z))
