class_name CombatSim
extends RefCounted
## Fixed-step fight simulation. The host steps it; everyone else only displays it.

const ARENA_RADIUS := 12.0
const MAX_LAG := 0.3   ## most delay the host will forgive, in seconds

var fighters: Array[Fighter] = []
var events: Array[Dictionary] = []
var time := 0.0
var max_attackers := 1
var _tokens: Dictionary = {}
var _pending: Array[Dictionary] = []   ## swings waiting for a remote player to have seen them
var _landed: Dictionary = {}
var _history: Array = []


func add(kind: String, team: int, pos: Vector2, yaw := 0.0) -> Fighter:
	var f := Fighter.new().setup(kind, fighters.size() + 1, team, pos, yaw)
	fighters.append(f)
	return f


func by_id(id: int) -> Fighter:
	return fighters[id - 1] if id > 0 and id <= fighters.size() else null


func step(dt: float, inputs: Dictionary) -> void:
	time += dt
	for f in fighters:
		f.step(dt, inputs.get(f.id, FighterInput.new()), self)
	_separate()
	_resolve_pending()
	if fighters.any(func(f: Fighter) -> bool: return f.remote):
		_history.append([time, fighters.map(func(f: Fighter) -> Vector2: return f.pos)])
		if _history.size() > 40: _history.pop_front()
	for key: int in _tokens.keys():
		_tokens[key] -= dt
		if _tokens[key] <= 0.0 or not by_id(key).alive(): _tokens.erase(key)


func emit(type: String, who: Fighter, from: Fighter = null, extra := {}) -> void:
	var e := {"type": type, "who": who.id, "from": from.id if from else 0}
	e.merge(extra)
	events.append(e)


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


## Weapon sweep between two moments of the active window, tested against body circles.
func sweep(f: Fighter, t0: float, t1: float) -> void:
	var a := f.attack
	var p0 := clampf(t0 / a.active, 0.0, 1.0)
	var p1 := clampf(t1 / a.active, 0.0, 1.0)
	var a0 := lerpf(a.from, a.to, 0.0 if a.all_arc else p0)
	var a1 := lerpf(a.from, a.to, 1.0 if a.all_arc else p1)
	var reach: float = a.reach
	if a.from == a.to: reach *= lerpf(0.55, 1.0, p1)   # thrusts extend
	for other in fighters:
		if other.team == f.team or not other.alive() or f.hit_ids.has(other.id): continue
		if other.remote:
			_pending.append({"time": time, "from": f, "to": other, "attack": a, "serial": f.attack_serial,
				"pos": f.pos, "forward": f.forward(), "reach": reach, "a0": a0, "a1": a1})
			continue
		var at := _seen_position(other, f.view_time) if f.remote else other.pos
		if not _touches(a, f.pos, f.forward(), reach, a0, a1, at): continue
		f.hit_ids.append(other.id)
		other.receive(f, self)
		if f.state != Fighter.State.ATTACK: return   # parried mid-swing


func _touches(a: Dictionary, from: Vector2, forward: Vector2, reach: float, a0: float, a1: float, at: Vector2) -> bool:
	var offset := at - from
	var dist := offset.length()
	if dist - Fighter.RADIUS > reach: return false
	var angle := -rad_to_deg(forward.angle_to(offset))   # positive = left
	var margin: float = a.width + rad_to_deg(asin(clampf(Fighter.RADIUS / maxf(dist, 0.01), 0.0, 1.0)))
	return angle >= minf(a0, a1) - margin and angle <= maxf(a0, a1) + margin


## Enemy swings at a remote player are judged once that player has seen them, using what they did by then.
## So a parry or dodge that was on time on their screen counts.
func _resolve_pending() -> void:
	var waiting: Array[Dictionary] = []
	for p in _pending:
		var to: Fighter = p.to
		if to.view_time < p.time and time - float(p.time) < MAX_LAG:
			waiting.append(p)
			continue
		var key := [p.from.id, p.serial, to.id]
		if _landed.has(key) or not to.alive(): continue
		if not _touches(p.attack, p.pos, p.forward, p.reach, p.a0, p.a1, to.pos): continue
		_landed[key] = true
		to.receive(p.from, self, p.attack)
	_pending = waiting


## Where a target was on the attacking player's screen.
func _seen_position(target: Fighter, seen: float) -> Vector2:
	for i in range(_history.size() - 1, -1, -1):
		if _history[i][0] <= seen: return _history[i][1][target.id - 1]
	return target.pos


func request_token(f: Fighter) -> bool:
	if _tokens.has(f.id): return true
	if _tokens.size() >= max_attackers: return false
	_tokens[f.id] = 3.5
	return true


func release_token(f: Fighter) -> void:
	_tokens.erase(f.id)


func enemies_of(f: Fighter) -> Array[Fighter]:
	return fighters.filter(func(o: Fighter) -> bool: return o.team != f.team and o.alive())


func nearest_enemy(f: Fighter) -> Fighter:
	var best: Fighter = null
	for o in enemies_of(f):
		if best == null or o.pos.distance_to(f.pos) < best.pos.distance_to(f.pos): best = o
	return best


## Winning team, 0 while undecided.
func winner() -> int:
	var teams := {}
	for f in fighters:
		if f.alive(): teams[f.team] = true
	return teams.keys()[0] if teams.size() == 1 else 0


func _separate() -> void:
	for i in fighters.size():
		var a := fighters[i]
		if a.alive():
			for j in range(i + 1, fighters.size()):
				var b := fighters[j]
				if not b.alive(): continue
				var d := b.pos - a.pos
				var gap := Fighter.RADIUS * 2.0 - d.length()
				if gap > 0.0:
					var n := d.normalized() if d.length() > 0.001 else Vector2.RIGHT
					a.pos -= n * gap * 0.5
					b.pos += n * gap * 0.5
		a.pos = a.pos.limit_length(ARENA_RADIUS - Fighter.RADIUS)
