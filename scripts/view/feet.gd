class_name Feet
extends RefCounted
## Keeps each foot planted on the sand until it takes a real step, so bodies never slide over the ground.

var at := {"l": Vector3.ZERO, "r": Vector3.ZERO}
var _from := {"l": Vector3.ZERO, "r": Vector3.ZERO}
var _t := {"l": 1.0, "r": 1.0}
var _swinging := {"l": false, "r": false}
var _phase := 0.0
var _fresh := true


func reset() -> void:
	_fresh = true


## wide: a longer stance for attacks and guards.
func update(delta: float, body: Vector3, yaw: float, vel: Vector2, size: float, wide: float, walking: bool) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var rest := {"l": turn * Vector3(-0.17, 0, -0.16 - wide * 0.24) * size, "r": turn * Vector3(0.18, 0, 0.16 + wide * 0.18) * size}
	var v := Vector3(vel.x, 0, vel.y)
	var speed := v.length()
	if _fresh or at.l.distance_to(body) > 2.2:
		_fresh = false
		for k: String in at:
			at[k] = body + rest[k]
			_t[k] = 1.0
			_swinging[k] = false
	if walking and speed > 0.5: _walk(delta, body, v, speed, rest, size)
	else: _stand(delta, body, v, rest, size)


func _walk(delta: float, body: Vector3, v: Vector3, speed: float, rest: Dictionary, size: float) -> void:
	var cycle := clampf(0.80 - 0.06 * speed, 0.36, 0.74) * size
	var planted := clampf(0.62 - 0.035 * speed, 0.36, 0.6)   # share of the cycle on the ground
	_phase = fposmod(_phase + delta / cycle, 1.0)
	for k: String in at:
		var p := fposmod(_phase + (0.5 if k == "r" else 0.0), 1.0)
		if p < planted:
			_swinging[k] = false
			at[k].y = 0.0
			continue
		if not _swinging[k]:
			_swinging[k] = true
			_from[k] = at[k]
		var s := (p - planted) / (1.0 - planted)
		var remaining := (1.0 - s) * (1.0 - planted) * cycle
		var landing: Vector3 = body + v * (remaining + planted * cycle * 0.5) + rest[k] * 0.55
		at[k] = _from[k].lerp(landing, smoothstep(0.0, 1.0, s))
		at[k].y = sin(s * PI) * (0.08 + 0.03 * speed) * size
		_t[k] = 1.0


func _stand(delta: float, body: Vector3, v: Vector3, rest: Dictionary, size: float) -> void:
	for k: String in at:
		var other := "r" if k == "l" else "l"
		var goal: Vector3 = body + rest[k] + v * 0.07
		if _swinging[k]:   # caught mid-stride: finish the step
			_swinging[k] = false
			_from[k] = at[k]
			_t[k] = 0.35
		if _t[k] < 1.0:
			_t[k] = minf(1.0, _t[k] + delta / 0.15)
			at[k] = _from[k].lerp(goal, smoothstep(0.0, 1.0, _t[k]))
			at[k].y = sin(_t[k] * PI) * 0.1 * size
		else:
			var off: float = at[k].distance_to(goal)
			if off > 0.5 * size or (off > 0.17 * size and _t[other] >= 1.0):
				_from[k] = at[k]
				_t[k] = 0.0
