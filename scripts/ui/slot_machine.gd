class_name SlotMachine
extends VBoxContainer
## Three reels that stop one after another. Each lands on a boon; the player keeps one.

signal chosen(index: int)

const CELL := Vector2(290, 268)

var offers: Array = []
var auto := false   ## bots pull and pick by themselves
var _reels: Array = []
var _lever: Button
var _hint: Label
var _time := -1.0
var _done := false
var _waited := 0.0


func setup(p_offers: Array, lever: Button, hint: Label) -> void:
	offers = p_offers
	_lever = lever
	_hint = hint
	alignment = BoxContainer.ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in offers.size():
		var r := Reel.new()
		r.custom_minimum_size = CELL
		r.clip_contents = true
		for k in 14 + i * 7: r.strip.append(Boons.roll(rng, 1)[0])
		r.strip.append(offers[i])
		r.length = 1.5 + i * 0.75
		r.picked.connect(func() -> void: _pick(i))
		row.add_child(r)
		_reels.append(r)
	_lever.pressed.connect(pull)


func pull() -> void:
	if _time >= 0.0: return
	_time = 0.0
	_lever.disabled = true
	_hint.text = "..."


func ready_to_pick() -> bool: return _done


func _process(delta: float) -> void:
	if auto:
		_waited += delta
		if _waited > 0.4: pull()
	if _time < 0.0: return
	_time += delta
	var all := true
	for r: Reel in _reels:
		r.advance(_time)
		all = all and r.stopped >= 0.0
	if all and not _done:
		_done = true
		_waited = 0.0
		_hint.text = "Choose one to keep (click it, or press 1, 2 or 3)"
		for r: Reel in _reels: r.open = true
	if auto and _done and _waited > 1.2: _pick(0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	var k: int = (event as InputEventKey).physical_keycode
	if k == KEY_SPACE: pull()
	elif k >= KEY_1 and k <= KEY_3: _pick(k - KEY_1)


func _pick(i: int) -> void:
	if not _done or i >= offers.size(): return
	set_process(false)
	_done = false
	chosen.emit(i)


class Reel extends Control:
	signal picked
	var strip: Array = []
	var length := 1.5
	var stopped := -1.0
	var open := false
	var _at := 0.0
	var _hover := false

	func _ready() -> void:
		mouse_entered.connect(func() -> void: _hover = true)
		mouse_exited.connect(func() -> void: _hover = false)

	func _gui_input(event: InputEvent) -> void:
		if open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: picked.emit()

	func advance(time: float) -> void:
		var t := clampf(time / length, 0.0, 1.0)
		var s := 1.0 - pow(1.0 - t, 2.6)
		_at = s * (strip.size() - 1)
		if t >= 1.0 and stopped < 0.0: stopped = 0.0
		if stopped >= 0.0: stopped = time - length

	func _process(_delta: float) -> void: queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0e0906"))
		for i in strip.size():
			var y := (_at - i) * size.y
			if absf(y) < size.y: _card(strip[i], y)
		var c: Color = Boons.COLORS[strip[-1][1]]
		if stopped < 0.0:
			for k in 5:   # rounded-drum shading while spinning
				draw_rect(Rect2(0, k * 7, size.x, 7), Color(0, 0, 0, 0.5 - k * 0.1))
				draw_rect(Rect2(0, size.y - (k + 1) * 7, size.x, 7), Color(0, 0, 0, 0.5 - k * 0.1))
			draw_rect(Rect2(Vector2.ZERO, size), Color("a8763a"), false, 3.0)
			return
		var flash := maxf(0.0, 1.0 - stopped * 1.8)
		var rare: int = strip[-1][1]
		if rare >= 2:   # rays behind the best finds
			for k in 12:
				var a := k * TAU / 12.0 + stopped * 0.6
				var mid := size * 0.5
				draw_colored_polygon(PackedVector2Array([mid, mid + Vector2.from_angle(a) * 220, mid + Vector2.from_angle(a + 0.2) * 220]), Color(c, 0.07 + 0.05 * (rare - 2)))
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, flash * 0.55))
		draw_rect(Rect2(Vector2.ZERO, size), c if not (_hover and open) else Color.WHITE, false, 9.0 if _hover and open else 5.0)

	func _card(b: Array, y: float) -> void:
		var c: Color = Boons.COLORS[b[1]]
		draw_rect(Rect2(0, y, size.x, size.y), Color(c.darkened(0.78), 1.0))
		draw_rect(Rect2(0, y, size.x, 34), Color(c, 0.85))
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, y + 24), String(Boons.RARITIES[b[1]]).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color("160e08"))
		draw_string(font, Vector2(0, y + 82), Boons.title(b), HORIZONTAL_ALIGNMENT_CENTER, size.x, 27, c.lightened(0.45))
		draw_multiline_string(font, Vector2(14, y + 118), Boons.text(b), HORIZONTAL_ALIGNMENT_CENTER, size.x - 28, 18, 3, Color("f2e6cf"))
		draw_multiline_string(font, Vector2(14, y + 202), Boons.help(b[0]), HORIZONTAL_ALIGNMENT_CENTER, size.x - 28, 15, 3, Color("b8a88c"))
