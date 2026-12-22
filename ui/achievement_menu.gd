extends Control

const UI := preload("res://ui/rail_ui.gd")
const Badges := preload("res://ui/achievement_badges.gd")
const TIERS := ["Bronze", "Argent", "Or", "Platine"]
const METALS := [Color("e5a377"), Color("cddbe0"), UI.GOLD, Color("93e7e4")]
const PAGE_SIZE := 9

var page := 0
var selection := 0
var entries: Array = []
var tabs: Array[Button] = []
var cards := Control.new()
var page_label: Label
var previous: Button
var next: Button

func _ready() -> void:
	var bg := TextureRect.new()
	bg.texture = preload("res://assets/ui/terminal.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("03161bcc")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var book := Badges.make("book", 78)
	book.position = Vector2(42, 23)
	add_child(book)
	_text(self, "CARNET DU CONDUCTEUR", Rect2(137, 21, 655, 48), 34, UI.PAPER)
	var total := Achievements.definitions.size()
	var done := 0
	for d in Achievements.definitions:
		if Achievements.unlocked.has(d.id):
			done += 1
	_text(self, "%d / %d succès débloqués" % [done, total], Rect2(139, 69, 300, 28), 18, UI.GOLD)
	_bar(self, Rect2(391, 80, 260, 8), float(done) / maxi(1, total), UI.GOLD)
	var back := _button("Retour au menu", Rect2(1020, 40, 216, 46))
	UI.button(back, preload("res://assets/ui/exit.svg"), 20)
	back.pressed.connect(_back)
	for i in 3:
		var tab := _button(["Tous", "Débloqués", "À débloquer"][i], Rect2(44 + i*173, 120, 163, 40))
		tabs.append(tab)
		tab.pressed.connect(_filter.bind(i))
	add_child(cards)
	cards.position = Vector2(44, 178)
	cards.size = Vector2(1192, 436)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	previous = _button("‹   Précédent", Rect2(394, 640, 164, 44))
	next = _button("Suivant   ›", Rect2(722, 640, 164, 44))
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	page_label = _text(self, "", Rect2(558, 640, 164, 44), 18, UI.PAPER)
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_filter(0)

func _text(parent: Control, caption: String, area: Rect2, size: int, tint: Color) -> Label:
	var item := Label.new()
	item.text = caption
	item.position = area.position
	item.size = area.size
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", tint)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

func _button(caption: String, area: Rect2) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = area.position
	b.size = area.size
	UI.button(b)
	add_child(b)
	return b

func _bar(parent: Control, area: Rect2, ratio: float, color: Color) -> void:
	var track := ColorRect.new()
	track.color = Color("061115")
	track.position = area.position
	track.size = area.size
	parent.add_child(track)
	var fill := ColorRect.new()
	fill.color = color
	fill.size = Vector2(area.size.x * clampf(ratio, 0, 1), area.size.y)
	track.add_child(fill)

func _filter(index: int) -> void:
	selection = index
	for i in tabs.size():
		UI.button(tabs[i], null, 0, i == index)
	entries.clear()
	for d in Achievements.definitions:
		if index == 0 or Achievements.unlocked.has(d.id) == (index == 1):
			entries.append(d)
	page = 0
	_turn(0)

func _turn(offset: int) -> void:
	var pages := maxi(1, ceili(float(entries.size()) / PAGE_SIZE))
	page = clampi(page + offset, 0, pages - 1)
	page_label.text = "Page %d / %d" % [page + 1, pages]
	previous.disabled = page == 0
	next.disabled = page == pages - 1
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	if entries.is_empty():
		var empty := _text(cards, "Aucun succès débloqué pour le moment." if selection == 1 else "Tous les succès sont débloqués !", Rect2(0, 135, 1192, 120), 24, UI.PAPER)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in range(page * PAGE_SIZE, mini(entries.size(), (page+1)*PAGE_SIZE)):
		_card(entries[i], i % PAGE_SIZE)

func _card(d: Dictionary, slot: int) -> void:
	var done := Achievements.unlocked.has(d.id)
	var secret := bool(d.secret) and not done
	var tier := int(d.tier)
	var metal: Color = METALS[tier]
	var panel := Panel.new()
	panel.position = Vector2(slot % 3 * 402, floori(slot / 3.0) * 150)
	panel.size = Vector2(388, 136)
	var style := UI.plate(Color("183538") if done else Color("0d2429"), metal if done else Color("385458"), 0)
	style.border_width_left = 4 if done else 1
	panel.add_theme_stylebox_override("panel", style)
	cards.add_child(panel)
	var art := Badges.make("lock" if secret else d.id, 94, done)
	art.position = Vector2(13, 21)
	panel.add_child(art)
	var title := "Succès secret" if secret else str(d.name)
	_text(panel, title, Rect2(119, 10, 260, 27), 18, UI.PAPER)
	var desc := _text(panel, "Objectif masqué" if secret else str(d.desc), Rect2(119, 36, 258, 56), 12, Color("cad8d7"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	desc.add_theme_constant_override("line_spacing", -1)
	desc.offset_left = 119
	desc.offset_top = 36
	desc.offset_right = 377
	desc.offset_bottom = 92
	var target := maxi(1, int(d.target))
	var value := target if done else mini(int(Achievements.stats.get(d.key, 0)), target)
	var status := "Débloqué" if done else ("Verrouillé" if secret else "%d / %d" % [value, target])
	_text(panel, TIERS[tier].to_upper(), Rect2(119, 93, 90, 20), 13, metal)
	var progress := _text(panel, status, Rect2(208, 93, 162, 20), 14, UI.GOLD if done else Color("bed0d0"))
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar(panel, Rect2(119, 118, 251, 5), 0.0 if secret else float(value) / target, metal)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
	elif event.is_action_pressed("ui_page_up"):
		_turn(-1)
	elif event.is_action_pressed("ui_page_down"):
		_turn(1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_turn(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_turn(1)

func _back() -> void:
	get_tree().change_scene_to_file("res://ui/menu.tscn")

