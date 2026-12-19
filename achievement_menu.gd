extends Control
func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("151d22")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 45
	root.offset_right = -45
	root.offset_top = 24
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "LE CARNET DU CONDUCTEUR"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("e5c38c"))
	root.add_child(title)
	var count := Label.new()
	count.text = "%d / %d succès débloqués" % [Achievements.unlocked.size(), Achievements.definitions.size()]
	root.add_child(count)
	var progress := ProgressBar.new()
	progress.max_value = max(1, Achievements.definitions.size())
	progress.value = Achievements.unlocked.size()
	progress.custom_minimum_size.y = 22
	root.add_child(progress)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for d in Achievements.definitions:
		var done: bool = Achievements.unlocked.has(d.id)
		var hidden: bool = bool(d.secret) and not done
		var colors := [Color("bd916b"), Color("b7c9d6"), Color("e5c38c"), Color("b4e5e9")]
		var tint: Color = colors[int(d.tier)] if done else Color("77828b")
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(220, 152)
		card.add_theme_stylebox_override("panel", Achievements.style(Color("26323a") if done else Color("1c252b"), tint))
		grid.add_child(card)
		var box := VBoxContainer.new()
		card.add_child(box)
		var medal := Label.new()
		medal.text = "★" if done else "◇"
		medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		medal.add_theme_font_size_override("font_size", 34)
		medal.add_theme_color_override("font_color", tint)
		box.add_child(medal)
		var name_label := Label.new()
		name_label.text = "???" if hidden else str(d.name)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", tint)
		box.add_child(name_label)
		var desc := Label.new()
		desc.text = "Succès secret" if hidden else str(d.desc)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(desc)
		var status := Label.new()
		status.text = "Débloqué" if done else ("Verrouillé" if hidden else "%d / %d" % [mini(int(Achievements.stats.get(d.key, 0)), int(d.target)), int(d.target)])
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(status)
	var back := Button.new()
	back.text = "Retour au menu principal"
	back.custom_minimum_size.y = 42
	root.add_child(back)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn"))
