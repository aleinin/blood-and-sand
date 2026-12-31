class_name CombatSim
extends RefCounted
## Fixed-step fight simulation. The host steps it; everyone else only displays it.

const ARENA_RADIUS := 12.0
const MAX_LAG := 0.3   ## most delay the host will forgive, in seconds
const EDGE := 0.05     ## blade thickness
const HERO_EDGE := 0.13  ## players get slightly generous blades, enemies do not
const NET_SPEED := 15.0
const NET_SIZE := 0.45   ## radius of thrown nets and shields
const BOUNCE_RANGE := 7.0

var fighters: Array[Fighter] = []
var events: Array[Dictionary] = []
var nets: Array[Dictionary] = []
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
	_carry(dt)
	_separate()
	_move_nets(dt)
	_bowl()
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


## Everyone a fighter could bump into.
func crowd() -> Array[Fighter]:
	return fighters


## True when an opponent is right in front, so a step should stop rather than shove.
func blocked_ahead(f: Fighter) -> bool:
	for o in crowd():
		if o.team == f.team or not o.alive() or o.state == Fighter.State.DOWN: continue
		var to := o.pos - f.pos
		var ahead := to.dot(f.forward())
		if ahead > 0.0 and ahead < Fighter.RADIUS * 2.0 + 0.1 and absf(to.cross(f.forward())) < 0.45: return true
	return false


## Test the weapon's real path between two moments of the active window against bodies.
func sweep(f: Fighter, t0: float, t1: float) -> void:
	var a := f.attack
	var lines: Array = []
	if a.area <= 0.0:
		var path := Blade.bake(f.def.look, a, f.anim())
		var last: Array = []
		for k in 5:
			var p := clampf(lerpf(t0, t1, k / 4.0) / a.active, 0.0, 1.0)
			var now: Array = path[roundi(p * Blade.SAMPLES)].map(func(s: Array) -> Array: return [f.pos + s[0].rotated(-f.yaw), f.pos + s[1].rotated(-f.yaw)])
			lines.append_array(now)
			if last.size() == now.size():   # fast tips must not skip over anyone
				for n in now.size(): lines.append([last[n][1], now[n][1]])
			last = now
	var edge := HERO_EDGE if f.def.has("abilities") else EDGE
	for other in fighters:
		if other.team == f.team or not other.alive() or f.hit_ids.has(other.id): continue
		if other.remote:
			_pending.append({"time": time, "from": f, "to": other, "attack": a, "serial": f.attack_serial, "pos": f.pos, "lines": lines, "edge": edge})
			continue
		var at := _seen_position(other, f.view_time) if f.remote else other.pos
		if not _touches(a, f.pos, lines, at, other.body() + edge): continue
		f.hit_ids.append(other.id)
		other.receive(f, self)
		if f.state != Fighter.State.ATTACK: return   # parried mid-swing


func _touches(a: Dictionary, from: Vector2, lines: Array, at: Vector2, radius: float) -> bool:
	if a.area > 0.0: return at.distance_to(from) <= float(a.area) + radius
	for s: Array in lines:
		if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) <= radius: return true
	return false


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
		if not _touches(p.attack, p.pos, p.lines, to.pos, to.body() + float(p.edge)): continue
		_landed[key] = true
		to.receive(p.from, self, p.attack)
	_pending = waiting


## Where a target was on the attacking player's screen.
func _seen_position(target: Fighter, seen: float) -> Vector2:
	for i in range(_history.size() - 1, -1, -1):
		if _history[i][0] <= seen: return _history[i][1][target.id - 1]
	return target.pos


func holding(f: Fighter) -> bool:
	for o in crowd():
		if o.held_by == f.id and o.alive(): return true
	return false


