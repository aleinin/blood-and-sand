class_name Fighter
extends RefCounted
## Authoritative state and rules for one combatant. No rendering, no input devices.
## Plane coordinates: Vector2(x, z). Yaw 0 faces -Z, positive yaw turns left.

enum State { MOVE, ATTACK, CHARGE, BLOCK, DODGE, STAGGER, BROKEN, DOWN, DEAD, SNARED }

const RADIUS := 0.42            ## personal space, not the hit area (see Blade.body_radius)
const PERFECT_PARRY := 0.15
const PARRY := 0.28
const PARRY_REARM := 0.25
const PERFECT_DODGE := 0.12
const DODGE_IFRAMES := 0.20
const DODGE_TIME := 0.46
const DODGE_LINK := 0.27        ## a dodge flows into the next move from here
const DODGE_COST := 16.0
const INPUT_BUFFER := 0.18
const COMMIT := 0.3             ## share of the windup in which an attack can still be called off
const CHARGE_FULL := 0.6
const CHARGE_MIN := 0.16
const BLOCK_ARC := 80.0
const BROKEN_TIME := 1.7
const COUNTER_TIME := 1.5
const ULT_MAX := 100.0
const ULT_GAIN := {"perfect_parry": 40.0, "perfect_dodge": 40.0, "parry": 20.0, "broken": 20.0, "kill": 20.0, "crit": 8.0}
const ULT_PER_DAMAGE := 0.2
const ULT_PER_SECOND := 4.0
const RIPOSTE_TIME := 1.6
const FRENZY_MAX := 6
const FRENZY_TIME := 3.0
const SNAPSHOT := ["pos", "vel", "yaw", "state", "state_time", "attack_id", "attack_serial", "health", "stamina",
	"posture", "exhausted", "stun", "counter", "enraged", "dodge_dir", "speed_scale", "braced", "held_by", "frenzy", "frenzy_time", "riposte"]
## Extra state only the owning player needs, for prediction.
const PRIVATE := ["cooldowns", "ult", "_buffer", "_buffer_time", "_regen_delay", "_posture_delay", "_since_block",
	"_parry_armed", "_staggers", "_stagger_reset"]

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
var ult := 0.0
var exhausted := false
var stun := 0.0         ## length of the current stagger, fall or snare
var counter := 0.0      ## counterattack bonus window
var braced := 0.0       ## seconds left during which hits no longer stagger
var enraged := false
var riposte := 0.0      ## seconds left in which a light attack becomes the riposte
var frenzy := 0         ## dual swords: hits landed in a row, each making me faster and stronger
var frenzy_time := 0.0
var held_by := 0        ## id of the fighter who has me on their spear
var dodge_dir := Vector2.ZERO
var speed_scale := 1.0  ## windup multiplier
var cooldowns: Dictionary = {}
var hit_ids: Array = []

var boons: Array = []        ## slot machine rewards, [id, rarity]
var mods: Dictionary = {}    ## their summed strength by id
var power := 1.0             ## damage multiplier for tougher laps
var burning := 0.0           ## host only: seconds left on fire
var _burn := 0.0
var _burn_from: Fighter
var _defied := false
var _buffer := ""
var _buffer_time := 0.0
var _regen_delay := 0.0
var _posture_delay := 0.0
var _since_block := 9.0
var _parry_armed := false
var _staggers := 0
var _stagger_reset := 0.0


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
func steady() -> bool: return braced > 0.0
func forward() -> Vector2: return Vector2(-sin(yaw), -cos(yaw))
func windup() -> float: return attack.windup * speed_scale / (1.0 + haste())
func haste() -> float: return mod("haste") + frenzy * 0.04
func mod(key: String) -> float: return mods.get(key, 0.0)
func cooldown_of(move: String) -> float: return float(DB.attack(move).cooldown) * (1.0 - minf(0.7, mod("cooldown")))
func heal(amount: float) -> void: if alive(): health = minf(max_health(), health + amount)


