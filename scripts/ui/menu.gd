class_name Menu
extends Control
## Title, pause and result panels.

signal fight_chosen(index: int)
signal resumed
signal run_continued(index: int)   ## next or repeated fight, keeping boons
signal lap_pressed
signal host_pressed
signal join_pressed(code: String)
signal lobby_pressed
signal left
signal style_chosen(id: String)
signal name_changed(value: String)
signal setting_changed(id: String, on: bool)

const CONTROLS := "WASD move     Mouse aim     Shift sprint     Space dodge\nLeft click attack (hold to charge)     Right click block (tap just before a hit to parry)\nQ  E  F  your weapon's three abilities     R  ultimate, when charged     Middle click lock on"
const ULT_HINT := "Perfect parries and perfect dodges charge your ultimate fastest. A foe glowing blue has braced: defend, it is their turn.\nThe mark on the sand is exactly what your next attack will hit. It turns gold when an enemy is inside."
const LEGEND := "White circle: block, parry or dodge.   Yellow triangle: heavy, wrecks your guard.   Red cross: cannot be blocked, dodge it."

var settings := {"shake": true, "blood": true, "intent": true, "slowmo": true, "reach": true}
var paused := false
var player_name := "Gladiator"
var style := "player"
var machine: SlotMachine   ## while the slot machine is open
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
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 7)
	panel.add_child(_box)


