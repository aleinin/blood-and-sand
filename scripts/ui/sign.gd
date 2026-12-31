class_name Sign
extends Control
## The symbols used in a fight. The HUD, the tutorial and the guide all draw them here, so they always match.

var kind := "white"


static func make(p_kind: String, side := 64.0) -> Sign:
	var s := Sign.new()
	s.kind = p_kind
	s.custom_minimum_size = Vector2(side, side)
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	s.size_flags_horizontal = SIZE_SHRINK_CENTER
	return s


func _process(_delta: float) -> void:
	if is_visible_in_tree(): queue_redraw()


func _draw() -> void:
	var beat := fmod(Time.get_ticks_msec() * 0.001, 1.4) / 1.0
	paint(self, kind, size * 0.5, maxf(0.0, 1.0 - beat), size.x / 90.0)


## closing: how much of the warning is left, 1 to 0. The ring touches the symbol exactly when the blow lands.
static func paint(on: CanvasItem, what: String, c: Vector2, closing := 0.0, k := 1.0) -> void:
	match what:
		"white", "yellow", "red":
			var color: Color = FighterView.INTENT[what]
			on.draw_circle(c, 19 * k, Hud.DARK)
			on.draw_arc(c, (19 + closing * 26.0) * k, 0, TAU, 40, Color(color, 0.9), 3.0 * k)
			if what == "white": on.draw_circle(c, 9 * k, color)
			elif what == "yellow": on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -12) * k, c + Vector2(11, 8) * k, c + Vector2(-11, 8) * k]), color)
			else:
				on.draw_line(c + Vector2(-9, -9) * k, c + Vector2(9, 9) * k, color, 6.0 * k)
				on.draw_line(c + Vector2(9, -9) * k, c + Vector2(-9, 9) * k, color, 6.0 * k)
		"blue":
			on.draw_circle(c, 15 * k, Hud.DARK)
			on.draw_rect(Rect2(c - Vector2(7, 7) * k, Vector2(14, 14) * k), FighterView.INTENT.blue)
		"mark": _area(on, c, k, Color(1, 1, 1))
		"mark_gold": _area(on, c, k, Color("ffc930"))
		"mark_orange": _area(on, c, k, Color("ff9a2e"))
		"mark_red": _area(on, c, k, FighterView.INTENT.red)
		"broken":
			on.draw_rect(Rect2(c + Vector2(-36, -9) * k, Vector2(72, 7) * k), Color("a3221c"))
			on.draw_rect(Rect2(c + Vector2(-36, 2) * k, Vector2(72, 7) * k), Hud.GOLD)
		"frenzy":
			for i in 6: on.draw_rect(Rect2(c + Vector2(-37 + i * 12.6, -5) * k, Vector2(10, 10) * k), Color("ff5a3c") if i < 4 else Hud.DARK)
		"net":
			for i in 5:
				var a := (i - 2) * 11.0
				var reach := sqrt(30.0 * 30.0 - a * a)
				on.draw_line(c + Vector2(a, -reach) * k, c + Vector2(a, reach) * k, FighterView.INTENT.purple, 2.0 * k)
				on.draw_line(c + Vector2(-reach, a) * k, c + Vector2(reach, a) * k, FighterView.INTENT.purple, 2.0 * k)
		"ult":
			on.draw_circle(c, 32 * k, Color(0.85, 0.4, 0.08, 0.5))
			on.draw_arc(c, 32 * k, 0, TAU, 48, Color("ff9a2e"), 6.0 * k)
			var font := ThemeDB.fallback_font
			var px := int(34 * k)
			on.draw_string(font, c + Vector2(-font.get_string_size("R", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, px * 0.36), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, px, Hud.PARCHMENT)


static func _area(on: CanvasItem, c: Vector2, k: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 17: points.append(c + Vector2(0, 20) * k + Vector2.from_angle(-PI * (0.12 + 0.76 * i / 16.0)) * 42.0 * k)
	points.append(c + Vector2(0, 26) * k)
	on.draw_colored_polygon(points, Color(color, 0.22))
	points.append(points[0])
	on.draw_polyline(points, color, 3.0 * k)
