extends Translation
# Translate the final display string. Game state and save identifiers stay in
# their original language, including when a player switches during a trip.
var exact := {}
var patterns := []
var cache := {}

func setup(source: String) -> void:
	locale = "fr" if source == "en" else "en"
	var tokens := RegEx.create_from_string("%(?:[+]?[0-9]*(?:[.][0-9]+)?[dfs]|%)")
	var messages: Dictionary = preload("res://core/locale_data.gd").TEXT
	for fr in messages:
		var en: String = messages[fr]
		var key: String = en if source == "en" else fr
		var value: String = fr if source == "en" else en
		if key.is_empty() or key == value:
			continue
		exact[key] = value
		var fields := tokens.search_all(key)
		if fields.is_empty():
			continue
		var expression := "(?s)^"
		var pos := 0
		var weight := 0
		for field in fields:
			var literal := key.substr(pos,field.get_start()-pos)
			weight += literal.length()
			expression += "\\Q" + literal + "\\E"
			match field.get_string():
				"%%": expression += "%"
				"%s": expression += "(.*?)"
				_: expression += "([-+0-9.,]+)"
			pos = field.get_end()
		expression += "\\Q" + key.substr(pos) + "\\E$"
		var parts := PackedStringArray()
		pos = 0
		for field in tokens.search_all(value):
			if field.get_string() != "%%":
				parts.append(value.substr(pos,field.get_start()-pos).replace("%%","%"))
				pos = field.get_end()
		parts.append(value.substr(pos).replace("%%","%"))
		var pattern := RegEx.create_from_string(expression)
		if pattern.get_group_count() == parts.size()-1 and parts.size()>1:
			patterns.append([key.left(fields[0].get_start()),pattern,parts,weight+key.length()-fields[-1].get_end()])
	if source == "en":
		exact["TRADING POST"] = "COMPTOIR"
	patterns.sort_custom(func(a,b): return a[3] > b[3])

func _get_message(src_message: StringName, _context: StringName) -> StringName:
	var key := String(src_message)
	if exact.has(key):
		return exact[key]
	if not cache.has(key):
		if cache.size() >= 2048:
			cache.clear()
		var result := _render(key)
		cache[key] = result if result != key else ""
	return cache[key]

func _render(key: String, depth := 0) -> String:
	if key.is_empty() or depth > 6:
		return key
	if exact.has(key):
		return exact[key]
	for entry in patterns:
		if not key.begins_with(entry[0]):
			continue
		var found: RegExMatch = entry[1].search(key)
		if found == null:
			continue
		var parts: PackedStringArray = entry[2]
		var result := parts[0]
		for i in range(1,parts.size()):
			var arg := found.get_string(i)
			result += (_render(arg,depth+1) if arg != key else arg) + parts[i]
		return result
	for sep in ["\n"," • "," · "," — ",", "," / "]:
		if key.contains(sep):
			var pieces := key.split(sep)
			for i in pieces.size():
				var raw := pieces[i]
				var clean := raw.strip_edges()
				if not clean.is_empty():
					pieces[i] = raw.replace(clean,_render(clean,depth+1))
			return sep.join(pieces)
	return key

