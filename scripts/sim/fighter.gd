class_name Fighter
extends RefCounted
## Authoritative state and rules for one combatant. No rendering, no input devices.
## Plane coordinates: Vector2(x, z). Yaw 0 faces -Z, positive yaw turns left.

enum State { MOVE, ATTACK, CHARGE, BLOCK, DODGE, STAGGER, BROKEN, DOWN, DEAD }

const RADIUS := 0.45
const PERFECT_PARRY := 0.15
const PARRY := 0.28
const PARRY_REARM := 0.25
const PERFECT_DODGE := 0.12
const DODGE_IFRAMES := 0.20
const DODGE_TIME := 0.46
const DODGE_LINK := 0.27   ## a dodge flows into the next move from here
const DODGE_COST := 16.0
const INPUT_BUFFER := 0.15
const CHARGE_FULL := 0.6
const CHARGE_MIN := 0.16
const BLOCK_ARC := 80.0
const BROKEN_TIME := 1.7
const COUNTER_TIME := 1.5
const SNAPSHOT := ["pos", "vel", "yaw", "state", "state_time", "attack_id", "attack_serial", "health", "stamina",
	"posture", "exhausted", "stun", "counter", "enraged", "dodge_dir", "speed_scale"]

## Extra state only the owning player needs, for prediction.
const PRIVATE := ["cooldowns", "_buffer", "_buffer_time", "_regen_delay", "_posture_delay", "_since_block",
	"_parry_armed", "_staggers", "_stagger_reset", "_immune"]

var remote := false     ## host only: controlled over the network
var view_time := 0.0    ## host only: the moment in the fight this player is currently seeing
var id := 0
var team := 0
var kind := ""
var def: Dictionary = {}
var pos := Vector2.ZERO
var prev_pos := Vector2.ZERO
var vel := Vector2.ZERO
var yaw := 0.0
var state: int = State.MOVE
var state_time := 0.0
var attack_id := ""
var attack: Dictionary = {}
var attack_serial := 0
var health := 100.0
var stamina := 100.0
var posture := 0.0      ## damage taken to balance; breaks at max_posture
var exhausted := false
var stun := 0.0         ## length of current stagger
var counter := 0.0      ## counterattack bonus window
var enraged := false
var dodge_dir := Vector2.ZERO
var speed_scale := 1.0  ## windup multiplier
var cooldowns: Dictionary = {}
var hit_ids: Array = []

var _buffer := ""
var _buffer_time := 0.0
var _regen_delay := 0.0
var _posture_delay := 0.0
var _since_block := 9.0
var _parry_armed := false
var _staggers := 0
var _stagger_reset := 0.0
var _immune := 0.0


func setup(p_kind: String, p_id: int, p_team: int, p_pos: Vector2, p_yaw: float) -> Fighter:
	kind = p_kind
	id = p_id
	team = p_team
	pos = p_pos
	prev_pos = p_pos
	yaw = p_yaw
	def = DB.fighter(kind).duplicate(true)
	health = max_health()
	stamina = max_stamina()
	return self


func max_health() -> float: return def.health
func max_stamina() -> float: return def.stamina
func max_posture() -> float: return def.posture
func alive() -> bool: return state != State.DEAD
func steady() -> bool: return _immune > 0.0
func forward() -> Vector2: return Vector2(-sin(yaw), -cos(yaw))
func windup() -> float: return attack.windup * speed_scale


func attack_phase() -> int:
	## 0 windup, 1 active, 2 recovery, -1 not attacking
	if state != State.ATTACK: return -1
	if state_time < windup(): return 0
	return 1 if state_time < windup() + attack.active else 2


func snapshot() -> Dictionary:
	var out := {}
	for key: String in SNAPSHOT: out[key] = get(key)
	return out


func apply_snapshot(data: Dictionary) -> void:
	prev_pos = pos
	for key: String in SNAPSHOT: set(key, data[key])
	attack = DB.attack(attack_id)


func values(private := false) -> Array:
	var out: Array = SNAPSHOT.map(func(key: String) -> Variant: return get(key))
	if private: out.append_array(PRIVATE.map(func(key: String) -> Variant: return get(key)))
	return out


func set_values(from: Array) -> void:
	for i in SNAPSHOT.size(): set(SNAPSHOT[i], from[i])
	if from.size() > SNAPSHOT.size():
		for i in PRIVATE.size():
			var v: Variant = from[SNAPSHOT.size() + i]
			set(PRIVATE[i], v.duplicate() if v is Dictionary else v)
	attack = DB.attack(attack_id)


