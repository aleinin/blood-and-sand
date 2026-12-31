class_name PlayerBot
extends RefCounted
## Plays the hero for automated tests and screenshots. skill 0 = mashes attack, 1 = reads telegraphs.

var me: Fighter
var skill := 1.0
var rng := RandomNumberGenerator.new()
var _serial := {}
var _plan := {}
var _dodge := {}


func _init(f: Fighter, p_skill: float, seed_value: int) -> void:
	me = f
	skill = p_skill
	rng.seed = seed_value


func think(_dt: float, sim: CombatSim) -> FighterInput:
	var input := FighterInput.new()
	var t := sim.nearest_enemy(me)
	if t == null: return input
	var threat: Fighter = null
	for e in sim.enemies_of(me):
		if e.attack_phase() in [0, 1] and e.pos.distance_to(me.pos) < e.attack.reach + e.attack.lunge * 0.6 + 0.8:
			threat = e
	if threat: t = threat
	var to := t.pos - me.pos
	var dir := to.normalized()
	input.yaw = atan2(-dir.x, -dir.y)
	if threat:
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
	if to.length() > 2.0: input.move = dir
	elif me.stamina > (25.0 if skill > 0.0 else 0.0): input.want = "light"
	return input
