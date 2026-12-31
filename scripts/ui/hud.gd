class_name Hud
extends Control
## Combat HUD drawn directly: bars, intent symbols, floating words.

const GOLD := Color("d9a441")
const PARCHMENT := Color("eadfc6")
const DARK := Color(0.08, 0.05, 0.035, 0.82)

var sim: CombatSim
var me: Fighter
var camera: Camera3D
var locked: Fighter
var show_intent := true
var note := ""
var lesson: Tutorial   ## set while practising
var big := ""
var _words: Array = []
var _lag: Dictionary = {}
var _hurt := 0.0
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func say(text: String, at: Vector2, color: Color, size := 26) -> void:
	_words.append({"text": text, "at": Vector3(at.x, 2.1, at.y), "color": color, "size": size, "t": 0.0})


func hurt() -> void:
	_hurt = 1.0


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)
	_hurt = maxf(0.0, _hurt - delta * 2.2)
	for w: Dictionary in _words: w.t += delta
	_words = _words.filter(func(w: Dictionary) -> bool: return w.t < 1.0)
	if sim:
		for f in sim.fighters: _lag[f.id] = move_toward(_lag.get(f.id, f.health), f.health, delta * f.max_health() * 0.35)
	queue_redraw()


func _draw() -> void:
	if sim == null: return
	if _hurt > 0.0:
		for i in 5:
			draw_rect(Rect2(Vector2.ONE * i * 9.0, size - Vector2.ONE * i * 18.0), Color(0.6, 0.04, 0.02, _hurt * 0.3), false, 18.0)
	_player_panel()
	_team_list()
	if lesson and not lesson.finished(): _lesson()
	if big != "": _text(big, size * Vector2(0.5, 0.36), 96, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if note != "": _text(note, Vector2(size.x * 0.5, 120), 26, PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
	for f in sim.fighters:
		if f != me and f.alive(): _enemy(f)
	for w: Dictionary in _words:
		var p := camera.unproject_position(w.at) - Vector2(0, w.t * 46.0)
		_text(w.text, p, w.size, Color(w.color, 1.0 - w.t * w.t), HORIZONTAL_ALIGNMENT_CENTER)


func _text(text: String, at: Vector2, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var origin := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		origin.x -= _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0, 0, 0, color.a * 0.75))
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _bar(r: Rect2, part: float, color: Color, lag := 0.0) -> void:
	draw_rect(r.grow(2.0), DARK)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(lag, 0, 1), r.size.y)), Color(PARCHMENT, 0.55))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(part, 0, 1), r.size.y)), color)
	draw_rect(r.grow(2.0), Color("7a5426"), false, 1.5)


