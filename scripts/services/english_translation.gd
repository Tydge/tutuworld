extends Translation
## The server and old saves use the original Chinese messages. Resolve those
## messages at the display boundary, including already-formatted server replies.
var words: Dictionary
var by_initial := {}
var patterns: Array[Dictionary] = []
var cache := {}
var cjk := RegEx.new()
var placeholder := RegEx.new()
var singular := RegEx.new()
var word_separator := RegEx.new()

func _init() -> void:
	locale = "en"
	words = JSON.parse_string(FileAccess.get_file_as_string("res://data/english.json"))
	cjk.compile("[\\x{3000}-\\x{303f}\\x{3400}-\\x{9fff}\\x{ff01}-\\x{ff60}]")
	placeholder.compile("%(?:%|(?:[-+0-9.]*[sdf]))")
	singular.compile("^ (shell|bud|token|weight|time|seed|item|turn|beat|move|step|bag|visit|stone|piece|unit|letter|round|ticket|point|minute|second|guest|stamp|day|note|plot|coin|order|use|card|attempt|meter|branch|word|lap|room|cut|call|degree|load|light)s\\b")
	word_separator.compile("(?<=[A-Za-z])·(?=[A-Za-z])")
	for source: String in words:
		var tokens := placeholder.search_all(source)
		if not tokens.is_empty():
			register_pattern(source, tokens)
		else:
			var initial := source.left(1)
			if not by_initial.has(initial): by_initial[initial] = []
			by_initial[initial].append(source)
	for bucket: Array in by_initial.values():
		bucket.sort_custom(func(a, b): return a.length() > b.length())
	patterns.sort_custom(func(a, b): return a.specificity > b.specificity)

func register_pattern(source: String, tokens: Array[RegExMatch]) -> void:
	var expression := "(?s)^"
	var last := 0
	var anchor := ""
	var weight := 0
	for token in tokens:
		var literal := source.substr(last, token.get_start() - last)
		expression += "\\Q" + literal + "\\E"
		weight += literal.length()
		if literal.length() > anchor.length(): anchor = literal
		var spec := token.get_string()
		if spec == "%%": expression += "%"
		elif spec.ends_with("s"): expression += "(.*?)"
		elif spec.ends_with("d"): expression += "(-?[0-9]+)"
		else: expression += "(-?[0-9]+(?:\\.[0-9]+)?)"
		last = token.get_end()
	var tail := source.substr(last)
	if tail.length() > anchor.length(): anchor = tail
	var regex := RegEx.new()
	if regex.compile(expression + "\\Q" + tail + "\\E$") == OK:
		patterns.append({"anchor":anchor, "regex":regex, "specificity":weight + tail.length(), "english":words[source], "raw_first":source in ["%s一次只能认真做一件事情。","%s耐力不够啦，歇一会儿再做吧。","%s耐力不够啦，歇一会儿再照料吧。","%s开始认真干活了。","%s正在使用","%s正在使用，稍等一下吧。"]})

func _get_message(message: StringName, _context: StringName) -> StringName:
	var source := String(message)
	if words.has(source): return words[source]
	if cache.has(source): return cache[source]
	if cjk.search(source) == null: return &""
	var result := render(source, 0)
	if cache.size() >= 4096: cache.clear()
	cache[source] = result
	return result

func render(source: String, depth: int) -> String:
	if words.has(source): return words[source]
	if cjk.search(source) == null or depth > 8: return source
	for entry in patterns:
		if not source.contains(entry.anchor): continue
		var match_: RegExMatch = entry.regex.search(source)
		if match_ == null: continue
		var translated: String = entry.english
		var output := ""
		var last := 0
		var argument := 1
		var follows_one := false
		for token in placeholder.search_all(translated):
			var literal := translated.substr(last, token.get_start() - last)
			output += singular.sub(literal, " $1") if follows_one else literal
			if token.get_string() == "%%": output += "%"
			else:
				var value := match_.get_string(argument)
				follows_one = value == "1" and token.get_string().ends_with("d")
				output += render(value, depth + 1) if value != source and not (argument == 1 and entry.raw_first) else value
				argument += 1
			last = token.get_end()
		var tail := translated.substr(last)
		return output + (singular.sub(tail, " $1") if follows_one else tail)
	# Menus join names, descriptions and counts with separators. Match the
	# longest authored fragment at each position, retaining literal numbers.
	var parts := PackedStringArray()
	var at := 0
	while at < source.length():
		var key := ""
		for fragment: String in by_initial.get(source[at], []):
			if source.substr(at, fragment.length()) == fragment:
				key = fragment
				break
		if key.is_empty():
			parts.append(source[at])
			at += 1
		else:
			var piece: String = words[key]
			if not piece.is_empty() and not parts.is_empty() and needs_space(parts[-1],piece):
				parts.append(" ")
			parts.append(piece)
			at += key.length()
	var joined := word_separator.sub("".join(parts), " · ", true)
	return joined.replace("。",". ").strip_edges().replace("　"," ").replace("，",", ").replace("：",": ").replace("；","; ").replace("「","“").replace("」","”").replace("、",", ").replace("｜"," · ").replace("（"," (").replace("）",")").replace("㎡"," m²")

func needs_space(left: String, right: String) -> bool:
	if left.is_empty() or right.is_empty(): return false
	return (left.ends_with(".") or left.right(1).is_valid_identifier() or left.right(1).is_valid_int()) and right.left(1).is_valid_identifier()
