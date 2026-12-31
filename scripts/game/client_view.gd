class_name ClientView
extends RefCounted
## What a joined player sees: everyone else slightly in the past and smooth, themselves right now.

const BEHIND := 0.07

var time := 0.0
var latest := 0.0
var _snaps: Array = []
var _sent: Array = []      ## inputs the host has not confirmed yet
var _seq := 0
var _predict := PredictSim.new()
var _me: Fighter
var _sim: CombatSim


func setup(sim: CombatSim, me: Fighter) -> void:
	_sim = sim
	_me = me
	_predict.others = sim.fighters


func receive(at: float, fighters: Array, ack: int, own: Array, events: Array) -> void:
	if fighters.size() != _sim.fighters.size() or (at <= latest and latest > 0.0): return
	latest = at
	_snaps.append({"time": at, "fighters": fighters, "events": events})
	# Take the host's word for my state, then replay what it has not seen yet.
	_me.set_values(own)
	_sent = _sent.filter(func(s: Array) -> bool: return s[0] > ack)
	for s: Array in _sent: _predict.advance(_me, s[1], s[2])


## Advance the display clock. Returns events whose moment has come.
func advance(delta: float) -> Array:
	if _snaps.is_empty(): return []
	time += delta
	var off := latest - BEHIND - time
	time += off if absf(off) > 0.3 and Engine.time_scale >= 1.0 else off * 0.06
	var due: Array = []
	while _snaps.size() > 1 and _snaps[1].time <= time:
		due.append_array(_snaps[0].events)
		_snaps.pop_front()
	var a: Dictionary = _snaps[0]
	if a.time <= time:
		due.append_array(a.events)
		a.events = []
	var b: Dictionary = _snaps[1] if _snaps.size() > 1 else a
	var span: float = b.time - a.time
	var t := clampf((time - a.time) / span, 0.0, 1.0) if span > 0.0 else 0.0
	for i in _sim.fighters.size():
		var f := _sim.fighters[i]
		if f == _me: continue
		var was := f.pos
		f.set_values(a.fighters[i])
		f.prev_pos = was
		f.pos = f.pos.lerp(b.fighters[i][0], t)
		f.yaw = lerp_angle(f.yaw, b.fighters[i][2], t)
		f.state_time += clampf(time - float(a.time), 0.0, 0.1)
	return due


func act(delta: float, input: FighterInput) -> int:
	_seq += 1
	_sent.append([_seq, delta, input])
	if _sent.size() > 90: _sent.pop_front()
	_predict.advance(_me, delta, input)
	return _seq