func _player_panel() -> void:
	var o := Vector2(36, size.y - 124)
	draw_rect(Rect2(o - Vector2(14, 30), Vector2(388, 136)), DARK)
	draw_rect(Rect2(o - Vector2(14, 30), Vector2(388, 136)), Color("7a5426"), false, 2.0)
	_text("HEALTH", o + Vector2(0, -8), 13, PARCHMENT)
	_bar(Rect2(o, Vector2(360, 20)), me.health / me.max_health(), Color("a3221c"), _lag.get(me.id, 0.0) / me.max_health())
	_text("STAMINA" if not me.exhausted else "EXHAUSTED", o + Vector2(0, 38), 13, PARCHMENT if not me.exhausted else Color("ff8a5c"))
	_bar(Rect2(o + Vector2(0, 44), Vector2(360, 13)), me.stamina / me.max_stamina(), Color("6d9440") if not me.exhausted else Color("7d5a35"))
	_text("POSTURE (breaks when full)", o + Vector2(0, 75), 13, PARCHMENT)
	_bar(Rect2(o + Vector2(0, 81), Vector2(360, 9)), me.posture / me.max_posture(), GOLD)
	for i in me.boons.size(): _text(Boons.title(me.boons[i]), Vector2(24, size.y - 172 - i * 21), 15, Boons.COLORS[me.boons[i][1]], HORIZONTAL_ALIGNMENT_LEFT)
	for i in me.def.abilities.size():
		var a: Dictionary = me.def.abilities[i]
		_ability(Vector2(464 + i * 96, size.y - 78), 30.0, "QEF"[i], a.name, me.cooldowns.get(a.attack, 0.0), me.cooldown_of(a.attack))
	_ult(Vector2(770, size.y - 84))
	if me.riposte > 0.0: _text("RIPOSTE: ATTACK NOW", size * Vector2(0.5, 0.7), 30, Color("ffb45e"), HORIZONTAL_ALIGNMENT_CENTER)
	if me.def.get("frenzy", false):
		for i in Fighter.FRENZY_MAX:
			draw_rect(Rect2(464 - 30 + i * 43, size.y - 146, 38, 10), Color("ff5a3c") if i < me.frenzy else DARK)
		_text("FRENZY", Vector2(434, size.y - 152), 13, PARCHMENT)
	if me.counter > 0.0: _text("COUNTER READY", Vector2(size.x * 0.5 + 180, size.y - 60), 24, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if me.state == Fighter.State.CHARGE:
		var full := me.state_time >= Fighter.CHARGE_FULL
		_bar(Rect2(size.x * 0.5 - 90, size.y - 100, 180, 9), me.state_time / Fighter.CHARGE_FULL, GOLD if full else PARCHMENT)


func _ability(c: Vector2, r: float, key: String, title: String, left: float, total: float) -> void:
	draw_circle(c, r + 2.0, DARK)
	draw_arc(c, r, -PI / 2, -PI / 2 + TAU * (1.0 - left / total), 40, GOLD if left <= 0.0 else Color("6d5a3c"), 4.0)
	_text(key if left <= 0.0 else str(ceili(left)), c + Vector2(0, 9), 25, PARCHMENT if left <= 0.0 else Color("8a7a62"), HORIZONTAL_ALIGNMENT_CENTER)
	_text(title, c + Vector2(0, r + 20), 13, PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)


func _ult(c: Vector2) -> void:
	var part := me.ult / Fighter.ULT_MAX
	var full := part >= 1.0
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	draw_circle(c, 42, DARK)
	if full: draw_circle(c, 40, Color(0.85, 0.4, 0.08, 0.35 + 0.35 * pulse))
	draw_arc(c, 39, -PI / 2, -PI / 2 + TAU * part, 48, Color("ff9a2e") if full else Color("b5651d"), 6.0)
	_text("R" if full else "%d%%" % (part * 100.0), c + Vector2(0, 11), 34 if full else 20, PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(me.def.ult_name, c + Vector2(0, 62), 14, Color("ffb45e") if full else PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)


func _enemy(f: Fighter) -> void:
	if f.team == me.team:
		_ally(f)
		return
	var h: float = f.def.look.height
	var p := camera.unproject_position(Vector3(f.pos.x, 2.05 * h + 0.2, f.pos.y))
	var boss := f.def.has("phase_at")
	if boss:
		var r := Rect2(size.x * 0.5 - 330, 46, 660, 18)
		_text(String(f.def.name).to_upper(), Vector2(size.x * 0.5, 36), 24, PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
		_bar(r, f.health / f.max_health(), Color("a3221c"), _lag.get(f.id, 0.0) / f.max_health())
		_bar(Rect2(r.position + Vector2(0, 25), Vector2(660, 7)), f.posture / f.max_posture(), GOLD)
	else:
		_bar(Rect2(p - Vector2(46, 0), Vector2(92, 8)), f.health / f.max_health(), Color("a3221c"), _lag.get(f.id, 0.0) / f.max_health())
		_bar(Rect2(p - Vector2(46, -12), Vector2(92, 4)), f.posture / f.max_posture(), GOLD)
	if f == locked:
		var foot := camera.unproject_position(Vector3(f.pos.x, 0.9, f.pos.y))
		draw_arc(foot, 30, 0, TAU, 32, Color(GOLD, 0.8), 2.0)
	if f.state == Fighter.State.BROKEN:
		_text("BROKEN: STRIKE!", p - Vector2(0, 14), 20, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	elif show_intent and f.attack_phase() == 0: _intent(f, p - Vector2(0, 34))
	elif show_intent and f.steady():
		Sign.paint(self, "blue", p - Vector2(0, 34))


func _ally(f: Fighter) -> void:
	var p := camera.unproject_position(Vector3(f.pos.x, 2.3, f.pos.y))
	_text(f.def.name, p - Vector2(0, 6), 16, Color("a9d6a0"), HORIZONTAL_ALIGNMENT_CENTER)
	_bar(Rect2(p - Vector2(34, 0), Vector2(68, 6)), f.health / f.max_health(), Color("5f9a4e"))


func _team_list() -> void:
	var y := size.y - 190.0
	for f in sim.fighters:
		if f == me or f.team != me.team: continue
		_text(f.def.name if f.alive() else f.def.name + " (fallen)", Vector2(36, y - 5), 15, PARCHMENT if f.alive() else Color("b0604f"))
		_bar(Rect2(36, y, 200, 8), f.health / f.max_health(), Color("a3221c"))
		y -= 34.0


## Shape and colour both carry the meaning. The ring closes exactly when the blow lands.
func _intent(f: Fighter, c: Vector2) -> void:
	Sign.paint(self, f.attack.intent, c, 1.0 - f.state_time / f.windup())


## Tutorial: what to do now, how far along, and what went wrong.
func _lesson() -> void:
	var l := lesson.lesson()
	var box := Rect2(18, 18, 610, 172)   # to the side, so it never covers the signs above him
	draw_rect(box, DARK)
	draw_rect(box, Color("7a5426"), false, 2.0)
	Sign.paint(self, l.sign, box.position + Vector2(62, 74), 0.35, 0.95)
	var at := box.position + Vector2(126, 32)
	_text(l.title, at, 22, GOLD)
	var good := Color("a9d6a0")
	draw_multiline_string(_font, at + Vector2(0, 28), "Well done!" if lesson.done else String(l.task), HORIZONTAL_ALIGNMENT_LEFT, 470, 19, 2, good if lesson.done else PARCHMENT)
	draw_multiline_string(_font, at + Vector2(0, 82), lesson.note, HORIZONTAL_ALIGNMENT_LEFT, 470, 17, 2, Color("ff9a7a"))
	for i in int(l.goal): draw_circle(box.position + Vector2(62 + (i - (int(l.goal) - 1) * 0.5) * 22, 134), 7, good if i < lesson.progress else Color("4a3a28"))
	_text("T: skip this lesson     Esc: menu" + ("     Abilities are off for now" if l.has("attack") else ""), at + Vector2(0, 130), 14, Color("b8a88c"))
