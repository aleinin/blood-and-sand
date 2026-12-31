class_name CombatSim
extends RefCounted
## Fixed-step fight simulation. The host steps it; everyone else only displays it.

const ARENA_RADIUS := 12.0
const MAX_ATTACKERS := 1

var fighters: Array[Fighter] = []
var events: Array[Dictionary] = []
var time := 0.0
var _tokens: Dictionary = {}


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
		var offset := other.pos - f.pos
		var dist := offset.length()
		if dist - Fighter.RADIUS > reach: continue
		var angle := -rad_to_deg(f.forward().angle_to(offset))   # positive = left
		var margin: float = a.width + rad_to_deg(asin(clampf(Fighter.RADIUS / maxf(dist, 0.01), 0.0, 1.0)))
		if angle < minf(a0, a1) - margin or angle > maxf(a0, a1) + margin: continue
		f.hit_ids.append(other.id)
		other.receive(f, self)
		if f.state != Fighter.State.ATTACK: return   # parried mid-swing


func request_token(f: Fighter) -> bool:
	if _tokens.has(f.id): return true
	if _tokens.size() >= MAX_ATTACKERS: return false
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
