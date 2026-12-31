class_name PredictSim
extends CombatSim
## Runs only the local player on a client, so moves respond instantly. Hits are left to the host.

var others: Array[Fighter] = []


func crowd() -> Array[Fighter]: return others
func throw_net(_f: Fighter) -> void: pass
func sweep(_f: Fighter, _t0: float, _t1: float) -> void: pass
func emit(_type: String, _who: Fighter, _from: Fighter = null, _extra := {}) -> void: pass


func advance(me: Fighter, dt: float, input: FighterInput) -> void:
	me.step(dt, input, self)
	if not me.alive() or me.passing(): return
	for o in others:
		if o == me or not o.alive(): continue
		var d := me.pos - o.pos
		var gap := Fighter.RADIUS * 2.0 - d.length()
		if gap > 0.0 and d.length() > 0.001: me.pos += d.normalized() * gap * 0.5
	me.pos = me.pos.limit_length(ARENA_RADIUS - Fighter.RADIUS)