## Keep a speared fighter in front of whoever has them, or drop them if that ends.
func _carry(dt: float) -> void:
	for o in fighters:
		if o.held_by == 0: continue
		var by := by_id(o.held_by)
		if by.state == Fighter.State.ATTACK and by.attack.carry and not (by.attack.on_hit == "" and by.attack_phase() == 2):
			o.pos = o.pos.move_toward(by.pos + by.forward() * 1.3, 9.0 * dt)
			o.vel = Vector2.ZERO
		else:
			o.held_by = 0
			o.stun = o.state_time + 0.2


## Bodies slammed down knock back those standing next to them.
func splash(from: Fighter, at: Fighter, size: float) -> void:
	emit("slam", at, null, {"size": size, "pull": false})
	for o in enemies_of(from):
		if o == at or o.pos.distance_to(at.pos) > size: continue
		o.stagger(0.6, self, true)
		if o.state == Fighter.State.STAGGER: o.vel = (o.pos - at.pos).normalized() * 6.0


func throw_net(f: Fighter) -> void:
	nets.append({"from": f, "attack": f.attack, "pos": f.pos + f.forward() * 0.6, "dir": f.forward(), "left": f.attack.projectile, "bounces": int(f.attack.bounces), "last": 0})
	emit("shield_out" if f.attack.bounces > 0 else "net", f, null, {"pos": f.pos, "dir": f.forward(), "range": f.attack.projectile})


func _move_nets(dt: float) -> void:
	for n in nets:
		var speed: float = NET_SPEED * float(n.attack.flight)
		n.pos += n.dir * speed * dt
		n.left -= speed * dt
		for o in enemies_of(n.from):
			if n.left > 0.0 and o.id != n.last and o.pos.distance_to(n.pos) <= o.body() + NET_SIZE:
				o.receive(n.from, self, n.attack)
				n.left = 0.0
				_bounce(n, o)
		if n.left <= 0.0 and n.attack.bounces > 0: emit("shield_back", n.from, null, {"pos": n.pos})
	nets = nets.filter(func(n: Dictionary) -> bool: return n.left > 0.0)


## A thrown shield skips on to the next nearest enemy, or back into the same one if they are alone.
func _bounce(n: Dictionary, hit: Fighter) -> void:
	if n.bounces <= 0: return
	n.bounces -= 1
	n.last = hit.id
	var next: Fighter = null
	for o in enemies_of(n.from):
		if o == hit or o.pos.distance_to(hit.pos) > BOUNCE_RANGE: continue
		if next == null or o.pos.distance_to(hit.pos) < next.pos.distance_to(hit.pos): next = o
	if next == null: return
	n.dir = (next.pos - n.pos).normalized()
	n.left = BOUNCE_RANGE + 1.0
	emit("shield_hop", n.from, null, {"pos": n.pos, "to": next.pos})


## Anyone sent flying knocks over the companions they crash into.
func _bowl() -> void:
	for f in fighters:
		if f.state != Fighter.State.DOWN or f.state_time > 0.5 or f.vel.length() < 4.5: continue
		for o in fighters:
			if o == f or o.team != f.team or not o.alive() or o.state in [Fighter.State.DOWN, Fighter.State.BROKEN, Fighter.State.SNARED] or o.def.has("phase_at"): continue
			if o.pos.distance_to(f.pos) > 1.05: continue
			o.vel = f.vel * 0.55
			o.stun = o.def.get("down_time", 1.2)
			o._enter(Fighter.State.DOWN)
			emit("bowled", o, f)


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
		if a.alive() and not a.passing():
			for j in range(i + 1, fighters.size()):
				var b := fighters[j]
				if not b.alive() or b.passing(): continue
				var d := b.pos - a.pos
				var gap := Fighter.RADIUS * 2.0 - d.length()
				if gap > 0.0:
					var n := d.normalized() if d.length() > 0.001 else Vector2.RIGHT
					a.pos -= n * gap * 0.5
					b.pos += n * gap * 0.5
		a.pos = a.pos.limit_length(ARENA_RADIUS - Fighter.RADIUS)