func step(dt: float, input: FighterInput, sim: CombatSim) -> void:
	prev_pos = pos
	if state == State.DEAD:
		state_time += dt
		vel = vel.move_toward(Vector2.ZERO, 14.0 * dt)
		pos += vel * dt
		return
	_tick_resources(dt)
	if input.want != "":
		_buffer = input.want
		_buffer_time = INPUT_BUFFER
	state_time += dt
	match state:
		State.MOVE: _step_move(dt, input, sim)
		State.BLOCK: _step_block(dt, input, sim)
		State.ATTACK: _step_attack(dt, input, sim)
		State.CHARGE: _step_charge(dt, input, sim)
		State.DODGE:
			vel = dodge_dir * lerpf(13.5, 3.5, state_time / DODGE_TIME)
			if state_time >= DODGE_TIME: _enter(State.MOVE)
			elif state_time >= DODGE_LINK and _buffer != "dodge": _try_action(input, sim)
		State.STAGGER, State.BROKEN, State.DOWN:
			vel = vel.move_toward(Vector2.ZERO, 18.0 * dt)
			if state_time >= stun:
				if state == State.BROKEN: posture = 0.0
				if state != State.STAGGER: _immune = 0.8
				_enter(State.MOVE)
	pos += vel * dt
	_buffer_time -= dt
	if _buffer_time <= 0.0: _buffer = ""


func _tick_resources(dt: float) -> void:
	for key: String in cooldowns: cooldowns[key] = maxf(0.0, cooldowns[key] - dt)
	counter = maxf(0.0, counter - dt)
	_immune = maxf(0.0, _immune - dt)
	_since_block += dt
	_stagger_reset -= dt
	if _stagger_reset <= 0.0: _staggers = 0
	_regen_delay -= dt
	if _regen_delay <= 0.0 and state != State.ATTACK and state != State.CHARGE:
		stamina = minf(max_stamina(), stamina + (18.0 if state == State.BLOCK else 46.0) * dt)
	if exhausted and stamina >= 30.0: exhausted = false
	_posture_delay -= dt
	if _posture_delay <= 0.0 and state != State.BROKEN: posture = maxf(0.0, posture - 16.0 * dt)
	if not enraged and def.has("phase_at") and health <= max_health() * float(def.phase_at):
		enraged = true
		speed_scale = def.phase_windup


