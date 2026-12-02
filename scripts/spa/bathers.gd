extends RefCounted
const Models = preload("res://scripts/spa/models.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")

static func set_wet(actor: CharacterBody3D, wet: bool) -> void:
	var towel := actor.get_node_or_null("Visual/Head/SpaTowel")
	if wet == is_instance_valid(towel):
		return
	if wet:
		towel=Models.towel(actor.rig_profile.species_id)
		towel.name="SpaTowel"
		actor.head.add_child(towel)
		hide_outfit(actor)
		if not actor.wardrobe_changed.is_connected(refresh_wet.bind(actor)):
			actor.wardrobe_changed.connect(refresh_wet.bind(actor))
	else:
		towel.get_parent().remove_child(towel)
		towel.queue_free()
		if actor.wardrobe_changed.is_connected(refresh_wet.bind(actor)):
			actor.wardrobe_changed.disconnect(refresh_wet.bind(actor))
		for part:Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
			if part.has_meta("spa_dry_visibility"):
				part.visible=part.get_meta("spa_dry_visibility")
				part.remove_meta("spa_dry_visibility")

static func refresh_wet(actor:CharacterBody3D) -> void:
	if actor.has_node("Visual/Head/SpaTowel"):
		hide_outfit(actor)

static func hide_outfit(actor:CharacterBody3D) -> void:
	for part:Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
		if not part.has_meta("spa_dry_visibility"):
			part.set_meta("spa_dry_visibility",part.visible)
		part.hide()

static func start(actor: CharacterBody3D, row: Dictionary, slot: int, transform_: Transform3D) -> void:
	var kind: String=row.kind
	var points := Catalog.slots(kind)
	if slot<0 or slot>=points.size():return
	var seat := transform_*Transform3D(Basis(Vector3.UP,Catalog.slot_yaw(kind,slot)),points[slot])
	if kind in ["sauna","massage","footbath","lounger","scrub","bench"]:
		actor.sit_on_surface(seat)
	else:
		actor.sit_on(seat)
	var action: String=Catalog.ITEMS[kind].action
	actor.play_action("spa_"+action,INF)
	if action in ["drink","tea"]:
		var cup := Models.drink("milk" if action=="drink" else "tea")
		cup.name="SpaDrink"
		actor.right_arm.add_child(cup)
		cup.position=actor.rig_profile.grip_offset

static func finish(actor: CharacterBody3D, destination:Vector3) -> void:
	var cup:Node3D=actor.right_arm.get_node_or_null("SpaDrink")
	if cup:
		cup.get_parent().remove_child(cup)
		cup.queue_free()
	actor.stand_up(destination)
