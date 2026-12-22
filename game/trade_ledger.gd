extends VBoxContainer

const UI := preload("res://ui/rail_ui.gd")
const CARD_BG := Color("0a1b20")
const CARD_EDGE := Color("48626a")
const TOTAL_BG := Color("162f35")
const BRASS := Color("c99853")
const MUTED := Color("c7bfb0")
const DIM := Color("8da3a6")
const GOOD := Color("a9e59c")
const WARN := Color("ff9d4f")
const BAD := Color("ff9a7a")

var _cargo_panel: PanelContainer
var _stock_value: Label
var _stock_bar: ProgressBar
var _overflow_label: Label
var _prod_value: Label
var _fill_value: Label
var _base_value: Label
var _bonus_value: Label
var _rate_value: Label
var _unit_value: Label
var _total_value: Label
var _total_panel: PanelContainer
var _bar_fill: StyleBoxFlat

func _init() -> void:
	name = "TradeLedger"
	custom_minimum_size.x = 520
	add_theme_constant_override("separation", 14)

	UI.heading(self, "COMPTOIR   /   Vente de marchandises", UI.icon(0), 60)

	var top_rule := ColorRect.new()
	top_rule.custom_minimum_size.y = 1
	top_rule.color = Color(BRASS, 0.48)
	add_child(top_rule)

	# --- CARGAISON ---
	_cargo_panel = PanelContainer.new()
	_cargo_panel.add_theme_stylebox_override("panel", UI.plate(CARD_BG, CARD_EDGE, 14))
	add_child(_cargo_panel)

	var cargo_box := VBoxContainer.new()
	cargo_box.add_theme_constant_override("separation", 10)
	_cargo_panel.add_child(cargo_box)

	cargo_box.add_child(_section_title("CARGAISON"))

	var stock_row := HBoxContainer.new()
	cargo_box.add_child(stock_row)
	var stock_lbl := Label.new()
	stock_lbl.text = "Stock"
	stock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock_lbl.add_theme_font_size_override("font_size", 14)
	stock_lbl.add_theme_color_override("font_color", MUTED)
	stock_row.add_child(stock_lbl)
	_stock_value = Label.new()
	_stock_value.add_theme_font_size_override("font_size", 16)
	_stock_value.add_theme_color_override("font_color", UI.PAPER)
	stock_row.add_child(_stock_value)

	_stock_bar = ProgressBar.new()
	_stock_bar.show_percentage = false
	_stock_bar.custom_minimum_size.y = 10
	_stock_bar.min_value = 0.0
	_stock_bar.max_value = 100.0
	var track := UI.plate(Color("061216"), Color("2f474d"), 0)
	track.set_corner_radius_all(4)
	_stock_bar.add_theme_stylebox_override("background", track)
	_bar_fill = UI.plate(UI.GOLD, Color("ffe6ac"), 0)
	_bar_fill.set_corner_radius_all(4)
	_stock_bar.add_theme_stylebox_override("fill", _bar_fill)
	cargo_box.add_child(_stock_bar)

	_overflow_label = Label.new()
	_overflow_label.text = "Capacité dépassée — stock conservé, production suspendue jusqu'à la vente."
	_overflow_label.custom_minimum_size.x = 460
	_overflow_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overflow_label.add_theme_font_size_override("font_size", 12)
	_overflow_label.add_theme_color_override("font_color", WARN)
	_overflow_label.visible = false
	cargo_box.add_child(_overflow_label)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 12)
	cargo_box.add_child(stats_row)
	_prod_value = _stat_chip(stats_row, "Production totale")
	_fill_value = _stat_chip(stats_row, "Temps pour remplir")

	# --- TARIFICATION ---
	var pricing_panel := PanelContainer.new()
	pricing_panel.add_theme_stylebox_override("panel", UI.plate(CARD_BG, CARD_EDGE, 14))
	add_child(pricing_panel)

	var pricing_box := VBoxContainer.new()
	pricing_box.add_theme_constant_override("separation", 8)
	pricing_panel.add_child(pricing_box)

	pricing_box.add_child(_section_title("TARIFICATION"))
	_base_value = _ledger_row(pricing_box, "Prix de base", 14, MUTED, 14, UI.PAPER)
	_bonus_value = _ledger_row(pricing_box, "Bonus raffinage", 14, MUTED, 14, UI.PAPER)
	_rate_value = _ledger_row(pricing_box, "Cours local", 14, MUTED, 14, UI.PAPER)

	var unit_rule := ColorRect.new()
	unit_rule.custom_minimum_size.y = 1
	unit_rule.color = Color("58727366")
	pricing_box.add_child(unit_rule)

	_unit_value = _ledger_row(pricing_box, "Valeur unitaire", 15, UI.PAPER, 17, UI.GOLD)

	# --- VALEUR TOTALE ---
	_total_panel = PanelContainer.new()
	var total_style := UI.plate(TOTAL_BG, BRASS, 14)
	total_style.border_width_left = 4
	_total_panel.add_theme_stylebox_override("panel", total_style)
	add_child(_total_panel)

	var total_row := HBoxContainer.new()
	total_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_total_panel.add_child(total_row)

	var total_lbl := Label.new()
	total_lbl.text = "Valeur totale"
	total_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	total_lbl.add_theme_font_size_override("font_size", 16)
	total_lbl.add_theme_color_override("font_color", UI.PAPER)
	total_row.add_child(total_lbl)

	_total_value = Label.new()
	_total_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_total_value.add_theme_font_size_override("font_size", 22)
	_total_value.add_theme_color_override("font_color", UI.GOLD)
	total_row.add_child(_total_value)