## Called once, before the fight starts.
func take_boons(list: Array) -> void:
	for b: Variant in list:
		if not Boons.valid(b): continue
		boons.append(b)
		mods[b[0]] = mod(b[0]) + Boons.value(b[0], b[1])
	def.health *= 1.0 + mod("health")
	def.stamina *= 1.0 + mod("stamina")
	def.speed *= 1.0 + mod("speed")
	def.sprint *= 1.0 + mod("speed")
	health = max_health()
	stamina = max_stamina()
	if mod("start") > 0.0: ult = ULT_MAX


func body() -> float: return Blade.body_radius(def.look)


## How far straight ahead a move is sure to land, whichever version plays.
func range_of(move: String) -> float:
	return Blade.range_ahead(self, move)


## Which version of the current move is playing. Everyone in the fight works out the same answer.
func anim() -> String:
	return anim_of(attack_id, attack_serial)


func anim_of(move: String, serial: int) -> String:
	var options: Array = DB.attack(move).anims
	return options[(serial * 5 + id * 3) % options.size()]


## The attack that would come out next: the current one until its swing ends, then whatever the attack button gives.
func next_move() -> String:
	if state == State.ATTACK:
		if attack_phase() < 2: return attack_id
		if attack.auto != "": return attack.auto
		if attack.next != "" and riposte <= 0.0: return attack.next
	if state == State.CHARGE: return def.moves["charged" if state_time >= CHARGE_FULL else "heavy"]
	return def.moves["riposte" if riposte > 0.0 else "light"]


func attack_phase() -> int:
	## 0 windup, 1 active, 2 recovery, -1 not attacking
	if state != State.ATTACK: return -1
	if state_time < windup(): return 0
	return 1 if state_time < windup() + attack.active else 2


func passing() -> bool:
	return (attack_phase() == 1 and attack.evade) or (attack_phase() == 0 and attack.leap)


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
	if burning > 0.0: _smoulder(dt, sim)
	match state:
		State.MOVE: _step_move(dt, input, sim)
		State.BLOCK: _step_block(dt, input, sim)
		State.ATTACK: _step_attack(dt, input, sim)
		State.CHARGE: _step_charge(dt, input, sim)
		State.DODGE:
			vel = dodge_dir * lerpf(13.0, 2.5, state_time / DODGE_TIME)
			if state_time >= DODGE_TIME: _enter(State.MOVE)
			elif state_time >= DODGE_LINK and _buffer != "dodge": _try_action(input, sim)
		_:
			vel = vel.move_toward(Vector2.ZERO, 18.0 * dt)
			if state_time >= stun:
				if state == State.BROKEN: posture = 0.0
				if state != State.STAGGER: braced = maxf(braced, 0.8)
				_enter(State.MOVE)
	pos += vel * dt
	_buffer_time -= dt
	if _buffer_time <= 0.0: _buffer = ""


func _tick_resources(dt: float) -> void:
	for key: String in cooldowns: cooldowns[key] = maxf(0.0, cooldowns[key] - dt)
	counter = maxf(0.0, counter - dt)
	braced = maxf(0.0, braced - dt)
	riposte = maxf(0.0, riposte - dt)
	frenzy_time = maxf(0.0, frenzy_time - dt)
	if frenzy_time <= 0.0: frenzy = 0
	gain_ult(ULT_PER_SECOND * dt)
	_since_block += dt
	_stagger_reset -= dt
	if _stagger_reset <= 0.0: _staggers = 0
	_regen_delay -= dt
	if _regen_delay <= 0.0 and state != State.ATTACK and state != State.CHARGE:
		stamina = minf(max_stamina(), stamina + (18.0 if state == State.BLOCK else 46.0) * (1.0 + mod("stamina")) * dt)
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


func gain_ult(amount: float) -> void:
	if def.has("abilities") and not (state == State.ATTACK and attack.ult): ult = minf(ULT_MAX, ult + amount * (1.0 + mod("ult")))


func _enter(next: int) -> void:
	if state == State.BLOCK: _since_block = 0.0
	state = next
	state_time = 0.0
	held_by = 0


func _turn(target: float, rate: float, dt: float) -> void:
	yaw = rotate_toward(yaw, target, rate * dt)


