class_name Brain
extends RefCounted
## Enemy decision making. Produces ordinary FighterInput, so enemies obey the same rules as players.

enum Mode { CIRCLE, COMMIT, RETREAT }

var me: Fighter
var ai: Dictionary
var rng := RandomNumberGenerator.new()
var mode: int = Mode.CIRCLE
var timer := 1.2
var strafe := 1.0
var sequence: Array = []
var _last_serial := 0
var _seen_serial := 0
var _guard_in := -1.0
var _guard_for := 0.0
var _target_guarding := 0.0
var _beat := 0
var _reacted := false
var _was_enraged := false
var _answer := false


func _init(fighter: Fighter, seed_value := 0) -> void:
	me = fighter
	ai = fighter.def.ai
	rng.seed = seed_value + fighter.id * 7919
	timer = rng.randf_range(0.5, 0.9)


func think(dt: float, sim: CombatSim) -> FighterInput:
	var input := FighterInput.new()
	var target := sim.nearest_enemy(me)
	if target == null or not me.alive(): return input
	var to := target.pos - me.pos
	var dist := to.length()
	var dir := to.normalized()
	input.yaw = atan2(-dir.x, -dir.y)
	_target_guarding = _target_guarding + dt if target.state == Fighter.State.BLOCK else maxf(0.0, _target_guarding - dt * 2.0)
	timer -= dt
	if me.state in [Fighter.State.STAGGER, Fighter.State.BROKEN, Fighter.State.DOWN, Fighter.State.SNARED]:
		_disengage(sim, 0.35)
		if me.steady() and me.state == Fighter.State.STAGGER:
			_answer = true   # done being comboed: take a turn
		return input
	if _answer and me.state == Fighter.State.MOVE:
		_answer = false
		mode = Mode.CIRCLE
		timer = 0.0
		if rng.randf() < float(ai.evade):   # hop clear first
			input.move = (-dir + dir.orthogonal() * strafe * 0.5).normalized()
			input.want = "dodge"
			timer = 0.42
		return input
	_consider_guard(dt, target, dist)
	match mode:
		Mode.CIRCLE:
			var want: float = ai.range
			var radial := clampf((dist - want) * 1.2, -1.0, 1.0)
			input.move = (dir * radial + dir.orthogonal() * strafe * 0.6).limit_length(1.0)
			input.sprint = dist > want + 3.5
			if me.pos.length() > CombatSim.ARENA_RADIUS - 1.5: strafe = -strafe if rng.randf() < 0.05 else strafe
			if timer <= 0.0:
				if me.stamina < 30.0 or not sim.request_token(me):
					timer = 0.4
				else:
					sequence = _choose(target, dist, dir, sim)
					_last_serial = me.attack_serial
					mode = Mode.COMMIT
					timer = 2.6
		Mode.COMMIT:
			_commit(input, dir, dist, sim)
		Mode.RETREAT:
			input.move = (-dir * 0.8 + dir.orthogonal() * strafe * 0.5) if dist < float(ai.range) else Vector2.ZERO
			if timer <= 0.0:
				mode = Mode.CIRCLE
				timer = rng.randf_range(ai.rest[0], ai.rest[1]) * (0.65 if me.enraged else 1.0)
	if _guard_for > 0.0 and mode != Mode.COMMIT: input.block = true
	return input


func _commit(input: FighterInput, dir: Vector2, dist: float, sim: CombatSim) -> void:
	if me.attack_serial != _last_serial:
		_last_serial = me.attack_serial
		sequence.pop_front()
		if not sequence.is_empty() and rng.randf() < float(ai.mistake): sequence.clear()   # loses nerve mid-combo
	if sequence.is_empty():
		if me.state != Fighter.State.ATTACK: _disengage(sim, 0.3)
		return
	if me.state == Fighter.State.ATTACK:
		if me.attack_phase() == 2:
			input.want = sequence[0]
			input.chain = true
		return
	if dist <= me.range_of(sequence[0]) * 0.93: input.want = sequence[0]
	elif timer <= 0.0: _disengage(sim, 0.2)
	else:
		input.move = dir
		input.sprint = dist > 4.5


func _disengage(sim: CombatSim, time: float) -> void:
	sequence.clear()
	sim.release_token(me)
	mode = Mode.RETREAT
	timer = time
	strafe = 1.0 if rng.randf() < 0.5 else -1.0


## Reacts to visible swings after a human-like delay, and not every time.
func _consider_guard(dt: float, target: Fighter, dist: float) -> void:
	_guard_for -= dt
	if target.attack_serial != _seen_serial:
		_seen_serial = target.attack_serial
		if target.state == Fighter.State.ATTACK and dist < 3.2 and me.stamina > 15.0 and rng.randf() < float(ai.block_chance):
			_guard_in = rng.randf_range(0.10, 0.28)
	if _guard_in > 0.0:
		_guard_in -= dt
		if _guard_in <= 0.0: _guard_for = rng.randf_range(0.4, 0.9)


## Plays the fighter's fixed cycle in order so it can be learned. A reaction may cut in, but never twice running.
func _choose(target: Fighter, dist: float, dir: Vector2, sim: CombatSim) -> Array:
	var facts := {
		"blocking": _target_guarding > 0.7,
		"retreating": target.vel.dot(dir) > 2.5 and dist > 3.5,
		"surrounded": sim.enemies_of(me).filter(func(o: Fighter) -> bool: return o.pos.distance_to(me.pos) < 3.0).size() > 1,
	}
	if not _reacted:
		for when: String in ai.reactions:
			if facts[when]:
				_reacted = true
				return ai.reactions[when].duplicate()
	_reacted = false
	if me.enraged and not _was_enraged:
		_was_enraged = true
		_beat = 0
	var cycle: Array = ai.enraged_cycle if me.enraged else ai.cycle
	_beat += 1
	return cycle[(_beat - 1) % cycle.size()].duplicate()