func _section_title(caption: String) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", UI.GOLD)
	return lbl

func _stat_chip(parent: HBoxContainer, caption: String) -> Label:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.add_theme_stylebox_override("panel", UI.plate(Color("10262c"), Color("354f55"), 10))
	parent.add_child(chip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	chip.add_child(col)
	var lbl := Label.new()
	lbl.text = caption
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", MUTED)
	col.add_child(lbl)
	var val := Label.new()
	val.add_theme_font_size_override("font_size", 16)
	val.add_theme_color_override("font_color", UI.PAPER)
	col.add_child(val)
	return val

func _ledger_row(parent: VBoxContainer, caption: String, lbl_size: int, lbl_color: Color, val_size: int, val_color: Color) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = caption
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", lbl_size)
	lbl.add_theme_color_override("font_color", lbl_color)
	row.add_child(lbl)
	var val := Label.new()
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.add_theme_font_size_override("font_size", val_size)
	val.add_theme_color_override("font_color", val_color)
	row.add_child(val)
	return val

func update_data(resources: int, cap: int, production: float, base_price: int, bonus: float, local_rate: float, unit_price: float) -> void:
	var overflow := resources > cap and cap > 0
	var full := resources == cap and cap > 0
	_stock_value.text = "%d / %d" % [resources, cap]
	_stock_value.add_theme_color_override("font_color", WARN if overflow else UI.PAPER)
	_cargo_panel.add_theme_stylebox_override("panel", UI.plate(CARD_BG, WARN if overflow else CARD_EDGE, 14))
	_stock_bar.value = clampf((float(resources) / maxf(1.0, float(cap))) * 100.0, 0.0, 100.0)
	_bar_fill.bg_color = WARN if overflow else UI.GOLD
	_bar_fill.border_color = Color("ffd099") if overflow else Color("ffe6ac")
	_overflow_label.visible = overflow

	var prod_label := ("%.2f" % production) if absf(production - roundf(production)) > 0.01 else str(roundi(production))
	_prod_value.text = "%s res/s" % prod_label
	_prod_value.add_theme_color_override("font_color", UI.PAPER if production > 0.0 else DIM)

	if overflow:
		_fill_value.text = "Capacité dépassée"
		_fill_value.add_theme_color_override("font_color", WARN)
	elif full:
		_fill_value.text = "Stock plein"
		_fill_value.add_theme_color_override("font_color", UI.GOLD)
	elif production > 0.0:
		_fill_value.text = "%d s" % ceili(float(cap - resources) / production)
		_fill_value.add_theme_color_override("font_color", UI.PAPER)
	else:
		_fill_value.text = "Production nulle"
		_fill_value.add_theme_color_override("font_color", DIM)

	_base_value.text = "%d $" % base_price
	_bonus_value.text = "+%.1f $" % bonus
	_bonus_value.add_theme_color_override("font_color", GOOD if bonus > 0.0 else DIM)
	_rate_value.text = "×%.2f" % local_rate
	if local_rate > 1.005:
		_rate_value.add_theme_color_override("font_color", GOOD)
	elif local_rate < 0.995:
		_rate_value.add_theme_color_override("font_color", BAD)
	else:
		_rate_value.add_theme_color_override("font_color", UI.PAPER)

	_unit_value.text = "%.2f $" % unit_price

	var total := roundi(resources * unit_price)
	_total_value.text = "%d $" % total
	_total_value.add_theme_color_override("font_color", UI.GOLD if total > 0 else DIM)
	var total_style := UI.plate(TOTAL_BG if total > 0 else CARD_BG, BRASS if total > 0 else CARD_EDGE, 14)
	total_style.border_width_left = 4
	_total_panel.add_theme_stylebox_override("panel", total_style)
