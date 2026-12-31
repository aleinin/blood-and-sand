class_name SlowMo
extends RefCounted
## Cinematic speed ramps. They change how fast real time feeds the simulation, never the combat rules.
## Online, only the final kill slows time (everyone sees it together). Other moments get just the camera push-in.

var enabled := true
var online := false
var punch := 0.0        ## 0..1, drives the camera push-in
var _active := false
var _scale := 1.0
var _hold := 0.0
var _ease := 0.3
var _rest := 0.0


func trigger(scale: float, hold: float, ease_out: float, force := false) -> void:
	if not enabled and not (online and force): return
	if _rest > 0.0 and not force: return
	_active = true
	_scale = 1.0 if online and not force else scale
	_hold = hold
	_ease = ease_out
	_rest = hold + ease_out + 1.2


func reset() -> void:
	_active = false
	_scale = 1.0
	_hold = 0.0
	_rest = 0.0
	punch = 0.0
	Engine.time_scale = 1.0


## real_delta is unscaled time.
func update(real_delta: float) -> void:
	_rest -= real_delta
	if _hold > 0.0: _hold -= real_delta
	elif _active:
		_scale = minf(1.0, _scale + real_delta / _ease)
		_active = _scale < 1.0
	punch = lerpf(punch, 1.0 if _active and _hold > 0.0 else 0.0, 1.0 - exp((-14.0 if _active else -5.0) * real_delta))
	Engine.time_scale = _scale