## Walking backward or sideways is slower, and speed takes a moment to build.
func _walk(dt: float, input: FighterInput, speed: float) -> void:
	var move := input.move.limit_length(1.0)
	var facing := forward().dot(move.normalized())
	var goal := move * speed * lerpf(0.78, 1.0, clampf(facing + 0.6, 0.0, 1.0))
	vel = vel.move_toward(goal, (42.0 if goal.length() > vel.length() else 58.0) * dt)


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
	_walk(dt, input, float(def.speed) * float(def.get("block_speed", 0.48)))


## Attacks commit: after the first moment there is no steering or stopping, and the body steps into the blow.
func _step_attack(dt: float, input: FighterInput, sim: CombatSim) -> void:
	var w := windup()
	var active: float = attack.active
	if state_time < w:
		_turn(input.yaw, float(attack.track) * (1.0 if state_time < w * 0.7 else 0.25), dt)
		var shield: bool = def.get("guard_cancel", false)   # the shield can come up late in a windup, but never mid-swing
		if attack.cancel and state_time < w * (0.8 if shield else COMMIT):
			if _buffer == "dodge" and state_time < w * COMMIT and _try_dodge(input, sim): return
			if input.block:
				_start_block()
				return
		if attack.chargeable and input.hold and state_time >= w * 0.85:
			_enter(State.CHARGE)
			return
	if state_time < w + active:
		if attack.drift > 0.0: _walk(dt, input, float(def.speed) * float(attack.drift))   # steerable whirlwind
		else: _step_forward(dt, w, active, sim)
		if state_time >= w:
			if attack.area > 0.0 and not attack.evade and attack_phase() == 1 and state_time - dt < w: sim.emit("slam", self, null, {"size": attack.area, "pull": attack.pull > 0.0})
			if attack.projectile > 0.0:
				if state_time - dt < w: sim.throw_net(self)
			else: sim.sweep(self, state_time - w - dt, state_time - w)
		return
	vel = vel.move_toward(Vector2.ZERO, 60.0 * dt)
	var rec: float = (state_time - w - active) * (1.0 + haste()) / maxf(attack.recovery, 0.001)
	if attack.on_hit != "" and (sim.holding(self) if attack.carry else not hit_ids.is_empty()):
		_start_attack(attack.on_hit, sim, true)
		return
	if attack.auto != "":
		if rec >= 1.0: _start_attack(attack.auto, sim, true)
		return
	if input.block and rec > 0.25 and def.get("guard_cancel", false) and not attack.ult:
		_start_block()
		return
	if _buffer == "light" and riposte > 0.0 and rec > 0.2: _start_attack(def.moves.riposte, sim)
	elif _buffer == "light" and attack.next != "" and rec > 0.35 and stamina > 0.0: _start_attack(attack.next, sim)
	elif input.chain and rec > 0.2 and not DB.attack(_buffer).is_empty(): _start_attack(_buffer, sim)
	elif rec > (0.45 if attack.cancel else 0.6) and _buffer == "dodge" and _try_dodge(input, sim): return
	elif rec > 0.6 and _buffer != "light" and _buffer != "dodge" and not input.chain and _try_action(input, sim): return
	elif rec >= 1.0: _enter(State.MOVE)


func _step_forward(dt: float, w: float, active: float, sim: CombatSim) -> void:
	var speed := 0.0
	if attack.leap:
		if state_time > w * 0.15 and state_time < w: speed = attack.step / (w * 0.85)
	elif attack.dash:
		if state_time >= w: speed = attack.step / active
	else:
		var span := w * 0.4 + active
		var u := (state_time - w * 0.6) / span
		if u > 0.0: speed = attack.step / span * PI * 0.5 * sin(PI * u)
		if speed > 0.0 and not attack.evade and not attack.leap and sim.blocked_ahead(self): speed = 0.0
	if speed > 0.0: vel = forward() * speed
	else: vel = vel.move_toward(Vector2.ZERO, 50.0 * dt)


func _step_charge(dt: float, input: FighterInput, sim: CombatSim) -> void:
	_turn(input.yaw, 6.0, dt)
	_walk(dt, input, 1.6)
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
	if _buffer == "light" and riposte > 0.0: next = moves.riposte
	var a := DB.attack(next)
	if a.is_empty() or cooldowns.get(next, 0.0) > 0.0: return false
	if a.ult:
		if ult < ULT_MAX: return false
		ult = 0.0
		sim.emit("ult", self)
	elif exhausted: return false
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


