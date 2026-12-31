class_name Menu
extends Control
## Title, pause and result panels.

signal fight_chosen(index: int)
signal resumed
signal setting_changed(id: String, on: bool)

const CONTROLS := "WASD move     Mouse aim     Shift sprint     Space dodge\nLeft click attack (hold to charge)     Right click block (tap just before a hit to parry)\nQ shield bash     E shield charge     F kick (breaks blocks)     Middle click lock on"
const LEGEND := "White circle: block, parry or dodge.   Yellow triangle: heavy, wrecks your guard.   Red cross: cannot be blocked, dodge it."

var settings := {"shake": true, "blood": true, "intent": true, "slowmo": true}
var paused := false
var _box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.02, 0.62)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1d130c")
	style.border_color = Color("a8763a")
	style.set_border_width_all(2)
	style.set_content_margin_all(34)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	panel.add_child(_box)


func _label(text: String, px: int, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	_box.add_child(l)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(480, 46)
	b.size_flags_horizontal = SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 20)
	for look: Array in [["normal", "4a1512"], ["hover", "7d1f19"], ["pressed", "320e0c"], ["focus", "7d1f19"]]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(look[1])
		s.border_color = Color("a8763a")
		s.set_border_width_all(1)
		s.content_margin_left = 18
		s.content_margin_right = 18
		b.add_theme_stylebox_override(look[0], s)
	b.pressed.connect(action)
	_box.add_child(b)
	return b


func _open(title: String, color: Color, text: String) -> void:
	paused = false
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_label(title, 52, color)
	if text != "": _label(text, 19, Hud.PARCHMENT)
	show()


func _fights() -> void:
	for i in DB.fights().size():
		var f: Dictionary = DB.fights()[i]
		_button("%s:  %s" % [f.title, f.blurb], func() -> void: fight_chosen.emit(i))


func title() -> void:
	_open("BLOOD AND SAND", Hud.GOLD, "Combat prototype")
	_fights()
	_label(CONTROLS, 16, Hud.PARCHMENT)
	_label(LEGEND, 16, Hud.PARCHMENT)
	_button("Quit", get_tree().quit)


func pause() -> void:
	_open("PAUSED", Hud.GOLD, "")
	paused = true
	_button("Resume", func() -> void: resumed.emit())
	for row: Array in [["shake", "Camera shake"], ["slowmo", "Slow motion"], ["blood", "Blood"], ["intent", "Attack warning symbols"]]:
		var c := CheckButton.new()
		c.text = row[1]
		c.button_pressed = settings[row[0]]
		c.size_flags_horizontal = SIZE_SHRINK_CENTER
		c.toggled.connect(func(on: bool) -> void:
			settings[row[0]] = on
			setting_changed.emit(row[0], on))
		_box.add_child(c)
	_label(CONTROLS, 16, Hud.PARCHMENT)
	_button("Leave fight", title)


func result(won: bool, index: int, stats: String) -> void:
	_open("VICTORY" if won else "YOU HAVE FALLEN", Hud.GOLD if won else Color("c23a2c"), stats)
	if won and index + 1 < DB.fights().size():
		_button("Next fight: " + DB.fights()[index + 1].title, func() -> void: fight_chosen.emit(index + 1))
	_button("Fight again", func() -> void: fight_chosen.emit(index))
	_button("Main menu", title)