func spend(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_regen_delay = 0.4
	if stamina <= 0.0: exhausted = true


func _enter(next: int) -> void:
	if state == State.BLOCK: _since_block = 0.0
	state = next
	state_time = 0.0


func _turn(target: float, rate: float, dt: float) -> void:
	yaw = rotate_toward(yaw, target, rate * dt)


func _walk(dt: float, input: FighterInput, speed: float) -> void:
	vel = vel.move_toward(input.move.limit_length(1.0) * speed, 70.0 * dt)


func _step_move(dt: float, input: FighterInput, sim: CombatSim) -> void:
	_turn(input.yaw, def.turn, dt)
	if _try_action(input, sim): return
	if input.block:
		_start_block()
		return
	var speed: float = def.speed
	if exhausted: speed *= 0.6
	elif input.sprint and input.move.length() > 0.1 and stamina > 0.0:
		speed = def.sprint
		stamina = maxf(0.0, stamina - 13.0 * dt)
		_regen_delay = 0.3
		if stamina <= 0.0: exhausted = true
	_walk(dt, input, speed)


func _start_block() -> void:
	_parry_armed = _since_block >= PARRY_REARM and bool(def.get("can_parry", false))
	_enter(State.BLOCK)


func _step_block(dt: float, input: FighterInput, sim: CombatSim) -> void:
	_turn(input.yaw, float(def.turn) * 0.7, dt)
	if _try_action(input, sim): return
	if not input.block:
		_enter(State.MOVE)
		return
	_walk(dt, input, float(def.speed) * 0.48)


func _step_attack(dt: float, input: FighterInput, sim: CombatSim) -> void:
	var w := windup()
	var end: float = w + attack.active + attack.recovery
	if state_time < w:
		_turn(input.yaw, attack.track, dt)
		if attack.cancel and state_time < w * 0.7:
			if _buffer == "dodge" and _try_dodge(input, sim): return
			if input.block:
				_start_block()   # early cancel doubles as a feint
				return
		if attack.chargeable and input.hold and state_time >= w * 0.85:
			_enter(State.CHARGE)
			return
		var lunging: bool = state_time > w * 0.6
		vel = vel.move_toward(forward() * float(attack.lunge) if lunging else input.move * float(def.speed) * (0.55 if attack.cancel else 0.25), 80.0 * dt)
	elif state_time < w + attack.active:
		vel = forward() * float(attack.lunge)
		sim.sweep(self, state_time - w - dt, state_time - w)
	else:
		vel = vel.move_toward(Vector2.ZERO, 40.0 * dt)
		var rec: float = (state_time - w - attack.active) / attack.recovery
		if _buffer == "light" and attack.next != "" and rec > 0.1 and stamina > 0.0:
			_start_attack(attack.next, sim)
		elif input.chain and rec > 0.2 and not DB.attack(_buffer).is_empty():
			_start_attack(_buffer, sim)
		elif rec > (0.1 if attack.cancel else 0.35) and _buffer == "dodge" and _try_dodge(input, sim): return
		elif state_time >= end: _enter(State.MOVE)


func _step_charge(dt: float, input: FighterInput, sim: CombatSim) -> void:
	_turn(input.yaw, 6.0, dt)
	_walk(dt, input, 2.8)
	if _buffer == "dodge" and _try_dodge(input, sim): return
	if input.block:
		_start_block()
		return
	if (not input.hold and state_time >= CHARGE_MIN) or state_time > 2.0:
		_start_attack(def.moves["charged" if state_time >= CHARGE_FULL else "heavy"], sim)


func _try_action(input: FighterInput, sim: CombatSim) -> bool:
	if _buffer == "": return false
	if _buffer == "dodge": return _try_dodge(input, sim)
	var moves: Dictionary = def.get("moves", {})
	var next: String = moves.get(_buffer, _buffer)
	if DB.attack(next).is_empty() or exhausted or cooldowns.get(next, 0.0) > 0.0: return false
	_start_attack(next, sim)
	return true


func _try_dodge(input: FighterInput, sim: CombatSim) -> bool:
	if exhausted: return false
	_buffer = ""
	dodge_dir = input.move.normalized() if input.move.length() > 0.1 else -forward()
	spend(DODGE_COST)
	_enter(State.DODGE)
	sim.emit("dodge", self)
	return true


func _start_attack(next: String, sim: CombatSim) -> void:
	_buffer = ""
	attack_id = next
	attack = DB.attack(next)
	attack_serial += 1
	hit_ids.clear()
	if attack.cooldown > 0.0: cooldowns[next] = attack.cooldown
	spend(attack.stamina)
	_enter(State.ATTACK)
	sim.emit("attack", self)


## Resolve a weapon that has physically reached this fighter.
func receive(from: Fighter, sim: CombatSim, atk: Dictionary = from.attack) -> void:
	if state == State.DEAD: return
	var toward := (from.pos - pos).normalized()
	if state == State.DOWN: return
	if state == State.DODGE and state_time <= DODGE_IFRAMES:
		if state_time <= PERFECT_DODGE:
			stamina = minf(max_stamina(), stamina + DODGE_COST)
			counter = COUNTER_TIME
			sim.emit("perfect_dodge", self, from)
		return
	var facing := rad_to_deg(absf(forward().angle_to(toward)))
	if state == State.BLOCK and facing <= BLOCK_ARC and atk.intent != "red":
		if _parry_armed and state_time <= PARRY and not atk.guard_break:
			var perfect := state_time <= PERFECT_PARRY
			if perfect:
				counter = COUNTER_TIME
				stamina = minf(max_stamina(), stamina + 12.0)
				from.add_posture(38.0, sim, self)
				from.stagger(0.75, sim, true)
			sim.emit("perfect_parry" if perfect else "parry", self, from)
			return
		var pressure: float = atk.posture * (2.2 if atk.guard_break else 1.0)
		spend(float(atk.damage) * 0.7)
		vel = -toward * 3.0
		sim.emit("block", self, from)
		if exhausted: pressure += max_posture()
		add_posture(pressure, sim, from)
		return
	var amount: float = atk.damage
	var crit := state == State.BROKEN
	if crit: amount *= 2.2
	elif facing > 120.0: amount *= 1.3
	if from.counter > 0.0:
		amount *= 1.4
		from.counter = 0.0
	health = maxf(0.0, health - amount)
	vel = -toward * (6.0 if atk.heavy else 3.0)
	sim.emit("hit", self, from, {"amount": amount, "crit": crit, "heavy": atk.heavy or crit})
	if health <= 0.0:
		vel = -toward * 5.0
		_enter(State.DEAD)
		sim.emit("death", self, from)
		return
	if crit: return
	add_posture(float(atk.posture) * 0.7, sim, from)
	if state == State.BROKEN: return
	if atk.knockdown and _immune <= 0.0:
		stun = 1.1
		_enter(State.DOWN)
	else: stagger(0.45 if atk.heavy else 0.32, sim, atk.heavy)


func add_posture(amount: float, sim: CombatSim, from: Fighter) -> void:
	if state == State.BROKEN or state == State.DEAD: return
	posture = minf(max_posture(), posture + amount)
	_posture_delay = 1.6
	if posture >= max_posture():
		stun = BROKEN_TIME
		_enter(State.BROKEN)
		sim.emit("broken", self, from)


func stagger(time: float, _sim: CombatSim, strong: bool) -> void:
	if state == State.BROKEN or state == State.DOWN or state == State.DEAD or _immune > 0.0: return
	if not strong and (def.get("unflinching", false) or (state == State.ATTACK and attack.armor)): return
	_staggers += 1
	_stagger_reset = 2.0
	if _staggers >= int(def.max_staggers): _immune = time + 1.1   # no endless stun chains
	stun = time
	_enter(State.STAGGER)