func moves_to(kind_of: String, move: String) -> bool: return def.has("moves") and def.moves.get(kind_of, "") == move


func _start_attack(next: String, sim: CombatSim, free := false) -> void:
	_buffer = ""
	if moves_to("riposte", next): riposte = 0.0
	attack_id = next
	attack = DB.attack(next)
	attack_serial += 1
	hit_ids.clear()
	if attack.cooldown > 0.0: cooldowns[next] = cooldown_of(next)
	if not free: spend(attack.stamina)
	_enter(State.ATTACK)
	sim.emit("attack", self)


## Resolve a weapon that has physically reached this fighter.
func receive(from: Fighter, sim: CombatSim, atk: Dictionary = from.attack) -> void:
	if state == State.DEAD or passing(): return
	var floored := state == State.DOWN
	if floored and def.has("abilities"): return   # players are safe while down; enemies are not
	var toward := (from.pos - pos).normalized()
	if state == State.DODGE and state_time <= DODGE_IFRAMES:
		if state_time <= PERFECT_DODGE:
			stamina = minf(max_stamina(), stamina + DODGE_COST)
			counter = COUNTER_TIME
			gain_ult(ULT_GAIN.perfect_dodge * _mastery())
			sim.emit("perfect_dodge", self, from)
			if def.get("frenzy", false): cooldowns[def.moves.a3] = 0.0
			_on_perfect(sim)
		return
	var facing := rad_to_deg(absf(forward().angle_to(toward)))
	var guarding := state == State.BLOCK and facing <= float(def.get("block_arc", BLOCK_ARC))
	if guarding and not atk.intent in ["red", "purple"]:
		var ease: float = def.get("parry_window", 1.0)
		if _parry_armed and state_time <= PARRY * ease and not atk.guard_break:
			var perfect := state_time <= PERFECT_PARRY * ease
			gain_ult(ULT_GAIN["perfect_parry" if perfect else "parry"] * (_mastery() if perfect else 1.0))
			if perfect:
				counter = COUNTER_TIME
				stamina = minf(max_stamina(), stamina + 12.0)
				from.braced = 0.0
				from.add_posture(38.0, sim, self)
				from.stagger(0.75, sim, true)
			elif def.has("parry_stagger"): from.stagger(def.parry_stagger, sim, false)
			sim.emit("perfect_parry" if perfect else "parry", self, from)
			if perfect: _on_perfect(sim)
			_arm_riposte()
			return
		var weak: float = def.get("guard", 1.0)   # blades and shafts block worse than a shield
		spend(float(atk.damage) * 0.7 * weak)
		vel = -toward * 3.0
		sim.emit("block", self, from)
		gain_ult(def.get("block_ult", 0.0))
		_arm_riposte()
		add_posture(float(atk.posture) * weak * (2.2 if atk.guard_break else 1.0) + (max_posture() if exhausted else 0.0), sim, from)
		return
	var amount: float = float(atk.damage) * from.power * (1.0 + from.mod("damage") + from.frenzy * 0.04) * (1.0 - minf(0.6, mod("armor")))
	if guarding and atk.intent == "red": amount *= float(def.get("red_guard", 1.0))   # a big shield still takes the edge off
	var crit := state == State.BROKEN
	var held := held_by == from.id
	if crit: amount *= 2.0 + from.mod("crit")
	elif state == State.SNARED: amount *= 1.2
	elif facing > 120.0: amount *= 1.3
	if from.counter > 0.0 and not atk.ult:
		amount *= 1.0 + 0.4 * from._mastery() + from.mod("counter")
		from.counter = 0.0
	var unstoppable: bool = state == State.ATTACK and attack.ult
	if unstoppable: amount *= 0.35
	health = maxf(0.0, health - amount)
	frenzy = 0
	if from.def.get("frenzy", false):
		from.frenzy = mini(FRENZY_MAX, from.frenzy + 1)
		from.frenzy_time = FRENZY_TIME
	from.heal(amount * from.mod("leech"))
	if from.mod("burn") > 0.0:
		if burning <= 0.0: burning = 3.0
		else: burning = maxf(burning, 2.5 + fmod(burning, 0.5))
		_burn = from.mod("burn") / 6.0
		_burn_from = from
	if not atk.ult: from.gain_ult(amount * ULT_PER_DAMAGE + (ULT_GAIN.crit if crit else 0.0))
	if not unstoppable:
		vel = toward * float(atk.pull) if atk.pull > 0.0 else -toward * (float(atk.knock) if atk.knock > 0.0 else (6.0 if atk.heavy else 3.4))
	sim.emit("hit", self, from, {"amount": amount, "crit": crit, "heavy": atk.heavy or crit})
	if health <= 0.0 and _defy(sim): return
	if health <= 0.0:
		vel = -toward * maxf(5.0, atk.knock)
		_enter(State.DEAD)
		if not atk.ult: from.gain_ult(ULT_GAIN.kill)
		sim.emit("death", self, from)
		return
	if unstoppable or crit: return
	if floored and not (atk.carry or atk.snare > 0.0):   # stay down: a floored enemy is a chance, not an escape
		vel *= 0.4
		return
	if atk.carry and atk.on_hit != "" and not sim.holding(from):
		stun = 3.0   # until the spearman lets go
		_enter(State.SNARED)
		held_by = from.id
		sim.emit("impaled", self, from)
		return
	if atk.snare > 0.0:
		stun = float(atk.snare) * float(def.get("snare_scale", 1.0))
		_enter(State.SNARED)
		sim.emit("snared", self, from)
		return
	add_posture(float(atk.posture) * 0.7, sim, from)
	if state == State.BROKEN or state == State.SNARED and not held: return
	if atk.splash > 0.0: sim.splash(from, self, atk.splash)
	if atk.knockdown and (braced <= 0.0 or atk.ult or atk.sure or held):
		stun = def.get("down_time", 1.2)
		_enter(State.DOWN)
	else: stagger(atk.stagger if atk.stagger > 0.0 else (0.45 if atk.heavy else 0.32), sim, atk.heavy)


