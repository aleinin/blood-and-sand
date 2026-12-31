class_name SlowMo
extends RefCounted
## Cinematic speed ramps for local play. It only changes how fast real time feeds the simulation,
## so combat rules are untouched. Online play must replace this with a shared or display-only version.

var enabled := true
var punch := 0.0        ## 0..1, drives the camera push-in
var _scale := 1.0
var _hold := 0.0
var _ease := 0.3
var _rest := 0.0


func trigger(scale: float, hold: float, ease_out: float, force := false) -> void:
	if not enabled or (_rest > 0.0 and not force): return
	_scale = scale
	_hold = hold
	_ease = ease_out
	_rest = hold + ease_out + 1.2


func reset() -> void:
	_scale = 1.0
	_hold = 0.0
	_rest = 0.0
	punch = 0.0
	Engine.time_scale = 1.0


## real_delta is unscaled time.
func update(real_delta: float) -> void:
	_rest -= real_delta
	var slow := _scale < 1.0
	if _hold > 0.0: _hold -= real_delta
	elif slow: _scale = minf(1.0, _scale + real_delta / _ease)
	punch = lerpf(punch, 1.0 if slow and _hold > 0.0 else 0.0, 1.0 - exp((-14.0 if slow else -5.0) * real_delta))
	Engine.time_scale = _scale