func _label(text: String, px: int, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	_box.add_child(l)


func _field(parent: Node, hint: String, value: String, longest: int, width: float) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = value
	e.max_length = longest
	e.custom_minimum_size = Vector2(width, 46)
	e.add_theme_font_size_override("font_size", 20)
	parent.add_child(e)
	return e


func _button(text: String, action: Callable, parent: Node = null, width := 480.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 42)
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
	(parent if parent else _box).add_child(b)
	return b


func _open(title: String, color: Color, text: String) -> void:
	paused = false
	machine = null
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_label(title, 52, color)
	if text != "": _label(text, 19, Hud.PARCHMENT)
	show()


## Weapon picker. Picking one shows its abilities.
func _styles() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var info := Label.new()
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_color_override("font_color", Hud.GOLD)
	var buttons := {}
	var refresh := func() -> void:
		for id: String in buttons: buttons[id].modulate = Color(1.5, 1.4, 1.1) if id == style else Color(0.6, 0.6, 0.6)
		var d := DB.fighter(style)
		info.text = d.blurb
		for i in 3: info.text += "\n%s   %s: %s" % ["QEF"[i], d.abilities[i].name, d.abilities[i].tip]
		info.text += "\nR   %s: %s" % [d.ult_name, d.ult_tip]
	for id: String in DB.STYLES:
		buttons[id] = _button(DB.fighter(id).style, func() -> void:
			style = id
			refresh.call()
			style_chosen.emit(id), row, 230)
	_box.add_child(info)
	refresh.call()


func _fights() -> void:
	for i in DB.fights().size():
		var f: Dictionary = DB.fights()[i]
		_button("%s:  %s" % [f.title, f.blurb], func() -> void: fight_chosen.emit(i))


func title() -> void:
	_open("BLOOD AND SAND", Hud.GOLD, "Choose your weapon")
	_styles()
	_label("Play alone", 19, Hud.PARCHMENT)
	_fights()
	_label("Play together (2 to 4 players)", 19, Hud.PARCHMENT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var who := _field(row, "Your name", player_name, 14, 200)
	who.text_changed.connect(func(t: String) -> void:
		player_name = t
		name_changed.emit(t))
	_button("Host a game", func() -> void: host_pressed.emit(), row, 170)
	var code := _field(row, "Code", "", 5, 110)
	code.text_changed.connect(func(t: String) -> void:
		var at := code.caret_column
		code.text = t.to_upper()
		code.caret_column = at)
	var go := func() -> void:
		if code.text.strip_edges().length() == 5: join_pressed.emit(code.text)
	code.text_submitted.connect(func(_t: String) -> void: go.call())
	_button("Join", go, row, 110)
	_label(CONTROLS, 16, Hud.PARCHMENT)
	_label(LEGEND, 16, Hud.PARCHMENT)
	_label(ULT_HINT, 16, Hud.PARCHMENT)
	_button("Quit", get_tree().quit)
	_label("Version " + str(ProjectSettings.get_setting("application/config/version")), 13, Color("8a7a62"))


func message(title_text: String, text: String) -> void:
	_open(title_text, Hud.GOLD, text)
	_button("Main menu", func() -> void: left.emit())


func lobby(code: String, people: Array, hosting: bool) -> void:
	_open("CODE: " + code, Hud.GOLD, "Friends pick Join on the main menu and type this code." if hosting else "Waiting for the host to pick a fight.")
	for p: Variant in people:
		if p is Dictionary: _label(str(p.get("name", "?")) + (",  " + str(DB.fighter(p.style).style).to_lower() if p.get("style", "") in DB.STYLES else "") + ("" if p.get("online", true) else " (reconnecting)"), 22, Color("a9d6a0"))
	_styles()
	if hosting:
		_button("Copy code", func() -> void: DisplayServer.clipboard_set(code))
		_fights()
	_button("Leave", func() -> void: left.emit())


func pause(online := false) -> void:
	_open("MENU" if online else "PAUSED", Hud.GOLD, "The fight goes on while this is open." if online else "")
	paused = true
	_button("Resume", func() -> void: resumed.emit())
	for row: Array in [["shake", "Camera shake"], ["slowmo", "Slow motion"], ["blood", "Blood"], ["intent", "Attack warning symbols"], ["reach", "Show my next attack on the sand"]]:
		var c := CheckButton.new()
		c.text = row[1]
		c.button_pressed = settings[row[0]]
		c.size_flags_horizontal = SIZE_SHRINK_CENTER
		c.toggled.connect(func(on: bool) -> void:
			settings[row[0]] = on
			setting_changed.emit(row[0], on))
		_box.add_child(c)
	_label(CONTROLS, 16, Hud.PARCHMENT)
	_button("Leave game" if online else "Leave fight", func() -> void: left.emit())


func slots(offers: Array, done: Callable) -> void:
	_open("FORTUNE FAVOURS YOU", Hud.GOLD, "The crowd wants a reward. Pull the lever.")
	var hint := Label.new()
	var lever := _button("Pull the lever", func() -> void: pass, null, 300)
	machine = SlotMachine.new()
	machine.setup(offers, lever, hint)
	machine.chosen.connect(done, CONNECT_DEFERRED)
	_box.add_child(machine)
	_box.move_child(machine, lever.get_index())
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Hud.PARCHMENT)
	_box.add_child(hint)
	var odds := HBoxContainer.new()
	odds.alignment = BoxContainer.ALIGNMENT_CENTER
	odds.add_theme_constant_override("separation", 22)
	_box.add_child(odds)
	for i in 4:
		var l := Label.new()
		l.text = "%s %d%%" % [Boons.RARITIES[i], DB.boons().chances[i]]
		l.add_theme_color_override("font_color", Boons.COLORS[i])
		odds.add_child(l)


func result(won: bool, index: int, stats: String, role := 0, boons: Array = [], waiting: Array = []) -> void:
	_open("VICTORY" if won else "YOU HAVE FALLEN", Hud.GOLD if won else Color("c23a2c"), stats)
	for b: Array in boons: _label("%s: %s" % [Boons.title(b), Boons.text(b)], 17, Boons.COLORS[b[1]])
	if not waiting.is_empty():
		_label("Waiting for %s to choose a reward..." % ", ".join(waiting), 19, Hud.PARCHMENT)
		_button("Back to lobby", func() -> void: lobby_pressed.emit())
		return
	if role == 2:
		_label("Waiting for the host to pick the next fight.", 19, Hud.PARCHMENT)
		_button("Leave game", func() -> void: left.emit())
		return
	if won and index + 1 < DB.fights().size():
		_button("Next fight: " + DB.fights()[index + 1].title, func() -> void: run_continued.emit(index + 1))
	elif won: _button("Go again with your rewards, against tougher foes", func() -> void: lap_pressed.emit())
	_button("Fight again", func() -> void: run_continued.emit(index))
	if role == 1: _button("Back to lobby", func() -> void: lobby_pressed.emit())
	else: _button("Main menu", func() -> void: left.emit())
