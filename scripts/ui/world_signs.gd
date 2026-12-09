extends RefCounted
## Keep translated lettering within the space allocated to a physical sign.
const GROUP := &"localized_world_signs"

static func observe(node: Node) -> void:
	if node is Label3D:
		node.add_to_group(GROUP)
		if TranslationServer.get_locale() == "en":
			fit.call_deferred(weakref(node))

static func refresh(tree: SceneTree) -> void:
	for label: Label3D in tree.get_nodes_in_group(GROUP):
		fit(weakref(label))

static func width(font: Font, message: String, font_size: int) -> float:
	var widest := 0.0
	for line in message.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return widest

static func fit(reference: WeakRef) -> void:
	var label := reference.get_ref() as Label3D
	if not is_instance_valid(label) or not label.is_inside_tree(): return
	if label.has_meta(&"untranslated_pixel_size"):
		label.pixel_size = label.get_meta(&"untranslated_pixel_size")
		label.remove_meta(&"untranslated_pixel_size")
	if label.has_meta(&"untranslated_basis"):
		label.basis = label.get_meta(&"untranslated_basis")
		label.remove_meta(&"untranslated_basis")
	if TranslationServer.get_locale() != "en" or label.billboard != BaseMaterial3D.BILLBOARD_DISABLED or label.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED or label.text.is_empty(): return
	var english := label.tr(label.text)
	if english == label.text: return
	var font := label.font if label.font else ThemeDB.fallback_font
	var space := width(font, label.text, label.font_size) * 1.12
	var lines := label.text.split("\n")
	var narrow_plaque := lines.size() == 2 and lines[0].length() == 1 and lines[1].length() == 1
	var vertical := narrow_plaque and not english.contains("\n")
	if vertical:
		# Jade's narrow hanging banners read along the long axis.
		space = 1.18 / label.pixel_size
		label.set_meta(&"untranslated_basis", label.basis)
		label.rotate_object_local(Vector3.BACK, PI / 2.0)
	elif narrow_plaque:
		space = 0.43 / label.pixel_size
	var needed := width(font, english, label.font_size)
	if needed <= 0.0 or space <= 0.0: return
	var factor := minf(1.0, space / needed)
	if vertical: factor = minf(factor, 0.43 / (font.get_height(label.font_size) * label.pixel_size))
	elif narrow_plaque:
		var height := english.split("\n").size() * font.get_height(label.font_size) * label.pixel_size
		factor = minf(factor, 1.18 / height)
	if factor < 1.0:
		label.set_meta(&"untranslated_pixel_size", label.pixel_size)
		label.pixel_size *= factor
