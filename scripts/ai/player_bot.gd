class_name PlayerBot
extends RefCounted
## Plays the hero for automated tests and screenshots. skill 0 = mashes attack, 1 = reads telegraphs and takes turns.

var me: Fighter
var skill := 1.0
var novice := false   ## swings a lot, blocks late and clumsily, never times anything
var rng := RandomNumberGenerator.new()
var _serial := {}
var _plan := {}
var _dodge := {}
var _think := 0.0
var _pick := ""


func _init(f: Fighter, p_skill: float, seed_value: int) -> void:
	me = f
	skill = p_skill
	rng.seed = seed_value


func think(dt: float, sim: CombatSim) -> FighterInput:
	var input := FighterInput.new()
	var t := sim.nearest_enemy(me)
	if t == null: return input
	var threat: Fighter = null
	for e in sim.enemies_of(me):
		if e.attack_phase() in [0, 1] and e.pos.distance_to(me.pos) < e.range_of(e.attack_id) + 0.6:
			threat = e
	if threat: t = threat
	var to := t.pos - me.pos
	var dir := to.normalized()
	input.yaw = atan2(-dir.x, -dir.y)
	if threat and novice:
		if _serial.get(threat.id, -1) != threat.attack_serial:
			_serial[threat.id] = threat.attack_serial
			_plan[threat.id] = rng.randf() < 0.75
			_dodge[threat.id] = rng.randf_range(0.22, 0.5)   # how long they take to notice
		if _plan[threat.id] and threat.state_time > _dodge[threat.id]:
			if threat.attack.intent == "red" and rng.randf() < 0.05:
				input.move = dir.orthogonal()
				input.want = "dodge"
			else: input.block = true
			return input
	elif threat:
		if _serial.get(threat.id, -1) != threat.attack_serial:
			_serial[threat.id] = threat.attack_serial
			_plan[threat.id] = rng.randf() < skill
			_dodge[threat.id] = rng.randf() < 0.3
		if _plan[threat.id]:
			var left: float = threat.windup() - threat.state_time
			if threat.attack.intent == "red":
				input.move = dir.orthogonal()
				if left < 0.05 and me.state != Fighter.State.DODGE: input.want = "dodge"
			elif _dodge[threat.id]:
				input.move = [dir.orthogonal(), -dir.orthogonal(), -dir][threat.attack_serial % 3]
				if left < 0.02 and me.state != Fighter.State.DODGE: input.want = "dodge"
			elif left < 0.09: input.block = true
			return input
	_think -= dt
	if _think <= 0.0:
		_think = 0.5
		_pick = ["a1", "a2", "a3"][rng.randi() % 3] if skill > 0.0 and rng.randf() < 0.45 else "light"
	if skill > 0.0 and me.ult >= Fighter.ULT_MAX and to.length() < 2.4: input.want = "ult"
	elif skill > 0.0 and not novice and t.steady() and rng.randf() < skill and t.state != Fighter.State.ATTACK:   # their turn
		if to.length() < 2.6: input.move = -dir * 0.7
	else:
		var move: String = me.def.moves[_pick]
		if me.cooldowns.get(move, 0.0) > 0.0: _pick = "light"
		if to.length() > me.range_of(me.def.moves[_pick]) * 0.85: input.move = dir
		elif me.stamina > (25.0 if skill > 0.0 else 0.0): input.want = _pick
	return input