func _arm_riposte() -> void:
	if def.has("moves") and def.moves.has("riposte"): riposte = RIPOSTE_TIME


func _on_perfect(sim: CombatSim) -> void:
	heal(mod("mend"))
	if mod("shock") > 0.0: sim.splash(self, self, mod("shock"))


func _defy(sim: CombatSim) -> bool:
	if _defied or mod("defy") <= 0.0: return false
	_defied = true
	health = max_health() * minf(1.0, mod("defy"))
	braced = 1.5
	sim.emit("defied", self)
	return true


## Fire ticks twice a second and can kill.
func _smoulder(dt: float, sim: CombatSim) -> void:
	var was := ceili(burning * 2.0)
	burning = maxf(0.0, burning - dt)
	if ceili(burning * 2.0) == was: return
	health = maxf(0.0, health - _burn)
	sim.emit("burn", self, _burn_from, {"amount": _burn})
	if health <= 0.0 and not _defy(sim):
		burning = 0.0
		_enter(State.DEAD)
		sim.emit("death", self, _burn_from)


## How much this weapon rewards perfect timing. Forgiving weapons gain less from it.
func _mastery() -> float:
	return def.get("mastery", 1.0)


func add_posture(amount: float, sim: CombatSim, from: Fighter) -> void:
	if state == State.BROKEN or state == State.DEAD: return
	posture = minf(max_posture(), posture + amount)
	_posture_delay = 1.6
	if posture >= max_posture():
		stun = BROKEN_TIME
		_enter(State.BROKEN)
		from.gain_ult(ULT_GAIN.broken)
		sim.emit("broken", self, from)


## Every hit interrupts, but only a few in a row. Then the fighter braces and gets a turn.
func stagger(time: float, sim: CombatSim, strong: bool) -> void:
	if state in [State.BROKEN, State.DOWN, State.DEAD, State.SNARED] or braced > 0.0: return
	if state == State.ATTACK and (attack.ult or attack.intent == "red" or (attack.armor and not strong)): return
	_staggers += 1
	_stagger_reset = 1.6
	time *= float(def.get("flinch", 1.0))
	if _staggers >= int(def.max_staggers):
		_staggers = 0
		braced = time + 1.2
		sim.emit("braced", self)
	stun = time
	_enter(State.STAGGER)
